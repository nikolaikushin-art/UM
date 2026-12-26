import Foundation

/// "Time to come back": clients the studio should invite again.
///
/// Two reasons, in this order:
///  - repeat — a service with a repeat interval falls due within 30 days, or
///    fell due up to 90 days ago, and nothing later was booked;
///  - quiet  — no visit for 6–24 months (and no repeat still months ahead).
///
/// A client drops off the list when they have anything booked, an open lead,
/// or were invited in the last 60 days (an invite is a lead with source
/// `.repeatVisit`, so it syncs and waits in Leads for the follow-up call).
///
/// Same rules as web lib/winback.ts and Android WinBack.kt.
nonisolated enum WinBack {
    enum Kind: Sendable { case repeatService, quiet }

    struct Row: Identifiable, Sendable {
        var key: String
        var name: String
        var phone: String
        var vehicle: String
        var kind: Kind
        var service: String
        var due: Date?
        var lastVisit: Date
        var months: Int
        var visits: Int
        var spent: Int
        var id: String { key }
    }

    private static let day: TimeInterval = 86_400

    static func phoneKey(_ phone: String) -> String { String(phone.filter(\.isNumber).suffix(8)) }

    static func monthsBetween(_ from: Date, _ to: Date, calendar: Calendar = .current) -> Int {
        let a = calendar.dateComponents([.year, .month, .day], from: from)
        let b = calendar.dateComponents([.year, .month, .day], from: to)
        var months = ((b.year ?? 0) - (a.year ?? 0)) * 12 + ((b.month ?? 0) - (a.month ?? 0))
        if (b.day ?? 0) < (a.day ?? 0) { months -= 1 }
        return max(months, 0)
    }

    static func rows(jobs: [Job], services: [ServiceItem], leads: [Lead], customers: [Customer], now: Date = Date(), calendar: Calendar = .current) -> [Row] {
        var repeatOf: [String: Int] = [:]
        for service in services { if let months = service.repeatMonths, months > 0 { repeatOf[service.name] = months } }

        var byPerson: [String: [Job]] = [:]
        var order: [String] = []
        for job in jobs {
            let key = phoneKey(job.customerPhone)
            guard key.count == 8 else { continue }
            if byPerson[key] == nil { order.append(key) }
            byPerson[key, default: []].append(job)
        }

        var busy = Set<String>()
        for lead in leads {
            let key = phoneKey(lead.phone)
            guard key.count == 8 else { continue }
            let recentInvite = lead.source == .repeatVisit && now.timeIntervalSince(lead.createdAt) < 60 * day
            if !lead.isConverted || recentInvite { busy.insert(key) }
        }

        var result: [Row] = []
        for key in order {
            guard !busy.contains(key), let list = byPerson[key] else { continue }
            // Anything still to come (or in the bay) means they are already back.
            if list.contains(where: { $0.status != .done && $0.end >= now.addingTimeInterval(-day) }) { continue }
            let done = list
                .filter { $0.status == .done }
                .map { (job: $0, at: $0.completedAt ?? $0.end) }
                .filter { $0.at <= now }
                .sorted { $0.at > $1.at }
            guard let latest = done.first else { continue }
            let customer = latest.job.clientID.flatMap { id in customers.first { $0.id == id } }
            let name = (customer?.fullName.isEmpty == false ? customer!.fullName : latest.job.customerName).trimmingCharacters(in: .whitespaces)
            let months = monthsBetween(latest.at, now, calendar: calendar)
            var row = Row(
                key: key,
                name: name.isEmpty ? "—" : name,
                phone: customer?.phone.isEmpty == false ? customer!.phone : latest.job.customerPhone,
                vehicle: latest.job.vehicle,
                kind: .quiet,
                service: "",
                due: nil,
                lastVisit: latest.at,
                months: months,
                visits: done.count,
                spent: done.reduce(0) { $0 + $1.job.total }
            )

            var best: (service: String, due: Date, vehicle: String)?
            var seen = Set<String>()
            var repeatAhead = false
            for entry in done {
                guard let interval = repeatOf[entry.job.service], !seen.contains(entry.job.service) else { continue }
                seen.insert(entry.job.service)
                // Calendar clamps 31 Jan + 1 month to the end of February.
                guard let due = calendar.date(byAdding: .month, value: interval, to: entry.at) else { continue }
                let days = due.timeIntervalSince(now) / day
                if days > 30 { repeatAhead = true }
                if days > 30 || days < -90 { continue }
                if best == nil || due < best!.due { best = (entry.job.service, due, entry.job.vehicle) }
            }
            if let best {
                row.kind = .repeatService
                row.service = best.service
                row.due = best.due
                row.vehicle = best.vehicle
                result.append(row)
            } else if !repeatAhead, (6...24).contains(months) {
                result.append(row)
            }
        }

        return result.sorted { a, b in
            if a.kind != b.kind { return a.kind == .repeatService }
            if a.kind == .repeatService { return (a.due ?? .distantPast) < (b.due ?? .distantPast) }
            if a.spent != b.spent { return a.spent > b.spent }
            return a.lastVisit > b.lastVisit
        }
    }

    /// The invitation the client receives (first name only, booking link when online booking is on).
    static func text(_ row: Row, studio: String, bookURL: String?) -> String {
        let first = row.name.split(separator: " ").first.map(String.init) ?? row.name
        let car = row.vehicle.isEmpty ? L10n.t("automobilis", "car", "автомобиль") : row.vehicle
        let link = bookURL.map {
            L10n.t(" Laiką galite pasirinkti čia: \($0)", " Pick a time here: \($0)", " Выбрать время можно здесь: \($0)")
        } ?? L10n.t(" Parašykite, kada jums patogu.", " Let us know when suits you.", " Напишите, когда вам удобно.")
        if row.kind == .repeatService {
            return L10n.t(
                "Sveiki, \(first)! Jūsų \(car) laikas pakartoti „\(row.service)“ — taip apsauga ir išvaizda išliks kaip naujos.\(link) \(studio)",
                "Hello \(first)! It's time to repeat “\(row.service)” on your \(car), so the protection and finish stay like new.\(link) \(studio)",
                "Здравствуйте, \(first)! Вашему \(car) пора повторить «\(row.service)», чтобы защита и вид оставались как новые.\(link) \(studio)"
            )
        }
        return L10n.t(
            "Sveiki, \(first)! Seniai matėme jūsų \(car) — gal metas jį atgaivinti? Mielai pasirūpinsime.\(link) \(studio)",
            "Hello \(first)! We haven't seen your \(car) for a while — time for a refresh? We'd be glad to take care of it.\(link) \(studio)",
            "Здравствуйте, \(first)! Давно не видели ваш \(car) — может, пора его освежить? С радостью позаботимся.\(link) \(studio)"
        )
    }

    /// The lead that records the invite: drops the client off the list, waits in Leads for a call-back in 3 days.
    static func lead(_ row: Row, channel: String, now: Date = Date(), calendar: Calendar = .current) -> Lead {
        let day = calendar.date(byAdding: .day, value: 3, to: calendar.startOfDay(for: now)) ?? now
        let callback = calendar.date(bySettingHour: 10, minute: 0, second: 0, of: day) ?? day
        let note = row.kind == .repeatService
            ? L10n.t("Pakviesta (\(channel)): laikas pakartoti paslaugą.", "Invited (\(channel)): repeat service due.", "Приглашён (\(channel)): пора повторить услугу.")
            : L10n.t("Pakviesta (\(channel)): nesilankė \(row.months) mėn.", "Invited (\(channel)): no visit for \(row.months) months.", "Приглашён (\(channel)): не был \(row.months) мес.")
        return Lead(fullName: row.name, phone: row.phone, vehicleModel: row.vehicle, serviceName: row.service, source: .repeatVisit, callbackAt: callback, note: note, createdAt: now)
    }
}
