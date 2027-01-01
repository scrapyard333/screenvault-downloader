import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Home", systemImage: "house.fill") }
            QueueView()
                .tabItem { Label("Queue", systemImage: "arrow.down.circle.fill") }
            HistoryView()
                .tabItem { Label("History", systemImage: "play.rectangle.fill") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .tint(Theme.orange)
    }
}

#Preview {
    ContentView().environmentObject(DownloadManager())
}
