import SwiftUI
import UIKit
import AVKit

// MARK: - Founder branding

/// Frameless founder portrait (`FounderPortrait` asset, added separately).
/// Falls back to a navy/orange monogram if the asset is ever missing, so
/// the UI never shows a broken-image hole. The framed emblem is only the
/// `AppIcon` asset, per the branding rule.
struct FounderPortraitView: View {
    var size: CGFloat = 64
    var showsGlow: Bool = true

    var body: some View {
        ZStack {
            if showsGlow {
                Circle()
                    .fill(Theme.glowGradient)
                    .frame(width: size * 1.9, height: size * 1.9)
            }
            if UIImage(named: "FounderPortrait") != nil {
                Image("FounderPortrait")
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.orange.opacity(0.55), lineWidth: 2))
            } else {
                Circle()
                    .fill(Theme.cardGradient)
                    .frame(width: size, height: size)
                    .overlay(Circle().stroke(Theme.orange.opacity(0.55), lineWidth: 2))
                    .overlay(
                        Text("AB")
                            .font(.system(size: size * 0.34, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.orangeLight)
                    )
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Thumbnail

/// Video thumbnail with a branded placeholder while loading / when the
/// engine has not resolved one yet.
struct ThumbnailView: View {
    let url: URL?
    var width: CGFloat = 96
    var height: CGFloat = 56
    var showsPlayIcon: Bool = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.deepNavy.opacity(0.85))
            if let url {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        placeholder
                    case .empty:
                        ProgressView().tint(Theme.orangeLight)
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
            if showsPlayIcon {
                Circle()
                    .fill(.black.opacity(0.45))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Image(systemName: "play.fill")
                            .font(.caption)
                            .foregroundStyle(.white)
                    )
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.cream.opacity(0.10), lineWidth: 1)
        )
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: "play.rectangle.fill")
            .font(.title2)
            .foregroundStyle(Theme.orange.opacity(0.75))
    }
}

// MARK: - TV-safe badge (README §5: badge only verified files)

struct TVSafeBadge: View {
    var compact: Bool = false

    var body: some View {
        Label(compact ? "TV-safe" : "TV-safe · H.264 + AAC",
              systemImage: "checkmark.seal.fill")
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.success)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.success.opacity(0.14))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Theme.success.opacity(0.35), lineWidth: 1))
            .accessibilityLabel("TV-safe, verified H.264 video with AAC sound")
    }
}

// MARK: - Empty states

struct BuddyEmptyState: View {
    let systemImage: String
    let title: String
    let message: String
    var showsPortrait: Bool = false

    var body: some View {
        VStack(spacing: 14) {
            if showsPortrait {
                FounderPortraitView(size: 92)
                    .padding(.bottom, 4)
            } else {
                ZStack {
                    Circle().fill(Theme.glowGradient)
                        .frame(width: 150, height: 150)
                    Image(systemName: systemImage)
                        .font(.system(size: 46))
                        .foregroundStyle(Theme.orangeLight)
                }
            }
            Text(title)
                .font(.title3.bold())
                .foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Progress ring (Queue active job)

struct ProgressRing: View {
    /// 0...1; nil shows a spinning indeterminate ring.
    let progress: Double?
    var size: CGFloat = 72

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.cream.opacity(0.12), lineWidth: 7)
            if let progress {
                Circle()
                    .trim(from: 0, to: min(max(progress, 0), 1))
                    .stroke(Theme.orangeGradient,
                            style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.3), value: progress)
                Text("\(Int((min(max(progress, 0), 1) * 100).rounded()))%")
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.cream)
            } else {
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(Theme.orangeGradient,
                            style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(spinning ? 360 : 0))
                    .animation(.linear(duration: 1.1).repeatForever(autoreverses: false),
                               value: spinning)
                    .onAppear { spinning = true }
                Image(systemName: "arrow.down")
                    .font(.headline)
                    .foregroundStyle(Theme.orangeLight)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(progress.map { "Downloaded \(Int($0 * 100)) percent" }
                            ?? "Working")
    }

