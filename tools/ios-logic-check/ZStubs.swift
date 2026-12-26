import Foundation

// ---- Stand-ins for what the real app gets from SwiftUI / Theme / Services.
// Signatures copied from the real files (AppStore.swift, StudioSync.swift,
// PushNotificationService.swift, Theme.swift). Behaviour is a small in-memory
// model so the shared NLU cases and Senis scenarios can actually run.

struct Color { static let clear = Color() }
enum Theme {
    static let success = Color(), warning = Color(), textSecondary = Color(), accent = Color()
    static let successFill = Color(), warningFill = Color(), accentFill = Color(), surfaceElevated = Color()
}

enum AppAppearance: String, Codable, CaseIterable, Sendable, Hashable { case system, light, dark }

struct SyncConfig: Codable, Hashable, Sendable { var url: String; var anonKey: String; var studioKey: String }
enum SyncPhase: String, Sendable { case off, idle, syncing, error, offline }

final class SyncEngine {
    var phase: SyncPhase = .off
    var lastError: String?
    var config: SyncConfig?
}

protocol PushNotificationService: Sendable {
    func deliver(title: String, body: String, category: String, after delay: TimeInterval) async
}
struct TestPush: PushNotificationService {
    func deliver(title: String, body: String, category: String, after delay: TimeInterval) async {}
}

struct SearchHit: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case job(UUID), customer(UUID) }
    let kind: Kind
    let title: String
    let subtitle: String
    var id: UUID { switch kind { case .job(let id), .customer(let id): return id } }
}

final class AppStore {
    var account: StaffMember?
    var jobs: [Job] = []
    var zones: [Zone] = Zones.defaultZones()
    var bays: [Bay] = Zones.defaultBays()
    func placeLabel(_ job: Job) -> String { Zones.placeLabel(zones: zones, bays: bays, job: job) }
    var bookableBays: [BayOption] { Zones.calendarBays(zones: zones, bays: bays).filter(\.bookable) }
    var customers: [Customer] = []
    var vehiclesList: [Vehicle] = []
    var leads: [Lead] = []
    var services: [ServiceItem] = []
    var payments: [Payment] = []
    var inventory: [InventoryItem] = []
    var movements: [StockMovement] = []
    var shifts: [ShiftRecord] = []
    var staff: [StaffMember] = []
    var dataRequests: [DataRequest] = []
    var senis: [SenisRecord] = []
    var settings = AppSettings()
    var studioProfile = StudioProfile()
    var isLocked = false
    let sync = SyncEngine()
    let pushService: PushNotificationService = TestPush()
    var notifications: [(String, String)] = []
    var audit: [String] = []

    var role: StaffRole { account?.role ?? .master }
    func can(_ permission: Permission) -> Bool {
        switch role {
        case .manager: return true
        case .reception: return permission != .staffManage
        case .master: return [.ordersRead, .ordersCheckIn, .clientsRead, .inventoryRead, .pricesRead, .teamRead].contains(permission)
        }
    }

