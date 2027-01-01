import Foundation
import Combine

// MARK: - Queue / state owner
//
// Serial FIFO queue (one active job by default: extraction, mux and
// verify are foreground/CPU work, and parallel background transfers of
// 1080p files mostly fight for the same Wi-Fi). Jobs + history persist
// as JSON via JobStore; jobs that were mid-flight when the app died are
// restored as `.waiting` and re-run — URLSession resume data (keyed by
// job id in BackgroundTransferDownloader) lets the transfer continue
// instead of restarting from zero when the media URL is still valid.

@MainActor
final class DownloadManager: ObservableObject {
    @Published var jobs: [DownloadJob] = []        // waiting + active + failed
    @Published var history: [DownloadJob] = []     // verified, finished

    private let engine: DownloaderService
    private let store: JobStore
    private let maxConcurrent: Int

    private var runningTasks: [UUID: Task<Void, Never>] = [:]
    private var lastAppliedProgress: [UUID: Double] = [:]
    private var lastPersistedProgress: [UUID: Double] = [:]

    /// Default engine stays the mock until the BeeWare/yt-dlp extractor
    /// lands (see DownloaderService.swift). Use `.live()` / `.companion`
    /// to run a real engine.
    init(engine: DownloaderService = MockDownloader(),
         store: JobStore = JobStore(),
         maxConcurrent: Int = 1) {
        self.engine = engine
        self.store = store
        self.maxConcurrent = max(1, maxConcurrent)

        let snapshot = store.load()
        history = snapshot.history
        jobs = snapshot.jobs.compactMap { job in
            var restored = job
            switch restored.stage {
            case .done:
                return nil   // belongs in history; drop the duplicate
            case .extracting, .downloading, .normalizing, .verifying:
                // Interrupted by termination. Re-queue; transfer resume
                // data may still exist. Progress is kept as a hint only —
                // the engine reports fresh progress when it restarts.
                restored.stage = .waiting
                restored.failureMessage = nil
                return restored
            case .waiting, .failed, .cancelled:
                return restored
            }
        }

        if engine.usesBackgroundTransfer {
            // Recreate the background session with the same identifier as
            // early as possible so the system delivers pending completion
            // events to its delegate after a background relaunch.
            _ = BackgroundTransferDownloader.shared
        }
        if jobs.contains(where: { $0.stage == .waiting }) {
            Task { @MainActor [weak self] in self?.pump() }
        }
    }

    // MARK: Factories for real engines

    static func live() -> DownloadManager {
        DownloadManager(engine: OnDeviceDownloader())
    }

    static func companion(baseURL: URL, token: String?,
                          rightsConfirmed: Bool) -> DownloadManager {
        DownloadManager(engine: CompanionDownloader(
            configuration: .init(baseURL: baseURL, token: token,
                                 rightsConfirmed: rightsConfirmed)))
    }

    var activeJob: DownloadJob? { jobs.first(where: \.isActive) }
    var waitingJobs: [DownloadJob] { jobs.filter { $0.stage == .waiting } }

    // MARK: Queue operations

    func enqueue(url: URL, quality: QualityOption, tvSafe: Bool) {
        let job = DownloadJob(sourceURL: url, quality: quality, tvSafe: tvSafe)
        jobs.append(job)
        persist()
        pump()
    }

    func cancel(_ job: DownloadJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        switch jobs[index].stage {
        case .waiting:
            jobs[index].stage = .cancelled
            jobs[index].progress = 0
            persist()
        case .extracting, .downloading, .normalizing, .verifying:
            engine.cancel(jobID: job.id)
            runningTasks[job.id]?.cancel()
            // The engine should throw CancellationError; mark now so the
            // UI settles immediately and late progress updates are ignored
            // (see apply). Resume data is kept for "Download again".
            jobs[index].stage = .cancelled
            persist()
            pump()
        case .done, .failed, .cancelled:
            break
        }
    }

