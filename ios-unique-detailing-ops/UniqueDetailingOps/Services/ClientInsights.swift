import Foundation

/// One client at a glance: what they are worth to the studio and which
/// protection or care services are coming due on each car.
///
/// Only handed-over orders count. A repeatable service (`repeatMonths`) done
/// on a car shows when it falls due; a later visit for the same service on the
/// same car replaces it. Same rules as web lib/clientInsights.ts and Android.
nonisolated struct ClientInsights: Sendable {
    enum PlanState: Sendable { case ok, soon, overdue }

    struct PlanItem: Identifiable, Sendable {
        var service: String
        var vehicle: String
        var doneAt: Date
        var due: Date
        var state: PlanState
        var id: String { "\(vehicle)|\(service)" }
    }

    var spent = 0
    var visits = 0
    var average = 0
    var firstVisit: Date?
    var lastVisit: Date?
    /// Booked and not yet handed over.
    var upcoming = 0
    var plan: [PlanItem] = []

    /// "soon" is within 30 days.
    static func state(_ due: Date, now: Date) -> PlanState {
        let days = due.timeIntervalSince(now) / 86_400
        return days < 0 ? .overdue : days <= 30 ? .soon : .ok
    }

    init(jobs: [Job], services: [ServiceItem], now: Date = Date(), calendar: Calendar = .current) {
        let done = jobs
            .filter { $0.status == .done }
            .map { (job: $0, at: $0.completedAt ?? $0.end) }
            .sorted { $0.at > $1.at }
        spent = done.reduce(0) { $0 + $1.job.total }
        visits = done.count
        average = done.isEmpty ? 0 : Int((Double(spent) / Double(done.count)).rounded())
        firstVisit = done.last?.at
        lastVisit = done.first?.at
        upcoming = jobs.filter { $0.status != .done }.reduce(0) { $0 + $1.total }

        var repeatOf: [String: Int] = [:]
        for service in services { if let months = service.repeatMonths, months > 0 { repeatOf[service.name] = months } }
        var seen = Set<String>()
        var items: [PlanItem] = []
        for entry in done {
            guard let months = repeatOf[entry.job.service] else { continue }
            let car = entry.job.vehicleID?.uuidString.lowercased() ?? entry.job.vehicle.trimmingCharacters(in: .whitespaces).lowercased()
            guard seen.insert("\(car)|\(entry.job.service)").inserted else { continue }
            guard let due = calendar.date(byAdding: .month, value: months, to: entry.at) else { continue }
            items.append(PlanItem(service: entry.job.service, vehicle: entry.job.vehicle, doneAt: entry.at, due: due, state: Self.state(due, now: now)))
        }
        plan = items.sorted { $0.due < $1.due }
    }
}
