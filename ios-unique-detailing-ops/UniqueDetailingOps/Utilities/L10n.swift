import Foundation

/// Interface languages. Lithuanian is the studio's primary language and the
/// default for a fresh install; English and Russian are full translations.
/// The raw values are persisted, so they never change.
nonisolated enum AppLanguage: String, Codable, CaseIterable, Sendable, Hashable {
    case lt
    case en
    case ru

    /// Each language names itself, so a person who cannot read the current
    /// language can still find their own.
    var title: String {
        switch self {
        case .lt: return "Lietuvių"
        case .en: return "English"
        case .ru: return "Русский"
        }
    }

    /// Short code for compact pickers.
    var code: String { rawValue.uppercased() }
}

/// Localization layer. Business logic never embeds a display string directly —
/// it calls `L10n.t(lt, en, ru)`, so every string ships in all three languages
/// side by side and none can be forgotten. The same strings, word for word,
/// are used by the Android and desktop apps (see `shared/i18n/catalog.json`).
///
/// The current language is a process-wide value guarded by a lock, because
/// model types are `nonisolated` and may format text off the main actor.
nonisolated enum L10n {
    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var value: AppLanguage = .lt

        var current: AppLanguage {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func set(_ language: AppLanguage) {
            lock.lock()
            value = language
            lock.unlock()
        }
    }

    private static let box = Box()

    static var language: AppLanguage { box.current }

    static func setLanguage(_ language: AppLanguage) {
        box.set(language)
    }

    /// Picks the string for the active language.
    static func t(_ lt: String, _ en: String, _ ru: String) -> String {
        switch language {
        case .lt: return lt
        case .en: return en
        case .ru: return ru
        }
    }

    /// Locale used by every formatter in the app, so dates and money follow the
    /// chosen language instead of the device's.
    static var locale: Locale {
        switch language {
        case .lt: return Locale(identifier: "lt_LT")
        case .en: return Locale(identifier: "en_IE")
        case .ru: return Locale(identifier: "ru_RU")
        }
    }
}
