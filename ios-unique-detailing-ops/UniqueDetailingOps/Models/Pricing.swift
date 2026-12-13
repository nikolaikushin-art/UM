import Foundation

/// Prices, offers and discounts — the same rules as web (src/lib/pricing.ts)
/// and Android (data/Pricing.kt).
///  - a discount is never negative and never more than the price;
///  - the front desk gives a manual discount up to 10 %; more needs a manager;
///  - after handover only a manager changes the discount;
///  - an offer is snapshotted on the order (offerId, offerName), so editing or
///    deleting the offer later never reprices an order.
/// Offers are the synced `offers` collection, edited on web/desktop (Studio → Offers).
nonisolated struct Offer: Identifiable, Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case percent, amount }

    var id: String = UUID().uuidString.lowercased()
    var name: String
    var kind: Kind = .percent
    /// Percent (1–100) for `.percent`, cents for `.amount`.
    var value: Int
    /// Empty = every service (orders store the service by name).
    var services: [String] = []
    /// ISO dates (yyyy-MM-dd), inclusive; nil = open-ended.
    var startsOn: String? = nil
    var endsOn: String? = nil
    var code: String = ""
    /// Loyalty: completed visits the client needs (0 = anyone).
    var minVisits: Int = 0
    var active: Bool = true
    var createdAt: String = ""

    init(id: String = UUID().uuidString.lowercased(), name: String, kind: Kind = .percent, value: Int, services: [String] = [],
         startsOn: String? = nil, endsOn: String? = nil, code: String = "", minVisits: Int = 0, active: Bool = true, createdAt: String = "") {
        self.id = id; self.name = name; self.kind = kind; self.value = value; self.services = services
        self.startsOn = startsOn; self.endsOn = endsOn; self.code = code; self.minVisits = minVisits; self.active = active; self.createdAt = createdAt
    }

    /// Tolerant decoding: a field another app version leaves out falls back to its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        kind = (try? c.decode(Kind.self, forKey: .kind)) ?? .percent
        value = Int((try? c.decode(Double.self, forKey: .value)) ?? 0)
        services = (try? c.decode([String].self, forKey: .services)) ?? []
        startsOn = try? c.decodeIfPresent(String.self, forKey: .startsOn)
        endsOn = try? c.decodeIfPresent(String.self, forKey: .endsOn)
        code = (try? c.decode(String.self, forKey: .code)) ?? ""
        minVisits = Int((try? c.decode(Double.self, forKey: .minVisits)) ?? 0)
        active = (try? c.decode(Bool.self, forKey: .active)) ?? true
        createdAt = (try? c.decode(String.self, forKey: .createdAt)) ?? ""
    }
}

nonisolated struct OfferMatch: Hashable, Sendable {
    let offer: Offer
    let discount: Int
}

