import SwiftUI
import Photos

/// History (README §4.3): finished downloads with TV-safe badge, size and
/// date; tap for detail, play in-app, Save to Photos / Files, Share,
/// swipe or menu to delete.
struct HistoryView: View {
    @EnvironmentObject private var downloads: DownloadManager

    @State private var detailJob: DownloadJob?
    @State private var playerJob: DownloadJob?
    @State private var shareJob: DownloadJob?
    @State private var exportJob: DownloadJob?
    @State private var deleteJob: DownloadJob?
    @State private var feedbackMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if downloads.history.isEmpty {
                    BuddyEmptyState(
                        systemImage: "play.rectangle",
                        title: "No downloads yet",
                        message: "Paste a link on Home to start. Finished videos will live here, ready to play or share.",
                        showsPortrait: true
                    )
                } else {
                    List {
                        Section {
                            ForEach(downloads.history) { job in
                                HistoryRow(job: job) { action in
                                    handle(action, for: job)
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { detailJob = job }
                                .listRowBackground(Theme.card.opacity(0.88))
                                .listRowSeparatorTint(Theme.cream.opacity(0.08))
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        deleteJob = job
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                    Button {
                                        shareJob = job
                                    } label: {
                                        Label("Share", systemImage: "square.and.arrow.up")
                                    }
                                    .tint(Theme.orange)
                                }
                            }
                        } header: {
                            Text("\(downloads.history.count) saved · \(totalSizeText)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.muted)
                                .textCase(nil)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .buddyBackground()
            .navigationTitle("History")
            .sheet(item: $detailJob) { job in
                HistoryDetailView(job: job)
                    .environmentObject(downloads)
            }
            .fullScreenCover(item: $playerJob) { job in
                if let url = job.localFileURL {
                    VideoPlayerView(url: url, title: job.title)
                }
            }
            .sheet(item: $shareJob) { job in
                ShareSheet(items: HistoryActions.shareItems(for: job))
            }
            .sheet(item: $exportJob) { job in
                if let url = job.localFileURL {
                    DocumentExporter(fileURL: url)
                }
            }
            .confirmationDialog(
                "Delete this download?",
                isPresented: Binding(
                    get: { deleteJob != nil },
                    set: { if !$0 { deleteJob = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) {
                    if let job = deleteJob {
                        HistoryActions.deleteFile(for: job)
                        downloads.deleteFromHistory(job)
                        Haptics.tap()
                    }
                    deleteJob = nil
                }
                Button("Keep it", role: .cancel) { deleteJob = nil }
            } message: {
                Text("“\(deleteJob?.title ?? "This video")” will be removed from this iPhone.")
            }
            .alert("Abbas Buddy",
                   isPresented: Binding(
                       get: { feedbackMessage != nil },
                       set: { if !$0 { feedbackMessage = nil } }
                   )) {
                Button("OK", role: .cancel) { feedbackMessage = nil }
            } message: {
                Text(feedbackMessage ?? "")
            }
        }
    }

    private var totalSizeText: String {
        let total = downloads.history.reduce(Int64(0)) {
            $0 + ($1.fileSizeBytes ?? $1.totalBytes ?? 0)
        }
        guard total > 0 else { return "ready to play" }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    private func handle(_ action: HistoryAction, for job: DownloadJob) {
        switch action {
        case .play:
            if job.hasLocalFile {
                playerJob = job
            } else {
                feedbackMessage = HistoryActions.missingFileMessage
            }
        case .saveToPhotos:
            HistoryActions.saveToPhotos(job) { feedbackMessage = $0 }
        case .saveToFiles:
            if job.hasLocalFile {
                exportJob = job
            } else {
                feedbackMessage = HistoryActions.missingFileMessage
            }
        case .share:
            shareJob = job
        case .delete:
            deleteJob = job
        }
    }
}

enum HistoryAction {
    case play, saveToPhotos, saveToFiles, share, delete
}

// MARK: - Row

private struct HistoryRow: View {
    let job: DownloadJob
    var onAction: (HistoryAction) -> Void

    var body: some View {
        HStack(spacing: 14) {
            ThumbnailView(url: job.thumbnailURL, width: 96, height: 56)

            VStack(alignment: .leading, spacing: 5) {
                Text(job.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                if job.tvVerified {
                    TVSafeBadge(compact: true)
                }
                Text(metaText)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Menu {
                Button { onAction(.play) } label: {
                    Label("Play", systemImage: "play.fill")
                }
                Button { onAction(.saveToPhotos) } label: {
                    Label("Save to Photos", systemImage: "photo")
                }
                Button { onAction(.saveToFiles) } label: {
                    Label("Save to Files", systemImage: "folder")
                }
                Button { onAction(.share) } label: {
                    Label(job.hasLocalFile ? "Share" : "Share original link",
                          systemImage: "square.and.arrow.up")
                }
                Divider()
                Button(role: .destructive) { onAction(.delete) } label: {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.orangeLight)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Actions for \(job.title)")
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Tap for details and actions")
    }

    private var metaText: String {
        var parts = [job.quality.rawValue]
        if let size = job.formattedSize { parts.append(size) }
        if let duration = job.formattedDuration { parts.append(duration) }
        if let finished = job.finishedAt {
            parts.append(finished.formatted(date: .abbreviated, time: .omitted))
        }
        return parts.joined(separator: " · ")
    }

    private var accessibilityText: String {
        "\(job.title). \(metaText).\(job.tvVerified ? " TV-safe verified." : "")"
    }
}

// MARK: - Detail sheet

private struct HistoryDetailView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.dismiss) private var dismiss
    let job: DownloadJob

    @State private var showingPlayer = false
    @State private var showingShare = false
    @State private var showingExporter = false
    @State private var confirmingDelete = false
    @State private var feedbackMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ThumbnailView(url: job.thumbnailURL, width: 340, height: 192)
                        .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(job.title)
                            .font(.title3.bold())
                            .foregroundStyle(Theme.cream)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            if job.tvVerified { TVSafeBadge() }
                            Text(job.quality.rawValue)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Theme.orangeLight)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Theme.orange.opacity(0.14))
                                .clipShape(Capsule())
                        }
                    }

                    if !job.hasLocalFile {
                        Label(
                            "This file isn't on your iPhone yet, so Play and Save will work once the download engine saves it here. You can still share the original link.",
                            systemImage: "info.circle"
                        )
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .buddyCard(padding: 14)
                    }

                    Button {
                        if job.hasLocalFile {
                            showingPlayer = true
                        } else {
                            feedbackMessage = HistoryActions.missingFileMessage
                        }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                    }
                    .buttonStyle(BuddyPrimaryButtonStyle(isEnabled: job.hasLocalFile))

                    VStack(spacing: 10) {
                        actionRow("Save to Photos", icon: "photo") {
                            HistoryActions.saveToPhotos(job) { feedbackMessage = $0 }
                        }
                        actionRow("Save to Files", icon: "folder") {
                            if job.hasLocalFile {
                                showingExporter = true
                            } else {
                                feedbackMessage = HistoryActions.missingFileMessage
                            }
                        }
                        actionRow(job.hasLocalFile ? "Share" : "Share original link",
                                  icon: "square.and.arrow.up") {
                            showingShare = true
                        }
                        actionRow("Delete download", icon: "trash", destructive: true) {
                            confirmingDelete = true
                        }
                    }

                    detailGrid
                }
                .padding(Theme.pagePadding)
            }
            .buddyBackground()
            .navigationTitle("Download")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Theme.orangeLight)
                }
            }
            .fullScreenCover(isPresented: $showingPlayer) {
                if let url = job.localFileURL {
                    VideoPlayerView(url: url, title: job.title)
                }
            }
            .sheet(isPresented: $showingShare) {
                ShareSheet(items: HistoryActions.shareItems(for: job))
            }
            .sheet(isPresented: $showingExporter) {
                if let url = job.localFileURL {
                    DocumentExporter(fileURL: url)
                }
            }
            .confirmationDialog("Delete this download?",
                                isPresented: $confirmingDelete,
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    HistoryActions.deleteFile(for: job)
                    downloads.deleteFromHistory(job)
                    dismiss()
                }
                Button("Keep it", role: .cancel) {}
            } message: {
                Text("“\(job.title)” will be removed from this iPhone.")
            }
            .alert("Abbas Buddy",
                   isPresented: Binding(
                       get: { feedbackMessage != nil },
                       set: { if !$0 { feedbackMessage = nil } }
                   )) {
                Button("OK", role: .cancel) { feedbackMessage = nil }
            } message: {
                Text(feedbackMessage ?? "")
            }
        }
        .preferredColorScheme(.dark)
    }

    private func actionRow(_ title: String, icon: String,
                           destructive: Bool = false,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundStyle(destructive ? Theme.danger : Theme.orangeLight)
                    .frame(width: 28)
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(destructive ? Theme.danger : Theme.cream)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(Theme.faint)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .background(Theme.card.opacity(0.88))
            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                    .stroke(Theme.cream.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var detailGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            detailRow("Quality", job.quality.rawValue)
            if let size = job.formattedSize { detailRow("File size", size) }
            if let duration = job.formattedDuration { detailRow("Duration", duration) }
            if let finished = job.finishedAt {
                detailRow("Downloaded",
                          finished.formatted(date: .long, time: .shortened))
            }
            detailRow("TV sound",
                      job.tvVerified ? "Checked — H.264 + AAC" : "Not verified")
            detailRow("Original link", job.sourceURL.absoluteString)
        }
        .buddyCard(padding: 16)
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.faint)
                .frame(width: 104, alignment: .leading)
            Text(value)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - File actions (real once the engine writes Documents/Downloads)

