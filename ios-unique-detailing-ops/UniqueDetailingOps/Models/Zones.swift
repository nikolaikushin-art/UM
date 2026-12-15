import Foundation

// Zones and bays: the studio's operational structure (Zona → Boksas), synced as
// the `zones` and `bays` collections and edited in Studio → Zones and bays.
// Same rules as web (src/lib/zones.ts) and Android (data/Zones.kt):
//  - jobs made before zones carry only a bay number N; they belong to the bay
//    with id "bay-N", which the migration creates in Detailingas;
//  - zones and bays used by jobs are archived, never removed, so history keeps
//    its labels; ones with unfinished jobs cannot be deleted at all.

nonisolated struct Zone: Identifiable, Codable, Hashable, Sendable {
    var id: String = UUID().uuidString.lowercased()
    var name: String
    var order: Int
    var active: Bool = true
    var archived: Bool? = nil
    var createdAt: Date = Date()

    var isArchived: Bool { archived ?? false }
}

nonisolated struct Bay: Identifiable, Codable, Hashable, Sendable {
    var id: String = UUID().uuidString.lowercased()
    var zoneId: String
    var name: String
    var order: Int
    var active: Bool = true
    var archived: Bool? = nil
    var createdAt: Date = Date()

    var isArchived: Bool { archived ?? false }
}

/// A bay as booking forms and the calendar use it.
nonisolated struct BayOption: Identifiable, Hashable, Sendable {
    let id: String
    /// Legacy number written to `job.bay` for older app versions.
    let number: Int
    let zoneId: String
    let zoneName: String
    let bayName: String
    /// "Detailingas · Boksas 2"
    let label: String
    let bookable: Bool
}

nonisolated enum StructureError: Error, Sendable {
    case empty, tooLong, duplicate

    var message: String {
        switch self {
        case .empty: return L10n.t("Įveskite pavadinimą.", "Enter a name.", "Введите название.")
        case .tooLong: return L10n.t("Pavadinimas per ilgas (iki 40 simbolių).", "Name is too long (40 characters max).", "Слишком длинное название (до 40 символов).")
        case .duplicate: return L10n.t("Toks pavadinimas jau yra.", "That name already exists.", "Такое название уже есть.")
        }
    }
}

nonisolated enum DeleteCheck: Equatable, Sendable {
    case allowed(archive: Bool)
    case blocked(activeJobs: Int)
}

