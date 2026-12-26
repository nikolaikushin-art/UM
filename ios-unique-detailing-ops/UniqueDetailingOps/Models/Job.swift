import Foundation

/// The central object of the studio: one card that carries a car from booking
/// to handover and payment. Client, vehicle, service, bay, master, steps,
/// materials, photos, check-in, handover, payments and the invoice all hang
/// off it — nothing lives in a separate module.
nonisolated struct Job: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var vehicle: String
    var plate: String
    var customerName: String
    var customerPhone: String
    var service: String
    /// Legacy bay number (older app versions show it); `bayId` is authoritative.
    var bay: Int
    /// The bay, and through it the zone (see Zones.swift).
    var bayId: String? = nil
    var start: Date
    var end: Date
    var price: Int
    var status: JobStatus
    var assetName: String
    var assignedTo: String
    var steps: [ChecklistStep]
    var materials: [MaterialUse] = []
    var photos: [JobPhoto] = []
    var notes: String = ""
    var completedAt: Date?

    // Linked records
    var clientID: UUID?
    var vehicleID: UUID?
    var discount: Int = 0
    /// Offer the discount came from (snapshot: later offer edits never reprice the order).
    var offerId: String? = nil
    var offerName: String? = nil
    /// Why a manual discount was given.
    var discountReason: String? = nil
    var checkIn: CheckInRecord?
    var handover: HandoverRecord?
    var invoice: InvoiceRecord?
    var history: [JobEvent] = []

    /// Final amount after discount.
    var total: Int { max(price - discount, 0) }

    var completedStepCount: Int { steps.filter(\.isDone).count }

    var progress: Double {
        // An order without a checklist is complete once the work is finished.
        guard !steps.isEmpty else { return status == .ready || status == .done ? 1 : 0 }
        return Double(completedStepCount) / Double(steps.count)
    }

    var loggedSeconds: Int {
        steps.reduce(0) { $0 + $1.liveSeconds() }
    }

    var timeRangeText: String {
        guard spansDays else {
            return "\(Self.timeFormatter.string(from: start))–\(Self.timeFormatter.string(from: end))"
        }
        // Multi-day work (wrapping runs up to 72 h): show the dates too.
        return "\(Self.dayTimeFormatter.string(from: start)) – \(Self.dayTimeFormatter.string(from: end))"
    }

    /// True when the work runs past midnight (multi-day wrapping).
    var spansDays: Bool {
        !Calendar.current.isDate(start, inSameDayAs: end.addingTimeInterval(-1))
    }

    /// True when any part of the booking falls on `day` — a 48-hour wrap shows
    /// on each of the days it occupies, not only the day it starts.
    func occurs(on day: Date, calendar: Calendar = .current) -> Bool {
        let dayStart = calendar.startOfDay(for: day)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        return start < dayEnd && max(end, start.addingTimeInterval(1)) > dayStart
    }

    nonisolated static let dayTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "dd.MM HH:mm"
        return formatter
    }()

    nonisolated static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
