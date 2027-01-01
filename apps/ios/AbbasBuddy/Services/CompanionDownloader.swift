import Foundation

// MARK: - Companion mode client (README §2.5)
//
// Talks to the existing Windows helper's LAN API (apps/helper):
//   POST /analyse            {url}                       -> title/thumbnail
//   POST /downloads          {url, max_height, quality_mode,
//                             rights_confirmed}          -> job (201)
//   GET  /downloads/{id}                                 -> state/progress
//   GET  /downloads/{id}/file                            -> finished MP4
//   POST /downloads/{id}/cancel
// Auth is the helper's Bearer pairing token. The laptop runs the
// audited v1.6.1 selection + ffprobe proof + repair; the phone still
// re-verifies the pulled file before marking the job done (proof, not
// trust). Needs Kian's explicit yes for companion mode (README §2.5),
// a Settings UI for address + pairing code, the token in Keychain,
// and NSAllowsLocalNetworking in Info.plist for http:// LAN access —
// all outside Services/, listed in the engine report.

final class CompanionDownloader: DownloaderService, @unchecked Sendable {
    struct Configuration {
        var baseURL: URL                 // e.g. http://192.168.1.20:8765
        var token: String?               // pairing token; store in Keychain, never log
        /// The helper refuses jobs without this. It must come from an
        /// explicit in-app confirmation, never be hardcoded true.
        var rightsConfirmed: Bool
        var pollInterval: TimeInterval = 2
        var overallTimeout: TimeInterval = 6 * 60 * 60
    }

    var usesBackgroundTransfer: Bool { true }

    private let configuration: Configuration
    private let transfer: BackgroundTransferDownloader
    private let verifier = TVSafeVerifier()
    private let apiSession: URLSession

    private let lock = NSLock()
    private var cancelledJobIDs: Set<UUID> = []
    private var remoteJobIDs: [UUID: String] = [:]

    init(configuration: Configuration,
         transfer: BackgroundTransferDownloader = .shared) {
        self.configuration = configuration
        self.transfer = transfer
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.timeoutIntervalForRequest = 30
        sessionConfiguration.waitsForConnectivity = true
        self.apiSession = URLSession(configuration: sessionConfiguration)
    }

    // MARK: DownloaderService

    func probe(url: URL) async throws -> DownloadJob {
        let analysis: AnalyseResponse = try await api(
            path: "analyse", method: "POST",
            body: AnalyseRequest(url: url.absoluteString))
        var job = DownloadJob(sourceURL: url)
        job.title = analysis.title ?? "Untitled video"
        job.thumbnailURL = analysis.thumbnail.flatMap(URL.init(string:))
        job.durationSeconds = analysis.duration
        return job
    }

    func cancel(jobID: UUID) {
        lock.lock()
        cancelledJobIDs.insert(jobID)
        let remoteID = remoteJobIDs[jobID]
        lock.unlock()
        transfer.cancelAll(jobID: jobID)
        if let remoteID {
            Task { [weak self] in
                _ = try? await self?.apiRaw(path: "downloads/\(remoteID)/cancel",
                                            method: "POST", body: EmptyBody())
            }
        }
    }