nonisolated enum Zones {
    static let wash = "zone-plovykla"
    static let detailing = "zone-detailingas"
    static let wrap = "zone-klijavimas"

    /// How long one booking or service may take, by zone. Wrapping (PPF,
    /// colour change) runs 6–72 h; every other zone 0.5–12 h. The same rule
    /// lives in web `zones.ts` and Android `Zones.kt`.
    static func durationRange(zoneID: String?) -> ClosedRange<Double> {
        zoneID == wrap ? 6...72 : 0.5...12
    }

    /// Slider step: whole hours for multi-day wrapping, half hours elsewhere.
    static func durationStep(zoneID: String?) -> Double {
        zoneID == wrap ? 1 : 0.5
    }

    static func clampDuration(_ hours: Double, zoneID: String?) -> Double {
        let range = durationRange(zoneID: zoneID)
        return min(max(hours, range.lowerBound), range.upperBound)
    }

    /// "6–72 val." for hints and errors.
    static func durationRangeText(zoneID: String?) -> String {
        let range = durationRange(zoneID: zoneID)
        func number(_ value: Double) -> String {
            value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))" : String(format: "%.1f", value).replacingOccurrences(of: ".", with: ",")
        }
        return "\(number(range.lowerBound))–\(number(range.upperBound)) " + L10n.t("val.", "h", "ч")
    }

    private static let seededAt = Date(timeIntervalSince1970: 1_797_120_000) // 2026-12-13T00:00:00Z

    static func defaultZones() -> [Zone] {
        [
            Zone(id: wash, name: "Plovykla", order: 1, createdAt: seededAt),
            Zone(id: detailing, name: "Detailingas", order: 2, createdAt: seededAt),
            Zone(id: wrap, name: "Klijavimas", order: 3, createdAt: seededAt),
        ]
    }

    static func legacyBayID(_ number: Int) -> String { "bay-\(number)" }

    static func defaultBays() -> [Bay] {
        [
            Bay(id: "bay-plovykla-1", zoneId: wash, name: "Boksas 1", order: 1, createdAt: seededAt),
            Bay(id: "bay-plovykla-2", zoneId: wash, name: "Boksas 2", order: 2, createdAt: seededAt),
            Bay(id: legacyBayID(1), zoneId: detailing, name: "Boksas 1", order: 1, createdAt: seededAt),
            Bay(id: legacyBayID(2), zoneId: detailing, name: "Boksas 2", order: 2, createdAt: seededAt),
            Bay(id: legacyBayID(3), zoneId: detailing, name: "Boksas 3", order: 3, createdAt: seededAt),
            Bay(id: "bay-klijavimas-1", zoneId: wrap, name: "Boksas 1", order: 1, createdAt: seededAt),
            Bay(id: "bay-klijavimas-2", zoneId: wrap, name: "Boksas 2", order: 2, createdAt: seededAt),
        ]
    }

    static func jobBayID(_ job: Job) -> String {
        if let id = job.bayId, !id.isEmpty { return id }
        return legacyBayID(job.bay)
    }

    /// Defaults (first time only) plus a Detailingas bay for any legacy bay number no bay covers.
    static func missingStructure(zones: [Zone], bays: [Bay], jobs: [Job], initialized: Bool) -> (zones: [Zone], bays: [Bay]) {
        var addZones: [Zone] = []
        var addBays: [Bay] = []
        if !initialized && zones.isEmpty {
            addZones = defaultZones()
            addBays = defaultBays().filter { d in !bays.contains { $0.id == d.id } }
        }
        var known = Set((bays + addBays).map(\.id))
        let allZones = zones + addZones
        let legacyZone = allZones.contains { $0.id == detailing } ? detailing : allZones.min { $0.order < $1.order }?.id
        if let legacyZone {
            for job in jobs where (job.bayId ?? "").isEmpty && job.bay > 0 {
                let id = legacyBayID(job.bay)
                guard known.insert(id).inserted else { continue }
                addBays.append(Bay(id: id, zoneId: legacyZone, name: "Boksas \(job.bay)", order: job.bay, createdAt: seededAt))
            }
        }
        return (addZones, addBays)
    }

    private static func ordered<T>(_ items: [T], order: (T) -> Int, name: (T) -> String) -> [T] {
        items.sorted { order($0) != order($1) ? order($0) < order($1) : name($0) < name($1) }
    }

    static func activeZones(_ zones: [Zone]) -> [Zone] {
        ordered(zones.filter { $0.active && !$0.isArchived }, order: \.order, name: \.name)
    }

    static func visibleZones(_ zones: [Zone]) -> [Zone] {
        ordered(zones.filter { !$0.isArchived }, order: \.order, name: \.name)
    }

    static func zoneBays(_ bays: [Bay], zoneID: String, includeInactive: Bool = false) -> [Bay] {
        ordered(bays.filter { $0.zoneId == zoneID && !$0.isArchived && (includeInactive || $0.active) }, order: \.order, name: \.name)
    }

    static func legacyNumber(_ bay: Bay) -> Int {
        if bay.id.hasPrefix("bay-"), let n = Int(bay.id.dropFirst(4)) { return n }
        let digits = bay.name.reversed().prefix { $0.isNumber }
        if let n = Int(String(digits.reversed())) { return n }
        return bay.order
    }

    /// Display names. Records keep the names the studio gave them (defaults are
    /// Lithuanian); the three default zone names and "Boksas N" are shown in the
    /// interface language. A name the manager typed is shown exactly as typed.
    static func zoneTitle(_ name: String) -> String {
        switch name.trimmingCharacters(in: .whitespaces).lowercased() {
        case "plovykla": return L10n.t("Plovykla", "Wash", "Мойка")
        case "detailingas": return L10n.t("Detailingas", "Detailing", "Детейлинг")
        case "klijavimas": return L10n.t("Klijavimas", "Wrapping", "Оклейка")
        default: return name
        }
    }

    static func bayTitle(_ name: String) -> String {
        let parts = name.trimmingCharacters(in: .whitespaces).split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count == 2, parts[0].lowercased() == "boksas", let number = Int(parts[1]) else { return name }
        return L10n.t("Boksas \(number)", "Bay \(number)", "Бокс \(number)")
    }

    /// Bookable bays zone by zone, then bays kept only because `jobs` use them.
    static func calendarBays(zones: [Zone], bays: [Bay], jobs: [Job] = []) -> [BayOption] {
        func option(_ zone: Zone?, _ bay: Bay, _ bookable: Bool) -> BayOption {
            BayOption(
                id: bay.id, number: legacyNumber(bay), zoneId: zone?.id ?? "", zoneName: zone.map { zoneTitle($0.name) } ?? "",
                bayName: bayTitle(bay.name), label: zone.map { "\(zoneTitle($0.name)) · \(bayTitle(bay.name))" } ?? bayTitle(bay.name), bookable: bookable
            )
        }
        var list = activeZones(zones).flatMap { zone in zoneBays(bays, zoneID: zone.id).map { option(zone, $0, true) } }
        for job in jobs {
            let id = jobBayID(job)
            if list.contains(where: { $0.id == id }) { continue }
            if let bay = bays.first(where: { $0.id == id }) {
                list.append(option(zones.first { $0.id == bay.zoneId }, bay, false))
            } else {
                list.append(BayOption(id: id, number: job.bay, zoneId: "", zoneName: "", bayName: bayTitle("Boksas \(job.bay)"), label: bayTitle("Boksas \(job.bay)"), bookable: false))
            }
        }
        return list
    }

    /// "Detailingas · Boksas 2" (falls back to the bay number of old jobs).
    static func placeLabel(zones: [Zone], bays: [Bay], job: Job) -> String {
        if let bay = bays.first(where: { $0.id == jobBayID(job) }) {
            if let zone = zones.first(where: { $0.id == bay.zoneId }) { return "\(zoneTitle(zone.name)) · \(bayTitle(bay.name))" }
            return bayTitle(bay.name)
        }
        return job.bay > 0 ? "\(L10n.t("Boksas", "Bay", "Бокс")) \(job.bay)" : "—"
    }

    private static func norm(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespaces).split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    static func zoneNameError(_ zones: [Zone], name: String, except: String? = nil) -> StructureError? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .empty }
        if trimmed.count > 40 { return .tooLong }
        return zones.contains { !$0.isArchived && $0.id != except && norm($0.name) == norm(name) } ? .duplicate : nil
    }

    static func bayNameError(_ bays: [Bay], zoneID: String, name: String, except: String? = nil) -> StructureError? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .empty }
        if trimmed.count > 40 { return .tooLong }
        return bays.contains { !$0.isArchived && $0.zoneId == zoneID && $0.id != except && norm($0.name) == norm(name) } ? .duplicate : nil
    }

    static func activeJobsInBay(_ jobs: [Job], bayID: String) -> Int {
        jobs.filter { jobBayID($0) == bayID && $0.status != .done }.count
    }

    static func checkDeleteBay(_ jobs: [Job], bayID: String) -> DeleteCheck {
        let active = activeJobsInBay(jobs, bayID: bayID)
        if active > 0 { return .blocked(activeJobs: active) }
        return .allowed(archive: jobs.contains { jobBayID($0) == bayID })
    }

    static func checkDeleteZone(_ jobs: [Job], bays: [Bay], zoneID: String) -> DeleteCheck {
        let ids = bays.filter { $0.zoneId == zoneID }.map(\.id)
        let active = ids.reduce(0) { $0 + activeJobsInBay(jobs, bayID: $1) }
        if active > 0 { return .blocked(activeJobs: active) }
        return .allowed(archive: ids.contains { id in jobs.contains { jobBayID($0) == id } })
    }

    static func nextBayNames(_ bays: [Bay], zoneID: String, count: Int, word: String = "Boksas") -> [String] {
        let taken = Set(bays.filter { $0.zoneId == zoneID && !$0.isArchived }.map { norm($0.name) })
        var names: [String] = []
        var n = 1
        while names.count < count && n < 10_000 {
            let name = "\(word) \(n)"
            if !taken.contains(norm(name)) { names.append(name) }
            n += 1
        }
        return names
    }

    static func nextOrder(_ orders: [Int]) -> Int { (orders.max() ?? 0) + 1 }

    /// Bookings that clash with `bayID` (handed-over jobs free the bay).
    static func bayConflicts(_ jobs: [Job], bayID: String, start: Date, end: Date, excluding: UUID? = nil) -> [Job] {
        jobs.filter { $0.id != excluding && jobBayID($0) == bayID && $0.status != .done && start < $0.end && $0.start < end }
    }
}

