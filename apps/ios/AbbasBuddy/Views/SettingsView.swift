import SwiftUI

/// Settings (README §4.4): download defaults, storage, engine, optional
/// laptop companion, About with founder portrait + open-source licenses.
struct SettingsView: View {
    @EnvironmentObject private var downloads: DownloadManager

    @AppStorage(SettingsKeys.defaultQuality)
    private var defaultQuality = QualityOption.bestTVSafe.rawValue
    @AppStorage(SettingsKeys.tvSafeDefault) private var tvSafeDefault = true
    @AppStorage(SettingsKeys.wifiOnly) private var wifiOnly = false
    @AppStorage(SettingsKeys.saveDestination)
    private var saveDestination = SaveDestination.app.rawValue

    @State private var downloadsBytes: Int64 = 0
    @State private var cacheBytes: Int64 = 0
    @State private var confirmingClearCache = false
    @State private var confirmingDeleteAll = false
    @State private var feedbackMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                downloadsSection
                storageSection
                engineSection
                companionSection
                aboutSection
            }
            .scrollContentBackground(.hidden)
            .buddyBackground()
            .navigationTitle("Settings")
            .tint(Theme.orange)
            .onAppear(perform: refreshStorage)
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

    // MARK: Downloads defaults

    private var downloadsSection: some View {
        Section {
            Picker(selection: $defaultQuality) {
                ForEach(QualityOption.allCases) { option in
                    Label(option.rawValue, systemImage: option.systemImage)
                        .tag(option.rawValue)
                }
            } label: {
                Label("Default quality", systemImage: "slider.horizontal.3")
            }

            Toggle(isOn: $tvSafeDefault) {
                Label("TV-safe by default", systemImage: "tv.fill")
            }
            Text("New downloads start with the TV-safe check on, so files play with sound on TV/LCD.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)

            Toggle(isOn: $wifiOnly) {
                Label("Wi-Fi only", systemImage: "wifi")
            }
            Text("Wait for Wi-Fi instead of using mobile data for downloads.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)

            Picker(selection: $saveDestination) {
                ForEach(SaveDestination.allCases) { destination in
                    Label(destination.label, systemImage: destination.systemImage)
                        .tag(destination.rawValue)
                }
            } label: {
                Label("Save finished videos to", systemImage: "tray.and.arrow.down")
            }
        } header: {
            sectionHeader("Downloads")
        }
        .listRowBackground(Theme.card.opacity(0.88))
        .foregroundStyle(Theme.cream)
    }

    // MARK: Storage

    private var storageSection: some View {
        Section {
            LabeledContent {
                Text(formatted(downloadsBytes))
                    .foregroundStyle(Theme.muted)
            } label: {
                Label("Downloads (\(downloads.history.count))",
                      systemImage: "play.rectangle")
            }
            LabeledContent {
                Text(formatted(cacheBytes))
                    .foregroundStyle(Theme.muted)
            } label: {
                Label("Cache", systemImage: "internaldrive")
            }

            Button {
                confirmingClearCache = true
            } label: {
                Label("Clear cache", systemImage: "trash")
            }
            .disabled(cacheBytes == 0)
            .confirmationDialog("Clear the cache?",
                                isPresented: $confirmingClearCache,
                                titleVisibility: .visible) {
                Button("Clear cache", role: .destructive, action: clearCache)
                Button("Keep it", role: .cancel) {}
            } message: {
                Text("Temporary files are removed. Your downloaded videos are not touched.")
            }

            Button(role: .destructive) {
                confirmingDeleteAll = true
            } label: {
                Label("Delete all downloads", systemImage: "trash.fill")
                    .foregroundStyle(Theme.danger)
            }
            .disabled(downloads.history.isEmpty)
            .confirmationDialog("Delete all downloads?",
                                isPresented: $confirmingDeleteAll,
                                titleVisibility: .visible) {
                Button("Delete all", role: .destructive, action: deleteAllDownloads)
                Button("Keep them", role: .cancel) {}
            } message: {
                Text("Every video in History will be removed from this iPhone. This cannot be undone.")
            }
        } header: {
            sectionHeader("Storage")
        }
        .listRowBackground(Theme.card.opacity(0.88))
        .foregroundStyle(Theme.cream)
    }

    // MARK: Engine

    private var engineSection: some View {
        Section {
            LabeledContent {
                Text("Not installed yet")
                    .foregroundStyle(Theme.muted)
            } label: {
                Label("Download engine (yt-dlp)", systemImage: "gearshape.2")
            }
            Button {
                feedbackMessage = "The download engine arrives with the next phase. This build is for checking the screens on your iPhone."
            } label: {
                Label("Check for engine update", systemImage: "arrow.triangle.2.circlepath")
            }
            Text("Video sites change often, so the engine will update itself safely when it is installed. If a link ever stops working, check here first.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        } header: {
            sectionHeader("Engine")
        }
        .listRowBackground(Theme.card.opacity(0.88))
        .foregroundStyle(Theme.cream)
    }

    // MARK: Laptop companion (only if approved — README §2.5)

    private var companionSection: some View {
        Section {
            Text("Optional: download on your Windows laptop over home Wi-Fi, then watch on iPhone. The laptop does the TV-sound check with the same trusted pipeline.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            Button {
                feedbackMessage = "Laptop companion is not set up in this build yet."
            } label: {
                Label("Set up laptop", systemImage: "laptopcomputer")
            }
        } header: {
            sectionHeader("Laptop companion (optional)")
        }
        .listRowBackground(Theme.card.opacity(0.88))
        .foregroundStyle(Theme.cream)
    }

    // MARK: About

    private var aboutSection: some View {
        Section {
            HStack(spacing: 16) {
                FounderPortraitView(size: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Abbas Buddy")
                        .font(.headline)
                        .foregroundStyle(Theme.cream)
                    Text("Paste a link. Keep the video.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                    Text("Version \(appVersion)")
                        .font(.caption)
                        .foregroundStyle(Theme.faint)
                }
                Spacer()
            }
            .padding(.vertical, 4)

            Text("Abbas Buddy is a personal tool for saving public videos you have the right to keep. Please respect creators and each site's terms. Made for personal use.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)

            NavigationLink {
                LicensesView()
            } label: {
                Label("Open-source licenses", systemImage: "doc.text")
            }
        } header: {
            sectionHeader("About")
        }
        .listRowBackground(Theme.card.opacity(0.88))
        .foregroundStyle(Theme.cream)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.orangeLight)
            .textCase(.uppercase)
    }

    private var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "0.1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    // MARK: Storage maths

    private func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func refreshStorage() {
        downloadsBytes = Self.folderSize(
            FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
                .first?.appendingPathComponent("Downloads", isDirectory: true))
        cacheBytes = Self.folderSize(
            FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)
    }

    private static func folderSize(_ url: URL?) -> Int64 {
        guard let url,
              let enumerator = FileManager.default.enumerator(
                  at: url,
                  includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey])
        else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(
                forKeys: [.fileSizeKey, .isRegularFileKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
    }

    private func clearCache() {
        guard let caches = FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask).first
        else { return }
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: caches, includingPropertiesForKeys: nil)) ?? []
        for item in contents {
            try? FileManager.default.removeItem(at: item)
        }
        refreshStorage()
        Haptics.success()
        feedbackMessage = "Cache cleared. Your downloaded videos are untouched."
    }

    private func deleteAllDownloads() {
        for job in downloads.history {
            HistoryActions.deleteFile(for: job)
            downloads.deleteFromHistory(job)
        }
        refreshStorage()
        Haptics.tap()
        feedbackMessage = "All downloads deleted from this iPhone."
    }
}

// MARK: - Open-source licenses

struct LicensesView: View {
    private struct LicenseEntry: Identifiable {
        let id = UUID()
        let name: String
        let license: String
        let note: String
    }

    /// Components the finished engine will bundle (README §3). Notices are
    /// listed now so the screen is complete; each ships with its full
    /// license text when the component is actually included.
    private let entries: [LicenseEntry] = [
        LicenseEntry(
            name: "yt-dlp",
            license: "Unlicense (public domain)",
            note: "Resolves public video links and formats. No account, no cookies, public videos only."),
        LicenseEntry(
            name: "Python (CPython)",
            license: "Python Software Foundation License",
            note: "Embedded runtime that runs yt-dlp on-device (BeeWare Python-Apple-support)."),
        LicenseEntry(
            name: "certifi",
            license: "Mozilla Public License 2.0",
            note: "Certificate bundle so secure connections can be verified on iOS."),
        LicenseEntry(
            name: "FFmpeg",
            license: "LGPL 2.1 or later (LGPL build only)",
            note: "Used only if needed to fix TV sound. No GPL components are included."),
    ]

    var body: some View {
        List {
            Section {
                Text("Abbas Buddy is built with open-source software. The download engine is not bundled in this build yet; these notices cover the components it will include, and full license texts ship with them.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .listRowBackground(Theme.card.opacity(0.88))
            }
            ForEach(entries) { entry in
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.name)
                            .font(.headline)
                            .foregroundStyle(Theme.cream)
                        Text(entry.license)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.orangeLight)
                        Text(entry.note)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(Theme.card.opacity(0.88))
                }
            }
        }
        .scrollContentBackground(.hidden)
        .buddyBackground()
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    SettingsView().environmentObject(PreviewSamples.manager())
}