enum HistoryActions {
    static let missingFileMessage =
        "This file isn't on your iPhone yet. Once the download engine saves it here, Play and Save will work."

    static func shareItems(for job: DownloadJob) -> [Any] {
        if job.hasLocalFile, let url = job.localFileURL {
            return [url]
        }
        return [job.sourceURL]
    }

    static func deleteFile(for job: DownloadJob) {
        guard let url = job.localFileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    /// Save the finished file to Photos (add-only permission; the
    /// NSPhotoLibraryAddUsageDescription string is in project.yml).
    static func saveToPhotos(_ job: DownloadJob,
                             completion: @escaping (String) -> Void) {
        guard job.hasLocalFile, let url = job.localFileURL else {
            completion(missingFileMessage)
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async {
                guard status == .authorized || status == .limited else {
                    completion("Photos access is off. You can allow it in iPhone Settings → Privacy → Photos → Abbas Buddy.")
                    return
                }
                PHPhotoLibrary.shared().performChanges {
                    _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(
                        atFileURL: url)
                } completionHandler: { success, _ in
                    DispatchQueue.main.async {
                        if success { Haptics.success() }
                        completion(success
                            ? "Saved to Photos."
                            : "Photos could not save this file. Try Save to Files instead.")
                    }
                }
            }
        }
    }
}

#Preview {
    HistoryView().environmentObject(PreviewSamples.manager())
}
