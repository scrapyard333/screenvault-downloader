import SwiftUI

/// Four thumb-reachable tabs (README §4): Home · Queue · History · Settings.
struct ContentView: View {
    @EnvironmentObject private var downloads: DownloadManager
    @State private var selectedTab: Tab = .home
    /// Link arriving via `abbasbuddy://download?url=…` (Share Extension /
    /// Shortcuts, Phase 3) — Home picks it up and fills the paste field.
    @State private var incomingLink: String?

    private enum Tab: Int {
        case home, queue, history, settings
    }

    private var queueCount: Int {
        downloads.jobs.filter { $0.isActive || $0.isWaiting }.count
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView(incomingLink: $incomingLink) {
                withAnimation { selectedTab = .queue }
            }
            .tabItem { Label("Home", systemImage: "house.fill") }
            .tag(Tab.home)

            QueueView()
                .tabItem { Label("Queue", systemImage: "arrow.down.circle.fill") }
                .badge(queueCount)
                .tag(Tab.queue)

            HistoryView()
                .tabItem { Label("History", systemImage: "play.rectangle.fill") }
                .tag(Tab.history)

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(Tab.settings)
        }
        .tint(Theme.orange)
        .onOpenURL { url in
            guard url.scheme == "abbasbuddy" else { return }
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems ?? []
            if let shared = items.first(where: { $0.name == "url" })?.value,
               !shared.isEmpty {
                incomingLink = shared
                selectedTab = .home
            }
        }
    }
}

#Preview {
    ContentView().environmentObject(PreviewSamples.manager())
}