    func jobs(on date: Date) -> [Job] { jobs.filter { Calendar.current.isDate($0.start, inSameDayAs: date) } }
    func job(id: UUID) -> Job? { jobs.first { $0.id == id } }
    var jobsInStudio: [Job] { jobs.filter { $0.status.isInStudio && $0.status != .ready } }
    var readyJobs: [Job] { jobs.filter { $0.status == .ready } }
    var debtJobs: [Job] { jobs.filter { $0.status == .done && dueAmount($0) > 0 } }
    func payments(for jobID: UUID) -> [Payment] { payments.filter { $0.jobID == jobID } }
    func paidAmount(_ job: Job) -> Int { payments(for: job.id).filter { $0.status == .paid }.reduce(0) { $0 + $1.amount } }
    func dueAmount(_ job: Job) -> Int { max(job.total - paidAmount(job), 0) }
    var totalDebt: Int { debtJobs.reduce(0) { $0 + dueAmount($1) } }
    func clientBalance(_ customerID: UUID) -> Int { 0 }
    func revenue(from startDate: Date, to endDate: Date) -> Int { payments.filter { $0.date >= startDate && $0.date <= endDate }.reduce(0) { $0 + $1.amount } }
    var todayRevenue: Int { 0 }
    var revenueThisMonth: Int { 0 }
    func jobsCompleted(from startDate: Date, to endDate: Date) -> [Job] { jobs.filter { ($0.completedAt ?? .distantPast) >= startDate && ($0.completedAt ?? .distantFuture) <= endDate } }
    func search(_ query: String) -> [SearchHit] { [] }
    func addJob(_ job: Job) { jobs.append(job) }
    func updateJob(_ job: Job) { if let i = jobs.firstIndex(where: { $0.id == job.id }) { jobs[i] = job } }
    func setStatus(jobID: UUID, status: JobStatus) { if let i = jobs.firstIndex(where: { $0.id == jobID }) { jobs[i].status = status } }
    func updateNotes(jobID: UUID, notes: String) { if let i = jobs.firstIndex(where: { $0.id == jobID }) { jobs[i].notes = notes } }
    func completeWork(jobID: UUID) { setStatus(jobID: jobID, status: .ready) }
    func handOver(jobID: UUID, receivedBy name: String, finishFirst: Bool = false) { setStatus(jobID: jobID, status: .done) }
    func reopenJob(jobID: UUID) { setStatus(jobID: jobID, status: .inProgress) }
    @discardableResult func addPayment(jobID: UUID, amount: Int, method: PaymentMethod, note: String) throws -> Payment {
        let p = Payment(jobID: jobID, amount: amount, method: method, note: note); payments.append(p); return p
    }
    func issueInvoice(jobID: UUID, sentTo email: String) -> InvoiceRecord? { nil }
    func customer(id: UUID) -> Customer? { customers.first { $0.id == id } }
    func vehicles(for customerID: UUID) -> [Vehicle] { vehiclesList.filter { $0.customerID == customerID } }
    @discardableResult func addVehicle(_ vehicle: Vehicle) -> Vehicle { vehiclesList.append(vehicle); return vehicle }
    func jobs(forCustomer customerID: UUID) -> [Job] { jobs.filter { $0.clientID == customerID } }
    func findOrCreateCustomer(name: String, phone: String) -> Customer { let c = Customer(fullName: name, phone: phone); customers.append(c); return c }
    var openLeads: [Lead] { leads.filter { !$0.isConverted } }
    var leadsAwaitingCallback: [Lead] { openLeads.filter { $0.callbackAt != nil } }
    func addLead(_ lead: Lead) { leads.append(lead) }
    var lowStockItems: [InventoryItem] { inventory.filter(\.isLow) }
    func reorderLowStock() -> [SupplierOrder] { [] }
    func restock(itemID: UUID, quantity: Double, reason: String) {}
    var isOnShift: Bool { false }
    var shiftSeconds: Int { 0 }
    enum ShiftPeriod { case day, week, month }
    func shiftSeconds(for staffID: UUID, period: ShiftPeriod) -> Int { 0 }
    func startShift() {}
    func endShift() {}
    func topServices(limit: Int = 5) -> [(name: String, count: Int, revenue: Int)] { [] }
    func setAppearance(_ appearance: AppAppearance) {}
    func setLanguage(_ language: AppLanguage) {}
    func syncNow() {}
    func pushNotification(kind: NotificationKind, title: String, message: String) { notifications.append((title, message)) }
    func addSenis(_ record: SenisRecord) { senis.removeAll { $0.id == record.id }; senis.insert(record, at: 0); if record.kind != "chat" { audit.append("add \(record.kind)") } }
    func updateSenis(_ record: SenisRecord) { if let i = senis.firstIndex(where: { $0.id == record.id }) { senis[i] = record; if record.kind != "chat" { audit.append("update \(record.kind)") } } }
    func removeSenis(id: String) { senis.removeAll { $0.id == id }; audit.append("remove") }
}
