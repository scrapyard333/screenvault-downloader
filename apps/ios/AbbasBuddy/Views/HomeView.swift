import SwiftUI
import UIKit

/// Home (README §4.1): founder header, paste link + clipboard auto-detect,
/// quality chips (Best TV-safe default), TV-safe toggle ON by default,
/// one big orange Download button.
struct HomeView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @Environment(\.scenePhase) private var scenePhase

    /// Link handed in from `abbasbuddy://download?url=…`, if any.
    @Binding var incomingLink: String?
    /// Called after a job is queued so the shell can jump to Queue.
    var onDownloadStarted: () -> Void = {}

    @State private var linkText = ""
    @State private var quality: QualityOption
    @State private var tvSafe: Bool
    @State private var showInvalidLink = false
    @State private var showEmptyClipboard = false
    @State private var clipboardHasLink = false
    @State private var dismissedClipboardChange = -1
    @FocusState private var linkFieldFocused: Bool

    init(incomingLink: Binding<String?>,
         onDownloadStarted: @escaping () -> Void = {}) {
        _incomingLink = incomingLink
        self.onDownloadStarted = onDownloadStarted
        // Start from the user's Settings defaults (TV-safe ON unless changed).
        let defaults = UserDefaults.standard
        let savedQuality = defaults.string(forKey: SettingsKeys.defaultQuality)
            .flatMap(QualityOption.init(rawValue:)) ?? .bestTVSafe
        _quality = State(initialValue: savedQuality)
        _tvSafe = State(initialValue:
            defaults.object(forKey: SettingsKeys.tvSafeDefault) as? Bool ?? true)
    }

    /// First real http(s) link inside the field — share-sheet text like
    /// "Watch this https://…" works too.
    private var parsedURL: URL? {
        Self.extractLink(from: linkText)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if clipboardHasLink && parsedURL == nil {
                        clipboardBanner
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    pasteCard
                    qualityCard
                    tvSafeCard
                    downloadButton
                    trustNotes
                }
                .padding(Theme.pagePadding)
                .animation(.easeInOut(duration: 0.25), value: clipboardHasLink)
            }
            .scrollDismissesKeyboard(.interactively)
            .buddyBackground()
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                checkClipboard()
                consumeIncomingLink()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { checkClipboard() }
            }
            .onChange(of: incomingLink) { _, _ in consumeIncomingLink() }
            .alert("Paste a valid video link", isPresented: $showInvalidLink) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Copy a public video link, then tap Paste.")
            }
            .alert("Nothing to paste", isPresented: $showEmptyClipboard) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Copy a video link first, then come back and tap Paste.")
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 16) {
            FounderPortraitView(size: 68)
            VStack(alignment: .leading, spacing: 3) {
                Text("Abbas Buddy")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.cream)
                Text("Paste a link. Keep the video.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Abbas Buddy. Paste a link. Keep the video.")
    }

    // MARK: Clipboard auto-detect (pattern only — content is read on tap)

    private var clipboardBanner: some View {
        Button {
            pasteFromClipboard()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "link.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.orangeLight)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Link copied — download it?")
                        .font(.subheadline.bold())
                        .foregroundStyle(Theme.cream)
                    Text("Tap to paste the link you copied.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(Theme.orangeLight)
            }
            .padding(14)
            .background(Theme.orange.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                    .stroke(Theme.orange.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityHint("Pastes the copied link into the video link field")
        .overlay(alignment: .topTrailing) {
            Button {
                dismissedClipboardChange = UIPasteboard.general.changeCount
                withAnimation { clipboardHasLink = false }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Theme.muted)
                    .padding(6)
            }
            .accessibilityLabel("Dismiss copied-link suggestion")
        }
    }

    private func checkClipboard() {
        let pasteboard = UIPasteboard.general
        guard pasteboard.changeCount != dismissedClipboardChange else {
            clipboardHasLink = false
            return
        }
        // Pattern detection only: iOS tells us a probable web link exists
        // without handing over (or prompting for) the clipboard contents.
        pasteboard.detectPatterns(for: [.probableWebURL]) { result in
            DispatchQueue.main.async {
                if case .success(let patterns) = result {
                    clipboardHasLink = patterns.contains(.probableWebURL)
                } else {
                    clipboardHasLink = false
                }
            }
        }
    }

    private func pasteFromClipboard() {
        guard let pasted = UIPasteboard.general.string,
              !pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            showEmptyClipboard = true
            clipboardHasLink = false
            return
        }
        linkText = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        clipboardHasLink = false
        linkFieldFocused = false
        Haptics.tap()
    }

    private func consumeIncomingLink() {
        guard let incomingLink, !incomingLink.isEmpty else { return }
        linkText = incomingLink
        self.incomingLink = nil
        clipboardHasLink = false
    }

    // MARK: Paste card

    private var pasteCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Video link", systemImage: "link")
                .font(.headline)
                .foregroundStyle(Theme.cream)

            TextField("Paste a public video link…", text: $linkText, axis: .vertical)
                .font(.body)
                .foregroundStyle(Theme.cream)
                .tint(Theme.orangeLight)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .lineLimit(1...3)
                .focused($linkFieldFocused)
                .padding(14)
                .background(Theme.deepNavy.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                        .stroke(linkFieldFocused ? Theme.orange : Theme.cream.opacity(0.10),
                                lineWidth: linkFieldFocused ? 2 : 1)
                )
                .accessibilityLabel("Video link")

            if let url = parsedURL {
                Label(url.host ?? url.absoluteString, systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.success)
                    .lineLimit(1)
            }

            HStack(spacing: 12) {
                Button {
                    pasteFromClipboard()
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(BuddySecondaryButtonStyle())

                Button {
                    linkText = ""
                    Haptics.tap()
                    checkClipboard()
                } label: {
                    Label("Clear", systemImage: "xmark.circle")
                }
                .buttonStyle(BuddySecondaryButtonStyle())
                .disabled(linkText.isEmpty)
                .opacity(linkText.isEmpty ? 0.45 : 1)
            }
        }
        .buddyCard()
    }

    // MARK: Quality chips

    private var qualityCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Quality", systemImage: "slider.horizontal.3")
                    .font(.headline)
                    .foregroundStyle(Theme.cream)
                Spacer()
                Text(quality.subtitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.orangeLight)
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 104), spacing: 10)],
                spacing: 10
            ) {
                ForEach(QualityOption.allCases) { option in
                    qualityChip(option)
                }
            }
        }
        .buddyCard()
    }

    private func qualityChip(_ option: QualityOption) -> some View {
        let selected = quality == option
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) { quality = option }
            Haptics.tap()
        } label: {
            VStack(spacing: 3) {
                HStack(spacing: 5) {
                    Image(systemName: option.systemImage)
                        .font(.caption)
                    Text(option.rawValue)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Text(option.subtitle)
                    .font(.caption2)
                    .opacity(0.85)
            }
            .foregroundStyle(selected ? .white : Theme.cream)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                selected
                    ? AnyShapeStyle(Theme.orangeGradient)
                    : AnyShapeStyle(Theme.deepNavy.opacity(0.75))
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                    .stroke(selected ? Theme.orangeLight : Theme.cream.opacity(0.10),
                            lineWidth: 1)
            )
            .shadow(color: Theme.orange.opacity(selected ? 0.4 : 0), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(option.rawValue), \(option.subtitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: TV-safe toggle

    private var tvSafeCard: some View {
        Toggle(isOn: $tvSafe) {
            HStack(spacing: 14) {
                Image(systemName: "tv.fill")
                    .font(.title3)
                    .foregroundStyle(tvSafe ? Theme.success : Theme.faint)
                    .frame(width: 44, height: 44)
                    .background((tvSafe ? Theme.success : Theme.faint).opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("TV-safe file")
                        .font(.headline)
                        .foregroundStyle(Theme.cream)
                    Text(tvSafe
                         ? "Plays with sound on TV/LCD — H.264 + AAC, checked before saving."
                         : "Off: the file may have no sound on some TVs.")
                        .font(.footnote)
                        .foregroundStyle(tvSafe ? Theme.muted : Theme.orangeLight)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.orange)
        .onChange(of: tvSafe) { _, _ in Haptics.tap() }
        .buddyCard()
        .accessibilityHint("When on, downloads are checked so they play with sound on TV")
    }

    // MARK: Download

    private var downloadButton: some View {
        Button {
            guard let url = parsedURL else {
                Haptics.warning()
                showInvalidLink = true
                return
            }
            linkFieldFocused = false
            downloads.enqueue(url: url, quality: quality, tvSafe: tvSafe)
            linkText = ""
            Haptics.success()
            onDownloadStarted()
        } label: {
            Label("Download", systemImage: "arrow.down.to.line")
        }
        .buttonStyle(BuddyPrimaryButtonStyle(isEnabled: parsedURL != nil))
        .accessibilityHint(parsedURL == nil
                           ? "Paste a video link first"
                           : "Starts downloading in \(quality.rawValue) quality")
    }

    private var trustNotes: some View {
        VStack(alignment: .leading, spacing: 8) {
            trustNote("lock.open", "Public videos only — no account or login needed.")
            trustNote("checkmark.shield", "Every file is checked before it is saved. A silent file is never kept.")
            trustNote("iphone", "Finished videos live in History, ready to play, share or save.")
        }
        .padding(.horizontal, 4)
    }

    private func trustNote(_ icon: String, _ text: String) -> some View {
        Label {
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: icon)
                .foregroundStyle(Theme.orangeLight)
        }
    }

    // MARK: Link parsing

    static func extractLink(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), isWebLink(url) { return url }
        // Shared text ("Title https://… via …"): pull the first link out.
        guard let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return nil }
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        for match in detector.matches(in: trimmed, range: range) {
            if let url = match.url, isWebLink(url) { return url }
        }
        return nil
    }

    private static func isWebLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else { return false }
        return url.host != nil
    }
}

#Preview {
    HomeView(incomingLink: .constant(nil))
        .environmentObject(PreviewSamples.manager())
}