// MARK: - Workshop board (Apžvalga)

nonisolated struct BoardBay: Identifiable, Sendable {
    let bay: Bay
    /// The car shown in the bay: work in progress first, then the earliest.
    let job: Job?
    /// Other cars parked in the same bay.
    let more: Int
    var id: String { bay.id }
}

nonisolated struct BoardZone: Identifiable, Sendable {
    let zone: Zone
    let bays: [BoardBay]
    var occupied: Int { bays.filter { $0.job != nil }.count }
    var id: String { zone.id }
}

extension Zones {
    /// A car physically in the studio occupies its bay until it is handed over.
    private static func occupyRank(_ status: JobStatus) -> Int? {
        switch status {
        case .inProgress: return 0
        case .checkedIn: return 1
        case .pending: return 2
        case .ready: return 3
        case .scheduled, .done: return nil
        }
    }

    /// Every active zone with its active bays and the car in each, built only
    /// from the synced zones, bays and jobs (same rule as web `workshopBoard`
    /// and Android `Zones.workshopBoard`).
    static func workshopBoard(zones: [Zone], bays: [Bay], jobs: [Job]) -> [BoardZone] {
        var inside: [String: [Job]] = [:]
        for job in jobs where occupyRank(job.status) != nil {
            inside[jobBayID(job), default: []].append(job)
        }
        return activeZones(zones).map { zone in
            let rows = zoneBays(bays, zoneID: zone.id).map { bay -> BoardBay in
                let cars = (inside[bay.id] ?? []).sorted {
                    let a = occupyRank($0.status) ?? 9, b = occupyRank($1.status) ?? 9
                    return a != b ? a < b : $0.start < $1.start
                }
                return BoardBay(bay: bay, job: cars.first, more: max(0, cars.count - 1))
            }
            return BoardZone(zone: zone, bays: rows)
        }
    }
}