    func download(_ job: DownloadJob,
                  onUpdate: @escaping (DownloadJob) -> Void) async throws -> DownloadJob {
        defer {
            lock.lock()
            cancelledJobIDs.remove(job.id)
            remoteJobIDs[job.id] = nil
            lock.unlock()
        }
        guard configuration.rightsConfirmed else {
            throw DownloaderError.rightsConfirmationRequired
        }
        var current = job
        current.failureMessage = nil
        current.tvVerified = false
        current.stage = .extracting
        current.progress = 0
        onUpdate(current)

        let audioOnly = job.quality == .audioOnly
        let qualityMode = audioOnly ? "audio-only"
            : (job.tvSafe ? "tv-mp4" : "maximum")
        let createRequest = CreateDownloadRequest(
            url: job.sourceURL.absoluteString,
            maxHeight: job.quality.maxHeight ?? 1080,
            qualityMode: qualityMode,
            rightsConfirmed: true)

        let remote: RemoteJob
        do {
            remote = try await api(path: "downloads", method: "POST",
                                   body: createRequest)
        } catch let CompanionHTTPError.duplicate(existingJobID) {
            // Already downloaded on the laptop in this quality: pull
            // that finished file instead of failing or duplicating.
            remote = try await api(path: "downloads/\(existingJobID)",
                                   method: "GET", body: EmptyBody?.none)
        }
        lock.lock(); remoteJobIDs[job.id] = remote.id; lock.unlock()
        current.title = remote.title ?? current.title
        current.thumbnailURL = remote.thumbnail.flatMap(URL.init(string:))
            ?? current.thumbnailURL
        current.durationSeconds = remote.duration ?? current.durationSeconds
        onUpdate(current)

        // Poll until the laptop finishes (or fails/cancels).
        let deadline = Date().addingTimeInterval(configuration.overallTimeout)
        var latest = remote
        while true {
            try checkCancelled(job.id)
            switch latest.state {
            case "queued", "paused":
                current.stage = .waiting
            case "downloading":
                current.stage = .downloading
                current.progress = min(max((latest.progressPercent ?? 0) / 100, 0), 1)
                current.fileSizeBytes = latest.totalBytes ?? current.fileSizeBytes
                current.totalBytes = latest.totalBytes ?? current.totalBytes
                current.downloadedBytes = latest.downloadedBytes
                current.speedBytesPerSecond = latest.speedBps
                current.etaSeconds = latest.etaSeconds
            case "merging":
                current.stage = .normalizing
                current.progress = 1
            case "complete":
                return try await pullFinishedFile(latest, job: current,
                                                  audioOnly: audioOnly,
                                                  onUpdate: onUpdate)
            case "failed":
                // Helper error text is for the log; UI gets plain words.
                throw DownloaderError.transferFailed(latest.error)
            case "cancelled":
                throw CancellationError()
            default:
                throw DownloaderError.invalidResponse
            }
            onUpdate(current)
            guard Date() < deadline else {
                throw DownloaderError.transferFailed("companion job timed out")
            }
            try await Task.sleep(
                nanoseconds: UInt64(configuration.pollInterval * 1_000_000_000))
            latest = try await api(path: "downloads/\(remote.id)",
                                   method: "GET", body: EmptyBody?.none)
        }
    }

    // MARK: Pull + verify the finished file

    private func pullFinishedFile(_ remote: RemoteJob, job: DownloadJob,
                                  audioOnly: Bool,
                                  onUpdate: @escaping (DownloadJob) -> Void) async throws -> DownloadJob {
        var current = job
        let scratch = DownloadPaths.scratchDirectory(jobID: job.id)
        try DownloadPaths.ensureDirectory(scratch)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let stagingURL = scratch.appendingPathComponent(
            audioOnly ? "staging.m4a" : "staging.mp4")

        current.stage = .downloading
        current.progress = 0
        onUpdate(current)
        var request = URLRequest(url: configuration.baseURL
            .appendingPathComponent("downloads/\(remote.id)/file"))
        authorize(&request)
        _ = try await transfer.download(
            request: request,
            transferID: "\(job.id.uuidString)-companion",
            destination: stagingURL) { fraction, written, expected in
                var update = current
                update.progress = fraction < 0 ? 0 : fraction
                update.downloadedBytes = written
                if expected > 0 { update.totalBytes = expected }
                onUpdate(update)
            }
        try checkCancelled(job.id)

        current.stage = .verifying
        current.progress = 1
        onUpdate(current)
        let report = await verifier.verify(
            url: stagingURL, requireVideo: !audioOnly,
            requireMoovFirst: job.tvSafe && !audioOnly)
        if job.tvSafe && !report.isTVSafe {
            // Even a helper-produced file is withheld if proof fails.
            throw DownloaderError.verificationFailed
        }

        try DownloadPaths.ensureDirectory(DownloadPaths.downloadsDirectory)
        let fileName = OnDeviceDownloader.finalFileName(
            title: current.title, jobID: job.id, audioOnly: audioOnly)
        let finalURL = DownloadPaths.downloadsDirectory
            .appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: finalURL)
        do {
            try FileManager.default.moveItem(at: stagingURL, to: finalURL)
        } catch {
            throw DownloaderError.fileSystem("publish companion download: \(error)")
        }

