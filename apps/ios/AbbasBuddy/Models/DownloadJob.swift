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

    var isActive: Bool {
        switch stage {
        case .extracting, .downloading, .normalizing, .verifying: return true
        default: return false
        }
    }
}
