import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var downloads: DownloadManager

    var body: some View {
        NavigationStack {
            Group {
                if downloads.history.isEmpty {
                    emptyState
                } else {
                    List {
                        ForEach(downloads.history) { job in
                            HistoryRow(job: job)
                                .listRowBackground(Theme.card.opacity(0.85))
                                .swipeActions {
                                    Button(role: .destructive) {
                                        downloads.deleteFromHistory(job)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .buddyBackground()
            .navigationTitle("History")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "play.rectangle")
                .font(.system(size: 48))
                .foregroundStyle(Theme.orangeLight)
            Text("No downloads yet")
                .font(.headline).foregroundStyle(Theme.cream)
            Text("Finished videos will live here, ready to play or share.")
                .font(.subheadline).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(32)
    }
}

private struct HistoryRow: View {
    let job: DownloadJob

    var body: some View {
        HStack(spacing: 14) {
            // TODO(Phase 2): AsyncImage thumbnail + tap-to-play (AVPlayer).
            RoundedRectangle(cornerRadius: 10)
                .fill(Theme.deepNavy.opacity(0.8))
                .frame(width: 84, height: 48)
                .overlay(
                    Image(systemName: "play.fill")
                        .foregroundStyle(Theme.orangeLight)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(job.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Text(job.quality.rawValue)
                    if job.tvVerified {
                        Label("TV-safe", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Theme.success)
                    }
                    if let finished = job.finishedAt {
                        Text(finished, style: .date)
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.muted)
            }

            Spacer()

            Menu {
                // TODO(Phase 2): wire to the real file in Documents/Downloads.
                // Save to Photos (PHPhotoLibrary), Save to Files
                // (UIDocumentPicker export), ShareLink with the file URL.
                Button { } label: { Label("Play", systemImage: "play.fill") }
                Button { } label: { Label("Save to Photos", systemImage: "photo") }
                Button { } label: { Label("Save to Files", systemImage: "folder") }
                Button { } label: { Label("Share", systemImage: "square.and.arrow.up") }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.orangeLight)
            }
            .accessibilityLabel("Actions for \(job.title)")
        }
        .padding(.vertical, 6)
    }
}

#Preview {
    HistoryView().environmentObject(DownloadManager())
}