        current.stage = .done
        current.progress = 1
        current.localFileName = fileName
        current.fileSizeBytes = DownloadPaths.fileSize(at: finalURL)
        current.downloadedBytes = current.fileSizeBytes
        current.totalBytes = current.fileSizeBytes
        current.speedBytesPerSecond = nil
        current.etaSeconds = nil
        current.tvVerified = job.tvSafe && !audioOnly && report.isTVSafe
        current.finishedAt = Date()
        onUpdate(current)
        return current
    }

    // MARK: Helper API plumbing

    private struct EmptyBody: Encodable {}

    private struct AnalyseRequest: Encodable { var url: String }

    private struct AnalyseResponse: Decodable {
        var title: String?
        var thumbnail: String?
        var duration: Double?
    }

    private struct CreateDownloadRequest: Encodable {
        var url: String
        var maxHeight: Int
        var qualityMode: String
        var rightsConfirmed: Bool
        enum CodingKeys: String, CodingKey {
            case url
            case maxHeight = "max_height"
            case qualityMode = "quality_mode"
            case rightsConfirmed = "rights_confirmed"
        }
    }

    private struct RemoteJob: Decodable {
        var id: String
        var title: String?
        var thumbnail: String?
        var state: String
        var progressPercent: Double?
        var downloadedBytes: Int64?
        var totalBytes: Int64?
        var speedBps: Double?
        var etaSeconds: Double?
        var duration: Double?
        var error: String?
        enum CodingKeys: String, CodingKey {
            case id, title, thumbnail, state, error, duration
            case progressPercent = "progress_percent"
            case downloadedBytes = "downloaded_bytes"
            case totalBytes = "total_bytes"
            case speedBps = "speed_bps"
            case etaSeconds = "eta_seconds"
        }
    }

    private enum CompanionHTTPError: Error {
        case duplicate(existingJobID: String)
    }

    private struct ErrorDetail: Decodable {
        var detail: String?
        var existingJobID: String?
        enum CodingKeys: String, CodingKey {
            case detail
            case existingJobID = "existing_job_id"
        }
    }

    private func authorize(_ request: inout URLRequest) {
        if let token = configuration.token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }

    private func api<Response: Decodable, Body: Encodable>(
        path: String, method: String, body: Body?) async throws -> Response {
        let data = try await apiRaw(path: path, method: method, body: body)
        do {
            return try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw DownloaderError.invalidResponse
        }
    }

    @discardableResult
    private func apiRaw<Body: Encodable>(path: String, method: String,
                                         body: Body?) async throws -> Data {
        var request = URLRequest(url: configuration.baseURL
            .appendingPathComponent(path))
        request.httpMethod = method
        authorize(&request)
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await apiSession.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw DownloaderError.companionUnreachable
        }
        guard let http = response as? HTTPURLResponse else {
            throw DownloaderError.invalidResponse
        }
        switch http.statusCode {
        case 200...299:
            return data
        case 401, 403:
            throw DownloaderError.companionUnauthorized
        case 409:
            if let detail = try? JSONDecoder().decode(ErrorDetail.self, from: data),
               let existingJobID = detail.existingJobID {
                throw CompanionHTTPError.duplicate(existingJobID: existingJobID)
            }
            throw DownloaderError.transferFailed("HTTP 409")
        case 422:
            // Helper validation (unsupported/private link, rights, ...).
            let detail = (try? JSONDecoder().decode(ErrorDetail.self, from: data))?
                .detail?.lowercased() ?? ""
            if detail.contains("private") || detail.contains("unavailable")
                || detail.contains("removed") || detail.contains("blocked") {
                throw DownloaderError.privateOrRestricted
            }
            if detail.contains("right") {
                throw DownloaderError.rightsConfirmationRequired
            }
            throw DownloaderError.unsupportedLink
        default:
            throw DownloaderError.transferFailed("helper HTTP \(http.statusCode)")
        }
    }

    private func checkCancelled(_ jobID: UUID) throws {
        lock.lock(); let cancelled = cancelledJobIDs.contains(jobID); lock.unlock()
        if cancelled || Task.isCancelled { throw CancellationError() }
    }
}
