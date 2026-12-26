import Foundation
import Testing
@testable import UniqueDetailingOps

/// Same cases as web lib/winback.test.ts.
struct WinBackTests {
    static let calendar = Calendar.current
    static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
    static func at(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 14))! }

    static func job(_ phone: String, _ completed: Date, _ service: String = "Plovimas", price: Int = 10000, status: JobStatus = .done) -> Job {
        var job = Job(vehicle: "BMW X5", plate: "AAA111", customerName: "Jonas Petraitis", customerPhone: phone, service: service, bay: 1,
                      start: completed, end: completed, price: price, status: status, assetName: "", assignedTo: "", steps: [])
        if status == .done { job.completedAt = completed }
        return job
    }

    static let services = [
        ServiceItem(name: "Keramika", price: 1, hours: 1, steps: [], repeatMonths: 12),
        ServiceItem(name: "Plovimas", price: 1, hours: 1, steps: []),
    ]

    func rows(_ jobs: [Job], leads: [Lead] = []) -> [WinBack.Row] {
        WinBack.rows(jobs: jobs, services: Self.services, leads: leads, customers: [], now: Self.now, calendar: Self.calendar)
    }

    @Test func repeatDueWithin30Days() {
        let result = rows([Self.job("+37060000001", Self.at(2026, 1, 5), "Keramika")])
        #expect(result.count == 1)
        #expect(result.first?.kind == .repeatService)
        #expect(result.first?.service == "Keramika")
    }

    @Test func repeatAheadIsNotQuiet() {
        #expect(rows([Self.job("+37060000001", Self.at(2026, 3, 1), "Keramika")]).isEmpty)
        #expect(rows([Self.job("+37060000001", Self.at(2025, 8, 1), "Keramika")]).map(\.kind) == [.quiet])
    }

    @Test func quietWindow() {
        let result = rows([
            Self.job("+37060000002", Self.at(2026, 4, 1)),
            Self.job("+37060000003", Self.at(2026, 11, 1)),
            Self.job("+37060000004", Self.at(2023, 1, 1)),
        ])
        #expect(result.map(\.phone) == ["+37060000002"])
        #expect(result.first?.months == 8)
    }

    @Test func bookedOrInvitedClientsDropOff() {
        let jobs = [
            Self.job("+37060000005", Self.at(2026, 4, 1)),
            Self.job("+37060000005", Self.at(2026, 12, 28), status: .scheduled),
            Self.job("+37060000006", Self.at(2026, 4, 1)),
            Self.job("+37060000007", Self.at(2026, 4, 1)),
            Self.job("+37060000008", Self.at(2026, 4, 1)),
        ]
        let leads = [
            Lead(fullName: "", phone: "860000006", source: .phone, createdAt: Self.at(2026, 6, 1)),
            Lead(fullName: "", phone: "+370 600 00007", source: .repeatVisit, createdAt: Self.at(2026, 12, 1), isConverted: true),
            Lead(fullName: "", phone: "+37060000008", source: .repeatVisit, createdAt: Self.at(2026, 9, 1), isConverted: true),
        ]
        #expect(rows(jobs, leads: leads).map(\.phone) == ["+37060000008"])
    }

    @Test func repeatsFirstThenBySpend() {
        let result = rows([
            Self.job("+37060000010", Self.at(2026, 4, 1), price: 5000),
            Self.job("+37060000011", Self.at(2026, 4, 1), price: 90000),
            Self.job("+37060000012", Self.at(2026, 1, 2), "Keramika"),
        ])
        #expect(result.map(\.phone) == ["+37060000012", "+37060000011", "+37060000010"])
    }

    @Test func inviteTextAndLead() throws {
        let row = try #require(rows([Self.job("+37060000001", Self.at(2026, 1, 5), "Keramika")]).first)
        let text = WinBack.text(row, studio: "Unique Motorworks", bookURL: "https://umw.lt/book")
        #expect(text.contains("Jonas"))
        #expect(!text.contains("Petraitis"))
        #expect(text.contains("https://umw.lt/book"))
        let lead = WinBack.lead(row, channel: "WhatsApp", now: Self.now, calendar: Self.calendar)
        #expect(lead.source == .repeatVisit)
        #expect(Self.calendar.component(.day, from: lead.callbackAt!) == 23)
        #expect(rows([Self.job("+37060000001", Self.at(2026, 1, 5), "Keramika")], leads: [lead]).isEmpty)
    }

    @Test func wholeMonths() {
        #expect(WinBack.monthsBetween(Self.at(2026, 1, 31), Self.at(2026, 2, 28), calendar: Self.calendar) == 0)
        #expect(WinBack.monthsBetween(Self.at(2026, 1, 15), Self.at(2026, 7, 15), calendar: Self.calendar) == 6)
    }
}

/// The Lock Screen activity follows the order this person is working on.
@MainActor
struct JobLiveActivityTests {
    static func job(_ who: String, _ status: JobStatus, start: Date, steps: [Bool] = [true, false, false]) -> Job {
        Job(vehicle: "Audi Q7", plate: "AAA111", customerName: "Rūta K.", customerPhone: "+37060000001", service: "Poliravimas", bay: 2,
            start: start, end: start.addingTimeInterval(4 * 3600), price: 1, status: status, assetName: "", assignedTo: who,
            steps: steps.enumerated().map { ChecklistStep(title: "Žingsnis \($0.offset + 1)", isDone: $0.element) })
    }

