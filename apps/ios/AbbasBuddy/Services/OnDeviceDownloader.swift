import Foundation

// MARK: - On-device engine pipeline
//
// extract (Extractor.swift) → select strict TV-safe formats →
// background transfer of direct media URLs → AVFoundation passthrough
// mux → verify (README §5) → one audio repair export if needed →
// re-verify → only then move into Documents/Downloads and report done.
//
// With the BeeWare extractor still a stub, page links fail honestly
// with .extractorUnavailable; direct media links run the full pipeline.

final class OnDeviceDownloader: DownloaderService, @unchecked Sendable {
    var usesBackgroundTransfer: Bool { true }

    private let extractor: MediaExtractor
    private let transfer: BackgroundTransferDownloader
    private let verifier = TVSafeVerifier()
    private let muxer = MediaMuxer()

    private let lock = NSLock()
    private var cancelledJobIDs: Set<UUID> = []
    /// Probe → download extraction cache. Media URLs expire, so the TTL
    /// is minutes: long enough to avoid extracting twice for one job,
    /// short enough that a queued job re-extracts fresh URLs.
    private var extractionCache: [URL: (media: ExtractedMedia, at: Date)] = [:]
    private let cacheTTL: TimeInterval = 5 * 60

    init(extractor: MediaExtractor = BeeWareYTDlpExtractor(),
         transfer: BackgroundTransferDownloader = .shared) {
        self.extractor = extractor
        self.transfer = transfer
    }

    var engineVersion: String { extractor.engineVersion }

    // MARK: DownloaderService

    func probe(url: URL) async throws -> DownloadJob {
        let media = try await extract(url: url)
        var job = DownloadJob(sourceURL: url)
        job.title = media.title
        job.thumbnailURL = media.thumbnailURL
        job.durationSeconds = media.durationSeconds
        if let selection = try? FormatSelector.select(
            from: media.formats, quality: .bestTVSafe, tvSafe: true) {
            job.fileSizeBytes = selection.estimatedBytes
        }
        return job
    }

    func cancel(jobID: UUID) {
        lock.lock(); cancelledJobIDs.insert(jobID); lock.unlock()
        transfer.cancelAll(jobID: jobID)
    }

