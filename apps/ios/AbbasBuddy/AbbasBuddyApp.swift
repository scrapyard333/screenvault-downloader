import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        BackgroundTransferDownloader.shared.handleBackgroundEvents(
            identifier: identifier, completionHandler: completionHandler)
    }
}

@main
struct AbbasBuddyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    // Live engine: direct-media links run the full TV-safe pipeline today;
    // page links fail honestly until the BeeWare yt-dlp extractor lands.
    @StateObject private var downloads = DownloadManager.live()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(downloads)
                .preferredColorScheme(.dark)
                .tint(Theme.orange)
        }
    }
}
