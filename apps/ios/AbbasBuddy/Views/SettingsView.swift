import SwiftUI

struct SettingsView: View {
    @AppStorage("defaultQuality") private var defaultQuality = QualityOption.bestTVSafe.rawValue
    @AppStorage("tvSafeDefault") private var tvSafeDefault = true
    @AppStorage("wifiOnly") private var wifiOnly = false
    @AppStorage("saveDestination") private var saveDestination = "App"

    var body: some View {
        NavigationStack {
            Form {
                Section("Downloads") {
                    Picker("Default quality", selection: $defaultQuality) {
                        ForEach(QualityOption.allCases) { option in
                            Text(option.rawValue).tag(option.rawValue)
                        }
                    }
                    Toggle("TV-safe by default", isOn: $tvSafeDefault)
                    Toggle("Wi-Fi only", isOn: $wifiOnly)
                    Picker("Save to", selection: $saveDestination) {
                        Text("Abbas Buddy").tag("App")
                        Text("Photos").tag("Photos")
                        Text("Files").tag("Files")
                    }
                }

                // Companion mode ships only if Kian approves README §2.5.
                Section("Laptop companion (optional)") {
                    Text("Download on your Windows laptop, watch on iPhone. Same Wi-Fi required.")
                        .font(.footnote).foregroundStyle(.secondary)
                    // TODO(Phase 1.5): laptop address, one-time pairing code,
                    // token in Keychain, "Test connection" button.
                    Button("Set up laptop") { }
                        .disabled(true)
                }

                Section("Engine") {
                    LabeledContent("yt-dlp", value: "Not installed yet")
                    // TODO(Phase 2/3): version + signature-verified self-update.
                    Button("Check for engine update") { }
                        .disabled(true)
                }

                Section("Storage") {
                    LabeledContent("Downloads", value: "0 MB")
                    Button("Clear cache", role: .destructive) { }
                        .disabled(true)
                }

                Section("About") {
                    LabeledContent("Version", value: "0.1.0 (UI shell)")
                    Text("Abbas Buddy is a personal tool for saving public videos you have the right to keep. Please respect creators and each site's terms.")
                        .font(.footnote).foregroundStyle(.secondary)
                    // TODO(Phase 2): open-source licenses (yt-dlp, Python,
                    // certifi, FFmpeg LGPL) — required notices.
                    NavigationLink("Open-source licenses") {
                        Text("License notices will be added with the engine.")
                            .padding()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .buddyBackground()
            .navigationTitle("Settings")
            .tint(Theme.orange)
        }
    }
}

#Preview {
    SettingsView()
}