    func download(_ job: DownloadJob,
                  onUpdate: @escaping (DownloadJob) -> Void) async throws -> DownloadJob {
        defer { clearCancelled(job.id) }
        var current = job
        current.failureMessage = nil
        current.tvVerified = false

        let scratch = DownloadPaths.scratchDirectory(jobID: job.id)
        try DownloadPaths.ensureDirectory(scratch)
        // Scratch parts are deleted on every exit; resume data lives
        // elsewhere, so a retry can still continue the transfer.
        defer { try? FileManager.default.removeItem(at: scratch) }

        // 1. Extract + select.
        current.stage = .extracting
        current.progress = 0
        onUpdate(current)
        let media = try await extract(url: job.sourceURL)
        try checkCancelled(job.id)
        current.title = media.title
        current.thumbnailURL = media.thumbnailURL ?? current.thumbnailURL
        current.durationSeconds = media.durationSeconds ?? current.durationSeconds

        let audioOnly = job.quality == .audioOnly
        let selection: FormatSelector.Selection
        if DirectMediaExtractor.isDirectMediaURL(job.sourceURL),
           media.formats.count == 1, media.formats[0].formatID == "direct" {
            // Codecs unknown until the file is inspected; the verifier,
            // not the selector, gates direct links.
            let format = media.formats[0]
            selection = audioOnly
                ? .init(video: nil, audio: format)
                : .init(video: format, audio: nil)
        } else {
            selection = try FormatSelector.select(from: media.formats,
                                                  quality: job.quality,
                                                  tvSafe: job.tvSafe)
        }
        current.fileSizeBytes = selection.estimatedBytes ?? current.fileSizeBytes
        current.totalBytes = selection.estimatedBytes ?? current.totalBytes
        current.downloadedBytes = 0
        onUpdate(current)

        // 2. Transfer direct media URLs (background session).
        current.stage = .downloading
        onUpdate(current)
        let reporter = ProgressReporter(job: current, onUpdate: onUpdate)
        let stagingURL = scratch.appendingPathComponent(
            audioOnly ? "staging.m4a" : "staging.mp4")

        if let video = selection.video, let audio = selection.audio {
            let videoPart = scratch.appendingPathComponent(
                "video.\(video.containerExtension ?? "mp4")")
            let audioPart = scratch.appendingPathComponent(
                "audio.\(audio.containerExtension ?? "m4a")")
            // Sequential transfers keep progress weighting honest and
            // avoid two background tasks fighting for the same Wi-Fi.
            // Video dominates the bytes; weight by known sizes if present.
            let videoWeight = Self.weight(videoBytes: video.fileSizeBytes,
                                          audioBytes: audio.fileSizeBytes)
            try await transferFormat(video, jobID: job.id, role: "video",
                                     to: videoPart) { fraction, written, expected in
                reporter.report(fraction: fraction * videoWeight,
                                written: written, expected: expected)
            }
            reporter.finishPart()
            try checkCancelled(job.id)
            try await transferFormat(audio, jobID: job.id, role: "audio",
                                     to: audioPart) { fraction, written, expected in
                reporter.report(
                    fraction: videoWeight + fraction * (1 - videoWeight),
                    written: written, expected: expected)
            }
            reporter.finishPart()
            try checkCancelled(job.id)

            // 3. Mux (passthrough; tracks already H.264 + AAC-LC).
            current.stage = .normalizing
            current.progress = 1
            onUpdate(current)
            try await muxer.mux(videoURL: videoPart, audioURL: audioPart,
                                to: stagingURL)
        } else if let single = selection.video ?? selection.audio {
            let role = selection.video != nil ? "combined" : "audio"
            let part = scratch.appendingPathComponent(
                "single.\(single.containerExtension ?? (audioOnly ? "m4a" : "mp4"))")
            try await transferFormat(single, jobID: job.id, role: role,
                                     to: part) { fraction, written, expected in
                reporter.report(fraction: fraction,
                                written: written, expected: expected)
            }
            reporter.finishPart()
            try checkCancelled(job.id)
            current.stage = .normalizing
            current.progress = 1
            onUpdate(current)
            // Re-wrap passthrough so moov lands first; if AVFoundation
            // cannot read the container at all, verification below
            // decides — a readable-but-unwrappable file is kept as-is
            // only when it still passes every codec check.
            do {
                try await muxer.passthroughExport(
                    inputURL: part, to: stagingURL,
                    fileType: audioOnly ? .m4a : .mp4)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try FileManager.default.copyItem(at: part, to: stagingURL)
            }
        } else {
            throw DownloaderError.noTVSafeFormat
        }
        try checkCancelled(job.id)

        // 4. Verify, repair once if audio/moov is the only problem,
        //    re-verify. A silent file is never marked complete.
        current.stage = .verifying
        onUpdate(current)
        var report = await verifier.verify(
            url: stagingURL, requireVideo: !audioOnly,
            requireMoovFirst: job.tvSafe && !audioOnly)

        if job.tvSafe && !report.isTVSafe {
            guard report.canRepairByAudioExport else {
                throw DownloaderError.verificationFailed
            }
            current.stage = .normalizing
            onUpdate(current)
            let repairedURL = scratch.appendingPathComponent(
                audioOnly ? "repaired.m4a" : "repaired.mp4")
            try await muxer.repairExport(inputURL: stagingURL,
                                         height: report.height,
                                         audioOnly: audioOnly,
                                         to: repairedURL)
            try checkCancelled(job.id)
            current.stage = .verifying
            onUpdate(current)
            report = await verifier.verify(
                url: repairedURL, requireVideo: !audioOnly,
                requireMoovFirst: !audioOnly)
            guard report.isTVSafe else {
                throw DownloaderError.verificationFailed
            }
            try? FileManager.default.removeItem(at: stagingURL)
            try FileManager.default.moveItem(at: repairedURL, to: stagingURL)
        } else if !job.tvSafe {
            // Non-TV mode still requires a readable file with the tracks
            // the user asked for; it just does not promise TV playback.
            let fatal: [TVSafeIssue] = [.unreadable, .durationZero, .noAudioTrack]
            if report.issues.contains(where: fatal.contains)
                || (!audioOnly && report.issues.contains(.noVideoTrack)) {
                throw DownloaderError.verificationFailed
            }
        }

        // 5. Publish into Documents/Downloads.
        try DownloadPaths.ensureDirectory(DownloadPaths.downloadsDirectory)
        let fileName = Self.finalFileName(title: current.title, jobID: job.id,
                                          audioOnly: audioOnly)
        let finalURL = DownloadPaths.downloadsDirectory
            .appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: finalURL)
        do {
            try FileManager.default.moveItem(at: stagingURL, to: finalURL)
        } catch {
            throw DownloaderError.fileSystem("publish download: \(error)")
        }

