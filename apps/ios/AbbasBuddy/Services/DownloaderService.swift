import Foundation

// MARK: - Engine boundary
//
// The UI talks only to this protocol (see apps/ios/README.md §3). Engines:
//
//  1. OnDeviceDownloader (OnDeviceDownloader.swift)
//     Extractor (BeeWare CPython + yt-dlp, extraction ONLY — currently a
//     stub, see Extractor.swift) → BackgroundTransferDownloader (URLSession
//     background session) → AVFoundation mux → TV-safe verify/repair
//     (TVSafeMedia.swift, README §5).
//  2. CompanionDownloader (CompanionDownloader.swift)
//     LAN HTTP client for the existing Windows helper API; the laptop
//     downloads + TV-normalizes, the phone pulls the finished MP4 and
//     re-verifies it before marking the job done.
//  3. MockDownloader — fake progress for the Phase 1 UI shell. It is still
//     DownloadManager's default engine because the on-device extractor is
//     a stub: flipping the default before BeeWare/yt-dlp lands would make
//     every real link fail. One-line switch once the extractor works:
//     `DownloadManager.live()` (see DownloadManager.swift).

protocol DownloaderService: AnyObject {
    /// True when the engine transfers via the shared background URLSession,
    /// so DownloadManager recreates that session early after relaunch and
    /// pending system events are delivered to its delegate.
    var usesBackgroundTransfer: Bool { get }

    /// Resolve title/thumbnail/formats for a pasted link.
    func probe(url: URL) async throws -> DownloadJob

    /// Run a job to completion, reporting stage/progress updates.
    /// Implementations MUST run normalize + verify (README §5) before
    /// reporting `.done`, and set `tvVerified` only on proof — selection
    /// alone is a promise, verification is the proof; a silent file is
    /// never marked complete.
    /// `onUpdate` may be called from any queue; callers hop to MainActor.
    func download(_ job: DownloadJob,
                  onUpdate: @escaping (DownloadJob) -> Void) async throws -> DownloadJob

    /// Best-effort cancel. The in-flight `download` should then throw
    /// CancellationError. Resume data may be kept for a later retry.
    func cancel(jobID: UUID)
}

extension DownloaderService {
    var usesBackgroundTransfer: Bool { false }
}

// MARK: - Errors (plain language; raw engine output goes to a log, never UI)

enum DownloaderError: LocalizedError {
    case unsupportedLink
    case privateOrRestricted      // public videos only; never ask for login
    case noTVSafeFormat           // no avc1 + AAC-LC pair at any height
    case verificationFailed       // file would be silent on TV — withheld
    case companionUnreachable
    case companionUnauthorized    // helper rejected the pairing token
    case rightsConfirmationRequired
    case engineOutdated           // yt-dlp extractor broke; prompt update
    case extractorUnavailable     // BeeWare/yt-dlp not bundled yet (stub)
    case transferFailed(String?)  // network/HTTP detail for the log
    case muxFailed(String?)
    case fileSystem(String?)
    case invalidResponse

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
        case .companionUnauthorized:
            return "Your laptop did not accept this phone. Pair it again in Settings."
        case .rightsConfirmationRequired:
            return "Confirm you have the right to download this video for personal use first."
        case .engineOutdated:
            return "The video site changed something. Update the engine in Settings, then try again."
        case .extractorUnavailable:
            return "On-device downloading is not ready in this build yet. Direct media links and laptop mode still work."
        case .transferFailed:
            return "The download was interrupted. Check your connection and try again."
        case .muxFailed:
            return "The video and sound could not be combined. Please try again."
        case .fileSystem:
            return "There was not enough space or the file could not be saved."
        case .invalidResponse:
            return "The server sent an unexpected reply. Please try again."
        }
    }

    /// Detail kept for Settings → log; never shown as the main message.
    var logDetail: String? {
        switch self {
        case .transferFailed(let detail), .muxFailed(let detail), .fileSystem(let detail):
            return detail
        default:
            return nil
        }
    }
}

// MARK: - Mock engine for the UI shell (Phase 1)

final class MockDownloader: DownloaderService {
    private let lock = NSLock()
    private var cancelled: Set<UUID> = []

    func probe(url: URL) async throws -> DownloadJob {
        try await Task.sleep(nanoseconds: 600_000_000)
        var job = DownloadJob(sourceURL: url)
        job.title = "Sample video (mock engine)"
        job.durationSeconds = 214
        job.totalBytes = 48_000_000
        return job
    }

    func download(_ job: DownloadJob,
                  onUpdate: @escaping (DownloadJob) -> Void) async throws -> DownloadJob {
        defer { clearCancelled(job.id) }
        var current = job
        for stage in [JobStage.extracting, .downloading, .normalizing, .verifying] {
            current.stage = stage
            if stage == .downloading {
                for step in 0...20 {
                    if isCancelled(job.id) || Task.isCancelled { throw CancellationError() }
                    current.progress = Double(step) / 20.0
                    let total = current.totalBytes ?? 48_000_000
                    current.totalBytes = total
                    current.downloadedBytes = Int64(current.progress * Double(total))
                    current.speedBytesPerSecond = 6_000_000
                    current.etaSeconds = current.progress < 1
                        ? Double(total - (current.downloadedBytes ?? 0)) / 6_000_000
                        : nil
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
        current.downloadedBytes = current.totalBytes
        current.fileSizeBytes = current.totalBytes
        current.speedBytesPerSecond = nil
        current.etaSeconds = nil
        current.tvVerified = job.tvSafe   // mock only; real engines must prove it
        current.finishedAt = Date()
        onUpdate(current)
        return current
    }

    func cancel(jobID: UUID) {
        lock.lock(); cancelled.insert(jobID); lock.unlock()
    }

    private func isCancelled(_ id: UUID) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled.contains(id)
    }

    private func clearCancelled(_ id: UUID) {
        lock.lock(); cancelled.remove(id); lock.unlock()
    }
}