// MARK: - One zone in detail (zone dashboards)

extension Zones {
    /// Today's bookings in a zone that are not in yet, earliest first.
    static func zoneQueue(zoneID: String, bays: [Bay], jobs: [Job], day: Date = Date(), calendar: Calendar = .current) -> [Job] {
        let ids = Set(bays.filter { $0.zoneId == zoneID }.map(\.id))
        return jobs
            .filter { $0.status == .scheduled && ids.contains(jobBayID($0)) && calendar.isDate($0.start, inSameDayAs: day) }
            .sorted { $0.start < $1.start }
    }

    /// The next booking in a bay today (shown on a free bay).
    static func nextBooking(bayID: String, jobs: [Job], after: Date = Date(), calendar: Calendar = .current) -> Job? {
        jobs.filter { $0.status == .scheduled && jobBayID($0) == bayID && calendar.isDate($0.start, inSameDayAs: after) && $0.end > after }
            .min { $0.start < $1.start }
    }
}


// MARK: - Services by zone

extension Zones {
    /// The zone a service belongs to: the one set in the price list if it still
    /// exists, otherwise inferred from the name (washing → Plovykla, film and
    /// colour change → Klijavimas, the rest → Detailingas). nil = every zone.
    static func serviceZoneID(_ service: ServiceItem, zones: [Zone]) -> String? {
        let active = Set(activeZones(zones).map(\.id))
        if let id = service.zoneId, active.contains(id) { return id }
        let name = service.name.lowercased()
        let guess: String
        if name.contains("plovim") || name.contains("wash") || name.contains("мойк") {
            guess = "zone-plovykla"
        } else if ["klijav", "ppf", "plėvel", "spalvos keitim", "wrap", "оклей", "плёнк", "пленк"].contains(where: name.contains) {
            guess = "zone-klijavimas"
        } else {
            guess = "zone-detailingas"
        }
        return active.contains(guess) ? guess : nil
    }

    /// Services offered in a zone, in price-list order (services without a zone
    /// are offered everywhere).
    static func services(_ services: [ServiceItem], inZone zoneID: String, zones: [Zone]) -> [ServiceItem] {
        services.filter { serviceZoneID($0, zones: zones).map { $0 == zoneID } ?? true }
    }
}