nonisolated enum Pricing {
    static let frontDeskManualLimitPercent = 10

    enum OfferBlock: Sendable { case inactive, notStarted, ended, service, visits, code }

    enum DiscountBlock: Error, LocalizedError, Sendable {
        case negative, overPrice, needsManager, handedOver, reason

        var errorDescription: String? {
            let limit = Pricing.frontDeskManualLimitPercent
            switch self {
            case .negative: return L10n.t("Neteisinga suma.", "Invalid amount.", "Неверная сумма.")
            case .overPrice: return L10n.t("Nuolaida negali viršyti kainos.", "The discount cannot exceed the price.", "Скидка не может превышать цену.")
            case .needsManager:
                return L10n.t(
                    "Administratorius gali suteikti iki \(limit) % — didesnei nuolaidai reikia vadovo.",
                    "The front desk may give up to \(limit)% — a bigger discount needs a manager.",
                    "Администратор может дать до \(limit) % — для большей скидки нужен руководитель."
                )
            case .handedOver:
                return L10n.t(
                    "Atiduoto užsakymo nuolaidą keičia tik vadovas.",
                    "Only a manager changes the discount of a handed-over order.",
                    "Скидку выданного заказа меняет только руководитель."
                )
            case .reason: return L10n.t("Nurodykite nuolaidos priežastį.", "Give a reason for the discount.", "Укажите причину скидки.")
            }
        }
    }

    private static func day(_ iso: String, calendar: Calendar) -> Date? {
        let parts = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func offerBlock(_ offer: Offer, service: String, date: Date, clientVisits: Int, code: String = "",
                           calendar: Calendar = .current) -> OfferBlock? {
        guard offer.active else { return .inactive }
        let today = calendar.startOfDay(for: date)
        if let start = offer.startsOn.flatMap({ day($0, calendar: calendar) }), today < start { return .notStarted }
        if let end = offer.endsOn.flatMap({ day($0, calendar: calendar) }), today > end { return .ended }
        if !offer.services.isEmpty && !offer.services.contains(service) { return .service }
        if clientVisits < offer.minVisits { return .visits }
        let wanted = offer.code.trimmingCharacters(in: .whitespaces)
        if !wanted.isEmpty && wanted.uppercased() != code.trimmingCharacters(in: .whitespaces).uppercased() { return .code }
        return nil
    }

    static func offerDiscount(_ offer: Offer, price: Int) -> Int {
        guard price > 0 else { return 0 }
        let raw: Int
        switch offer.kind {
        case .percent: raw = Int((Double(price) * Double(min(max(offer.value, 0), 100)) / 100).rounded())
        case .amount: raw = max(offer.value, 0)
        }
        return min(raw, price)
    }

    /// Offers that apply, best first (ones needing a code only when it is named).
    static func applicableOffers(_ offers: [Offer], service: String, date: Date, clientVisits: Int, price: Int, code: String = "") -> [OfferMatch] {
        offers
            .filter { offerBlock($0, service: service, date: date, clientVisits: clientVisits, code: code) == nil }
            .map { OfferMatch(offer: $0, discount: offerDiscount($0, price: price)) }
            .filter { $0.discount > 0 }
            .sorted { $0.discount != $1.discount ? $0.discount > $1.discount : $0.offer.name < $1.offer.name }
    }

    static func manualDiscountBlock(job: Job, amount: Int, reason: String, role: StaffRole) -> DiscountBlock? {
        if amount < 0 { return .negative }
        if amount > job.price { return .overPrice }
        if job.status == .done && role != .manager { return .handedOver }
        if amount > 0 && reason.trimmingCharacters(in: .whitespaces).isEmpty { return .reason }
        if role != .manager && amount > job.price * frontDeskManualLimitPercent / 100 { return .needsManager }
        return nil
    }

    static func canChangeDiscount(job: Job, role: StaffRole) -> Bool {
        role == .manager || (role == .reception && job.status != .done)
    }

    static func discountPercent(price: Int, discount: Int) -> Int {
        price > 0 ? Int((Double(discount) * 100 / Double(price)).rounded()) : 0
    }

    /// Completed (handed-over) orders of the client, excluding `excluding`.
    static func clientVisits(jobs: [Job], clientID: UUID?, phone: String, excluding: UUID? = nil) -> Int {
        let digits = phone.filter(\.isNumber)
        return jobs.filter { job in
            job.id != excluding && job.status == .done &&
                ((clientID != nil && job.clientID == clientID) || (!digits.isEmpty && job.customerPhone.filter(\.isNumber) == digits))
        }.count
    }

    struct CashUp: Sendable {
        var byMethod: [PaymentMethod: Int] = [:]
        var received = 0
        var refunded = 0
        var count = 0
        var net: Int { received - refunded }
    }

    /// Takings in [from, to) by method, refunds apart.
    static func cashUp(_ payments: [Payment], from: Date, to: Date) -> CashUp {
        var result = CashUp()
        for payment in payments where payment.date >= from && payment.date < to {
            result.count += 1
            result.byMethod[payment.method, default: 0] += payment.amount
            if payment.amount >= 0 { result.received += payment.amount } else { result.refunded += -payment.amount }
        }
        return result
    }
}

/// End-of-day cash closing: the counted drawer against the system's cash for
/// that day. Written once per day, never edited (the server keeps it append-only).
nonisolated struct CashClosing: Identifiable, Codable, Hashable, Sendable {
    var id: String = UUID().uuidString.lowercased()
    /// Local day, yyyy-MM-dd.
    var day: String
    var expected: Int
    var counted: Int
    var difference: Int
    var note: String = ""
    var closedBy: String = ""
    var closedAt: String = ""
}

nonisolated enum CashClosings {
    enum Block: Error, LocalizedError, Sendable {
        case alreadyClosed, future, negative, note

        var errorDescription: String? {
            switch self {
            case .alreadyClosed: return L10n.t("Ši diena jau uždaryta.", "This day is already closed.", "Этот день уже закрыт.")
            case .future: return L10n.t("Būsimos dienos uždaryti negalima.", "A future day cannot be closed.", "Нельзя закрыть будущий день.")
            case .negative: return L10n.t("Įveskite suskaičiuotą sumą.", "Enter the counted amount.", "Введите посчитанную сумму.")
            case .note: return L10n.t("Suma nesutampa — parašykite priežastį.", "The amounts differ — write the reason.", "Суммы не совпадают — укажите причину.")
            }
        }
    }

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// [start of day, start of next day) in local time, DST-safe.
    static func dayRange(_ day: String, calendar: Calendar = .current) -> (Date, Date) {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        let start = parts.count == 3
            ? calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? calendar.startOfDay(for: Date())
            : calendar.startOfDay(for: Date())
        return (start, calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400))
    }

    static func closing(_ closings: [CashClosing], day: String) -> CashClosing? {
        closings.first { $0.day == day }
    }

    static func block(_ closings: [CashClosing], day: String, expected: Int, counted: Int, note: String, today: String) -> Block? {
        if closing(closings, day: day) != nil { return .alreadyClosed }
        if day > today { return .future }
        if counted < 0 { return .negative }
        if counted != expected && note.trimmingCharacters(in: .whitespaces).isEmpty { return .note }
        return nil
    }
}

extension Pricing {
    /// Validation for the offer editor (same as web and Android).
    static func offerError(_ offers: [Offer], _ offer: Offer) -> String? {
        let name = offer.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty { return L10n.t("Įveskite pavadinimą.", "Enter a name.", "Введите название.") }
        if offer.kind == .percent && !(1...100).contains(offer.value) { return L10n.t("Procentas nuo 1 iki 100.", "Percent from 1 to 100.", "Процент от 1 до 100.") }
        if offer.kind == .amount && offer.value <= 0 { return L10n.t("Suma turi būti didesnė už nulį.", "The amount must be above zero.", "Сумма должна быть больше нуля.") }
        if let start = offer.startsOn, let end = offer.endsOn, end < start {
            return L10n.t("Pabaiga negali būti anksčiau už pradžią.", "The end cannot be before the start.", "Конец не может быть раньше начала.")
        }
        if offers.contains(where: { $0.id != offer.id && $0.name.trimmingCharacters(in: .whitespaces).lowercased() == name.lowercased() }) {
            return L10n.t("Tokia akcija jau yra.", "An offer with this name exists.", "Такая акция уже есть.")
        }
        return nil
    }
}
