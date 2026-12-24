import Foundation
import Security

/// The app's snapshot of today (see UniqueDetailingOps/Services/WidgetBridge.swift),
/// read from the shared keychain group. Keep the fields in step.
struct WidgetSnapshot: Codable {
    struct Item: Codable, Hashable {
        var start: Date
        var end: Date
        var vehicle: String
        var service: String
        var status: String
        var bay: Int
    }

    var updatedAt: Date
    var language: String
    var showsMoney: Bool
    var cars: Int
    var finished: Int
    var inWork: Int
    var revenueToday: Int
    var bookedToday: Int
    var items: [Item]

    /// Counts and money are about the day the app last saw; after midnight
    /// only the booking times (which carry their own dates) stay meaningful.
    func isFresh(at date: Date) -> Bool { Calendar.current.isDate(updatedAt, inSameDayAs: date) }

    func next(after date: Date) -> Item? { items.first { $0.end > date } }

    func upcoming(after date: Date, limit: Int) -> [Item] { Array(items.filter { $0.end > date }.prefix(limit)) }

    static func load() -> WidgetSnapshot? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "lt.uniquemotorworks.widget",
            kSecAttrAccount as String: "today",
            kSecReturnData as String: true,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    static let preview = WidgetSnapshot(
        updatedAt: Date(),
        language: "lt",
        showsMoney: true,
        cars: 4,
        finished: 1,
        inWork: 2,
        revenueToday: 42_000,
        bookedToday: 185_000,
        items: [
            Item(start: Date().addingTimeInterval(1_800), end: Date().addingTimeInterval(9_000), vehicle: "BMW X5", service: "Keraminė danga", status: "scheduled", bay: 3),
            Item(start: Date().addingTimeInterval(7_200), end: Date().addingTimeInterval(14_400), vehicle: "Audi A6", service: "Poliravimas", status: "scheduled", bay: 4),
            Item(start: Date().addingTimeInterval(14_400), end: Date().addingTimeInterval(18_000), vehicle: "Tesla Model Y", service: "Plovimas", status: "scheduled", bay: 1),
        ]
    )
}

/// The widget speaks the app's language (LT / EN / RU).
struct Words {
    let language: String

    func t(_ lt: String, _ en: String, _ ru: String) -> String {
        switch language {
        case "en": return en
        case "ru": return ru
        default: return lt
        }
    }

    func money(_ cents: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        formatter.maximumFractionDigits = 0
        formatter.locale = Locale(identifier: language == "en" ? "en_IE" : language == "ru" ? "ru_RU" : "lt_LT")
        return formatter.string(from: NSNumber(value: Double(cents) / 100)) ?? "\(cents / 100) €"
    }

    func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: language == "en" ? "en_GB" : language == "ru" ? "ru_RU" : "lt_LT")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    func cars(_ count: Int) -> String {
        switch language {
        case "en": return count == 1 ? "1 car" : "\(count) cars"
        case "ru":
            let mod10 = count % 10, mod100 = count % 100
            let word = mod10 == 1 && mod100 != 11 ? "машина" : (2...4).contains(mod10) && !(12...14).contains(mod100) ? "машины" : "машин"
            return "\(count) \(word)"
        default:
            let mod10 = count % 10, mod100 = count % 100
            let word = mod10 == 1 && mod100 != 11 ? "automobilis" : mod10 == 0 || (11...19).contains(mod100) ? "automobilių" : "automobiliai"
            return "\(count) \(word)"
        }
    }
}
