import Foundation

/// Business rules of an order, in one place: the store refuses what breaks them
/// and the screens use them to show only the actions that make sense.
/// Same rules as web (src/lib/rules.ts) and Android (data/Rules.kt).
nonisolated enum Rules {
    static func canCheckIn(_ status: JobStatus) -> Bool { status == .scheduled }
    static func canCompleteWork(_ status: JobStatus) -> Bool { [.checkedIn, .pending, .inProgress].contains(status) }
    static func canHandOver(_ status: JobStatus) -> Bool { status == .ready }

    /// Statuses a booking may be set to directly ("ready" and "done" have their own flow).
    static let directStatuses: [JobStatus] = [.scheduled, .checkedIn, .pending, .inProgress]

    enum DeleteBlock: Equatable, Sendable { case payments, invoice }

    /// An order with money on it or an issued invoice is bookkeeping: never deleted.
    static func deleteJobBlock(_ job: Job, payments: [Payment]) -> DeleteBlock? {
        if payments.contains(where: { $0.jobID == job.id }) { return .payments }
        if job.invoice != nil { return .invoice }
        return nil
    }

    static func fitsStock(onHand: Double, quantity: Double) -> Bool { quantity > 0 && quantity <= onHand + 1e-9 }
}
