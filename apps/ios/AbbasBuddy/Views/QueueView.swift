import SwiftUI

/// Queue (README §4.2): active job with progress ring, stage stepper,
/// speed/ETA when the engine reports them, cancel; waiting jobs below;
/// failed/cancelled jobs with plain-language message + Try again.
struct QueueView: View {
    @EnvironmentObject private var downloads: DownloadManager

    private var activeJobs: [DownloadJob] { downloads.jobs.filter(\.isActive) }
    private var waitingJobs: [DownloadJob] { downloads.jobs.filter(\.isWaiting) }
    private var attentionJobs: [DownloadJob] { downloads.jobs.filter(\.needsAttention) }

    var body: some View {
        NavigationStack {
            Group {
                if downloads.jobs.isEmpty {
                    BuddyEmptyState(
                        systemImage: "arrow.down.circle",
                        title: "Nothing downloading",
                        message: "Paste a link on Home and your download will appear here, step by step."
                    )
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            if !activeJobs.isEmpty {
                                sectionTitle("Now downloading", icon: "arrow.down.circle.fill")
                                ForEach(activeJobs) { job in
                                    ActiveJobCard(job: job)
                                }
                            }
                            if !waitingJobs.isEmpty {
                                sectionTitle("Waiting", icon: "clock.fill")
                                ForEach(waitingJobs) { job in
                                    WaitingJobRow(job: job)
                                }
                            }
                            if !attentionJobs.isEmpty {
                                sectionTitle("Needs attention", icon: "exclamationmark.circle.fill")
                                ForEach(attentionJobs) { job in
                                    AttentionJobRow(job: job)
                                }
                            }
                        }
                        .padding(Theme.pagePadding)
                        .animation(.easeInOut(duration: 0.25), value: downloads.jobs)
                    }
                }
            }
            .buddyBackground()
            .navigationTitle("Queue")
            .onChange(of: downloads.history.count) { oldCount, newCount in
                if newCount > oldCount { Haptics.success() }
            }
        }
    }

    private func sectionTitle(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.headline)
            .foregroundStyle(Theme.cream)
    }
}

// MARK: - Active job

private struct ActiveJobCard: View {
    @EnvironmentObject private var downloads: DownloadManager
    let job: DownloadJob
    @State private var confirmingCancel = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ThumbnailView(url: job.thumbnailURL, width: 104, height: 60)
                VStack(alignment: .leading, spacing: 5) {
                    Text(job.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(2)
                    metaLine
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 16) {
                ProgressRing(progress: job.stage == .downloading ? job.progress : nil)
                VStack(alignment: .leading, spacing: 5) {
                    Label(job.stage.rawValue, systemImage: job.stage.systemImage)
                        .font(.headline)
                        .foregroundStyle(Theme.orangeLight)
                    if let detail = detailLine {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if job.stage == .downloading {
                        ProgressView(value: min(max(job.progress, 0), 1))
                            .tint(Theme.orange)
                            .accessibilityHidden(true)
                    }
                }
                Spacer(minLength: 0)
            }

            StageStepper(stage: job.stage)
                .frame(maxWidth: .infinity)

            Button(role: .destructive) {
                confirmingCancel = true
            } label: {
                Label("Cancel download", systemImage: "xmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .foregroundStyle(Theme.danger)
            .background(Theme.danger.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .confirmationDialog("Cancel this download?",
                                isPresented: $confirmingCancel,
                                titleVisibility: .visible) {
                Button("Cancel download", role: .destructive) {
                    downloads.cancel(job)
                    Haptics.warning()
                }
                Button("Keep downloading", role: .cancel) {}
            } message: {
                Text("The partial file will be thrown away. You can start again any time.")
            }
        }
        .buddyCard()
    }

    private var metaLine: some View {
        HStack(spacing: 8) {
            Text(job.quality.rawValue)
            if job.tvSafe {
                Label("TV-safe", systemImage: "tv")
                    .foregroundStyle(Theme.success)
            }
            if let duration = job.formattedDuration {
                Text(duration)
            }
            if let size = job.formattedSize {
                Text(size)
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.muted)
    }

    /// Speed / ETA / bytes when the engine reports them; otherwise a
    /// plain-language explanation of the current stage.
    private var detailLine: String? {
        var parts: [String] = []
        if let progressSize = job.formattedProgressSize { parts.append(progressSize) }
        if let speed = job.formattedSpeed { parts.append(speed) }
        if let eta = job.formattedETA { parts.append(eta) }
        if !parts.isEmpty { return parts.joined(separator: " · ") }

        switch job.stage {
        case .extracting: return "Finding the best quality for your TV…"
        case .downloading: return "\(job.percentText) downloaded"
        case .normalizing: return "Making sure the sound plays on TV/LCD…"
        case .verifying: return "Checking video and sound before saving…"
        default: return nil
        }
    }
}

// MARK: - Waiting job

private struct WaitingJobRow: View {
    @EnvironmentObject private var downloads: DownloadManager
    let job: DownloadJob

    var body: some View {
        HStack(spacing: 14) {
            ThumbnailView(url: job.thumbnailURL, width: 84, height: 50)
            VStack(alignment: .leading, spacing: 4) {
                Text(job.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                Label("Waiting · \(job.quality.rawValue)\(job.tvSafe ? " · TV-safe" : "")",
                      systemImage: "clock")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Button(role: .destructive) {
                downloads.cancel(job)
                Haptics.tap()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.faint)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Remove \(job.title) from the queue")
        }
        .buddyCard(padding: 14)
    }
}

// MARK: - Failed / cancelled job

private struct AttentionJobRow: View {
    @EnvironmentObject private var downloads: DownloadManager
    let job: DownloadJob

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ThumbnailView(url: job.thumbnailURL, width: 84, height: 50,
                              showsPlayIcon: false)
                VStack(alignment: .leading, spacing: 4) {
                    Text(job.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(2)
                    Text(job.quality.rawValue)
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
            }

            Label(
                job.stage == .cancelled
                    ? "Cancelled. Nothing was saved."
                    : (job.failureMessage ?? "Something went wrong. Please try again."),
                systemImage: job.stage.systemImage
            )
            .font(.footnote)
            .foregroundStyle(job.stage == .cancelled ? Theme.muted : Theme.danger)
            .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Button {
                    downloads.retry(job)
                    Haptics.tap()
                } label: {
                    Label(job.stage == .cancelled ? "Download again" : "Try again",
                          systemImage: "arrow.clockwise")
                }
                .buttonStyle(BuddySecondaryButtonStyle())

                Button {
                    downloads.discard(job)
                    Haptics.tap()
                } label: {
                    Label("Dismiss", systemImage: "xmark")
                }
                .buttonStyle(BuddySecondaryButtonStyle())
            }
        }
        .buddyCard(padding: 14)
    }
}

#Preview {
    QueueView().environmentObject(PreviewSamples.manager())
}