        current.stage = .done
        current.progress = 1
        current.localFileName = fileName
        current.fileSizeBytes = DownloadPaths.fileSize(at: finalURL)
        current.downloadedBytes = current.fileSizeBytes
        current.totalBytes = current.fileSizeBytes
        current.speedBytesPerSecond = nil
        current.etaSeconds = nil
        // TV-safe badge only on proof, and only for video jobs.
        current.tvVerified = job.tvSafe && !audioOnly && report.isTVSafe
        current.finishedAt = Date()
        onUpdate(current)
        return current
    }

    // MARK: Helpers

    private func extract(url: URL) async throws -> ExtractedMedia {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", url.host != nil else {
            throw DownloaderError.unsupportedLink
        }
        lock.lock()
        if let cached = extractionCache[url],
           Date().timeIntervalSince(cached.at) < cacheTTL {
            lock.unlock()
            return cached.media
        }
        lock.unlock()

        let media: ExtractedMedia
        do {
            media = try await extractor.extract(url: url)
        } catch DownloaderError.extractorUnavailable
                    where DirectMediaExtractor.isDirectMediaURL(url) {
            media = try await DirectMediaExtractor().extract(url: url)
        }
        lock.lock()
        extractionCache[url] = (media, Date())
        lock.unlock()
        return media
    }

    private func transferFormat(
        _ format: ExtractedFormat, jobID: UUID, role: String, to destination: URL,
        onProgress: @escaping (Double, Int64, Int64) -> Void) async throws {
        var request = URLRequest(url: format.url)
        for (field, value) in format.httpHeaders {
            request.setValue(value, forHTTPHeaderField: field)
        }
        _ = try await transfer.download(
            request: request,
            transferID: "\(jobID.uuidString)-\(role)",
            destination: destination) { fraction, written, expected in
                // Unknown total size: report 0 rather than inventing
                // progress; stage label still shows activity.
                onProgress(fraction < 0 ? 0 : fraction, written, expected)
            }
    }

    private static func weight(videoBytes: Int64?, audioBytes: Int64?) -> Double {
        if let videoBytes, let audioBytes, videoBytes + audioBytes > 0 {
            return Double(videoBytes) / Double(videoBytes + audioBytes)
        }
        return 0.9
    }

    static func finalFileName(title: String, jobID: UUID, audioOnly: Bool) -> String {
        let illegal = CharacterSet(charactersIn: "/\\:?%*|\"<>")
            .union(.controlCharacters)
        let cleaned = title.components(separatedBy: illegal)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = String((cleaned.isEmpty ? "Abbas Buddy video" : cleaned).prefix(80))
        let suffix = String(jobID.uuidString.prefix(8)).lowercased()
        return "\(base) [\(suffix)].\(audioOnly ? "m4a" : "mp4")"
    }

    private func checkCancelled(_ jobID: UUID) throws {
        lock.lock(); let cancelled = cancelledJobIDs.contains(jobID); lock.unlock()
        if cancelled || Task.isCancelled { throw CancellationError() }
    }

    private func clearCancelled(_ jobID: UUID) {
        lock.lock(); cancelledJobIDs.remove(jobID); lock.unlock()
    }
}

// MARK: - Transfer progress → job detail fields (bytes, speed, ETA)

/// Accumulates per-part byte counts into whole-job downloaded/total,
/// smoothed speed and ETA for the Queue UI. Callbacks arrive on the
/// URLSession delegate queue; parts transfer sequentially, so no
/// locking is needed beyond that serialisation.
private final class ProgressReporter {
    private var job: DownloadJob
    private let onUpdate: (DownloadJob) -> Void
    private var baseBytes: Int64 = 0          // completed parts
    private var lastPartWritten: Int64 = 0
    private var lastSample: (date: Date, bytes: Int64)?
    private var smoothedSpeed: Double?

    init(job: DownloadJob, onUpdate: @escaping (DownloadJob) -> Void) {
        self.job = job
        self.onUpdate = onUpdate
    }

    func report(fraction: Double, written: Int64, expected: Int64) {
        lastPartWritten = written
        let downloaded = baseBytes + written
        job.progress = min(max(fraction, 0), 1)
        job.downloadedBytes = downloaded
        if job.totalBytes == nil, expected > 0 {
            job.totalBytes = baseBytes + expected
        }
        let now = Date()
        if let last = lastSample {
            let elapsed = now.timeIntervalSince(last.date)
            if elapsed >= 0.5, downloaded > last.bytes {
                let instant = Double(downloaded - last.bytes) / elapsed
                smoothedSpeed = smoothedSpeed.map { $0 * 0.7 + instant * 0.3 }
                    ?? instant
                lastSample = (now, downloaded)
            }
        } else {
            lastSample = (now, downloaded)
        }
        job.speedBytesPerSecond = smoothedSpeed
        if let speed = smoothedSpeed, speed > 0,
           let total = job.totalBytes, total > downloaded {
            job.etaSeconds = Double(total - downloaded) / speed
        } else {
            job.etaSeconds = nil
        }
        onUpdate(job)
    }

    func finishPart() {
        baseBytes += lastPartWritten
        lastPartWritten = 0
    }
}
