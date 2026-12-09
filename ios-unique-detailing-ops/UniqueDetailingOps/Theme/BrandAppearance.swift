import SwiftUI

/// Applies the studio's chosen appearance to a view hierarchy.
///
/// Sheets are presented in their own hierarchy, so the root `preferredColorScheme`
/// does not reach them — every sheet applies this modifier instead of hard-coding
/// a scheme. Switching the setting (or flipping the device switch while on
/// `.system`) updates everything live, with no relaunch.
private struct BrandAppearanceModifier: ViewModifier {
    /// Optional on purpose. A non-optional lookup traps at runtime the moment
    /// this modifier ends up above the store (or in a preview without one), and
    /// a theme preference must never be able to take the whole app down: with no
    /// store we simply follow the system.
    @Environment(AppStore.self) private var store: AppStore?

    func body(content: Content) -> some View {
        content.preferredColorScheme(store?.settings.appearance.colorScheme)
    }
}

extension View {
    /// Applies the studio's light / dark / system preference.
    func brandAppearance() -> some View {
        modifier(BrandAppearanceModifier())
    }
}
