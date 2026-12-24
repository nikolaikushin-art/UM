//
//  UniqueDetailingOpsApp.swift
//  UniqueDetailingOps
//

import SwiftUI

@main
struct UniqueDetailingOpsApp: App {
    @UIApplicationDelegateAdaptor(QuickActionAppDelegate.self) private var appDelegate
    @State private var store = UniqueDetailingOpsApp.makeStore()

    init() {
        configureAppearance()
        // Crash and hang reports from Apple's MetricKit, kept on the device.
        CrashDiagnostics.shared.start()
    }

    /// Debug builds launched with `-uiScreenshots` (the screenshot UI test) start
    /// on in-memory demo data, signed in, in the language passed with `-lang`.
    /// Release builds (TestFlight, App Store) never take this path.
    private static func makeStore() -> AppStore {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uiScreenshots") {
            let store = AppStore.ephemeral()
            if let index = arguments.firstIndex(of: "-lang"), index + 1 < arguments.count,
               let language = AppLanguage(rawValue: arguments[index + 1]) {
                store.setLanguage(language)
            }
            try? store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "UI tests")
            for type in ConsentType.allCases { store.grantConsent(type) }
            store.needsPasscodeSetup = false
            return store
        }
        #endif
        return AppStore()
    }

    var body: some Scene {
        WindowGroup {
            // Order matters: the appearance modifier reads the store from the
            // environment, so the store has to be injected *outside* it.
            TextSizeRoot {
                ContentView()
            }
                // Every label is resolved through `L10n` at render time; giving
                // the tree the language as identity re-renders all of it at
                // once when the person switches LT / EN / RU.
                .id(store.settings.language)
                // One place decides light / dark / system for the whole app.
                .brandAppearance()
                .environment(store)
        }
    }

    /// Configures the system chrome with *dynamic* colours, so the navigation
    /// bar follows the studio palette in both appearances without being
    /// re-configured when the theme changes.
    private func configureAppearance() {
        let canvas = Theme.uiDynamic(dark: 0x0A0A0B, light: 0xF3F3F5)
        let divider = Theme.uiDynamic(dark: 0x2A2A2E, light: 0xDDDDE2)
        let title = Theme.uiDynamic(dark: 0xF5F5F0, light: 0x101014)
        let surface = Theme.uiDynamic(dark: 0x17171B, light: 0xFFFFFF)

        let navigationAppearance = UINavigationBarAppearance()
        navigationAppearance.configureWithOpaqueBackground()
        navigationAppearance.backgroundColor = canvas
        navigationAppearance.shadowColor = divider
        navigationAppearance.titleTextAttributes = [.foregroundColor: title]
        UINavigationBar.appearance().standardAppearance = navigationAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navigationAppearance
        UINavigationBar.appearance().compactAppearance = navigationAppearance

        let tabAppearance = UITabBarAppearance()
        tabAppearance.configureWithOpaqueBackground()
        tabAppearance.backgroundColor = surface
        UITabBar.appearance().standardAppearance = tabAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabAppearance
    }
}
