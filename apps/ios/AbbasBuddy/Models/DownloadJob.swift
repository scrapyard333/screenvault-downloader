import Foundation

/// Quality choices shown as chips on Home. Heights cap at 1080p:
/// above that YouTube serves VP9/AV1 + Opus, which TVs/Photos reject.
enum QualityOption: String, CaseIterable, Identifiable, Codable {
    case bestTVSafe = "Best TV-safe"
    case p1080 = "1080p"
    case p720 = "720p"
    case p480 = "480p"
    case audioOnly = "Audio only"

    var id: String { rawValue }

    /// Max height passed to the format selector; nil = audio only.
    var maxHeight: Int? {
        switch self {
        case .bestTVSafe, .p1080: return 1080
        case .p720: return 720
        case .p480: return 480
        case .audioOnly: return nil
        }
    }

    /// Plain-language caption under the chip label.
    var subtitle: String {
        switch self {
        case .bestTVSafe: return "Recommended"
        case .p1080: return "Full HD"
        case .p720: return "HD, smaller"
        case .p480: return "Smallest video"
        case .audioOnly: return "Sound only"
        }
    }

    var systemImage: String {
        switch self {
        case .bestTVSafe: return "tv.fill"
        case .p1080, .p720, .p480: return "play.rectangle.fill"
        case .audioOnly: return "music.note"
        }
    }
}

/// Plain-language pipeline stages. Raw engine errors never reach the UI;
/// they go to the log in Settings.
enum JobStage: String, Codable {
    case waiting = "Waiting"
    case extracting = "Getting video info"
    case downloading = "Downloading"
    case normalizing = "Fixing TV sound"   // AAC-LC normalize, see README §5
    case verifying = "Checking file"       // H.264 + AAC-LC proof, see README §5
    case done = "Done"
    case failed = "Failed"
    case cancelled = "Cancelled"

    var systemImage: String {
        switch self {
        case .waiting: return "clock"
        case .extracting: return "magnifyingglass"
        case .downloading: return "arrow.down.circle"
        case .normalizing: return "speaker.wave.2"
        case .verifying: return "checkmark.shield"
        case .done: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        case .cancelled: return "xmark.circle"
        }
    }

    /// Position in the four-step pipeline shown in Queue; nil when the job
    /// is not in the pipeline (waiting / done / failed / cancelled).
    var pipelineIndex: Int? {
        switch self {
        case .extracting: return 0
        case .downloading: return 1
        case .normalizing: return 2
        case .verifying: return 3
        case .waiting, .done, .failed, .cancelled: return nil
        }
    }

    /// The four pipeline steps, in order, for the Queue stepper.
    static let pipeline: [JobStage] = [.extracting, .downloading, .normalizing, .verifying]
}

/// Where finished downloads should go (Settings → Save to).
enum SaveDestination: String, CaseIterable, Identifiable {
    case app = "App"
    case photos = "Photos"
    case files = "Files"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .app: return "Abbas Buddy"
        case .photos: return "Photos"
        case .files: return "Files"
        }
    }

    var systemImage: String {
        switch self {
        case .app: return "arrow.down.app"
        case .photos: return "photo"
        case .files: return "folder"
        }
    }
}

/// UserDefaults / @AppStorage keys shared by Home and Settings.
enum SettingsKeys {
    static let defaultQuality = "defaultQuality"
    static let tvSafeDefault = "tvSafeDefault"
    static let wifiOnly = "wifiOnly"
    static let saveDestination = "saveDestination"
}

struct DownloadJob: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var sourceURL: URL
    var title: String = "Untitled video"
    var thumbnailURL: URL?
    var quality: QualityOption = .bestTVSafe
    var tvSafe: Bool = true
    var stage: JobStage = .waiting
    var progress: Double = 0            // 0...1, transfer progress only
    var fileSizeBytes: Int64?
    var localFileName: String?          // relative to Documents/Downloads
    /// True only after the verify step proves H.264 + AAC-LC (README §5).
    /// A file is never marked done, let alone TV-safe, on selection alone.
    var tvVerified: Bool = false
    var failureMessage: String?         // plain language, with retry
    var createdAt: Date = Date()
    var finishedAt: Date?

    // MARK: Optional engine detail (added for the UI; all optional so old
    // persisted jobs still decode and the mock engine needs no changes.
    // Real engines fill these in as they learn them.)
    var durationSeconds: Double?
    var downloadedBytes: Int64?
    var totalBytes: Int64?
    var speedBytesPerSecond: Double?
    var etaSeconds: Double?

    var isActive: Bool {
        switch stage {
        case .extracting, .downloading, .normalizing, .verifying: return true
        default: return false
        }
    }

    var isWaiting: Bool { stage == .waiting }
    var needsAttention: Bool { stage == .failed || stage == .cancelled }

    /// Absolute URL of the downloaded file, if the engine saved one.
    var localFileURL: URL? {
        guard let localFileName, !localFileName.isEmpty,
              let documents = FileManager.default
                .urls(for: .documentDirectory, in: .userDomainMask).first
        else { return nil }
        return documents
            .appendingPathComponent("Downloads", isDirectory: true)
            .appendingPathComponent((localFileName as NSString).lastPathComponent)
    }

    /// True when the finished file is actually on this iPhone (the mock
    /// engine finishes jobs without writing a file, so History uses this
    /// to explain instead of pretending to play/save nothing).
    var hasLocalFile: Bool {
        guard let url = localFileURL else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    // MARK: Display formatting (plain language, no raw engine numbers)

    var formattedSize: String? {
        guard let bytes = fileSizeBytes ?? totalBytes, bytes > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    var formattedProgressSize: String? {
        guard let downloaded = downloadedBytes, let total = totalBytes, total > 0
        else { return nil }
        let done = ByteCountFormatter.string(fromByteCount: downloaded, countStyle: .file)
        let all = ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
        return "\(done) of \(all)"
    }

    var formattedSpeed: String? {
        guard let speed = speedBytesPerSecond, speed > 0 else { return nil }
        let perSecond = ByteCountFormatter.string(
            fromByteCount: Int64(speed), countStyle: .file)
        return "\(perSecond)/s"
    }

    var formattedETA: String? {
        guard let eta = etaSeconds, eta > 0, eta.isFinite else { return nil }
        if eta < 60 { return "\(Int(eta.rounded()))s left" }
        let minutes = Int(eta / 60)
        let seconds = Int(eta.truncatingRemainder(dividingBy: 60))
        return seconds == 0 ? "\(minutes)m left" : "\(minutes)m \(seconds)s left"
    }

    var formattedDuration: String? {
        guard let duration = durationSeconds, duration > 0 else { return nil }
        let total = Int(duration.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    var percentText: String {
        "\(Int((min(max(progress, 0), 1) * 100).rounded()))%"
    }
}
