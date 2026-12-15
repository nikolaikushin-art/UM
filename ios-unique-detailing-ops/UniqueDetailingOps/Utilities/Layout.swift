import SwiftUI

/// True when the app has tablet-class width available (full-screen iPad).
/// Multitasking slide-over and every iPhone keep the compact phone layout.
private struct WideLayoutKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

extension EnvironmentValues {
    var isWideLayout: Bool {
        get { self[WideLayoutKey.self] }
        set { self[WideLayoutKey.self] = newValue }
    }
}

extension View {
    /// Caps content to a comfortable reading measure and centres it, so nothing
    /// looks stretched across a landscape tablet.
    func readablePageWidth(_ maxWidth: CGFloat = 720) -> some View {
        frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }

    /// `readablePageWidth` for the root of a vertical `ScrollView`'s content.
    ///
    /// Also pins the content to exactly the scroll view's width. Without this,
    /// one row that is even a point too wide (a long Lithuanian word, a menu
    /// picker, a fixed-width column) makes the page wider than the screen, and
    /// iOS then lets it slide and rubber-band sideways — the "shaking" page.
    /// With the width pinned, the page can only ever scroll vertically.
    ///
    /// Uses `minWidth: 0` frames rather than `containerRelativeFrame`: the latter
    /// measured the whole window inside iPad's two-column layouts (Orders list
    /// beside the order panel) and spread the list under the panel. A flexible
    /// frame with a zero minimum is exactly as wide as the space it is offered —
    /// never wider, whatever a row inside asks for — in a column or full screen.
    func scrollPageWidth(_ maxWidth: CGFloat = 720) -> some View {
        frame(minWidth: 0, maxWidth: maxWidth)
            .frame(minWidth: 0, maxWidth: .infinity)
    }
}
