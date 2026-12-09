import Foundation

/// The fixed vocabulary of product events. A closed enum is the guarantee that
/// no screen can invent an event carrying a name, a phone or an amount.
nonisolated enum AnalyticsEvent: String, Codable, CaseIterable, Sendable, Hashable {
    case appOpened = "app_opened"
    case signInSuccess = "login_success"
    case signInFailed = "login_failed"
    case screenView = "screen_view"
    case orderCreated = "order_created"
    case checkInCompleted = "checkin_completed"
    case handoverCompleted = "handover_completed"
    case paymentStarted = "payment_started"
    case paymentSuccess = "payment_success"
    case paymentFailed = "payment_failed"
    case invoiceIssued = "invoice_issued"
    case featureUsed = "feature_used"
    case dataExported = "data_exported"

    var title: String {
        switch self {
        case .appOpened: return L10n.t("Programėlė atidaryta", "App opened", "Открытие приложения")
        case .signInSuccess: return L10n.t("Sėkmingas prisijungimas", "Sign-in success", "Успешный вход")
        case .signInFailed: return L10n.t("Nepavykęs prisijungimas", "Sign-in failed", "Неудачный вход")
        case .screenView: return L10n.t("Ekrano peržiūra", "Screen view", "Просмотр экрана")
        case .orderCreated: return L10n.t("Sukurtas užsakymas", "Order created", "Создан заказ")
        case .checkInCompleted: return L10n.t("Priėmimas baigtas", "Check-in completed", "Приёмка завершена")
        case .handoverCompleted: return L10n.t("Atidavimas baigtas", "Handover completed", "Выдача завершена")
        case .paymentStarted: return L10n.t("Pradėtas mokėjimas", "Payment started", "Начата оплата")
        case .paymentSuccess: return L10n.t("Mokėjimas gautas", "Payment received", "Оплата принята")
        case .paymentFailed: return L10n.t("Mokėjimo klaida", "Payment failed", "Ошибка оплаты")
        case .invoiceIssued: return L10n.t("Sąskaita išrašyta", "Invoice issued", "Счёт выставлен")
        case .featureUsed: return L10n.t("Panaudota funkcija", "Feature used", "Использована функция")
        case .dataExported: return L10n.t("Duomenų eksportas", "Data exported", "Выгрузка данных")
        }
    }
}

/// An event after sanitisation. Only a screen name, a role and a coarse bucket
/// ever survive — this type cannot physically hold a person or an amount.
nonisolated struct AnalyticsRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var event: AnalyticsEvent
    var date: Date = Date()
    /// Screen or feature key, e.g. "orders", "order_detail". Never free text.
    var screen: String = ""
    /// Role of the actor — an operational fact, not an identity.
    var role: StaffRole?
    /// Coarse magnitude bucket instead of an exact sum: "small", "medium", "large".
    var magnitude: String = ""
}

/// Privacy-aware analytics. The rule is enforced by construction, not by
/// discipline: the sink accepts only the closed event set above, and the
/// sanitiser strips anything that is not on the allow-list.
///
/// Version 1 keeps every record on the device and sends nothing anywhere. A
/// EU-hosted processor (e.g. self-hosted Matomo) or the studio's own API can
/// be added behind `AnalyticsSink` without changing a single call site.
@MainActor
protocol AnalyticsSink {
    var displayName: String { get }
    var jurisdiction: String { get }
    var isRemote: Bool { get }
    func record(_ record: AnalyticsRecord)
}

/// Default sink: counts events in memory so the manager can see which parts of
/// the app are actually used, and transmits nothing.
final class InMemoryAnalyticsSink: AnalyticsSink {
    var displayName: String {
        L10n.t("Vietinis skaitiklis (be perdavimo)", "Local counter (no transmission)", "Локальный счётчик (без передачи)")
    }
    var jurisdiction: String { L10n.t("Studijos įrenginys", "Studio device", "Устройство студии") }
    let isRemote = false

    private(set) var all: [AnalyticsRecord] = []

    func record(_ record: AnalyticsRecord) {
        all.append(record)
        if all.count > 500 {
            all.removeFirst(all.count - 500)
        }
    }

    func counts() -> [(event: AnalyticsEvent, count: Int)] {
        Dictionary(grouping: all, by: \.event)
            .map { (event: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
    }

    func clear() {
        all.removeAll()
    }
}

/// The only way the app emits analytics. Sanitises before it reaches any sink
/// and honours the analytics consent — no consent, no event, full stop.
struct Analytics {
    let sink: AnalyticsSink

    /// Screen keys that may be reported. Anything else becomes "other", so a
    /// free-form string can never smuggle personal data into a metric.
    static let allowedScreens: Set<String> = [
        "today", "orders", "order_detail", "clients", "client_detail",
        "team", "studio", "inventory", "prices", "reports",
        "security", "audit", "sign_in", "consent", "compliance",
    ]

    /// Coarse money buckets. The exact amount is a commercial fact and never
    /// leaves the order it belongs to. Pure arithmetic, so it stays off the main
    /// actor and can be used from any context.
    nonisolated static func magnitude(for amount: Int) -> String {
        switch abs(amount) {
        case 0..<20_000: return "small"
        case 20_000..<100_000: return "medium"
        default: return "large"
        }
    }

    func track(
        _ event: AnalyticsEvent,
        screen: String = "",
        role: StaffRole? = nil,
        amount: Int? = nil,
        isAllowed: Bool
    ) {
        // No analytics consent, no event. This is the switch, not a filter.
        guard isAllowed else { return }

        let safeScreen = Self.allowedScreens.contains(screen) ? screen : (screen.isEmpty ? "" : "other")
        let record = AnalyticsRecord(
            event: event,
            screen: safeScreen,
            role: role,
            magnitude: amount.map { Self.magnitude(for: $0) } ?? ""
        )
        sink.record(record)
    }
}
