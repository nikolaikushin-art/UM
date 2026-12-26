import AppIntents

/// Siri, Spotlight, the Shortcuts app and the Action button: the same four
/// actions as the Home Screen quick actions. Each opens the app and hands the
/// action to QuickActions; ContentView performs it once the app is unlocked
/// (Face ID / code first) and checks the person's role again.
nonisolated struct OpenTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Šiandien"
    static let description = IntentDescription("Atidaro šiandienos darbus. Opens today's work.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .today
        return .result()
    }
}

nonisolated struct OpenOrdersIntent: AppIntent {
    static let title: LocalizedStringResource = "Užsakymai"
    static let description = IntentDescription("Atidaro užsakymų kalendorių. Opens the orders calendar.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .orders
        return .result()
    }
}

nonisolated struct NewOrderIntent: AppIntent {
    static let title: LocalizedStringResource = "Naujas užsakymas"
    static let description = IntentDescription("Sukuria naują užsakymą. Creates a new order.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .newOrder
        return .result()
    }
}

nonisolated struct ShareBookingIntent: AppIntent {
    static let title: LocalizedStringResource = "Siųsti registracijos nuorodą"
    static let description = IntentDescription("Pasidalija internetinės registracijos nuoroda. Shares the online booking link.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActions.shared.pending = .shareBooking
        return .result()
    }
}

nonisolated struct UMAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenTodayIntent(),
            phrases: ["\(.applicationName) today", "Today in \(.applicationName)", "\(.applicationName) šiandien"],
            shortTitle: "Šiandien",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: NewOrderIntent(),
            phrases: ["New order in \(.applicationName)", "\(.applicationName) new order", "\(.applicationName) naujas užsakymas"],
            shortTitle: "Naujas užsakymas",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: OpenOrdersIntent(),
            phrases: ["\(.applicationName) orders", "Show orders in \(.applicationName)", "\(.applicationName) užsakymai"],
            shortTitle: "Užsakymai",
            systemImageName: "calendar"
        )
        AppShortcut(
            intent: ShareBookingIntent(),
            phrases: ["Send booking link from \(.applicationName)", "\(.applicationName) booking link", "\(.applicationName) registracijos nuoroda"],
            shortTitle: "Registracijos nuoroda",
            systemImageName: "link"
        )
    }
}
