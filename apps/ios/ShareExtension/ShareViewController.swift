import SwiftUI
import UniformTypeIdentifiers

/// Share Extension: "Download with Abbas Buddy" from YouTube/Safari.
/// Extracts the shared URL, stores it in the App Group, and opens the main
/// app via abbasbuddy://download?url=... where Home pre-fills the link.
/// App Group: group.com.abbasbuddy.app (must match entitlements both targets).
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.043, green: 0.122, blue: 0.227, alpha: 1) // navy #0B1F3A
        let label = UILabel()
        label.text = "Abbas Buddy mein bhej rahe hain…"
        label.textColor = .white
        label.font = .preferredFont(forTextStyle: .headline)
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        extractURL { [weak self] url in
            guard let self else { return }
            if let url {
                let defaults = UserDefaults(suiteName: "group.com.abbasbuddy.app")
                defaults?.set(url.absoluteString, forKey: "pendingShareURL")
                var components = URLComponents()
                components.scheme = "abbasbuddy"
                components.host = "download"
                components.queryItems = [URLQueryItem(name: "url", value: url.absoluteString)]
                if let openURL = components.url {
                    self.openURL(openURL)
                }
            }
            self.extensionContext?.completeRequest(returningItems: nil)
        }
    }

    private func extractURL(completion: @escaping (URL?) -> Void) {
        guard let item = extensionContext?.inputItems.first as? NSExtensionItem,
              let providers = item.attachments else { completion(nil); return }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.url.identifier) { value, _ in
                    DispatchQueue.main.async { completion(value as? URL) }
                }
                return
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) { value, _ in
                    let text = value as? String ?? ""
                    let found = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
                        .firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
                        .flatMap { Range($0.range, in: text) }
                        .map { URL(string: String(text[$0])) } ?? nil
                    DispatchQueue.main.async { completion(found) }
                }
                return
            }
        }
        completion(nil)
    }

    /// Extensions cannot call UIApplication.shared.open directly; walk the
    /// responder chain (standard sideload-app pattern).
    private func openURL(_ url: URL) {
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url)
                return
            }
            responder = current.next
        }
    }
}
