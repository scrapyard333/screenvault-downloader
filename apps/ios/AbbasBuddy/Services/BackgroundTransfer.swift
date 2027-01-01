import Foundation

// MARK: - URLSession background transfer for direct media URLs
//
// One shared background session (a second session with the same
// identifier is a programming error). Downloads continue while the app
// is backgrounded/suspended; the system relaunches the app to deliver
// completion events, which is why DownloadManager touches `.shared`
// at init and why the app delegate should forward
// `handleEventsForBackgroundURLSession` to `handleBackgroundEvents`
// below (App file is outside this change — see engine report).
//
// Resume data is persisted per transferID ("<jobID>-video" etc.) so a
// cancelled/interrupted job can continue on retry. If resuming fails
// (expired media URL is the usual cause), it retries once from scratch
// with the fresh request instead of failing the job.

final class BackgroundTransferDownloader: NSObject, URLSessionDownloadDelegate,
                                        @unchecked Sendable {
    static let shared = BackgroundTransferDownloader()

    private struct Pending {
        var transferID: String
        var destination: URL
        var onProgress: (Double, Int64, Int64) -> Void  // fraction (-1 = unknown), written, expected
        var continuation: CheckedContinuation<URL, Error>
    }

    private let lock = NSLock()
    private var sessionStorage: URLSession?
    private var pendingByTaskID: [Int: Pending] = [:]
    private var taskIDByTransferID: [String: Int] = [:]
    private var finishedResults: [Int: Result<URL, Error>] = [:]
    private var cancelledTransferIDs: Set<String> = []
    private var backgroundCompletionHandler: (() -> Void)?

    private let sessionIdentifier: String
    private let allowsCellularAccess: Bool

    init(sessionIdentifier: String? = nil, allowsCellularAccess: Bool = true) {
        self.sessionIdentifier = sessionIdentifier
            ?? ((Bundle.main.bundleIdentifier ?? "com.abbasbuddy.app") + ".downloads")
        self.allowsCellularAccess = allowsCellularAccess
        super.init()
    }

    private var session: URLSession {
        lock.lock(); defer { lock.unlock() }
        if let sessionStorage { return sessionStorage }
        let configuration = URLSessionConfiguration.background(
            withIdentifier: sessionIdentifier)
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        configuration.allowsCellularAccess = allowsCellularAccess
        configuration.waitsForConnectivity = true
        configuration.timeoutIntervalForRequest = 120
        configuration.timeoutIntervalForResource = 12 * 60 * 60
        // Delegate queue nil: session creates a serial queue for callbacks.
        let created = URLSession(configuration: configuration,
                                 delegate: self, delegateQueue: nil)
        sessionStorage = created
        return created
    }

    // MARK: Public API

    /// Download `request` to `destination` (parent directory created,
    /// existing file replaced). Throws CancellationError on cancel.
    func download(request: URLRequest,
                  transferID: String,
                  destination: URL,
                  onProgress: @escaping (Double, Int64, Int64) -> Void) async throws -> URL {
        try DownloadPaths.ensureDirectory(destination.deletingLastPathComponent())
        clearCancelledFlag(transferID)

        let hadResumeData = resumeData(for: transferID) != nil
        do {
            return try await perform(request: request, transferID: transferID,
                                     destination: destination, onProgress: onProgress)
        } catch {
            // A stale resume blob (expired URL, changed ETag) must not
            // poison every retry: drop it and try once from scratch.
            guard hadResumeData, !(error is CancellationError), !Task.isCancelled
            else { throw error }
            clearResumeData(transferID: transferID)
            return try await perform(request: request, transferID: transferID,
                                     destination: destination, onProgress: onProgress)
        }
    }

    /// Cancel one transfer, keeping resume data for a later retry.
    func cancel(transferID: String) {
        lock.lock()
        cancelledTransferIDs.insert(transferID)
        let taskID = taskIDByTransferID[transferID]
        lock.unlock()
        guard let taskID else { return }
        session.getAllTasks { [weak self] tasks in
            guard let self,
                  let task = tasks.first(where: { $0.taskIdentifier == taskID })
                      as? URLSessionDownloadTask
            else { return }
            task.cancel(byProducingResumeData: { [weak self] data in
                if let data, !data.isEmpty {
                    self?.saveResumeData(data, for: transferID)
                }
            })
        }
    }

    /// Cancel every transfer belonging to a job (video/audio/combined).
    func cancelAll(jobID: UUID) {
        let prefix = jobID.uuidString
        lock.lock()
        let transferIDs = taskIDByTransferID.keys.filter { $0.hasPrefix(prefix) }
        lock.unlock()
        // Also flag the well-known suffixes in case cancel lands before
        // the task is registered (perform() checks the flag).
        for suffix in ["video", "audio", "combined", "companion"] {
            cancel(transferID: "\(prefix)-\(suffix)")
        }
        for transferID in transferIDs { cancel(transferID: transferID) }
    }

    func clearResumeData(jobID: UUID) {
        let prefix = jobID.uuidString
        for suffix in ["video", "audio", "combined", "companion"] {
            clearResumeData(transferID: "\(prefix)-\(suffix)")
        }
    }

    func clearResumeData(transferID: String) {
        try? FileManager.default.removeItem(at: resumeDataURL(for: transferID))
    }

    /// Forward from the app delegate's
    /// `application(_:handleEventsForBackgroundURLSession:completionHandler:)`.
    /// Without that wiring downloads still finish, but the system may
    /// not get its completion signal promptly after a background relaunch.
    func handleBackgroundEvents(identifier: String,
                                completionHandler: @escaping () -> Void) {
        guard identifier == sessionIdentifier else {
            completionHandler()
            return
        }
        lock.lock()
        backgroundCompletionHandler = completionHandler
        lock.unlock()
        _ = session   // ensure the session exists to receive the events
    }

    // MARK: One attempt

    private func perform(request: URLRequest,
                         transferID: String,
                         destination: URL,
                         onProgress: @escaping (Double, Int64, Int64) -> Void) async throws -> URL {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled || isCancelledFlagSet(transferID) {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                let task: URLSessionDownloadTask
                if let data = resumeData(for: transferID), !data.isEmpty {
                    task = session.downloadTask(withResumeData: data)
                } else {
                    task = session.downloadTask(with: request)
                }
                task.taskDescription = transferID
                lock.lock()
                pendingByTaskID[task.taskIdentifier] = Pending(
                    transferID: transferID, destination: destination,
                    onProgress: onProgress, continuation: continuation)
                taskIDByTransferID[transferID] = task.taskIdentifier
                lock.unlock()
                task.resume()
                // Cancel may have raced registration.
                if isCancelledFlagSet(transferID) {
                    cancel(transferID: transferID)
                }
            }
        } onCancel: {
            self.cancel(transferID: transferID)
        }
    }

    // MARK: URLSessionDownloadDelegate

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        lock.lock()
        let pending = pendingByTaskID[downloadTask.taskIdentifier]
        lock.unlock()
        guard let pending else { return }
        let fraction = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : -1
        pending.onProgress(min(max(fraction, -1), 1),
                           totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession,
                    downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // The temp file is deleted when this method returns: move it now.
        lock.lock()
        let pending = pendingByTaskID[downloadTask.taskIdentifier]
        lock.unlock()
        guard let pending else { return }

        let result: Result<URL, Error>
        if let http = downloadTask.response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            result = .failure(DownloaderError.transferFailed(
                "HTTP \(http.statusCode) for \(pending.transferID)"))
        } else {
            do {
                try? FileManager.default.removeItem(at: pending.destination)
                try FileManager.default.moveItem(at: location, to: pending.destination)
                result = .success(pending.destination)
            } catch {
                result = .failure(DownloaderError.fileSystem(
                    "move downloaded file: \(error)"))
            }
        }
        lock.lock()
        finishedResults[downloadTask.taskIdentifier] = result
        lock.unlock()
    }

    func urlSession(_ session: URLSession,
                    task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        lock.lock()
        let pending = pendingByTaskID.removeValue(forKey: task.taskIdentifier)
        let finished = finishedResults.removeValue(forKey: task.taskIdentifier)
        if let pending, taskIDByTransferID[pending.transferID] == task.taskIdentifier {
            taskIDByTransferID[pending.transferID] = nil
        }
        lock.unlock()
        guard let pending else { return }

        if let error {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain,
               nsError.code == NSURLErrorCancelled {
                pending.continuation.resume(throwing: CancellationError())
            } else if case .failure(let failure)? = finished {
                pending.continuation.resume(throwing: failure)
            } else {
                pending.continuation.resume(throwing: DownloaderError.transferFailed(
                    "\(nsError.domain) \(nsError.code): \(nsError.localizedDescription)"))
            }
            return
        }
        switch finished {
        case .success(let url):
            clearResumeData(transferID: pending.transferID)
            pending.continuation.resume(returning: url)
        case .failure(let failure):
            pending.continuation.resume(throwing: failure)
        case nil:
            // Completed with no file and no error: treat as bad reply,
            // never as a successful download.
            if FileManager.default.fileExists(atPath: pending.destination.path) {
                clearResumeData(transferID: pending.transferID)
                pending.continuation.resume(returning: pending.destination)
            } else {
                pending.continuation.resume(throwing: DownloaderError.invalidResponse)
            }
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        lock.lock()
        let handler = backgroundCompletionHandler
        backgroundCompletionHandler = nil
        lock.unlock()
        DispatchQueue.main.async { handler?() }
    }

    // MARK: Resume data + cancel flags

    private func resumeDataURL(for transferID: String) -> URL {
        let safe = transferID.map { character -> Character in
            character.isLetter || character.isNumber || character == "-" ? character : "-"
        }
        return DownloadPaths.resumeDataDirectory
            .appendingPathComponent(String(safe) + ".resume")
    }

    private func resumeData(for transferID: String) -> Data? {
        try? Data(contentsOf: resumeDataURL(for: transferID))
    }

    private func saveResumeData(_ data: Data, for transferID: String) {
        do {
            try DownloadPaths.ensureDirectory(DownloadPaths.resumeDataDirectory)
            try data.write(to: resumeDataURL(for: transferID), options: [.atomic])
        } catch {
            // Losing resume data only costs a restart-from-zero on retry.
        }
    }

    private func isCancelledFlagSet(_ transferID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelledTransferIDs.contains(transferID)
    }

    private func clearCancelledFlag(_ transferID: String) {
        lock.lock(); cancelledTransferIDs.remove(transferID); lock.unlock()
    }
}