    /// Retry reuses the same job id so transfer resume data still matches.
    func retry(_ job: DownloadJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }),
              jobs[index].stage == .failed || jobs[index].stage == .cancelled
        else { return }
        jobs[index].stage = .waiting
        jobs[index].progress = 0
        jobs[index].failureMessage = nil
        jobs[index].tvVerified = false
        jobs[index].finishedAt = nil
        jobs[index].downloadedBytes = nil
        jobs[index].speedBytesPerSecond = nil
        jobs[index].etaSeconds = nil
        lastAppliedProgress[job.id] = nil
        lastPersistedProgress[job.id] = nil
        persist()
        pump()
    }

    func deleteFromHistory(_ job: DownloadJob) {
        history.removeAll { $0.id == job.id }
        if let localFileName = job.localFileName {
            try? FileManager.default.removeItem(
                at: DownloadPaths.finalFileURL(localFileName: localFileName))
        }
        persist()
    }

    /// Remove a failed/cancelled queue entry and its resume data.
    func discard(_ job: DownloadJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }),
              !jobs[index].isActive else { return }
        jobs.remove(at: index)
        BackgroundTransferDownloader.shared.clearResumeData(jobID: job.id)
        persist()
    }

    // MARK: Running

    private func pump() {
        while runningTasks.count < maxConcurrent,
              let next = jobs.first(where: { $0.stage == .waiting }) {
            // Claim it synchronously so a second pump() cannot double-run.
            update(next.id) { $0.stage = .extracting }
            let claimed = jobs.first(where: { $0.id == next.id }) ?? next
            runningTasks[next.id] = Task { @MainActor [weak self] in
                await self?.run(claimed)
            }
        }
    }

    private func run(_ job: DownloadJob) async {
        defer {
            runningTasks[job.id] = nil
            lastAppliedProgress[job.id] = nil
            lastPersistedProgress[job.id] = nil
            pump()
        }
        do {
            // Probe first so Queue shows a real title/thumbnail early.
            // OnDeviceDownloader caches the extraction, so download()
            // does not extract twice.
            let probed = try await engine.probe(url: job.sourceURL)
            if Task.isCancelled { throw CancellationError() }
            var current = probed
            current.id = job.id
            current.quality = job.quality
            current.tvSafe = job.tvSafe
            current.createdAt = job.createdAt
            current.stage = .extracting
            current.progress = 0
            apply(current, force: true)

            let finished = try await engine.download(current) { [weak self] update in
                Task { @MainActor in self?.apply(update) }
            }
            guard jobs.contains(where: { $0.id == job.id && $0.stage != .cancelled })
            else {
                // Cancelled while the engine was publishing: do not leave
                // an orphan file that History does not know about.
                if let localFileName = finished.localFileName {
                    try? FileManager.default.removeItem(
                        at: DownloadPaths.finalFileURL(localFileName: localFileName))
                }
                return
            }
            jobs.removeAll { $0.id == job.id }
            history.insert(finished, at: 0)
            BackgroundTransferDownloader.shared.clearResumeData(jobID: job.id)
            persist()
        } catch is CancellationError {
            update(job.id) {
                if $0.stage != .cancelled {
                    $0.stage = .cancelled
                    $0.progress = 0
                }
            }
            persist()
        } catch {
            update(job.id) {
                guard $0.stage != .cancelled else { return }
                $0.stage = .failed
                $0.failureMessage = (error as? LocalizedError)?.errorDescription
                    ?? "Something went wrong. Please try again."
            }
            persist()
        }
    }

    /// Apply an engine update, throttling pure-progress churn so SwiftUI
    /// and the JSON store are not rewritten on every network callback.
    private func apply(_ job: DownloadJob, force: Bool = false) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        let existing = jobs[index]
        if existing.stage == .cancelled && job.stage != .cancelled { return }

        let stageChanged = existing.stage != job.stage
        let progressDelta = abs(job.progress - (lastAppliedProgress[job.id] ?? -1))
        guard force || stageChanged || progressDelta >= 0.005 || job.progress >= 1
        else { return }

        var applied = job
        // Progress callbacks can arrive out of order; never go backwards
        // within a stage.
        if applied.stage == existing.stage, applied.progress < existing.progress {
            applied.progress = existing.progress
        }
        jobs[index] = applied
        lastAppliedProgress[job.id] = applied.progress

        let persistedDelta = abs(job.progress - (lastPersistedProgress[job.id] ?? -1))
        if stageChanged || persistedDelta >= 0.05 || job.progress >= 1 {
            lastPersistedProgress[job.id] = job.progress
            persist()
        }
    }

    private func update(_ id: UUID, _ mutate: (inout DownloadJob) -> Void) {
        if let index = jobs.firstIndex(where: { $0.id == id }) {
            mutate(&jobs[index])
        }
    }

    private func persist() {
        store.save(jobs: jobs, history: history)
    }
}
