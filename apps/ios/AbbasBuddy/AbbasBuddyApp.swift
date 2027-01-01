import SwiftUI

@main
struct AbbasBuddyApp: App {
    @StateObject private var downloads = DownloadManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(downloads)
                .preferredColorScheme(.dark)
                // TODO(Phase 3): .onOpenURL for abbasbuddy://download?url=…
                // (Share Extension + Shortcuts deep link into Home).
        }
    }
}
