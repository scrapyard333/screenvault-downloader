import Foundation

// MARK: - Engine boundary
//
// The UI talks only to this protocol. Two real engines are planned
// (see apps/ios/README.md §3); neither exists yet:
//
//  1. OnDeviceDownloader (Phase 2)
//     - Embedded CPython (BeeWare Python-Apple-support) + bundled yt-dlp
//       zipapp + certifi, extraction ONLY ("Python extracts; Swift downloads").
//       iOS cannot spawn subprocesses, so yt-dlp must never shell out.
//     - Transfer via URLSession background session (resume data persisted).
//     - Mux with AVFoundation passthrough; FFmpeg-as-library (LGPL build,
//       no libx264/GPL parts) only if AVFoundation cannot normalize.
//     - Strict selector: avc1 + mp4a.40.2, step height down before ever
//       accepting a non-TV codec; verify H.264 + AAC-LC before `.done`.
//     - yt-dlp self-update with signature/hash verification (sideload /
//       TestFlight-internal builds only; App Store 2.5.2 forbids it there).
//
//  2. CompanionDownloader (Phase 1.5, only if Kian approves README §2.5)
//     - POST job to the Windows helper on the home LAN (pairing token in
//       Keychain), poll progress, download the finished TV-safe MP4.
//     - Reuses the audited v1.6.1 selection + ffprobe proof + repair.
//
// Until then MockDownloader drives the UI shell with fake progress so the
// screens can be judged on a real iPhone (Phase 1 exit test).

protocol DownloaderService {
    /// Resolve title/thumbnail/formats for a pasted link.
    /// TODO(Phase 2): yt-dlp extraction. TODO(Phase 1.5): helper /probe.
    func probe(url: URL) async throws -> DownloadJob

    /// Run a job to completion, reporting stage/progress updates.
    /// Implementations MUST run normalize + verify (README §5) before
    /// reporting `.done`, and set `tvVerified` only on proof.
    func download(_ job: DownloadJob,
                  onUpdate: @escaping (DownloadJob) -> Void) async throws -> DownloadJob

    func cancel(jobID: UUID)
}

enum DownloaderError: LocalizedError {
    case unsupportedLink
    case privateOrRestricted      // public videos only; never ask for login
    case noTVSafeFormat           // no avc1 + AAC pair at any height
    case verificationFailed       // file would be silent on TV — withheld
    case companionUnreachable
    case engineOutdated           // yt-dlp extractor broke; prompt update

    var errorDescription: String? {
        switch self {
        case .unsupportedLink:
            return "This link is not supported. Paste a public video link and try again."
        case .privateOrRestricted:
            return "This video is private or restricted, so it cannot be downloaded."
        case .noTVSafeFormat:
            return "No TV-safe quality was found for this video."
        case .verificationFailed:
            return "The file did not pass the TV sound check, so it was not saved. Please try again."
        case .companionUnreachable:
            return "Your laptop could not be reached. Check both devices are on the same Wi-Fi."
        case .engineOutdated:
            return "The video site changed something. Update the engine in Settings, then try again."
        }
    }
}

// MARK: - Mock engine for the UI shell (Phase 1)

final class MockDownloader: DownloaderService {
    private var cancelled: Set<UUID> = []

    func probe(url: URL) async throws -> DownloadJob {
        try await Task.sleep(nanoseconds: 600_000_000)
        var job = DownloadJob(sourceURL: url)
        job.title = "Sample video (mock engine)"
        return job
    }

    func download(_ job: DownloadJob,
                  onUpdate: @escaping (DownloadJob) -> Void) async throws -> DownloadJob {
        var current = job
        for stage in [JobStage.extracting, .downloading, .normalizing, .verifying] {
            current.stage = stage
            if stage == .downloading {
                for step in 0...20 {
                    if cancelled.contains(job.id) { throw CancellationError() }
                    current.progress = Double(step) / 20.0
                    onUpdate(current)
                    try await Task.sleep(nanoseconds: 150_000_000)
                }
            } else {
                onUpdate(current)
                try await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        current.stage = .done
        current.progress = 1
        current.tvVerified = job.tvSafe   // mock only; real engines must prove it
        current.finishedAt = Date()
        onUpdate(current)
        return current
    }

    func cancel(jobID: UUID) { cancelled.insert(jobID) }
}

// MARK: - Queue / state owner

@MainActor
final class DownloadManager: ObservableObject {
    @Published var jobs: [DownloadJob] = []        // waiting + active + failed
    @Published var history: [DownloadJob] = []     // verified, finished

    private let engine: DownloaderService

    init(engine: DownloaderService = MockDownloader()) {
        self.engine = engine
        // TODO(Phase 2): persist jobs/history (SwiftData or JSON in Documents)
        // and restore background URLSession tasks after relaunch.
    }

    var activeJob: DownloadJob? { jobs.first(where: \.isActive) }
    var waitingJobs: [DownloadJob] { jobs.filter { $0.stage == .waiting } }

    func enqueue(url: URL, quality: QualityOption, tvSafe: Bool) {
        Task {
            do {
                var job = try await engine.probe(url: url)
                job.quality = quality
                job.tvSafe = tvSafe
                jobs.append(job)
                await run(job)
            } catch {
                var failed = DownloadJob(sourceURL: url, quality: quality, tvSafe: tvSafe)
                failed.stage = .failed
                failed.failureMessage = (error as? LocalizedError)?.errorDescription
                    ?? "Something went wrong. Please try again."
                jobs.append(failed)
            }
        }
    }

    func cancel(_ job: DownloadJob) {
        engine.cancel(jobID: job.id)
        update(job.id) { $0.stage = .cancelled }
    }

    func retry(_ job: DownloadJob) {
        jobs.removeAll { $0.id == job.id }
        enqueue(url: job.sourceURL, quality: job.quality, tvSafe: job.tvSafe)
    }

    func deleteFromHistory(_ job: DownloadJob) {
        history.removeAll { $0.id == job.id }
        // TODO(Phase 2): also delete the file in Documents/Downloads.
    }

    private func run(_ job: DownloadJob) async {
        do {
            let finished = try await engine.download(job) { [weak self] update in
                Task { @MainActor in self?.apply(update) }
            }
            jobs.removeAll { $0.id == job.id }
            history.insert(finished, at: 0)
        } catch is CancellationError {
            update(job.id) { $0.stage = .cancelled }
        } catch {
            update(job.id) {
                $0.stage = .failed
                $0.failureMessage = (error as? LocalizedError)?.errorDescription
                    ?? "Something went wrong. Please try again."
            }
        }
    }

    private func apply(_ job: DownloadJob) {
        if let index = jobs.firstIndex(where: { $0.id == job.id }) {
            jobs[index] = job
        }
    }

    private func update(_ id: UUID, _ mutate: (inout DownloadJob) -> Void) {
        if let index = jobs.firstIndex(where: { $0.id == id }) {
            mutate(&jobs[index])
        }
    }
}
