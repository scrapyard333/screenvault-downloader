import Foundation

// MARK: - On-disk locations
//
// Downloads live in Documents/Downloads (DownloadJob.localFileName is
// relative to it, per Models). Queue/history JSON and URLSession resume
// data live in Application Support so they are not user-visible documents.

enum DownloadPaths {
    static var documentsDirectory: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var downloadsDirectory: URL {
        documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
    }

    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask)[0]
        return base.appendingPathComponent("AbbasBuddy", isDirectory: true)
    }

    static var resumeDataDirectory: URL {
        supportDirectory.appendingPathComponent("ResumeData", isDirectory: true)
    }

    /// Per-job scratch (separate video/audio parts, staging output).
    /// In tmp so the system can reclaim it if the app dies mid-mux;
    /// transfer resume data is kept separately in Application Support.
    static func scratchDirectory(jobID: UUID) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("abbasbuddy-\(jobID.uuidString)", isDirectory: true)
    }

    static func ensureDirectory(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url,
                                                    withIntermediateDirectories: true)
        } catch {
            throw DownloaderError.fileSystem("createDirectory \(url.lastPathComponent): \(error)")
        }
    }

    /// Resolve a stored localFileName safely (never trust a persisted
    /// string to stay inside Downloads).
    static func finalFileURL(localFileName: String) -> URL {
        downloadsDirectory.appendingPathComponent(
            (localFileName as NSString).lastPathComponent)
    }

    static func fileSize(at url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize.map(Int64.init)
    }
}

// MARK: - Queue/history persistence (JSON, atomic writes)

/// Persists DownloadJob values exactly as modelled — no extra fields are
/// invented here. Anything the engine needs beyond the model (remote
/// companion job id, speed/ETA, extracted formats) is deliberately not
/// persisted: extracted media URLs expire, and the rest is listed as
/// needed model fields in the engine report instead of being smuggled in.
final class JobStore {
    struct Snapshot: Codable {
        var jobs: [DownloadJob]
        var history: [DownloadJob]
    }

    private let fileURL: URL
    private let lock = NSLock()

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL
            ?? DownloadPaths.supportDirectory.appendingPathComponent("jobs.json")
    }

    func load() -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        guard let data = try? Data(contentsOf: fileURL) else {
            return Snapshot(jobs: [], history: [])
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // A corrupt/older file must never crash launch: start empty.
        // (Downloaded files themselves stay in Documents/Downloads.)
        return (try? decoder.decode(Snapshot.self, from: data))
            ?? Snapshot(jobs: [], history: [])
    }

    func save(jobs: [DownloadJob], history: [DownloadJob]) {
        lock.lock(); defer { lock.unlock() }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(Snapshot(jobs: jobs, history: history)) else {
            return
        }
        do {
            try DownloadPaths.ensureDirectory(fileURL.deletingLastPathComponent())
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // Persistence failure must not break a download in progress.
            // The in-memory queue stays correct for this session.
        }
    }
}
