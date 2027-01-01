import SwiftUI
import UIKit

/// Abbas Buddy design tokens — navy/orange founder branding, dark-first.
/// Matches website/Android: frameless founder portrait inside the app
/// (`FounderPortrait` asset), framed emblem only as the app icon
/// (`AppIcon` asset). No external dependencies; system fonts, SF Symbols.
enum Theme {
    // MARK: Colours (exact brand hex values)
    static let navy = Color(red: 0.043, green: 0.122, blue: 0.227)        // #0B1F3A
    static let deepNavy = Color(red: 0.027, green: 0.078, blue: 0.149)    // #071426
    static let card = Color(red: 0.071, green: 0.165, blue: 0.290)        // #122A4A
    static let cardRaised = Color(red: 0.094, green: 0.204, blue: 0.353)  // #18345A
    static let orange = Color(red: 0.976, green: 0.451, blue: 0.086)      // #F97316
    static let orangeLight = Color(red: 0.984, green: 0.573, blue: 0.235) // #FB923C
    static let orangeDeep = Color(red: 0.918, green: 0.345, blue: 0.047)  // #EA580C
    static let cream = Color(red: 1.0, green: 0.953, blue: 0.894)         // #FFF3E4
    static let softCream = Color(red: 0.980, green: 0.965, blue: 0.941)   // #FAF6F0
    static let muted = Color(red: 0.780, green: 0.827, blue: 0.890)       // soft blue-grey
    static let faint = Color(red: 0.541, green: 0.624, blue: 0.722)       // dimmer blue-grey
    static let success = Color(red: 0.133, green: 0.773, blue: 0.369)     // #22C55E
    static let danger = Color(red: 0.973, green: 0.443, blue: 0.443)      // #F87171

    // MARK: Shape & spacing
    static let cornerRadius: CGFloat = 20
    static let smallRadius: CGFloat = 14
    static let pagePadding: CGFloat = 20

    // MARK: Gradients
    static let pageGradient = LinearGradient(
        colors: [deepNavy, navy, deepNavy],
        startPoint: .top, endPoint: .bottom
    )
    static let orangeGradient = LinearGradient(
        colors: [orangeLight, orange, orangeDeep],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let cardGradient = LinearGradient(
        colors: [cardRaised, card],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    /// Soft orange glow behind the founder portrait / hero art.
    static let glowGradient = RadialGradient(
        colors: [orange.opacity(0.35), orange.opacity(0.0)],
        center: .center, startRadius: 8, endRadius: 130
    )
}

// MARK: - Shared view styling

extension View {
    /// Standard Abbas Buddy card surface.
    func buddyCard(padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .background(Theme.cardGradient)
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .stroke(Theme.cream.opacity(0.09), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 8)
    }

    /// Full-screen navy background for every tab.
    func buddyBackground() -> some View {
        self.background(Theme.pageGradient.ignoresSafeArea())
    }
}

/// Big orange call-to-action (Home's Download button, detail actions).
struct BuddyPrimaryButtonStyle: ButtonStyle {
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.bold())
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                isEnabled
                    ? Theme.orangeGradient
                    : LinearGradient(colors: [Theme.faint, Theme.faint],
                                     startPoint: .top, endPoint: .bottom)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .shadow(color: Theme.orange.opacity(isEnabled ? 0.45 : 0), radius: 16, x: 0, y: 8)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Quiet navy button paired next to a primary action (Paste / Clear etc.).
struct BuddySecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.orangeLight)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Theme.deepNavy.opacity(0.75))
            .clipShape(RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.smallRadius, style: .continuous)
                    .stroke(Theme.orange.opacity(0.35), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.75 : 1.0)
    }
}

// MARK: - Haptics (paste, enqueue, finish — README §4)

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
