import SwiftUI

struct QueueView: View {
    @EnvironmentObject private var downloads: DownloadManager

    var body: some View {
        NavigationStack {
            Group {
                if downloads.jobs.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(downloads.jobs) { job in
                            JobRow(job: job)
                                .listRowBackground(Theme.card.opacity(0.85))
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .buddyBackground()
            .navigationTitle("Queue")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.circle")
                .font(.system(size: 48))
                .foregroundStyle(Theme.orangeLight)
            Text("Nothing downloading")
                .font(.headline).foregroundStyle(Theme.cream)
            Text("Paste a link on Home and it will appear here.")
                .font(.subheadline).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(32)
    }
}

private struct JobRow: View {
    @EnvironmentObject private var downloads: DownloadManager
    let job: DownloadJob

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(2)
                    Text("\(job.quality.rawValue)\(job.tvSafe ? " · TV-safe" : "")")
                        .font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                if job.isActive || job.stage == .waiting {
                    Button(role: .destructive) {
                        downloads.cancel(job)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .accessibilityLabel("Cancel download")
                }
            }

            if job.stage == .downloading {
                ProgressView(value: job.progress)
                    .tint(Theme.orange)
                Text("\(Int(job.progress * 100))% · \(job.stage.rawValue)")
                    .font(.caption).foregroundStyle(Theme.muted)
                // TODO(Phase 2): speed + ETA from URLSession byte counts.
            } else if job.isActive || job.stage == .waiting {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.orangeLight)
                    Text(job.stage.rawValue)
                        .font(.caption).foregroundStyle(Theme.muted)
                }
            } else if job.stage == .failed {
                Text(job.failureMessage ?? "Something went wrong.")
                    .font(.caption).foregroundStyle(.red)
                Button("Try again") { downloads.retry(job) }
                    .font(.caption.bold())
                    .tint(Theme.orangeLight)
            } else if job.stage == .cancelled {
                Text("Cancelled")
                    .font(.caption).foregroundStyle(Theme.muted)
                Button("Download again") { downloads.retry(job) }
                    .font(.caption.bold())
                    .tint(Theme.orangeLight)
            }
        }
        .padding(.vertical, 6)
    }
}

#Preview {
    QueueView().environmentObject(DownloadManager())
}
