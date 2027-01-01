import SwiftUI

/// Abbas Buddy design tokens — navy/orange founder branding, dark-first.
/// Matches website/Android: frameless portrait in-app, framed icon only as AppIcon.
enum Theme {
    static let navy = Color(red: 0.043, green: 0.122, blue: 0.227)       // #0B1F3A
    static let deepNavy = Color(red: 0.027, green: 0.078, blue: 0.149)   // #071426
    static let card = Color(red: 0.071, green: 0.165, blue: 0.290)       // #122A4A
    static let orange = Color(red: 0.976, green: 0.451, blue: 0.086)     // #F97316
    static let orangeLight = Color(red: 0.984, green: 0.573, blue: 0.235) // #FB923C
    static let cream = Color(red: 1.0, green: 0.953, blue: 0.894)        // #FFF3E4
    static let muted = Color(red: 0.780, green: 0.827, blue: 0.890)      // soft blue-grey
    static let success = Color(red: 0.133, green: 0.773, blue: 0.369)    // #22C55E

    static let cornerRadius: CGFloat = 18
    static let pageGradient = LinearGradient(
        colors: [deepNavy, navy],
        startPoint: .top, endPoint: .bottom
    )
}

extension View {
    /// Standard Abbas Buddy card surface.
    func buddyCard() -> some View {
        self
            .padding(16)
            .background(Theme.card.opacity(0.85))
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .stroke(Theme.cream.opacity(0.08), lineWidth: 1)
            )
    }

    /// Full-screen navy background for every tab.
    func buddyBackground() -> some View {
        self.background(Theme.pageGradient.ignoresSafeArea())
    }
}