    @Test func picksMyOrderInTheBay() throws {
        let me = StaffMember(fullName: "Tomas Kazlauskas", email: "t@um.lt", initials: "TK")
        let now = Date()
        let jobs = [
            Self.job("Kitas Meistras", .inProgress, start: now.addingTimeInterval(-7200)),
            Self.job("tomas  kazlauskas", .scheduled, start: now.addingTimeInterval(-9000)),
            Self.job("Tomas Kazlauskas", .inProgress, start: now.addingTimeInterval(-3600)),
        ]
        let target = try #require(JobLiveActivity.target(jobs: jobs, me: me, language: .lt))
        #expect(target.attributes.jobID == jobs[2].id.uuidString)
        #expect(target.state.done == 1)
        #expect(target.state.total == 3)
        #expect(target.state.step == "Žingsnis 2")
        #expect(!target.attributes.vehicle.isEmpty)
    }

    @Test func nothingWhenNotWorking() {
        let me = StaffMember(fullName: "Tomas Kazlauskas", email: "t@um.lt", initials: "TK")
        #expect(JobLiveActivity.target(jobs: [Self.job("Tomas Kazlauskas", .ready, start: Date())], me: me, language: .lt) == nil)
        #expect(JobLiveActivity.target(jobs: [Self.job("Tomas Kazlauskas", .inProgress, start: Date())], me: nil, language: .lt) == nil)
    }
}

/// Same cases as web lib/clientInsights.test.ts.
struct ClientInsightsTests {
    static let calendar = Calendar.current
    static let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
    static func at(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 14))! }
    static let car1 = UUID(), car2 = UUID()
    static let services = [
        ServiceItem(name: "Keramika", price: 1, hours: 1, steps: [], repeatMonths: 12),
        ServiceItem(name: "PPF", price: 1, hours: 1, steps: [], repeatMonths: 24),
        ServiceItem(name: "Plovimas", price: 1, hours: 1, steps: []),
    ]

    static func job(_ service: String, _ at: Date, price: Int = 10000, discount: Int = 0, status: JobStatus = .done, car: UUID = car1, vehicle: String = "Audi Q7") -> Job {
        var job = Job(vehicle: vehicle, plate: "", customerName: "", customerPhone: "", service: service, bay: 1, start: at, end: at,
                      price: price, status: status, assetName: "", assignedTo: "", steps: [], vehicleID: car)
        job.discount = discount
        if status == .done { job.completedAt = at }
        return job
    }

    @Test func handedOverOrdersOnly() {
        let result = ClientInsights(jobs: [
            Self.job("Plovimas", Self.at(2026, 1, 10), price: 5000),
            Self.job("Keramika", Self.at(2026, 6, 1), price: 90000, discount: 10000),
            Self.job("Plovimas", Self.at(2026, 12, 28), price: 6000, status: .scheduled),
        ], services: Self.services, now: Self.now, calendar: Self.calendar)
        #expect(result.spent == 85000)
        #expect(result.visits == 2)
        #expect(result.average == 42500)
        #expect(result.upcoming == 6000)
    }

    @Test func planPerCarLatestWins() {
        let result = ClientInsights(jobs: [
            Self.job("Keramika", Self.at(2025, 1, 5)),
            Self.job("Keramika", Self.at(2026, 1, 5)),
            Self.job("Keramika", Self.at(2025, 12, 1), car: Self.car2, vehicle: "BMW X5"),
            Self.job("PPF", Self.at(2026, 3, 1)),
        ], services: Self.services, now: Self.now, calendar: Self.calendar)
        #expect(result.plan.map(\.vehicle) == ["BMW X5", "Audi Q7", "Audi Q7"])
        #expect(result.plan.map(\.service) == ["Keramika", "Keramika", "PPF"])
        #expect(result.plan.map(\.state) == [.overdue, .soon, .ok])
    }

    @Test func emptyForNewClient() {
        let result = ClientInsights(jobs: [], services: Self.services, now: Self.now)
        #expect(result.visits == 0 && result.plan.isEmpty && result.lastVisit == nil)
    }
}

/// Erased clients and their cars: not offered for new bookings, no "—" plate shown.
@MainActor
struct ErasedClientTests {
    @Test func erasedClientRule() {
        #expect(AppStore.isErasedClient(Customer(fullName: "Pašalintas klientas", phone: "")))
        #expect(!AppStore.isErasedClient(Customer(fullName: "Band", phone: "")))
        #expect(!AppStore.isErasedClient(Customer(fullName: "Pašalintas klientas", phone: "+37060000000")))
    }

    @Test func dashIsNotAPlate() {
        #expect(!Vehicle.hasPlate("—"))
        #expect(!Vehicle.hasPlate("  "))
        #expect(Vehicle.hasPlate("ABC123"))
    }
}
