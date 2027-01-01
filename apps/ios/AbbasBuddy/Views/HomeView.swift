import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @State private var linkText = ""
    @State private var quality: QualityOption = .bestTVSafe
    @State private var tvSafe = true
    @State private var showInvalidLink = false

    private var parsedURL: URL? {
        let trimmed = linkText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme, ["http", "https"].contains(scheme),
              url.host != nil else { return nil }
        return url
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    pasteCard
                    qualityCard
                    tvSafeCard
                    downloadButton
                    Text("Public videos only. Files are checked so they play with sound on TV/LCD.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .padding(20)
            }
            .buddyBackground()
            .navigationBarHidden(true)
            .alert("Paste a valid video link", isPresented: $showInvalidLink) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Copy a public video link, then tap Paste.")
            }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            // Frameless founder portrait asset (branding/abbas-buddy-logo-frameless.png).
            // Falls back to an SF Symbol until the asset is added on the Mac.
            if UIImage(named: "FounderPortrait") != nil {
                Image("FounderPortrait")
                    .resizable().scaledToFit()
                    .frame(width: 56, height: 56)
                    .clipShape(Circle())
            } else {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 52))
                    .foregroundStyle(Theme.orangeLight)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Abbas Buddy")
                    .font(.title.bold())
                    .foregroundStyle(Theme.cream)
                Text("Paste a link. Keep the video.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var pasteCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Video link")
                .font(.headline).foregroundStyle(Theme.cream)
            TextField("https://…", text: $linkText, axis: .vertical)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .padding(12)
                .background(Theme.deepNavy.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .foregroundStyle(Theme.cream)
            HStack(spacing: 12) {
                Button {
                    if let pasted = UIPasteboard.general.string {
                        linkText = pasted
                    }
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(Theme.orangeLight)

                Button(role: .destructive) {
                    linkText = ""
                } label: {
                    Label("Clear", systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(linkText.isEmpty)
            }
            // TODO(Phase 1 polish): clipboard auto-detect banner
            // ("Link copied — download it?") using UIPasteboard changeCount,
            // without reading content until the user taps.
        }
        .buddyCard()
    }

    private var qualityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quality")
                .font(.headline).foregroundStyle(Theme.cream)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(QualityOption.allCases) { option in
                    Button {
                        quality = option
                    } label: {
                        Text(option.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(quality == option ? Theme.orange : Theme.deepNavy.opacity(0.7))
                            .foregroundStyle(quality == option ? .white : Theme.cream)
                            .clipShape(Capsule())
                    }
                    .accessibilityAddTraits(quality == option ? .isSelected : [])
                }
            }
        }
        .buddyCard()
    }

    private var tvSafeCard: some View {
        Toggle(isOn: $tvSafe) {
            VStack(alignment: .leading, spacing: 2) {
                Text("TV-safe file")
                    .font(.headline).foregroundStyle(Theme.cream)
                Text("H.264 + AAC sound, checked before saving — plays on TV/LCD.")
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
        }
        .tint(Theme.orange)
        .buddyCard()
    }

    private var downloadButton: some View {
        Button {
            guard let url = parsedURL else {
                showInvalidLink = true
                return
            }
            downloads.enqueue(url: url, quality: quality, tvSafe: tvSafe)
            linkText = ""
        } label: {
            Label("Download", systemImage: "arrow.down.to.line")
                .font(.title3.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
        }
        .background(Theme.orange)
        .foregroundStyle(.white)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
    }
}

#Preview {
    HomeView().environmentObject(DownloadManager())
}
