import SwiftUI
import UIKit

extension Font {
    /// The app's type scale, following the iPhone's text-size setting
    /// (Settings → Display & Brightness → Text Size, and Accessibility → Larger Text).
    ///
    /// Designs are drawn at the default size (`size`); larger settings scale them
    /// like Apple's text styles do. Growth stops at Extra Extra Large: the screens
    /// have fixed-height controls (pills, 52-pt fields, the tab bar) that stay
    /// readable up to there; beyond it they would clip.
    static func app(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: TextScale.scaled(TextScale.step(size)), weight: weight, design: design)
    }
}

enum TextScale {
    /// The type scale. Every size used in the app lands on one of these, so
    /// screens share a small, consistent set instead of 19 near-identical
    /// sizes; nothing goes below 11 pt (Apple's floor for readable text).
    static let steps: [CGFloat] = [11, 12, 13, 14, 15, 17, 20, 22, 24, 28, 34, 40]

    static func step(_ size: CGFloat) -> CGFloat {
        // Nearest step; on a tie the smaller one (16 → 15, 18 → 17).
        var best = steps[0]
        for candidate in steps where abs(candidate - size) < abs(best - size) { best = candidate }
        return best
    }

    /// Largest category the layout is built for.
    static let ceiling: UIContentSizeCategory = .extraExtraLarge

    /// Scaled sizes per text-size setting. `Font.app` runs for every text on
    /// every redraw, and building trait collections there each time costs
    /// real frames on long lists; there are only 12 sizes × a few settings.
    nonisolated(unsafe) private static var cache: [UIContentSizeCategory: [CGFloat: CGFloat]] = [:]
    private static let lock = NSLock()

    static func scaled(_ size: CGFloat) -> CGFloat {
        let current = UITraitCollection.current.preferredContentSizeCategory
        let category = current > ceiling ? ceiling : current
        lock.lock()
        defer { lock.unlock() }
        if let hit = cache[category]?[size] { return hit }
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let value = UIFontMetrics.default.scaledValue(for: size, compatibleWith: traits)
        cache[category, default: [:]][size] = value
        return value
    }
}

/// Re-renders the whole tree when the text size changes, so every `Font.app`
/// picks up the new scale at once (as the language switch does).
struct TextSizeRoot<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var content: () -> Content

    var body: some View {
        content().id(dynamicTypeSize)
    }
}
