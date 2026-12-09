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
}