    @State private var spinning = false
}

// MARK: - Pipeline stepper (Getting info → Downloading → TV sound → Check)

struct StageStepper: View {
    let stage: JobStage

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(JobStage.pipeline.enumerated()), id: \.offset) { index, step in
                stepView(index: index, step: step)
                if index < JobStage.pipeline.count - 1 {
                    Rectangle()
                        .fill(isComplete(index) ? Theme.orange : Theme.cream.opacity(0.15))
                        .frame(height: 2)
                        .padding(.horizontal, 4)
                        .padding(.bottom, 18)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stage: \(stage.rawValue)")
    }

    private func isComplete(_ index: Int) -> Bool {
        guard let current = stage.pipelineIndex else { return stage == .done }
        return index < current
    }

    private func isCurrent(_ index: Int) -> Bool {
        stage.pipelineIndex == index
    }

    private func stepView(index: Int, step: JobStage) -> some View {
        VStack(spacing: 5) {
            ZStack {
                Circle()
                    .fill(isComplete(index) || isCurrent(index)
                          ? Theme.orange : Theme.deepNavy.opacity(0.85))
                    .frame(width: 30, height: 30)
                    .overlay(
                        Circle().stroke(
                            isCurrent(index) ? Theme.orangeLight : Theme.cream.opacity(0.15),
                            lineWidth: isCurrent(index) ? 2 : 1)
                    )
                Image(systemName: isComplete(index) ? "checkmark" : step.systemImage)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isComplete(index) || isCurrent(index)
                                     ? .white : Theme.faint)
            }
            Text(shortLabel(step))
                .font(.caption2.weight(isCurrent(index) ? .bold : .regular))
                .foregroundStyle(isCurrent(index) ? Theme.cream : Theme.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: 62)
    }

    private func shortLabel(_ step: JobStage) -> String {
        switch step {
        case .extracting: return "Info"
        case .downloading: return "Download"
        case .normalizing: return "TV sound"
        case .verifying: return "Check"
        default: return step.rawValue
        }
    }
}

// MARK: - System sheets (Share / Save to Files / Play)

/// Share sheet for a file URL or the original link.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

/// Save-to-Files exporter; keeps the real filename.
struct DocumentExporter: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

/// In-app player for a downloaded file.
struct VideoPlayerView: View {
    let url: URL
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                VideoPlayer(player: player)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(Theme.orangeLight)
                }
            }
            .onAppear {
                let newPlayer = AVPlayer(url: url)
                player = newPlayer
                newPlayer.play()
            }
            .onDisappear { player?.pause() }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Preview sample data (UI shell only; not used at runtime)

enum PreviewSamples {
    @MainActor
    static func manager() -> DownloadManager {
        let manager = DownloadManager()
        var active = DownloadJob(sourceURL: URL(string: "https://example.com/video")!)
        active.title = "A very long sample video title that wraps nicely"
        active.stage = .downloading
        active.progress = 0.62
        active.downloadedBytes = 84_000_000
        active.totalBytes = 135_000_000
        active.speedBytesPerSecond = 4_200_000
        active.etaSeconds = 12
        active.durationSeconds = 754

        var waiting = DownloadJob(sourceURL: URL(string: "https://example.com/two")!)
        waiting.title = "Next video in line"
        waiting.quality = .p720

        var failed = DownloadJob(sourceURL: URL(string: "https://example.com/three")!)
        failed.title = "Private video"
        failed.stage = .failed
        failed.failureMessage = "This video is private or restricted, so it cannot be downloaded."

        manager.jobs = [active, waiting, failed]

        var done = DownloadJob(sourceURL: URL(string: "https://example.com/done")!)
        done.title = "Finished sample video"
        done.stage = .done
        done.progress = 1
        done.tvVerified = true
        done.fileSizeBytes = 96_500_000
        done.durationSeconds = 754
        done.finishedAt = Date().addingTimeInterval(-3600)
        manager.history = [done]
        return manager
    }
}
