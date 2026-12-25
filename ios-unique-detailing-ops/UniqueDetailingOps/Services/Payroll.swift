import Foundation

/// Pay for a calendar month: each person's handed-over orders (by the name the
/// order is assigned to), their commission and fixed pay, and hours from
/// shifts. Rates live on the server (manager only, backend/sync/private.ts),
/// never in sync. Same rules as web lib/payroll.ts and Android Payroll.kt.
nonisolated struct Payroll: Sendable {
    struct Rate: Equatable, Sendable {
        var percent: Double
        /// Fixed monthly pay, cents.
        var base: Int
    }

    struct Row: Identifiable, Sendable {
        var staffID: UUID?
        var name: String
        var orders = 0
        var revenue = 0
        var percent = 0.0
        var commission = 0
        var base = 0
        var total = 0
        var hours = 0.0
        var id: String { staffID?.uuidString ?? "name:\(name)" }
    }

    var from: Date
    var to: Date
    var rows: [Row]
    var totalRevenue: Int { rows.reduce(0) { $0 + $1.revenue } }
    var totalPay: Int { rows.reduce(0) { $0 + $1.total } }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(with: Locale(identifier: "lt"))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// `offset` 0 = this month (up to now), -1 = last month, …
    static func monthRange(_ offset: Int, now: Date = Date(), calendar: Calendar = .current) -> (from: Date, to: Date) {
        let thisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? now
        let from = calendar.date(byAdding: .month, value: offset, to: thisMonth) ?? thisMonth
        let end = calendar.date(byAdding: .month, value: 1, to: from) ?? now
        return (from, min(end, now))
    }

    init(jobs: [Job], staff: [StaffMember], shifts: [ShiftRecord], rates: [UUID: Rate], offset: Int = 0, now: Date = Date(), calendar: Calendar = .current) {
        let range = Self.monthRange(offset, now: now, calendar: calendar)
        from = range.from
        to = range.to
        var byName: [String: StaffMember] = [:]
        for person in staff { byName[Self.key(person.fullName)] = person }
        var table: [String: Row] = [:]
        var order: [String] = []

        func touch(_ person: StaffMember?, _ name: String, _ change: (inout Row) -> Void) {
            let id = person.map { $0.id.uuidString } ?? "name:\(Self.key(name).isEmpty ? "—" : Self.key(name))"
            if table[id] == nil {
                let rate = person.flatMap { rates[$0.id] }
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                table[id] = Row(staffID: person?.id, name: person?.fullName ?? (trimmed.isEmpty ? "—" : trimmed), percent: rate?.percent ?? 0, base: rate?.base ?? 0)
                order.append(id)
            }
            change(&table[id]!)
        }

        for job in jobs where job.status == .done {
            let at = job.completedAt ?? job.end
            guard at >= range.from, at < range.to else { continue }
            touch(byName[Self.key(job.assignedTo)], job.assignedTo) { row in
                row.orders += 1
                row.revenue += job.total
            }
        }

        for shift in shifts {
            guard let id = shift.staffID, let person = staff.first(where: { $0.id == id }) else { continue }
            let start = max(shift.start, range.from)
            let end = min(shift.end ?? range.to, range.to)
            if end > start { touch(person, person.fullName) { $0.hours += end.timeIntervalSince(start) / 3600 } }
        }

        // Everyone with a rate appears, even in a month without orders (fixed pay).
        for person in staff where person.isActive {
            if let rate = rates[person.id], rate.percent > 0 || rate.base > 0 { touch(person, person.fullName) { _ in } }
        }

        rows = order.compactMap { table[$0] }.map { row in
            var row = row
            row.commission = Int((Double(row.revenue) * row.percent / 100).rounded())
            row.total = row.commission + row.base
            row.hours = (row.hours * 10).rounded() / 10
            return row
        }
        .sorted { a, b in
            if a.total != b.total { return a.total > b.total }
            if a.revenue != b.revenue { return a.revenue > b.revenue }
            return a.name.localizedCompare(b.name) == .orderedAscending
        }
    }

    /// CSV for the accountant (semicolon, comma decimals — opens right in Lithuanian Excel).
    func csv() -> String {
        func euros(_ cents: Int) -> String { String(format: "%.2f", Double(cents) / 100).replacingOccurrences(of: ".", with: ",") }
        func number(_ value: Double) -> String {
            (value == value.rounded() ? String(Int(value)) : String(value)).replacingOccurrences(of: ".", with: ",")
        }
        func quote(_ text: String) -> String { "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = [[
            L10n.t("Darbuotojas", "Employee", "Сотрудник"), L10n.t("Užsakymai", "Orders", "Заказы"),
            L10n.t("Pajamos, €", "Revenue, €", "Выручка, €"), "%", L10n.t("Komisinis, €", "Commission, €", "Процент, €"),
            L10n.t("Bazė, €", "Fixed, €", "Оклад, €"), L10n.t("Iš viso, €", "Total, €", "Итого, €"), L10n.t("Valandos", "Hours", "Часы"),
        ].map(quote).joined(separator: ";")]
        for row in rows {
            lines.append([quote(row.name), String(row.orders), euros(row.revenue), number(row.percent), euros(row.commission), euros(row.base), euros(row.total), number(row.hours)].joined(separator: ";"))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }

    static func number(_ value: Double) -> String {
        (value == value.rounded() ? String(Int(value)) : String(value)).replacingOccurrences(of: ".", with: ",")
    }
}

extension PublicLinks {
    static func payrollRates(_ sync: SyncEngine) async throws -> [UUID: Payroll.Rate] {
        let answer = try await call(sync, path: "/private/payroll")
        return parseRates((answer as? [String: Any])?["rates"])
    }

    static func savePayrollRates(_ sync: SyncEngine, _ rates: [UUID: Payroll.Rate]) async throws -> [UUID: Payroll.Rate] {
        var body: [String: Any] = [:]
        for (id, rate) in rates { body[id.uuidString.lowercased()] = ["percent": rate.percent, "base": rate.base] }
        let answer = try await call(sync, path: "/private/payroll", method: "POST", body: ["rates": body])
        return parseRates((answer as? [String: Any])?["rates"])
    }

    private static func parseRates(_ value: Any?) -> [UUID: Payroll.Rate] {
        var result: [UUID: Payroll.Rate] = [:]
        for (key, raw) in (value as? [String: Any]) ?? [:] {
            guard let id = UUID(uuidString: key), let entry = raw as? [String: Any] else { continue }
            let percent = (entry["percent"] as? NSNumber)?.doubleValue ?? 0
            let base = (entry["base"] as? NSNumber)?.intValue ?? 0
            result[id] = Payroll.Rate(percent: percent, base: base)
        }
        return result
    }
}
