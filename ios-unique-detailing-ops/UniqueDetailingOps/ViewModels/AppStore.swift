import Foundation
import SwiftUI

/// A hit of the front-desk global search: by plate, phone or name — the fastest
/// way to greet a client who just drove in.
nonisolated struct SearchHit: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case job(UUID)
        case customer(UUID)

        var idValue: UUID {
            switch self {
            case .job(let id), .customer(let id): return id
            }
        }
    }

    let kind: Kind
    let title: String
    let subtitle: String

    var id: UUID { kind.idValue }

    var symbol: String {
        switch kind {
        case .job: return "car.fill"
        case .customer: return "person.fill"
        }
    }
}

/// Single source of truth for orders, clients, warehouse, shifts and the
/// signed-in account. All mutations persist to disk immediately so the
/// studio's state survives relaunch.
@Observable
final class AppStore {
    private(set) var jobs: [Job] = []
    private(set) var inventory: [InventoryItem] = []
    private(set) var movements: [StockMovement] = []
    private(set) var notifications: [AppNotification] = []
    private(set) var shifts: [ShiftRecord] = []
    private(set) var customers: [Customer] = []
    private(set) var vehicles: [Vehicle] = []
    private(set) var leads: [Lead] = []
    private(set) var services: [ServiceItem] = []
    /// Operational structure (Zona → Boksas), edited in Studio → Zones and bays.
    private(set) var zones: [Zone] = []
    private(set) var bays: [Bay] = []
    /// Passkeys of the studio (public keys only), see Models/Passkey.swift.
    private(set) var passkeys: [PasskeyRecord] = []
    /// Studio offers (synced `offers`, edited on web/desktop → Studio → Offers).
    private(set) var offers: [Offer] = []
    /// End-of-day cash closings (append-only).
    private(set) var cashClosings: [CashClosing] = []
    private(set) var payments: [Payment] = []
    private(set) var invoiceCounter: Int = 4100
    private(set) var account: StaffMember?

    /// The studio's staff directory. Editable by the manager, persisted with
    /// the rest of the data; passwords live separately in the Keychain.
    private(set) var staff: [StaffMember] = []

    /// The studio's own name and legal requisites. Entered by the owner rather
    /// than compiled in, because only the studio knows them — documents and the
    /// privacy screens read from here.
    private(set) var studioProfile: StudioProfile = StudioProfile()

    // MARK: Security, privacy and audit state

    private(set) var auditEvents: [AuditEvent] = []
    private(set) var consents: [ConsentRecord] = []
    private(set) var sessions: [SessionRecord] = []
    private(set) var settings: AppSettings = AppSettings()
    private(set) var dataRequests: [DataRequest] = []
    /// Senis's tasks, reminders, notes, decisions, issues and conversation.
    private(set) var senis: [SenisRecord] = []
    private(set) var currentSessionID: UUID?
    private(set) var failedSignInAttempts: Int = 0
    private(set) var lockoutUntil: Date?
    /// True while the app is covered by the lock screen (Face ID / quick code).
    var isLocked: Bool = false
    /// Why the app last signed out on its own, shown once on the sign-in screen.
    private(set) var lastSignOutNotice: String?
    /// The quick-unlock code of the signed-in person on this device (hash only).
    private(set) var passcode: AppPasscode?
    private(set) var failedPasscodeAttempts: Int = 0
    /// Offer to create the quick code once after a sign-in.
    var needsPasscodeSetup: Bool = false
    /// When the app went to the background, to lock it after a short absence.
    private var backgroundedAt: Date?

    /// True while the signed-in person still uses a password a manager issued
    /// for them. They can sign in, but nothing else until they replace it.
    private(set) var requiresPasswordChange: Bool = false

    /// Live one-time code awaiting confirmation, if any. Stored as a hash.
    private(set) var pendingCode: OneTimeCode?
    /// Outside production the issued code is surfaced, because a simulator has
    /// no way to receive an SMS. Never populated in a production build.
    private(set) var visibleTestCode: String?

    /// Swappable integrations — the app never hard-codes a vendor.
    let paymentProvider: PaymentProvider = CashDeskProvider()
    let mailTransport: MessageTransport = SystemMailTransport()
    let backend: OperationsBackend = OnDeviceBackend()
    let smsService: FailoverSMSService = .standard
    let pushService: PushNotificationService = LocalNotificationService()
    let analyticsSink = InMemoryAnalyticsSink()

    /// Guards every abusable action. Mirrored by the API gateway in version 2.
    let rateLimiter = RateLimiter()

    private var analytics: Analytics { Analytics(sink: analyticsSink) }

    /// Which build this is. Production never loads demonstration data.
    let environment: AppEnvironment = .current

    /// Version of the legal documents currently shipped in the app.
    static let policyVersion: String = "1.0"

    /// Drives per-second timer readouts without every view owning its own clock.
    var tick: Date = Date()

    let store: LocalStore
    let secureStore: SecureStore
    /// Password verification. Never returns or logs a password.
    let credentials: CredentialStore
    /// Keeps this device in step with the studio's other devices.
    let sync: SyncEngine
    let codec: WireCodec

    /// A store backed by throwaway storage, so tests and previews never read or
    /// write the studio's real data. It carries the demonstration team and data
    /// (in memory only) so tests and previews have something to work with; a real
    /// install never does.
    static func ephemeral() -> AppStore {
        AppStore(store: .ephemeral(), secureStore: .ephemeral(), demoData: true)
    }

    init(store: LocalStore = .shared, secureStore: SecureStore = .shared, demoData: Bool = AppEnvironment.current.usesDemoData) {
        self.store = store
        self.secureStore = secureStore
        self.credentials = CredentialStore(secureStore: secureStore)
        self.sync = SyncEngine(store: store, secureStore: secureStore)
        self.codec = WireCodec(store: store)

        // Demonstration data exists in development and staging only. A
        // production build starts empty — a real studio must never find
        // invented clients and payments in its books.
        let demo = demoData

        // The staff directory is real data, not a constant: the studio hires and
        // people leave. A production install starts empty and asks the owner to
        // create the first account.
        staff = store.load([StaffMember].self, key: "staff") ?? (demo ? Self.demoStaff : [])

        inventory = store.load([InventoryItem].self, key: "inventory") ?? (demo ? SeedData.inventory : [])
        customers = store.load([Customer].self, key: "customers") ?? (demo ? SeedData.customers : [])
        vehicles = store.load([Vehicle].self, key: "vehicles") ?? (demo ? SeedData.vehicles : [])
        leads = store.load([Lead].self, key: "leads") ?? (demo ? SeedData.leads : [])
        // The price list is the studio's own catalogue, not demo data: it ships
        // in every build so the first order can be created immediately.
        services = store.load([ServiceItem].self, key: "services") ?? SeedData.services
        zones = store.load([Zone].self, key: "zones") ?? []
        bays = store.load([Bay].self, key: "bays") ?? []
        passkeys = store.load([PasskeyRecord].self, key: "passkeys") ?? []
        offers = store.load([Offer].self, key: "offers") ?? []
        cashClosings = store.load([CashClosing].self, key: "cashClosings") ?? []
        payments = store.load([Payment].self, key: "payments") ?? (demo ? SeedData.payments : [])
        jobs = store.load([Job].self, key: "jobs") ?? (demo ? SeedData.jobs(inventory: inventory) : [])
        movements = store.load([StockMovement].self, key: "movements") ?? []
        shifts = store.load([ShiftRecord].self, key: "shifts") ?? (demo ? SeedData.shifts(staff: staff) : [])
        notifications = store.load([AppNotification].self, key: "notifications")
            ?? (demo ? Self.seedNotifications() : [])
        invoiceCounter = store.load(Int.self, key: "invoiceCounter") ?? 4100

        auditEvents = store.load([AuditEvent].self, key: "audit") ?? []
        consents = store.load([ConsentRecord].self, key: "consents") ?? []
        sessions = store.load([SessionRecord].self, key: "sessions") ?? []
        settings = store.load(AppSettings.self, key: "settings") ?? AppSettings()
        dataRequests = store.load([DataRequest].self, key: "dataRequests") ?? []
        senis = store.load([SenisRecord].self, key: "senis") ?? []
        studioProfile = store.load(StudioProfile.self, key: "studioProfile") ?? StudioProfile()
        L10n.setLanguage(settings.language)

        // Demonstration accounts get their demo password once, so development
        // and TestFlight behave exactly like production: the same verification
        // path, never a bypass.
        if demo, credentials.isEmpty {
            for member in staff {
                credentials.set(email: member.email, password: Self.demoPassword)
            }
        }

        // The signed-in account lives in the Keychain, never in a plain file.
        account = secureStore.load(StaffMember.self, key: "account")
        if account == nil, let legacy = store.load(StaffMember.self, key: "account") {
            account = legacy
            secureStore.save(legacy, key: "account")
            try? FileManager.default.removeItem(at: store.url(for: "account"))
        }
        passcode = secureStore.load(AppPasscode.self, key: "appPasscode").flatMap { $0.email == account?.email.lowercased() ? $0 : nil }
        isLocked = lockRequired && account != nil
        lastSignOutNotice = store.load(String.self, key: "signOutNotice")
        // The account in the Keychain means the person never pressed Sign out:
        // they stay signed in. Only a month away or a session ended on purpose
        // (from another device or by a manager) asks for the password again.
        restoreSession()

        purgeExpiredAudit()
        refreshStockAlerts()
        analytics.track(.appOpened, isAllowed: hasConsent(.analytics))

        registerSync()
        sync.start()
    }

    // MARK: - Account & roles

    var isSignedIn: Bool { account != nil }

    var role: StaffRole { account?.role ?? .master }

    /// Single place where access is decided. Views ask for a capability, never
    /// for a role, so the same rules can be mirrored by a server later.
    func can(_ permission: Permission) -> Bool {
        role.can(permission)
    }

    /// Seconds left of the brute-force lockout, zero when sign-in is allowed.
    var lockoutRemaining: Int {
        guard let lockoutUntil else { return 0 }
        return max(Int(lockoutUntil.timeIntervalSince(tick)), 0)
    }

    /// True when this device has no staff accounts yet: the very first launch
    /// of a production install, where the owner creates their own account.
    var needsOwnerSetup: Bool {
        staff.filter(\.isActive).isEmpty || credentials.isEmpty
    }

    /// Creates the studio's first account — always a manager — and signs them in.
    /// Available only while the directory is empty, so it can never be used to
    /// quietly grant a second owner later.
    func createOwnerAccount(
        fullName: String,
        email: String,
        password: String,
        deviceName: String
    ) throws {
        guard needsOwnerSetup else { throw AuthError.setupAlreadyDone }

        let name = try Validator.text(fullName, field: L10n.t("Vardas ir pavardė", "Full name", "Имя и фамилия"))
        let address = try Validator.email(email)
        _ = try Validator.password(password, email: address)

        let owner = StaffMember(
            fullName: name,
            email: address,
            role: .manager,
            initials: Self.initials(from: name)
        )
        guard credentials.set(email: address, password: password) else {
            throw AuthError.credentialStorageFailed
        }

        staff.removeAll { $0.email == address }
        staff.append(owner)
        persistStaff()

        try signIn(email: address, password: password, deviceName: deviceName)
    }

    /// Signs a staff member in by e-mail. The password is verified against a
    /// PBKDF2 hash kept in the Keychain; repeated failures lock the form.
    /// The account is stored in the Keychain, the password never is.
    func signIn(email: String, password: String, deviceName: String) throws {
        if let lockoutUntil, lockoutUntil > Date() {
            throw AuthError.temporarilyLocked(Int(lockoutUntil.timeIntervalSinceNow))
        }

        let trimmed: String
        do {
            trimmed = try Validator.email(email)
        } catch {
            throw AuthError.invalidEmail
        }
        guard !password.isEmpty else {
            throw AuthError.invalidCredentials
        }

        // Sliding-window limit on top of the lockout: five attempts a minute
        // per address, whatever the outcome.
        guard rateLimiter.allow("signin:\(trimmed)", rule: .signIn) else {
            let wait = rateLimiter.retryAfter("signin:\(trimmed)", rule: .signIn)
            lockoutUntil = Date().addingTimeInterval(TimeInterval(wait))
            throw AuthError.temporarilyLocked(wait)
        }

        // One indistinguishable answer covers "no such account", "this person
        // left" and "wrong password" — the form must not confirm which
        // addresses exist in the studio.
        let member = staff.first { $0.email == trimmed && $0.isActive }
        let credential = credentials.verify(email: trimmed, password: password)
        guard let member, let credential else {
            registerFailedSignIn(email: trimmed)
            throw AuthError.invalidCredentials
        }

        rateLimiter.reset("signin:\(trimmed)")
        completeSignIn(member, mustChangePassword: credential.mustChangePassword, deviceName: deviceName, method: "")
        // Server session: lets the server apply this person's role (background, offline-safe).
        Task { [sync] in await sync.signInOnServer(email: trimmed, password: password) }
    }

    /// What every successful sign-in does (password or passkey).
    private func completeSignIn(_ member: StaffMember, mustChangePassword: Bool, deviceName: String, method: String) {
        failedSignInAttempts = 0
        lockoutUntil = nil
        account = member
        requiresPasswordChange = mustChangePassword
        secureStore.save(member, key: "account")

        let session = SessionRecord(
            accountEmail: member.email,
            deviceName: deviceName,
            platform: "iOS",
            appVersion: Self.appVersion
        )
        sessions.insert(session, at: 0)
        currentSessionID = session.id
        isLocked = false
        failedPasscodeAttempts = 0
        if passcode?.email != member.email.lowercased() {
            passcode = nil
            secureStore.delete(key: "appPasscode")
        }
        needsPasscodeSetup = passcode == nil && !(store.load(Bool.self, key: "passcodeDeclined-\(member.email.lowercased())") ?? false)
        persistSecurity()
        logAudit(.signIn, object: member.fullName, details: "\(member.role.title) · \(deviceName)\(method.isEmpty ? "" : " · \(method)")")
        ensureStructure()
        analytics.track(.signInSuccess, screen: "sign_in", role: member.role, isAllowed: hasConsent(.analytics))
        pushNotification(
            kind: .security,
            title: L10n.t("Naujas prisijungimas prie paskyros", "New sign-in", "Новый вход в аккаунт"),
            message: "\(deviceName) · \(Formatters.historyDate(Date()))"
        )
    }

    private func registerFailedSignIn(email: String) {
        failedSignInAttempts += 1
        if failedSignInAttempts >= 5 {
            lockoutUntil = Date().addingTimeInterval(60)
            failedSignInAttempts = 0
        }
        // Only a masked address is recorded — never the password that was
        // tried, and never the address in full.
        logAuditAs(
            name: Validator.maskEmail(email),
            role: .master,
            action: .signInFailed,
            object: Validator.maskEmail(email),
            details: L10n.t("Neteisingi prisijungimo duomenys", "Invalid credentials", "Неверные учётные данные")
        )
        analytics.track(.signInFailed, screen: "sign_in", isAllowed: hasConsent(.analytics))
    }

    /// Closes sessions that ran out of time or went idle, without touching the
    /// ones a person deliberately revoked.
    private func sameEmail(_ a: String, _ b: String?) -> Bool {
        guard let b else { return false }
        return a.lowercased() == b.lowercased()
    }

    /// Picks up this person's session on launch or on return. Sessions closed
    /// by the clock under older builds (12 hours, 30 minutes idle) are
    /// reopened if the sign-in is under 30 days old; a revoked one is not.
    private func restoreSession() {
        guard let account else { currentSessionID = nil; return }
        let mine = sessions.indices
            .filter { sameEmail(sessions[$0].accountEmail, account.email) }
            .sorted { sessions[$0].startedAt > sessions[$1].startedAt }
        if let index = mine.first(where: { sessions[$0].revokedAt == nil && !sessions[$0].isExpired }) {
            currentSessionID = sessions[index].id
            return
        }
        if let latest = mine.first {
            let session = sessions[latest]
            if session.endReason == .revoked || session.endReason == .signedOut {
                signOutSilently(reason: .revoked)
                return
            }
            if Date().timeIntervalSince(session.lastActiveAt) > SessionRecord.lifetime {
                signOutSilently(reason: .expired)
                return
            }
            // Closed by an old timer: reopen it.
            sessions[latest].revokedAt = nil
            sessions[latest].endReason = nil
            sessions[latest].expiresAt = Date().addingTimeInterval(SessionRecord.lifetime)
            currentSessionID = sessions[latest].id
            persistSecurity()
            return
        }
        // No record at all (cleared storage, restored backup): start one.
        let session = SessionRecord(accountEmail: account.email, deviceName: "iPhone", platform: "iOS", appVersion: Self.appVersion)
        sessions.insert(session, at: 0)
        currentSessionID = session.id
        persistSecurity()
    }

    private func closeStaleSessions() {
        var changed = false
        for index in sessions.indices where sessions[index].revokedAt == nil {
            if sessions[index].isExpired {
                sessions[index].revokedAt = sessions[index].expiresAt
                sessions[index].endReason = .expired
                changed = true
            }
        }
        if let currentSessionID, !sessions.contains(where: { $0.id == currentSessionID && $0.isActive }) {
            self.currentSessionID = nil
        }
        if changed {
            persistSecurity()
        }
    }

    /// Ends the session without an audit line for a deliberate sign-out — used
    /// when the clock, not the person, closed it.
    private func signOutSilently(reason: SessionEndReason) {
        setSignOutNotice(reason == .revoked
            ? L10n.t("Sesija užbaigta kitame įrenginyje arba vadovo.", "Your session was ended on another device or by a manager.", "Сессия завершена на другом устройстве или руководителем.")
            : L10n.t("Praėjo 30 dienų — prisijunkite iš naujo.", "30 days have passed — please sign in again.", "Прошло 30 дней — войдите снова."))
        if let account {
            logAudit(
                .signOut,
                object: account.fullName,
                details: reason.title
            )
        }
        currentSessionID = nil
        account = nil
        sync.clearUserSession()
        isLocked = false
        pendingCode = nil
        visibleTestCode = nil
        clearPasscode()
        secureStore.delete(key: "account")
        persistSecurity()
    }

    func signOut() {
        if let account {
            logAudit(.signOut, object: account.fullName)
        }
        if let currentSessionID, let index = sessions.firstIndex(where: { $0.id == currentSessionID }) {
            sessions[index].revokedAt = Date()
            sessions[index].endReason = .signedOut
        }
        currentSessionID = nil
        account = nil
        isLocked = false
        pendingCode = nil
        visibleTestCode = nil
        clearPasscode()
        secureStore.delete(key: "account")
        try? FileManager.default.removeItem(at: store.url(for: "account"))
        persistSecurity()
    }

    /// Marks the current session as alive, slides its 30-day lifetime and
    /// rotates the short-lived token when due. Called every time the app
    /// returns to the front.
    func touchSession() {
        closeStaleSessions()
        if currentSessionID == nil, account != nil { restoreSession() }
        guard let currentSessionID,
              let index = sessions.firstIndex(where: { $0.id == currentSessionID }) else { return }
        if sessions[index].needsRotation {
            sessions[index].rotationCount += 1
        }
        if lockRequired && sessions[index].isIdleTimedOut { isLocked = true }
        sessions[index].lastActiveAt = Date()
        sessions[index].expiresAt = Date().addingTimeInterval(SessionRecord.lifetime)
        persistSecurity()
    }

    // MARK: - Quick unlock (Face ID / 6-digit code)

    /// The app locks when the person set a quick code or turned on Face ID.
    var lockRequired: Bool { passcode != nil || settings.isAppLockEnabled }
    var hasPasscode: Bool { passcode != nil }

    func appDidEnterBackground() {
        backgroundedAt = Date()
    }

    /// Back after more than a minute away: lock, like a banking app. A quick
    /// glance at another app does not ask for the code again.
    func appDidBecomeActive() {
        if let backgroundedAt, lockRequired, account != nil, Date().timeIntervalSince(backgroundedAt) > 60 {
            isLocked = true
        }
        backgroundedAt = nil
        touchSession()
        runAutomaticBackupIfDue()
    }

    // MARK: - Automatic backups

    /// When the last automatic copy was made on this device.
    var lastAutomaticBackupAt: Date? {
        _ = backupTick
        return UserDefaults.standard.object(forKey: "lastAutomaticBackupAt") as? Date
    }
    /// Bumped after a copy so the status panel re-reads the date.
    private(set) var backupTick = 0

    private static var automaticBackupFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Backups", isDirectory: true)
    }

    /// Once a day, a full copy of the studio's data is written into the app's
    /// protected storage (newest 7 kept). It travels with the iPhone's own
    /// iCloud/computer backup; the studio server holds a second copy when sync
    /// is on. Only people allowed to export data trigger it.
    func runAutomaticBackupIfDue(force: Bool = false) {
        guard account != nil, can(.dataExport) else { return }
        if !force, let last = lastAutomaticBackupAt, Date().timeIntervalSince(last) < 86_400 { return }
        do {
            let source = try createBackup(logged: false)
            let folder = Self.automaticBackupFolder
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appendingPathComponent(source.lastPathComponent)
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.moveItem(at: source, to: target)
            try (target as NSURL).setResourceValue(FileProtectionType.completeUntilFirstUserAuthentication, forKey: .fileProtectionKey)
            let copies = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent > $1.lastPathComponent }
            for old in copies.dropFirst(7) { try? FileManager.default.removeItem(at: old) }
            UserDefaults.standard.set(Date(), forKey: "lastAutomaticBackupAt")
            backupTick &+= 1
        } catch {
            // A failed copy is retried at the next launch; nothing is lost.
        }
    }

    func setPasscode(_ code: String, confirmation: String) throws {
        guard let account else { throw OperationError.notAllowed }
        if let problem = AppPasscode.problem(code) { throw problem }
        guard code == confirmation else { throw AppPasscode.Problem.mismatch }
        let record = AppPasscode.make(code, email: account.email)
        secureStore.save(record, key: "appPasscode")
        passcode = record
        failedPasscodeAttempts = 0
        needsPasscodeSetup = false
        logAudit(.appLockChanged, details: L10n.t("Nustatytas greito atrakinimo kodas", "Quick-unlock code set", "Установлен код быстрой разблокировки"))
    }

    func removePasscode() {
        guard passcode != nil else { return }
        clearPasscode()
        logAudit(.appLockChanged, details: L10n.t("Greito atrakinimo kodas pašalintas", "Quick-unlock code removed", "Код быстрой разблокировки удалён"))
    }

    /// The person chose not to create a code now; do not ask on every sign-in.
    func declinePasscode() {
        needsPasscodeSetup = false
        if let email = account?.email.lowercased() { store.save(true, key: "passcodeDeclined-\(email)") }
    }

    /// Unlocks with the code. Five wrong codes in a row end the session, so a
    /// lost phone falls back to the full e-mail and password.
    @discardableResult
    func unlock(passcode code: String) -> Bool {
        guard let passcode else { return false }
        if passcode.matches(code) {
            failedPasscodeAttempts = 0
            isLocked = false
            touchSession()
            return true
        }
        failedPasscodeAttempts += 1
        if failedPasscodeAttempts >= AppPasscode.maxAttempts {
            setSignOutNotice(L10n.t("5 neteisingi kodai — prisijunkite slaptažodžiu.", "5 wrong codes — sign in with your password.", "5 неверных кодов — войдите с паролем."))
            logAudit(.signInFailed, object: account?.fullName ?? "", details: L10n.t("5 neteisingi kodai — atsijungta", "5 wrong codes — signed out", "5 неверных кодов — выход"))
            signOut()
        }
        return false
    }

    func unlockWithBiometrics() {
        failedPasscodeAttempts = 0
        isLocked = false
        touchSession()
    }

    private func setSignOutNotice(_ text: String) {
        lastSignOutNotice = text
        store.save(text, key: "signOutNotice")
    }

    func clearSignOutNotice() {
        lastSignOutNotice = nil
        try? FileManager.default.removeItem(at: store.url(for: "signOutNotice"))
    }

    private func clearPasscode() {
        passcode = nil
        failedPasscodeAttempts = 0
        needsPasscodeSetup = false
        secureStore.delete(key: "appPasscode")
    }

    var accountSessions: [SessionRecord] {
        sessions
            .filter { $0.accountEmail == account?.email }
            .sorted { $0.lastActiveAt > $1.lastActiveAt }
    }

    /// Ends a session. Revoking the current device signs the person out.
    func revokeSession(id: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        sessions[index].revokedAt = Date()
        sessions[index].endReason = .revoked
        logAudit(.sessionRevoked, object: sessions[index].deviceName)
        persistSecurity()
        if id == currentSessionID {
            signOut()
        }
    }

    // MARK: - Step-up confirmation (one-time code)

    /// Seconds left before another code may be requested.
    var codeResendCooldown: Int {
        rateLimiter.retryAfter("otp:\(account?.email ?? "")", rule: .otpRequest)
    }

    /// Issues a one-time code for a dangerous action. The code is stored as a
    /// salted hash; the plain value goes straight to the SMS gateway.
    ///
    /// Outside production no gateway is reachable, so the code is shown on
    /// screen — an honest fallback instead of a form that silently never works.
    func requestConfirmationCode(purpose: String) throws {
        let key = "otp:\(account?.email ?? "")"
        guard rateLimiter.allow(key, rule: .otpRequest) else {
            throw OTPError.cooldown(seconds: rateLimiter.retryAfter(key, rule: .otpRequest))
        }

        let recipient = account?.email ?? ""
        let issued = OneTimeCode.issue(purpose: purpose, recipient: recipient)
        pendingCode = issued.record

        let message = SMSMessage(
            phone: recipient,
            text: L10n.t(
                "Patvirtinimo kodas: \(issued.plainCode). Niekam jo nesakykite.", "Confirmation code: \(issued.plainCode). Do not share it.", "Код подтверждения: \(issued.plainCode). Никому его не сообщайте."
            ),
            idempotencyKey: "\(purpose)-\(issued.record.createdAt.timeIntervalSince1970)"
        )
        let receipt = try? smsService.send(message)

        visibleTestCode = environment.revealsOTPForTesting ? issued.plainCode : nil
        // The code itself is never written to the journal — only the fact.
        logAudit(
            .codeRequested,
            object: purpose,
            details: receipt?.providerName ?? L10n.t("Pristatymas nepasiekiamas", "Delivery unavailable", "Доставка недоступна")
        )
    }

    /// Checks a code. Wrong attempts are counted and the code dies after five.
    func confirmCode(_ candidate: String) throws {
        guard var code = pendingCode else { throw OTPError.notRequested }
        guard !code.isExpired else {
            pendingCode = nil
            visibleTestCode = nil
            throw OTPError.expired
        }
        let key = "otpverify:\(code.codeHash.prefix(12))"
        guard rateLimiter.allow(key, rule: .otpVerify) else {
            pendingCode = nil
            visibleTestCode = nil
            throw OTPError.tooManyAttempts
        }
        guard code.attempts < OneTimeCode.maxAttempts else {
            pendingCode = nil
            visibleTestCode = nil
            throw OTPError.tooManyAttempts
        }

        guard code.matches(candidate) else {
            code.attempts += 1
            pendingCode = code
            let remaining = OneTimeCode.maxAttempts - code.attempts
            if remaining <= 0 {
                pendingCode = nil
                visibleTestCode = nil
                throw OTPError.tooManyAttempts
            }
            throw OTPError.incorrect(remaining: remaining)
        }

        code.isConsumed = true
        pendingCode = nil
        visibleTestCode = nil
        rateLimiter.reset(key)
        logAudit(.codeConfirmed, object: code.purpose)
    }

    func cancelConfirmationCode() {
        pendingCode = nil
        visibleTestCode = nil
    }

    enum AuthError: LocalizedError {
        case invalidEmail
        case invalidCredentials
        case temporarilyLocked(Int)
        case setupAlreadyDone
        case credentialStorageFailed
        case currentPasswordWrong
        case passwordReused

        var errorDescription: String? {
            switch self {
            case .invalidEmail:
                return L10n.t(
                    "Įveskite teisingą darbo el. paštą", "Enter a valid work e-mail", "Введите корректный рабочий e-mail"
                )
            case .invalidCredentials:
                // Deliberately the same answer for a wrong password and an
                // address that does not exist.
                return L10n.t(
                    "Neteisingas el. paštas arba slaptažodis", "Wrong e-mail or password", "Неверный e-mail или пароль"
                )
            case .temporarilyLocked(let seconds):
                return L10n.t(
                    "Per daug bandymų. Pakartokite po \(max(seconds, 1)) s", "Too many attempts. Try again in \(max(seconds, 1)) s", "Слишком много попыток. Повторите через \(max(seconds, 1)) сек"
                )
            case .setupAlreadyDone:
                return L10n.t(
                    "Studijos paskyra jau sukurta", "The studio account already exists", "Аккаунт студии уже создан"
                )
            case .credentialStorageFailed:
                return L10n.t(
                    "Nepavyko išsaugoti slaptažodžio. Paleiskite programėlę iš naujo", "The password could not be saved. Restart the app", "Не удалось сохранить пароль. Перезапустите приложение"
                )
            case .currentPasswordWrong:
                return L10n.t("Dabartinis slaptažodis įvestas neteisingai", "The current password is wrong", "Текущий пароль введён неверно")
            case .passwordReused:
                return L10n.t(
                    "Naujas slaptažodis turi skirtis nuo seno", "The new password must differ from the old one", "Новый пароль должен отличаться от старого"
                )
            }
        }
    }

    /// Errors any operation can raise. Messages are written for the person at
    /// the counter — no internals, no codes, no stack traces.
    enum OperationError: LocalizedError {
        case notAllowed
        case notFound
        case invalidAmount
        case amountExceedsBalance
        case paymentFailed
        case alreadyRefunded
        case tooManyRequests(Int)
        case exportFailed
        case offline
        case lastManager

        var errorDescription: String? {
            switch self {
            case .notAllowed:
                return L10n.t(
                    "Jūsų rolė neturi prieigos prie šio veiksmo", "Your role does not have access to this action", "У вашей роли нет доступа к этому действию"
                )
            case .notFound:
                return L10n.t("Įrašas nerastas", "Record not found", "Запись не найдена")
            case .invalidAmount:
                return L10n.t("Įveskite sumą, didesnę už nulį", "Enter an amount greater than zero", "Введите сумму больше нуля")
            case .amountExceedsBalance:
                return L10n.t("Suma didesnė už užsakymo likutį", "The amount exceeds the order balance", "Сумма больше остатка по заказу")
            case .paymentFailed:
                return L10n.t(
                    "Nepavyko atlikti mokėjimo. Bandykite dar kartą", "The payment could not be completed. Please try again", "Не удалось провести оплату. Попробуйте ещё раз"
                )
            case .alreadyRefunded:
                return L10n.t(
                    "Už šį mokėjimą grąžinimas jau atliktas", "This payment has already been refunded", "По этому платежу уже сделан возврат"
                )
            case .tooManyRequests(let seconds):
                return L10n.t(
                    "Per dažnai. Pakartokite po \(max(seconds / 60, 1)) min.", "Too many requests. Try again in \(max(seconds / 60, 1)) min", "Слишком часто. Повторите через \(max(seconds / 60, 1)) мин"
                )
            case .exportFailed:
                return L10n.t(
                    "Nepavyko paruošti eksporto", "The export could not be prepared", "Не удалось подготовить выгрузку"
                )
            case .offline:
                return L10n.t(
                    "Nėra ryšio. Duomenys išsaugoti įrenginyje", "No connection. Your data is saved on the device", "Нет подключения. Данные сохранены на устройстве"
                )
            case .lastManager:
                return L10n.t(
                    "Tai vienintelis vadovas — studija negali likti be jo", "This is the only manager — the studio cannot be left without one", "Это единственный руководитель — студия не может остаться без него"
                )
            }
        }
    }

    static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    // MARK: - Derived order collections

    func jobs(on date: Date) -> [Job] {
        let calendar = Calendar.current
        return jobs
            .filter { $0.occurs(on: date, calendar: calendar) }
            .sorted { $0.start < $1.start }
    }

    var todayJobs: [Job] { jobs(on: Date()) }

    var todayRemaining: Int {
        todayJobs.filter { $0.status != .done }.count
    }

    func job(id: UUID) -> Job? {
        jobs.first { $0.id == id }
    }

    /// Orders currently in the studio (accepted but not handed over).
    var jobsInStudio: [Job] {
        jobs.filter { $0.status.isInStudio }
    }

    /// Orders ready for handover.
    var readyJobs: [Job] {
        jobs.filter { $0.status == .ready }
    }

    /// Cars handed over without full payment — the same rule as Android and web.
    var debtJobs: [Job] {
        jobs.filter { job in
            guard job.status == .done else { return false }
            return dueAmount(job) > 0
        }
    }

    // MARK: - Money

    func payments(for jobID: UUID) -> [Payment] {
        payments.filter { $0.jobID == jobID }.sorted { $0.date < $1.date }
    }

    /// Only settled money counts towards a balance; refunds carry a negative
    /// amount and therefore subtract themselves.
    func paidAmount(_ job: Job) -> Int {
        payments.reduce(0) { total, payment in
            guard payment.jobID == job.id else { return total }
            guard payment.status.countsTowardsBalance || payment.isRefund else { return total }
            return total + payment.amount
        }
    }

    func dueAmount(_ job: Job) -> Int {
        max(job.total - paidAmount(job), 0)
    }

    var totalDebt: Int {
        debtJobs.reduce(0) { $0 + dueAmount($1) }
    }

    func clientBalance(_ customerID: UUID) -> Int {
        jobs
            .filter { $0.clientID == customerID && ($0.status == .done || $0.status == .ready) }
            .reduce(0) { $0 + dueAmount($1) }
    }

    func revenue(from startDate: Date, to endDate: Date) -> Int {
        payments
            .filter { $0.date >= startDate && $0.date < endDate }
            .filter { $0.status.countsTowardsBalance || $0.isRefund }
            .reduce(0) { $0 + $1.amount }
    }

    /// Money actually received today — not the day's booked price.
    var todayRevenue: Int {
        let calendar = Calendar.current
        return payments
            .filter { calendar.isDateInToday($0.date) }
            .filter { $0.status.countsTowardsBalance || $0.isRefund }
            .reduce(0) { $0 + $1.amount }
    }

    var revenueThisWeek: Int {
        let calendar = Calendar.current
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return 0 }
        return revenue(from: weekStart, to: Date().addingTimeInterval(86_400))
    }

    var revenueThisMonth: Int {
        let calendar = Calendar.current
        guard let monthStart = calendar.dateInterval(of: .month, for: Date())?.start else { return 0 }
        return revenue(from: monthStart, to: Date().addingTimeInterval(86_400))
    }

    func jobsCompleted(from startDate: Date, to endDate: Date) -> [Job] {
        return jobs.filter { job in
            guard job.status == .done, let completedAt = job.completedAt else { return false }
            return completedAt >= startDate && completedAt < endDate
        }
    }

    // MARK: - Search

    /// Front-desk search across orders, clients and plates.
    func search(_ query: String) -> [SearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { return [] }
        var hits: [SearchHit] = []

        for job in jobs {
            let matches = job.plate.localizedStandardContains(trimmed)
                || job.customerName.localizedStandardContains(trimmed)
                || job.customerPhone.localizedStandardContains(trimmed)
                || job.vehicle.localizedStandardContains(trimmed)
            if matches {
                hits.append(SearchHit(
                    kind: .job(job.id),
                    title: "\(job.vehicle) · \(job.customerName)",
                    subtitle: "\(job.service) · \(job.status.title)"
                ))
            }
        }
        for customer in customers {
            let matches = customer.fullName.localizedStandardContains(trimmed)
                || customer.phone.localizedStandardContains(trimmed)
            if matches {
                let cars = vehicles(for: customer.id).map(\.plate).joined(separator: ", ")
                hits.append(SearchHit(
                    kind: .customer(customer.id),
                    title: customer.fullName,
                    subtitle: cars.isEmpty ? customer.phone : "\(customer.phone) · \(cars)"
                ))
            }
        }
        for vehicle in vehicles where vehicle.plate.localizedStandardContains(trimmed) {
            if let customer = customer(id: vehicle.customerID),
               !hits.contains(where: { $0.kind == .customer(customer.id) }) {
                hits.append(SearchHit(
                    kind: .customer(customer.id),
                    title: customer.fullName,
                    subtitle: "\(vehicle.displayTitle) · \(vehicle.plate)"
                ))
            }
        }
        return hits
    }

    // MARK: - Order mutations

    func addJob(_ job: Job) {
        guard can(.ordersCreate) else { return }
        var newJob = job
        newJob.history.append(JobEvent(
            title: L10n.t("Užsakymas sukurtas", "Order created", "Заказ создан"),
            detail: "\(job.service), \(placeLabel(job))",
            actor: account?.fullName ?? ""
        ))
        jobs.append(newJob)
        persistJobs()
        logAudit(
            .orderCreated,
            object: "\(job.vehicle) · \(job.customerName)",
            details: "\(job.service), \(placeLabel(job))",
            objectID: job.id
        )
        analytics.track(.orderCreated, screen: "orders", role: role, isAllowed: hasConsent(.analytics))
        pushNotification(
            kind: .job,
            title: L10n.t("Nauja rezervacija", "New booking", "Новая запись"),
            message: "\(job.vehicle) · \(job.service), \(placeLabel(job))"
        )
    }

    /// Returns why the order cannot be deleted, or nil once it is.
    @discardableResult
    func deleteJob(id: UUID) -> Rules.DeleteBlock? {
        guard can(.ordersDelete), let job = job(id: id) else { return nil }
        // Orders with money or an invoice are bookkeeping: refund instead.
        if let block = Rules.deleteJobBlock(job, payments: payments) { return block }
        for photo in job.photos {
            store.deletePhoto(fileName: photo.fileName)
        }
        jobs.removeAll { $0.id == id }
        persistJobs()
        logAudit(
            .orderDeleted,
            object: "\(job.vehicle) · \(job.customerName)",
            details: job.service,
            objectID: job.id
        )
        return nil
    }

    func updateJob(_ job: Job) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        let previous = jobs[index]
        jobs[index] = job
        persistJobs()
        // Only a meaningful change is journalled — re-saving an identical order
        // would otherwise flood the journal and bury the real events.
        if previous.total != job.total || previous.assignedTo != job.assignedTo || previous.service != job.service {
            logAudit(
                .orderUpdated,
                object: "\(job.vehicle) · \(job.plate)",
                details: previous.total != job.total
                    ? "\(Formatters.money(previous.total)) → \(Formatters.money(job.total))"
                    : "\(previous.service) · \(previous.assignedTo)",
                objectID: job.id
            )
        }
    }

    func mutate(jobID: UUID, _ transform: (inout Job) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else { return }
        transform(&jobs[index])
        persistJobs()
    }

    /// Toggles a step done. Finishing a running step banks its elapsed time.
    func toggleStep(jobID: UUID, stepID: UUID) {
        mutate(jobID: jobID) { job in
            guard let index = job.steps.firstIndex(where: { $0.id == stepID }) else { return }
            if job.steps[index].isDone {
                job.steps[index].isDone = false
            } else {
                if let startedAt = job.steps[index].startedAt {
                    job.steps[index].elapsedSeconds += Int(Date().timeIntervalSince(startedAt))
                    job.steps[index].startedAt = nil
                }
                job.steps[index].isDone = true
            }
            if job.status.isInStudio, job.status != .ready, job.completedStepCount > 0, job.status != .inProgress {
                job.status = .inProgress
            }
            if job.completedStepCount == 0, job.status == .inProgress {
                job.status = .pending
            }
        }
    }

    /// Starts or pauses the timer on a step. Only one step runs at a time per job.
    func toggleStepTimer(jobID: UUID, stepID: UUID) {
        mutate(jobID: jobID) { job in
            guard let index = job.steps.firstIndex(where: { $0.id == stepID }) else { return }
            let wasRunning = job.steps[index].isRunning

            for otherIndex in job.steps.indices where job.steps[otherIndex].isRunning {
                if let startedAt = job.steps[otherIndex].startedAt {
                    job.steps[otherIndex].elapsedSeconds += Int(Date().timeIntervalSince(startedAt))
                }
                job.steps[otherIndex].startedAt = nil
            }

            if !wasRunning {
                job.steps[index].startedAt = Date()
                job.steps[index].isDone = false
                if job.status != .inProgress, job.status.isInStudio {
                    job.status = .inProgress
                }
            }
        }
    }

    /// Only statuses without their own flow are set directly: "ready" and
    /// "handed over" go through completeWork / handOver, which close the steps,
    /// stamp the times and feed the reports.
    func setStatus(jobID: UUID, status: JobStatus) {
        guard Rules.directStatuses.contains(status) else { return }
        mutate(jobID: jobID) { job in
            if job.status != .done { job.status = status }
        }
    }

    func updateNotes(jobID: UUID, notes: String) {
        mutate(jobID: jobID) { $0.notes = notes }
    }

    /// Front desk accepted the arriving car: photos, mileage, damages, signature.
    func checkInVehicle(
        jobID: UUID,
        mileage: Int,
        damageNotes: String,
        signature: Data?,
        by name: String
    ) {
        guard can(.ordersCheckIn), let current = job(id: jobID), Rules.canCheckIn(current.status) else { return }
        mutate(jobID: jobID) { job in
            job.status = .checkedIn
            job.checkIn = CheckInRecord(
                mileage: mileage,
                damageNotes: damageNotes,
                signature: signature,
                checkedAt: Date(),
                receivedBy: name
            )
            job.history.append(JobEvent(
                title: L10n.t("Automobilis priimtas", "Car checked in", "Авто принято"),
                detail: L10n.t("Rida \(Formatters.mileage(mileage))\(damageNotes.isEmpty ? "" : " · \(damageNotes)")", "Mileage \(Formatters.mileage(mileage))\(damageNotes.isEmpty ? "" : " · \(damageNotes)")", "Пробег \(Formatters.mileage(mileage))\(damageNotes.isEmpty ? "" : " · \(damageNotes)")"),
                actor: name
            ))
        }
        if let job = job(id: jobID) {
            logAudit(
                .checkIn,
                object: "\(job.vehicle) · \(job.customerName)",
                details: L10n.t("Rida \(Formatters.mileage(mileage))", "Mileage \(Formatters.mileage(mileage))", "Пробег \(Formatters.mileage(mileage))"),
                objectID: jobID
            )
            pushNotification(
                kind: .job,
                title: L10n.t("Automobilis priimtas į studiją", "Car checked in at the studio", "Авто принято в студию"),
                message: "\(job.vehicle) · \(job.customerName)"
            )
            analytics.track(.checkInCompleted, screen: "order_detail", role: role, isAllowed: hasConsent(.analytics))
        }
    }

    /// Master finished the work: all steps banked, the car is ready for handover.
    func completeWork(jobID: UUID) {
        guard let current = job(id: jobID), Rules.canCompleteWork(current.status) else { return }
        mutate(jobID: jobID) { job in
            for index in job.steps.indices {
                if let startedAt = job.steps[index].startedAt {
                    job.steps[index].elapsedSeconds += Int(Date().timeIntervalSince(startedAt))
                    job.steps[index].startedAt = nil
                }
                job.steps[index].isDone = true
            }
            job.status = .ready
            job.completedAt = Date()
        }
        if let job = job(id: jobID) {
            logAudit(
                .orderStatusChanged,
                object: "\(job.vehicle) · \(job.customerName)",
                details: L10n.t("Darbas baigtas — paruošta atiduoti", "Work finished — ready for handover", "Работа завершена — готово к выдаче"),
                objectID: jobID
            )
            pushNotification(
                kind: .job,
                title: L10n.t("Automobilis paruoštas atiduoti", "Car ready for handover", "Авто готово к выдаче"),
                message: "\(job.vehicle) · \(job.customerName)"
            )
        }
    }

    /// Car left the studio: final inspection done, optional payment collected.
    func handOver(jobID: UUID, receivedBy name: String, finishFirst: Bool = false) {
        guard can(.ordersHandover), let current = job(id: jobID) else { return }
        let finish = !Rules.canHandOver(current.status) && finishFirst && Rules.canCompleteWork(current.status)
        guard Rules.canHandOver(current.status) || finish else { return }
        mutate(jobID: jobID) { job in
            if finish {
                for index in job.steps.indices {
                    if let startedAt = job.steps[index].startedAt {
                        job.steps[index].elapsedSeconds += Int(Date().timeIntervalSince(startedAt))
                        job.steps[index].startedAt = nil
                    }
                    job.steps[index].isDone = true
                }
            }
            job.status = .done
            job.completedAt = Date()
            job.handover = HandoverRecord(inspectionDone: true, handedAt: Date(), receivedBy: name)
            job.history.append(JobEvent(
                title: L10n.t("Automobilis atiduotas", "Car handed over", "Авто выдано"),
                detail: dueAmount(job) > 0 ? L10n.t("Likutis \(Formatters.money(dueAmount(job))) neapmokėtas", "Balance \(Formatters.money(dueAmount(job))) unpaid", "Остаток \(Formatters.money(dueAmount(job))) не оплачен") : L10n.t("Apmokėta pilnai", "Paid in full", "Оплачено полностью"),
                actor: name
            ))
        }
        if let job = job(id: jobID) {
            logAudit(
                .handover,
                object: "\(job.vehicle) · \(job.customerName)",
                details: dueAmount(job) > 0 ? L10n.t("Likutis \(Formatters.money(dueAmount(job)))", "Balance \(Formatters.money(dueAmount(job)))", "Остаток \(Formatters.money(dueAmount(job)))") : L10n.t("Apmokėta pilnai", "Paid in full", "Оплачено полностью"),
                objectID: jobID
            )
            analytics.track(.handoverCompleted, screen: "order_detail", role: role, isAllowed: hasConsent(.analytics))
        }
    }

    func reopenJob(jobID: UUID) {
        guard can(.ordersReopen) else { return }
        mutate(jobID: jobID) { job in
            job.status = .inProgress
            job.completedAt = nil
            job.handover = nil
        }
        if let job = job(id: jobID) {
            logAudit(
                .orderStatusChanged,
                object: "\(job.vehicle) · \(job.customerName)",
                details: L10n.t("Grąžintas į darbą", "Reopened", "Возвращён в работу"),
                objectID: jobID
            )
        }
    }

    // MARK: - Payments & invoices

    /// Records money against an order through the configured payment provider.
    /// The provider decides the resulting state — the app never marks an online
    /// payment as paid by itself.
    @discardableResult
    /// Closes the drawer for `day`: counted cash against the system's cash.
    func closeCash(day: String, counted: Int, note: String) throws {
        guard can(.paymentsCreate), let account else { throw OperationError.notAllowed }
        let (from, to) = CashClosings.dayRange(day)
        let expected = Pricing.cashUp(payments, from: from, to: to).byMethod[.cash] ?? 0
        if let block = CashClosings.block(cashClosings, day: day, expected: expected, counted: counted, note: note, today: CashClosings.dayKey(Date())) {
            throw block
        }
        let closing = CashClosing(
            day: day, expected: expected, counted: counted, difference: counted - expected,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines), closedBy: account.fullName,
            closedAt: ISO8601DateFormatter().string(from: Date())
        )
        cashClosings.append(closing)
        store.save(cashClosings, key: "cashClosings")
        sync.schedulePush()
        let diff = closing.difference == 0
            ? L10n.t("sutampa", "matches", "совпадает")
            : (closing.difference > 0 ? "+" : "−") + Formatters.money(abs(closing.difference))
        logAudit(.cashClosed, object: day, details: "\(Formatters.money(counted)) / \(Formatters.money(expected)) · \(diff)" + (closing.note.isEmpty ? "" : " · \(closing.note)"))
        if closing.difference != 0 {
            pushNotification(kind: .payment, title: L10n.t("Kasos neatitikimas", "Cash difference", "Расхождение в кассе"), message: "\(day): \(diff) · \(closing.note)")
        }
    }

    /// Creates or updates an offer (manager). Returns an error text, or nil.
    func saveOffer(_ offer: Offer) -> String? {
        guard can(.offersManage) else { return L10n.t("Keisti gali tik vadovas.", "Only a manager can change this.", "Изменять может только руководитель.") }
        if let error = Pricing.offerError(offers, offer) { return error }
        var clean = offer
        clean.name = offer.name.trimmingCharacters(in: .whitespaces)
        clean.code = offer.code.trimmingCharacters(in: .whitespaces).uppercased()
        if clean.createdAt.isEmpty { clean.createdAt = ISO8601DateFormatter().string(from: Date()) }
        if let index = offers.firstIndex(where: { $0.id == clean.id }) { offers[index] = clean } else { offers.append(clean) }
        store.save(offers, key: "offers")
        sync.schedulePush()
        logAudit(.offerChanged, object: clean.name,
                 details: (clean.kind == .percent ? "\(clean.value) %" : Formatters.money(clean.value)) + (clean.active ? "" : L10n.t(" · išjungta", " · off", " · выключена")))
        return nil
    }

    func deleteOffer(id: String) {
        guard can(.offersManage), let offer = offers.first(where: { $0.id == id }) else { return }
        // Orders keep their own snapshot (offerName, discount): deleting never reprices them.
        offers.removeAll { $0.id == id }
        store.save(offers, key: "offers")
        sync.schedulePush()
        logAudit(.offerChanged, object: offer.name, details: L10n.t("Pašalinta", "Deleted", "Удалена"))
    }

    /// Sets an order's discount: an offer (snapshotted), a manual amount with a
    /// reason, or 0 to remove it. Throws why it was refused.
    func setDiscount(jobID: UUID, amount: Int, reason: String, offer: Offer? = nil) throws {
        guard can(.paymentsCreate), let role = account?.role else { throw OperationError.notAllowed }
        guard let order = job(id: jobID) else { throw OperationError.notFound }
        guard Pricing.canChangeDiscount(job: order, role: role) else { throw Pricing.DiscountBlock.handedOver }
        let value = offer.map { Pricing.offerDiscount($0, price: order.price) } ?? amount
        let why = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        // Offers are the studio's own rules: only manual amounts face the front-desk limit.
        if offer == nil, let block = Pricing.manualDiscountBlock(job: order, amount: value, reason: why, role: role) { throw block }
        if value > order.price { throw Pricing.DiscountBlock.overPrice }
        let note = offer?.name ?? why
        mutate(jobID: jobID) { job in
            job.discount = value
            job.offerId = offer?.id
            job.offerName = offer?.name
            job.discountReason = offer == nil && !why.isEmpty ? why : nil
            job.history.append(JobEvent(
                title: value > 0
                    ? L10n.t("Nuolaida \(Formatters.money(value))", "Discount \(Formatters.money(value))", "Скидка \(Formatters.money(value))")
                    : L10n.t("Nuolaida panaikinta", "Discount removed", "Скидка снята"),
                detail: note,
                actor: account?.fullName ?? ""
            ))
        }
        logAudit(
            .discountApplied,
            object: "\(order.vehicle) · \(order.plate)",
            details: "\(Formatters.money(order.discount)) → \(Formatters.money(value))" + (note.isEmpty ? "" : " · \(note)"),
            objectID: jobID
        )
    }

    func addPayment(jobID: UUID, amount: Int, method: PaymentMethod, note: String) throws -> Payment {
        guard can(.paymentsCreate) else { throw OperationError.notAllowed }
        guard let order = job(id: jobID) else { throw OperationError.notFound }
        guard amount > 0 else { throw OperationError.invalidAmount }
        guard amount <= dueAmount(order) else { throw OperationError.amountExceedsBalance }

        let request = PaymentRequest(
            orderID: jobID,
            amount: amount,
            method: method,
            description: "\(order.service) · \(order.vehicle)",
            idempotencyKey: "\(jobID.uuidString)-\(amount)-\(Int(Date().timeIntervalSince1970))"
        )
        // A double tap within the same second can never charge twice.
        if let duplicate = payments.first(where: { $0.idempotencyKey == request.idempotencyKey }) {
            return duplicate
        }

        let authorization: PaymentAuthorization
        do {
            authorization = try paymentProvider.authorize(request)
        } catch {
            throw OperationError.paymentFailed
        }

        let payment = Payment(
            jobID: jobID,
            amount: amount,
            method: method,
            note: note,
            date: Date(),
            receivedBy: account?.fullName ?? "",
            status: authorization.status,
            externalID: authorization.externalID,
            provider: authorization.provider,
            idempotencyKey: request.idempotencyKey
        )
        payments.append(payment)
        store.save(payments, key: "payments")
        mutate(jobID: jobID) { job in
            job.history.append(JobEvent(
                title: L10n.t("Mokėjimas \(Formatters.money(amount))", "Payment \(Formatters.money(amount))", "Оплата \(Formatters.money(amount))"),
                detail: method.title + (note.isEmpty ? "" : " · \(note)"),
                actor: payment.receivedBy
            ))
        }
        logAudit(
            .paymentReceived,
            object: "\(order.vehicle) · \(order.customerName)",
            details: "\(Formatters.money(amount)) · \(method.title) · \(authorization.externalID)",
            objectID: jobID
        )
        pushNotification(
            kind: .job,
            title: L10n.t("Mokėjimas gautas", "Payment received", "Оплата принята"),
            message: "\(Formatters.money(amount)) · \(method.title)"
        )
        return payment
    }

    /// Returns money to the client as a linked negative record — the original
    /// payment is never edited or deleted.
    @discardableResult
    func refundPayment(paymentID: UUID, reason: String) throws -> Payment {
        guard can(.paymentsRefund) else { throw OperationError.notAllowed }
        guard let original = payments.first(where: { $0.id == paymentID }) else { throw OperationError.notFound }
        guard !original.isRefund, original.status == .paid else { throw OperationError.alreadyRefunded }
        guard !payments.contains(where: { $0.refundOf == paymentID }) else { throw OperationError.alreadyRefunded }

        let key = "refund-\(paymentID.uuidString)"
        let authorization: PaymentAuthorization
        do {
            authorization = try paymentProvider.refund(
                externalID: original.externalID,
                amount: original.amount,
                idempotencyKey: key
            )
        } catch {
            throw OperationError.paymentFailed
        }

        let refund = Payment(
            jobID: original.jobID,
            amount: -original.amount,
            method: original.method,
            note: reason,
            date: Date(),
            receivedBy: account?.fullName ?? "",
            // Same shape as the web and Android: a settled negative record next to
            // the original, which keeps its own status. Marking the original as
            // refunded as well would subtract the money twice (and other devices,
            // which only count settled records, would show a different balance).
            status: authorization.status == .failed ? .failed : original.status,
            externalID: authorization.externalID,
            provider: authorization.provider,
            idempotencyKey: key,
            refundOf: paymentID
        )
        payments.append(refund)
        store.save(payments, key: "payments")
        mutate(jobID: original.jobID) { job in
            job.history.append(JobEvent(
                title: L10n.t("Grąžinimas \(Formatters.money(original.amount))", "Refund \(Formatters.money(original.amount))", "Возврат \(Formatters.money(original.amount))"),
                detail: reason.isEmpty ? original.method.title : reason,
                actor: refund.receivedBy
            ))
        }
        logAudit(
            .paymentRefunded,
            object: job(id: original.jobID)?.vehicle ?? L10n.t("Užsakymas", "Order", "Заказ"),
            details: "\(Formatters.money(original.amount)) · \(reason)",
            objectID: original.jobID
        )
        return refund
    }

    /// Issues an invoice (or receipt when fully paid) from the order.
    @discardableResult
    func issueInvoice(jobID: UUID, sentTo email: String) -> InvoiceRecord? {
        guard can(.invoicesIssue), let existing = job(id: jobID) else { return nil }
        if let issued = existing.invoice { return issued }
        invoiceCounter += 1
        let record = InvoiceRecord(number: invoiceCounter, issuedAt: Date(), sentTo: email)
        store.save(invoiceCounter, key: "invoiceCounter")
        mutate(jobID: jobID) { job in
            job.invoice = record
            job.history.append(JobEvent(
                title: L10n.t("Sąskaita Nr. \(record.number)", "Invoice No. \(record.number)", "Счёт № \(record.number)"),
                detail: email.isEmpty ? L10n.t("Sugeneruota", "Generated", "Сформирован") : L10n.t("Išsiųsta \(email)", "Sent to \(email)", "Отправлен на \(email)"),
                actor: account?.fullName ?? ""
            ))
        }
        logAudit(
            .invoiceIssued,
            object: L10n.t("Sąskaita Nr. \(record.number)", "Invoice No. \(record.number)", "Счёт № \(record.number)"),
            details: email.isEmpty ? L10n.t("Sugeneruota", "Generated", "Сформирован") : L10n.t("Išsiųsta \(email)", "Sent to \(email)", "Отправлен на \(email)"),
            objectID: jobID
        )
        return record
    }

    // MARK: - Clients & vehicles

    func customer(id: UUID) -> Customer? {
        customers.first { $0.id == id }
    }

    func vehicle(id: UUID) -> Vehicle? {
        vehicles.first { $0.id == id }
    }

    func vehicles(for customerID: UUID) -> [Vehicle] {
        vehicles.filter { $0.customerID == customerID }
    }

    func jobs(forCustomer customerID: UUID) -> [Job] {
        jobs
            .filter { $0.clientID == customerID }
            .sorted { $0.start > $1.start }
    }

    func jobs(forVehicle vehicleID: UUID) -> [Job] {
        jobs
            .filter { $0.vehicleID == vehicleID }
            .sorted { $0.start > $1.start }
    }

    @discardableResult
    func addCustomer(_ customer: Customer) -> Customer {
        customers.append(customer)
        persistClients()
        logAudit(.clientCreated, object: customer.fullName, details: customer.phone, objectID: customer.id)
        return customer
    }

    func updateCustomer(_ customer: Customer) {
        guard can(.clientsUpdate),
              let index = customers.firstIndex(where: { $0.id == customer.id }) else { return }
        customers[index] = customer
        persistClients()
        // Personal data was edited — a data operator must be able to account for it.
        logAudit(.clientUpdated, object: customer.fullName, objectID: customer.id)
    }

    @discardableResult
    func addVehicle(_ vehicle: Vehicle) -> Vehicle {
        guard can(.clientsUpdate) else { return vehicle }
        vehicles.append(vehicle)
        persistClients()
        logAudit(
            .vehicleAdded,
            object: vehicle.displayTitle,
            details: vehicle.plate,
            objectID: vehicle.id
        )
        return vehicle
    }

    /// Finds an existing client by phone or creates a new one — used by quick
    /// order creation so the same person never gets duplicated.
    @discardableResult
    /// Same as the web: the phone is stored in one international form
    /// ("8 612 34567" → "+37061234567"), so the same client is never created twice.
    func findOrCreateCustomer(name: String, phone: String) -> Customer {
        let formatted = (try? Validator.phone(phone, required: false)) ?? phone
        let normalized = formatted.filter { $0.isNumber || $0 == "+" }
        if !normalized.isEmpty,
           let existing = customers.first(where: { ((try? Validator.phone($0.phone, required: false)) ?? $0.phone).filter { $0.isNumber || $0 == "+" } == normalized }) {
            return existing
        }
        return addCustomer(Customer(fullName: name, phone: formatted))
    }

    // MARK: - Leads

    var openLeads: [Lead] {
        leads.filter { !$0.isConverted }.sorted { $0.createdAt > $1.createdAt }
    }

    var leadsAwaitingCallback: [Lead] {
        openLeads.filter { lead in
            guard let callbackAt = lead.callbackAt else { return false }
            return callbackAt <= Date().addingTimeInterval(3_600)
        }
    }

    func addLead(_ lead: Lead) {
        guard can(.clientsCreate) else { return }
        leads.insert(lead, at: 0)
        persistClients()
        logAudit(.leadCreated, object: lead.fullName, details: lead.serviceName, objectID: lead.id)
        pushNotification(
            kind: .job,
            title: L10n.t("Nauja užklausa", "New lead", "Новая заявка"),
            message: "\(lead.fullName) · \(lead.serviceName.isEmpty ? L10n.t("paslauga nenurodyta", "service not specified", "услуга не указана") : lead.serviceName)"
        )
    }

    func deleteLead(id: UUID) {
        guard can(.clientsCreate), let lead = leads.first(where: { $0.id == id }) else { return }
        leads.removeAll { $0.id == id }
        persistClients()
        logAudit(.leadDeleted, object: lead.fullName, details: lead.serviceName, objectID: id)
    }

    /// One tap turns a lead into a client + vehicle + order.
    @discardableResult
    func convertLead(
        leadID: UUID,
        date: Date,
        bay: BayOption,
        master: String,
        offer: Offer? = nil
    ) -> Job? {
        // A lead becomes one order: a second tap must not book the car twice.
        guard let index = leads.firstIndex(where: { $0.id == leadID }), !leads[index].isConverted else { return nil }
        let lead = leads[index]

        let customer = findOrCreateCustomer(name: lead.fullName, phone: lead.phone)
        var vehicle = vehicles.first {
            $0.customerID == customer.id && $0.model.localizedCaseInsensitiveCompare(lead.vehicleModel) == .orderedSame
        }
        if vehicle == nil, !lead.vehicleModel.isEmpty {
            vehicle = addVehicle(Vehicle(
                customerID: customer.id,
                model: lead.vehicleModel,
                plate: ""
            ))
        }

        let service = services.first { $0.name == lead.serviceName }
        var job = Job(
            vehicle: lead.vehicleModel.isEmpty ? L10n.t("Kliento automobilis", "Client's car", "Авто клиента") : lead.vehicleModel,
            plate: vehicle?.plate ?? "",
            customerName: customer.fullName,
            customerPhone: customer.phone,
            service: lead.serviceName,
            bay: bay.number,
            bayId: bay.id,
            start: date,
            end: date.addingTimeInterval((service?.hours ?? 2) * 3_600),
            price: service?.price ?? 0,
            status: .scheduled,
            assetName: vehicleAsset(for: lead.vehicleModel),
            assignedTo: master,
            steps: (service?.steps ?? []).map { ChecklistStep(title: $0) },
            clientID: customer.id,
            vehicleID: vehicle?.id
        )
        if let offer {
            job.discount = Pricing.offerDiscount(offer, price: job.price)
            job.offerId = offer.id
            job.offerName = offer.name
        }
        addJob(job)
        leads[index].isConverted = true
        leads[index].convertedJobID = job.id
        persistClients()
        logAudit(
            .leadConverted,
            object: lead.fullName,
            details: L10n.t("Rezervacija \(Formatters.historyDate(date)), \(bay.label)", "Booking for \(Formatters.historyDate(date)), \(bay.label)", "Запись на \(Formatters.historyDate(date)), \(bay.label)"),
            objectID: job.id
        )
        return job
    }

    // MARK: - Service catalog

    /// Why a service name cannot be used, or nil. Offers and leads point at a
    /// service by its name, so two services with one name would be ambiguous.
    func serviceNameError(_ name: String, except id: UUID? = nil) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty {
            return L10n.t("Įveskite pavadinimą", "Enter a name", "Введите название")
        }
        if clean.count > 80 {
            return L10n.t("Pavadinimas per ilgas (iki 80 simbolių)", "Name is too long (80 characters max)", "Слишком длинное название (до 80 символов)")
        }
        let taken = services.contains {
            $0.id != id && $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == clean.lowercased()
        }
        return taken
            ? L10n.t("Tokia paslauga jau yra", "A service with this name already exists", "Такая услуга уже есть")
            : nil
    }

    /// Saves an edited service. A rename is carried over to everything that
    /// points at the service by name and is still open (offers, open leads).
    /// Orders keep the name they were made with: they are business records.
    @discardableResult
    func updateService(_ service: ServiceItem) -> String? {
        guard can(.pricesEdit), let index = services.firstIndex(where: { $0.id == service.id }) else { return nil }
        var service = service
        service.name = service.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let error = serviceNameError(service.name, except: service.id) { return error }
        let previous = services[index]
        services[index] = service
        store.save(services, key: "services")

        if previous.name != service.name {
            renameServiceReferences(from: previous.name, to: service.name)
            logAudit(
                .priceChanged,
                object: service.name,
                details: L10n.t("Pervadinta: \(previous.name) → \(service.name)", "Renamed: \(previous.name) → \(service.name)", "Переименована: \(previous.name) → \(service.name)"),
                objectID: service.id
            )
        }
        if previous.price != service.price || previous.hours != service.hours {
            logAudit(
                .priceChanged,
                object: service.name,
                details: "\(Formatters.money(previous.price)) → \(Formatters.money(service.price))",
                objectID: service.id
            )
        }
        return nil
    }

    @discardableResult
    func addService(_ service: ServiceItem) -> String? {
        guard can(.pricesEdit) else { return nil }
        var service = service
        service.name = service.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let error = serviceNameError(service.name) { return error }
        services.append(service)
        store.save(services, key: "services")
        logAudit(
            // priceChanged, as on web and Android: every device decodes it.
            .priceChanged,
            object: service.name,
            details: L10n.t("Pridėta paslauga · \(Formatters.money(service.price))", "Service added · \(Formatters.money(service.price))", "Добавлена услуга · \(Formatters.money(service.price))"),
            objectID: service.id
        )
        return nil
    }

    /// Removes a service from the price list. Orders already made keep their
    /// own copy of the name, price and checklist, so nothing is repriced.
    /// An offer limited to this service alone is switched off rather than
    /// left with an empty list — empty means "every service".
    func deleteService(id: UUID) {
        guard can(.pricesEdit), let service = services.first(where: { $0.id == id }) else { return }
        services.removeAll { $0.id == id }
        store.save(services, key: "services")

        var offersChanged = false
        for index in offers.indices where offers[index].services.contains(service.name) {
            offers[index].services.removeAll { $0 == service.name }
            if offers[index].services.isEmpty {
                offers[index].active = false
            }
            offersChanged = true
        }
        if offersChanged {
            store.save(offers, key: "offers")
        }

        logAudit(
            .priceChanged,
            object: service.name,
            details: L10n.t("Paslauga pašalinta", "Service deleted", "Услуга удалена"),
            objectID: service.id
        )
    }

    private func renameServiceReferences(from old: String, to new: String) {
        var offersChanged = false
        for index in offers.indices where offers[index].services.contains(old) {
            offers[index].services = offers[index].services.map { $0 == old ? new : $0 }
            offersChanged = true
        }
        if offersChanged {
            store.save(offers, key: "offers")
        }

        var leadsChanged = false
        for index in leads.indices where leads[index].serviceName == old {
            leads[index].serviceName = new
            leadsChanged = true
        }
        if leadsChanged {
            store.save(leads, key: "leads")
        }
    }

    // MARK: - Materials, linked to warehouse stock

    /// Logs material consumption on a job and decrements warehouse stock.
    func addMaterial(jobID: UUID, item: InventoryItem, quantity: Double) {
        // Only what is on the shelf can be written off.
        let onHand = inventory.first(where: { $0.id == item.id })?.quantity ?? 0
        guard Rules.fitsStock(onHand: onHand, quantity: quantity) else { return }
        mutate(jobID: jobID) { job in
            if let index = job.materials.firstIndex(where: { $0.itemID == item.id }) {
                job.materials[index].quantity += quantity
            } else {
                job.materials.append(
                    MaterialUse(itemID: item.id, name: item.name, quantity: quantity, unit: item.unit)
                )
            }
        }
        consumeStock(itemID: item.id, quantity: quantity, reason: job(id: jobID)?.vehicle ?? L10n.t("Užsakymas", "Order", "Заказ"))
    }

    /// Removes a logged material and returns the quantity to the warehouse.
    func removeMaterial(jobID: UUID, materialID: UUID) {
        guard let job = job(id: jobID),
              let material = job.materials.first(where: { $0.id == materialID }) else { return }
        mutate(jobID: jobID) { job in
            job.materials.removeAll { $0.id == materialID }
        }
        restock(itemID: material.itemID, quantity: material.quantity, reason: L10n.t("Grąžinimas iš užsakymo", "Returned from order", "Возврат с заказа"))
    }

    // MARK: - Photos

    func addPhoto(jobID: UUID, stage: PhotoStage, data: Data) {
        let fileName = "\(UUID().uuidString).jpg"
        guard store.savePhoto(data: data, fileName: fileName) else { return }
        mutate(jobID: jobID) { job in
            job.photos.append(JobPhoto(fileName: fileName, stage: stage))
        }
        // Photographs of a client's car are personal data: the journal records
        // that one appeared and who took it, never the image itself.
        logAudit(
            .photoAdded,
            object: job(id: jobID)?.vehicle ?? L10n.t("Užsakymas", "Order", "Заказ"),
            details: stage.title,
            objectID: jobID
        )
    }

    func removePhoto(jobID: UUID, photoID: UUID) {
        guard let job = job(id: jobID),
              let photo = job.photos.first(where: { $0.id == photoID }) else { return }
        store.deletePhoto(fileName: photo.fileName)
        mutate(jobID: jobID) { job in
            job.photos.removeAll { $0.id == photoID }
        }
        logAudit(.photoRemoved, object: job.vehicle, details: photo.stage.title, objectID: jobID)
    }

    func photoURL(_ photo: JobPhoto) -> URL {
        store.photoURL(fileName: photo.fileName)
    }

    // MARK: - Product photos

    /// Attaches (or replaces) the photo of a warehouse position.
    ///
    /// The previous file is deleted in the same step, so a position can never
    /// leave an orphaned image behind on disk.
    func setInventoryPhoto(itemID: UUID, data: Data) {
        guard can(.inventoryManage),
              let index = inventory.firstIndex(where: { $0.id == itemID }) else { return }

        let fileName = "item-\(UUID().uuidString).jpg"
        guard store.savePhoto(data: data, fileName: fileName) else { return }

        if let previous = inventory[index].photoFileName {
            store.deletePhoto(fileName: previous)
        }
        inventory[index].photoFileName = fileName
        persistInventory()
        logAudit(
            .photoAdded,
            object: inventory[index].name,
            details: L10n.t("Prekės nuotrauka atnaujinta", "Item photo updated", "Фото товара обновлено"),
            objectID: itemID
        )
    }

    func removeInventoryPhoto(itemID: UUID) {
        guard can(.inventoryManage),
              let index = inventory.firstIndex(where: { $0.id == itemID }),
              let fileName = inventory[index].photoFileName else { return }
        store.deletePhoto(fileName: fileName)
        inventory[index].photoFileName = nil
        persistInventory()
        logAudit(
            .photoRemoved,
            object: inventory[index].name,
            details: L10n.t("Prekės nuotrauka pašalinta", "Item photo removed", "Фото товара удалено"),
            objectID: itemID
        )
    }

    /// File URL of a product photo, or nil when the position has none.
    func inventoryPhotoURL(_ item: InventoryItem) -> URL? {
        guard let fileName = item.photoFileName else { return nil }
        return store.photoURL(fileName: fileName)
    }

    // MARK: - Inventory

    var lowStockItems: [InventoryItem] {
        inventory.filter(\.isLow)
    }

    func inventoryItem(id: UUID) -> InventoryItem? {
        inventory.first { $0.id == id }
    }

    func consumeStock(itemID: UUID, quantity: Double, reason: String) {
        guard let index = inventory.firstIndex(where: { $0.id == itemID }) else { return }
        let wasLow = inventory[index].isLow
        // Stock leaving the shelf is money leaving the studio, so every write-off
        // is journalled with its reason, not only kept in the movement list.
        logAudit(
            .materialUsed,
            object: inventory[index].name,
            details: L10n.t("Nurašyta \(Formatters.decimal(quantity)) \(inventory[index].unit) · \(reason)", "Written off \(Formatters.decimal(quantity)) \(inventory[index].unit) · \(reason)", "Списано \(Formatters.decimal(quantity)) \(inventory[index].unit) · \(reason)"),
            objectID: itemID
        )
        inventory[index].quantity = max(0, inventory[index].quantity - quantity)
        movements.insert(
            StockMovement(
                itemName: inventory[index].name,
                kind: .issued,
                quantity: quantity,
                unit: inventory[index].unit,
                reason: reason
            ),
            at: 0
        )
        if !wasLow, inventory[index].isLow {
            pushNotification(
                kind: .stock,
                title: L10n.t("Baigiasi sandėlyje", "Running low in stock", "Заканчивается на складе"),
                message: L10n.t("\(inventory[index].name) — liko \(inventory[index].quantityText)", "\(inventory[index].name) — \(inventory[index].quantityText) left", "\(inventory[index].name) — осталось \(inventory[index].quantityText)")
            )
        }
        persistInventory()
    }

    func restock(itemID: UUID, quantity: Double, reason: String) {
        guard quantity > 0, let index = inventory.firstIndex(where: { $0.id == itemID }) else { return }
        logAudit(
            .stockChanged,
            object: inventory[index].name,
            details: L10n.t("Gauta \(Formatters.decimal(quantity)) \(inventory[index].unit) · \(reason)", "Received \(Formatters.decimal(quantity)) \(inventory[index].unit) · \(reason)", "Поступление \(Formatters.decimal(quantity)) \(inventory[index].unit) · \(reason)"),
            objectID: itemID
        )
        inventory[index].quantity += quantity
        inventory[index].capacity = max(inventory[index].capacity, inventory[index].quantity)
        movements.insert(
            StockMovement(
                itemName: inventory[index].name,
                kind: .received,
                quantity: quantity,
                unit: inventory[index].unit,
                reason: reason
            ),
            at: 0
        )
        persistInventory()
    }

    func addInventoryItem(_ item: InventoryItem) {
        guard can(.inventoryManage) else { return }
        inventory.append(item)
        persistInventory()
        logAudit(.stockChanged, object: item.name, details: L10n.t("Pridėta pozicija", "Item added", "Добавлена позиция"), objectID: item.id)
    }

    /// Editing a position keeps its identity, so the movement history stays
    /// attached to the same item instead of splitting across a renamed copy.
    func updateInventoryItem(_ item: InventoryItem) {
        guard can(.inventoryManage),
              let index = inventory.firstIndex(where: { $0.id == item.id }) else { return }
        let previousName = inventory[index].name
        inventory[index] = item
        persistInventory()
        refreshStockAlerts()
        logAudit(
            .stockChanged,
            object: item.name,
            details: previousName == item.name ? L10n.t("Pozicija pakeista", "Item updated", "Изменена позиция") : L10n.t("Pervadinta iš „\(previousName)“", "Renamed from “\(previousName)”", "Переименована из «\(previousName)»"),
            objectID: item.id
        )
    }

    func deleteInventoryItem(id: UUID) {
        guard can(.inventoryManage), let item = inventoryItem(id: id) else { return }
        // Remove the image with the position so no orphan file survives on disk.
        if let fileName = item.photoFileName {
            store.deletePhoto(fileName: fileName)
        }
        inventory.removeAll { $0.id == id }
        persistInventory()
        logAudit(.stockChanged, object: item.name, details: L10n.t("Pozicija pašalinta", "Item removed", "Позиция удалена"), objectID: id)
    }

    /// Refills every low position up to its capacity — the "order supplies" action.
    @discardableResult
    /// Prepares one order e-mail per supplier for everything running low.
    /// Nothing is sent and no stock is added: the manager sends the e-mail from
    /// their own mail app and records the receipt when the goods arrive.
    func reorderLowStock() -> [SupplierOrder] {
        guard can(.inventoryManage) else { return [] }
        let low = lowStockItems
        guard !low.isEmpty else { return [] }
        logAudit(
            .stockOrdered,
            object: L10n.t("Pozicijų: \(low.count)", "\(low.count) items", "\(low.count) позиций"),
            details: L10n.t("Paruošti užsakymai tiekėjams", "Supplier orders prepared", "Подготовлены заказы поставщикам")
        )
        return SupplierOrder.prepare(for: low, studioName: studioProfile.displayName, phone: studioProfile.phone)
    }

    // MARK: - Shifts

    var activeShift: ShiftRecord? {
        shifts.first { $0.end == nil && $0.staffID == account?.id }
    }

    var isOnShift: Bool { activeShift != nil }

    func startShift() {
        guard let account, activeShift == nil else { return }
        shifts.insert(ShiftRecord(staffID: account.id, start: Date()), at: 0)
        persistShifts()
        pushNotification(kind: .shift, title: L10n.t("Pamaina pradėta", "Shift started", "Смена начата"), message: L10n.t("Darbo laiko skaičiavimas pradėtas", "Working time is being tracked", "Отсчёт рабочего времени запущен"))
    }

    func endShift() {
        guard account != nil,
              let index = shifts.firstIndex(where: { $0.end == nil && $0.staffID == account?.id }) else { return }
        shifts[index].end = Date()
        persistShifts()
        pushNotification(
            kind: .shift,
            title: L10n.t("Pamaina baigta", "Shift ended", "Смена завершена"),
            message: Formatters.duration(seconds: shifts[index].durationSeconds)
        )
    }

    var shiftSeconds: Int {
        activeShift.map { Int(tick.timeIntervalSince($0.start)) } ?? 0
    }

    enum ShiftPeriod {
        case day, week, month
    }

    func shiftSeconds(for staffID: UUID, period: ShiftPeriod) -> Int {
        let calendar = Calendar.current
        let now = Date()
        var startDate: Date?
        switch period {
        case .day: startDate = calendar.startOfDay(for: now)
        case .week: startDate = calendar.dateInterval(of: .weekOfYear, for: now)?.start
        case .month: startDate = calendar.dateInterval(of: .month, for: now)?.start
        }
        guard let startDate else { return 0 }
        return shifts
            .filter { $0.staffID == staffID && $0.start >= startDate }
            .reduce(0) { $0 + $1.durationSeconds }
    }

    /// Attendance state of a team member for today.
    func shiftState(for member: StaffMember) -> (isOnShift: Bool, workedToday: Bool, secondsToday: Int) {
        let calendar = Calendar.current
        let todayShifts = shifts.filter { $0.staffID == member.id && calendar.isDateInToday($0.start) }
        let seconds = todayShifts.reduce(0) { $0 + $1.durationSeconds }
        return (todayShifts.contains { $0.end == nil }, todayShifts.contains { $0.end != nil }, seconds)
    }

    // MARK: - Personal stats

    var completedToday: [Job] {
        jobsCompleted(from: Calendar.current.startOfDay(for: Date()), to: Date().addingTimeInterval(86_400))
    }

    func completedToday(for masterName: String) -> [Job] {
        completedToday.filter { $0.assignedTo == masterName }
    }

    var earnedThisWeek: Int {
        let calendar = Calendar.current
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return 0 }
        return jobs
            .filter { $0.status == .done && ($0.completedAt ?? $0.end) >= weekStart }
            .reduce(0) { $0 + $1.total }
    }

    var averageJobSeconds: Int {
        let finished = jobs.filter { $0.status == .done && $0.loggedSeconds > 0 }
        guard !finished.isEmpty else { return 0 }
        return finished.reduce(0) { $0 + $1.loggedSeconds } / finished.count
    }

    /// Completed jobs per weekday for the current week, Monday first.
    func weeklyCompletion() -> [(label: String, count: Int)] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start else { return [] }
        return (0..<7).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: weekStart) ?? weekStart
            let count = jobs.filter { job in
                guard job.status == .done, let completedAt = job.completedAt else { return false }
                return calendar.isDate(completedAt, inSameDayAs: day)
            }.count
            return (Formatters.shortWeekday(day), count)
        }
    }

    /// Top services by revenue across completed orders.
    func topServices(limit: Int = 5) -> [(name: String, count: Int, revenue: Int)] {
        let completed = jobs.filter { $0.status == .done }
        let grouped = Dictionary(grouping: completed, by: \.service)
        return grouped
            .map { (name: $0.key, count: $0.value.count, revenue: $0.value.reduce(0) { $0 + $1.total }) }
            .sorted { $0.revenue > $1.revenue }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: - Notifications

    var unreadNotificationCount: Int {
        notifications.filter { !$0.isRead }.count
    }

    func pushNotification(kind: NotificationKind, title: String, message: String) {
        // Categories the person switched off never reach the notification centre.
        guard !settings.isMuted(kind) else { return }
        notifications.insert(AppNotification(kind: kind, title: title, message: message), at: 0)
        if notifications.count > 40 {
            notifications = Array(notifications.prefix(40))
        }
        store.save(notifications, key: "notifications")
    }

    /// What colleagues did on other devices, as notifications here: a new
    /// booking, a car checked in, a car ready for handover. Only changes that
    /// arrived by sync are announced (this device's own edits are not), and a
    /// first sync or a large catch-up is not turned into a flood.
    func announceRemoteJobChanges(from previous: [Job], to next: [Job]) {
        guard !previous.isEmpty else { return }
        let before = Dictionary(previous.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var messages: [(title: String, body: String)] = []
        for job in next {
            let place = "\(job.vehicle) · \(job.customerName)"
            guard let old = before[job.id] else {
                if job.status == .scheduled, job.start > Date().addingTimeInterval(-3600) {
                    messages.append((L10n.t("Nauja rezervacija", "New booking", "Новая запись"),
                                     "\(place) · \(Formatters.historyDate(job.start)) \(job.timeRangeText)"))
                }
                continue
            }
            guard old.status != job.status else { continue }
            switch job.status {
            case .checkedIn:
                messages.append((L10n.t("Automobilis priimtas", "Car checked in", "Машина принята"), place))
            case .ready:
                messages.append((L10n.t("Automobilis paruoštas", "Car is ready", "Машина готова"), place))
            default:
                break
            }
        }
        guard !messages.isEmpty, messages.count <= 10 else { return }
        for message in messages {
            pushNotification(kind: .job, title: message.title, message: message.body)
            guard !settings.isMuted(.job) else { continue }
            let service = pushService
            Task { await service.deliver(title: message.title, body: message.body, category: "job", after: 1) }
        }
    }

    func markNotificationsRead() {
        guard unreadNotificationCount > 0 else { return }
        for index in notifications.indices {
            notifications[index].isRead = true
        }
        store.save(notifications, key: "notifications")
    }

    func clearNotifications() {
        notifications.removeAll()
        store.save(notifications, key: "notifications")
    }

    private func refreshStockAlerts() {
        for item in lowStockItems {
            let alreadyFlagged = notifications.contains {
                $0.kind == .stock && $0.message.contains(item.name)
            }
            if !alreadyFlagged {
                pushNotification(
                    kind: .stock,
                    title: L10n.t("Baigiasi sandėlyje", "Running low in stock", "Заканчивается на складе"),
                    message: L10n.t("\(item.name) — liko \(item.quantityText)", "\(item.name) — \(item.quantityText) left", "\(item.name) — осталось \(item.quantityText)")
                )
            }
        }
    }

    // MARK: - Persistence

    private func persistJobs() { store.save(jobs, key: "jobs") }

    private func persistClients() {
        store.save(customers, key: "customers")
        store.save(vehicles, key: "vehicles")
        store.save(leads, key: "leads")
    }

    private func persistInventory() {
        store.save(inventory, key: "inventory")
        store.save(movements, key: "movements")
    }

    private func persistShifts() { store.save(shifts, key: "shifts") }

    private func persistStaff() { store.save(staff, key: "staff") }

    func persistSecurity() {
        store.save(auditEvents, key: "audit")
        store.save(consents, key: "consents")
        store.save(sessions, key: "sessions")
        store.save(settings, key: "settings")
        store.save(dataRequests, key: "dataRequests")
        store.save(studioProfile, key: "studioProfile")
    }

    // MARK: - Senis

    func addSenis(_ record: SenisRecord) {
        senis.removeAll { $0.id == record.id }
        senis.insert(record, at: 0)
        store.save(senis, key: "senis")
        if record.kind != "chat" { logAudit(.assistantAction, object: record.kind, details: String(record.text.prefix(120))) }
        sync.schedulePush()
    }

    func updateSenis(_ record: SenisRecord) {
        guard let index = senis.firstIndex(where: { $0.id == record.id }) else { return }
        senis[index] = record
        store.save(senis, key: "senis")
        if record.kind != "chat" { logAudit(.assistantAction, object: "\(record.kind):\(record.status)", details: String(record.text.prefix(120))) }
        sync.schedulePush()
    }

    func removeSenis(id: String) {
        let record = senis.first { $0.id == id }
        senis.removeAll { $0.id == id }
        store.save(senis, key: "senis")
        if let record, record.kind != "chat" { logAudit(.assistantAction, object: "\(record.kind):removed", details: String(record.text.prefix(120))) }
        sync.schedulePush()
    }

    /// Saves the studio's requisites. Only a manager may: these values print on
    /// every invoice and name the data-protection operator, so they are not a
    /// cosmetic preference. Returns false when the role may not.
    @discardableResult
    func updateStudioProfile(_ profile: StudioProfile) -> Bool {
        guard can(.staffManage) else { return false }
        guard profile != studioProfile else { return true }
        studioProfile = profile
        persistSecurity()
        // The values themselves are business requisites, not secrets, but the
        // journal records only that they changed — consistent with every other
        // settings event.
        logAudit(.profileUpdated, object: profile.displayName)
        return true
    }

    // MARK: - Audit journal

    /// Appends an immutable record of what just happened. Never called with a
    /// password, a token or any other secret — only business facts.
    func logAudit(_ action: AuditAction, object: String = "", details: String = "", objectID: UUID? = nil) {
        logAuditAs(
            name: account?.fullName ?? L10n.t("Nežinomas naudotojas", "Unknown user", "Неизвестный пользователь"),
            role: role,
            action: action,
            object: object,
            details: details,
            objectID: objectID
        )
    }

    private func logAuditAs(
        name: String,
        role: StaffRole,
        action: AuditAction,
        object: String = "",
        details: String = "",
        objectID: UUID? = nil
    ) {
        auditEvents.insert(
            AuditEvent(
                actorName: name,
                actorRole: role,
                action: action,
                object: object,
                details: details,
                objectID: objectID
            ),
            at: 0
        )
        // Hard ceiling so the journal can never grow without bound on a device.
        if auditEvents.count > 2_000 {
            auditEvents = Array(auditEvents.prefix(2_000))
        }
        store.save(auditEvents, key: "audit")
    }

    func auditEvents(group: AuditGroup) -> [AuditEvent] {
        guard can(.auditRead) else { return [] }
        guard group != .all else { return auditEvents }
        return auditEvents.filter { $0.action.group == group }
    }

    /// Retention policy: entries older than the configured window are deleted
    /// automatically on every launch.
    func purgeExpiredAudit() {
        let days = max(settings.auditRetentionDays, 30)
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        let before = auditEvents.count
        auditEvents.removeAll { $0.date < cutoff }
        if auditEvents.count != before {
            store.save(auditEvents, key: "audit")
        }
    }

    // MARK: - Consent

    func activeConsent(_ type: ConsentType) -> ConsentRecord? {
        consents.last {
            $0.accountEmail == account?.email
                && $0.type == type
                && $0.isActive
                && $0.policyVersion == Self.policyVersion
        }
    }

    func hasConsent(_ type: ConsentType) -> Bool {
        activeConsent(type) != nil
    }

    /// True when the person still has to review the current version of the
    /// documents — shown right after sign-in, never pre-ticked.
    var needsConsent: Bool {
        guard account != nil else { return false }
        return !hasConsent(.personalData)
    }

    func grantConsent(_ type: ConsentType, email: String? = nil, source: String = "sign_in") {
        let address = email ?? account?.email ?? ""
        guard !address.isEmpty else { return }
        guard !consents.contains(where: {
            $0.accountEmail == address && $0.type == type && $0.isActive && $0.policyVersion == Self.policyVersion
        }) else { return }

        consents.append(ConsentRecord(
            accountEmail: address,
            type: type,
            policyVersion: Self.policyVersion,
            source: source
        ))
        persistSecurity()
        logAudit(.consentGranted, object: type.title, details: L10n.t("Redakcija \(Self.policyVersion)", "Revision \(Self.policyVersion)", "Редакция \(Self.policyVersion)"))
    }

    func revokeConsent(_ type: ConsentType) {
        guard !type.isRequired else { return }
        for index in consents.indices where consents[index].type == type
            && consents[index].accountEmail == account?.email
            && consents[index].isActive {
            consents[index].revokedAt = Date()
        }
        persistSecurity()
        logAudit(.consentRevoked, object: type.title)
    }

    var consentHistory: [ConsentRecord] {
        consents
            .filter { $0.accountEmail == account?.email }
            .sorted { $0.grantedAt > $1.grantedAt }
    }

    // MARK: - Settings

    func setAppLock(_ enabled: Bool) {
        settings.isAppLockEnabled = enabled
        persistSecurity()
        logAudit(.appLockChanged, details: enabled ? L10n.t("Įjungta", "On", "Включена") : L10n.t("Išjungta", "Off", "Выключена"))
    }

    func setNotificationKind(_ kind: NotificationKind, enabled: Bool) {
        // Security alerts cannot be silenced — a person must never be able to
        // hide that someone signed in to their account.
        guard !kind.isMandatory else { return }
        if enabled {
            settings.mutedNotificationKinds.remove(kind)
        } else {
            settings.mutedNotificationKinds.insert(kind)
        }
        persistSecurity()
    }

    func setAuditRetention(days: Int) {
        settings.auditRetentionDays = max(days, 30)
        persistSecurity()
        purgeExpiredAudit()
    }

    /// Light, dark or follow the device. Applied live, no relaunch.
    func setAppearance(_ appearance: AppAppearance) {
        guard settings.appearance != appearance else { return }
        settings.appearance = appearance
        persistSecurity()
    }

    /// Pins or unpins a Studio section so it sits at the top of the control
    /// centre. Purely a convenience: pinning never grants access to anything.
    func toggleStudioPin(_ sectionID: String) {
        if let index = settings.pinnedStudioSections.firstIndex(of: sectionID) {
            settings.pinnedStudioSections.remove(at: index)
        } else {
            // A short list stays useful; an unbounded one becomes another menu.
            guard settings.pinnedStudioSections.count < 6 else { return }
            settings.pinnedStudioSections.append(sectionID)
        }
        persistSecurity()
    }

    func isStudioPinned(_ sectionID: String) -> Bool {
        settings.pinnedStudioSections.contains(sectionID)
    }

    func setLanguage(_ language: AppLanguage) {
        guard settings.language != language else { return }
        settings.language = language
        L10n.setLanguage(language)
        persistSecurity()
        logAudit(.languageChanged, object: language.title)
    }

    /// Turns system alerts on, asking for permission in context. Returns false
    /// when the person declined at the OS level.
    @discardableResult
    func enableSystemPush() async -> Bool {
        let granted = await pushService.requestAuthorization()
        settings.isSystemPushEnabled = granted
        persistSecurity()
        return granted
    }

    func disableSystemPush() {
        settings.isSystemPushEnabled = false
        persistSecurity()
    }

    // MARK: - Backup and restore

    /// Writes a complete, restorable copy of the studio database to a file.
    ///
    /// Passwords are deliberately excluded: they live in the Keychain and are
    /// re-issued by the manager after a restore. A backup that could unlock
    /// accounts would be a bigger risk than the loss it protects against.
    func createBackup(logged: Bool = true) throws -> URL {
        guard can(.dataExport) else { throw BackupError.notAllowed }

        let backup = StudioBackup(
            createdAt: Date(),
            createdBy: account?.fullName ?? "",
            appVersion: Self.appVersion,
            staff: staff,
            customers: customers,
            vehicles: vehicles,
            leads: leads,
            services: services,
            jobs: jobs,
            payments: payments,
            inventory: inventory,
            movements: movements,
            shifts: shifts,
            consents: consents,
            dataRequests: dataRequests,
            audit: auditEvents,
            invoiceCounter: invoiceCounter
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(backup) else { throw OperationError.exportFailed }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmm"
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Documents", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("UNIQUE-backup-\(formatter.string(from: Date())).json")
        try data.write(to: url, options: .atomic)

        if logged {
            logAudit(
                .dataExported,
                object: L10n.t("Atsarginė kopija", "Backup", "Резервная копия"),
                details: backup.summary
            )
        }
        return url
    }

    /// Reads a backup file and verifies it *without* touching current data, so a
    /// person can see what they are about to overwrite before deciding.
    func inspectBackup(at url: URL) throws -> StudioBackup {
        guard can(.dataPurge) else { throw BackupError.notAllowed }

        // A file handed over by the system picker lives outside the sandbox.
        let needsScope = url.startAccessingSecurityScopedResource()
        defer { if needsScope { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url) else { throw BackupError.unreadable }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let backup = try? decoder.decode(StudioBackup.self, from: data) else {
            throw BackupError.unreadable
        }
        guard backup.format <= StudioBackup.currentFormat else {
            throw BackupError.unsupportedFormat(backup.format)
        }
        guard !backup.jobs.isEmpty || !backup.customers.isEmpty || !backup.staff.isEmpty else {
            throw BackupError.empty
        }
        return backup
    }

    /// Replaces the studio database with a verified backup.
    ///
    /// The audit journal is merged, never replaced: restoring must not be a way
    /// to erase the record of what happened before it. The restore itself is
    /// appended to that journal as well.
    func restore(from backup: StudioBackup) throws {
        guard can(.dataPurge) else { throw BackupError.notAllowed }

        staff = backup.staff
        customers = backup.customers
        vehicles = backup.vehicles
        leads = backup.leads
        services = backup.services
        jobs = backup.jobs
        payments = backup.payments
        inventory = backup.inventory
        movements = backup.movements
        shifts = backup.shifts
        consents = backup.consents
        dataRequests = backup.dataRequests
        invoiceCounter = backup.invoiceCounter

        // Union by identity, newest first, so neither history is lost.
        var seen = Set<UUID>()
        auditEvents = (backup.audit + auditEvents)
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.date > $1.date }

        persistStaff()
        persistClients()
        persistJobs()
        persistInventory()
        persistShifts()
        persistSecurity()
        store.save(payments, key: "payments")
        store.save(services, key: "services")
        store.save(invoiceCounter, key: "invoiceCounter")

        logAudit(
            .dataPurged,
            object: L10n.t("Atkūrimas iš kopijos", "Restored from backup", "Восстановление из копии"),
            details: L10n.t(
                "Kopija nuo \(Formatters.historyDate(backup.createdAt)) · \(backup.summary)", "Backup from \(Formatters.historyDate(backup.createdAt)) · \(backup.summary)", "Копия от \(Formatters.historyDate(backup.createdAt)) · \(backup.summary)"
            )
        )
        refreshStockAlerts()
    }

    // MARK: - Data subject requests

    /// Builds a full machine-readable snapshot of everything the studio stores.
    /// Used for the "Export data" action; photo binaries are referenced,
    /// not inlined, so the file stays shareable.
    func exportJSON() throws -> String {
        guard can(.dataExport) else { throw OperationError.notAllowed }
        // Exports are heavy and carry everything the studio holds — three per hour.
        let key = "export:\(account?.email ?? "")"
        guard rateLimiter.allow(key, rule: .dataExport) else {
            throw OperationError.tooManyRequests(rateLimiter.retryAfter(key, rule: .dataExport))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        let snapshot = ExportSnapshot(
            exportedAt: Date(),
            exportedBy: account?.fullName ?? "",
            appVersion: Self.appVersion,
            policyVersion: Self.policyVersion,
            customers: customers,
            vehicles: vehicles,
            leads: leads,
            services: services,
            jobs: jobs,
            payments: payments,
            inventory: inventory,
            shifts: shifts,
            consents: consents,
            audit: auditEvents
        )
        guard let data = try? encoder.encode(snapshot),
              let text = String(data: data, encoding: .utf8) else { throw OperationError.exportFailed }
        logAudit(.dataExported, object: L10n.t("Pilnas JSON eksportas", "Full JSON export", "Полная выгрузка JSON"), details: L10n.t("\(jobs.count) užsakymų, \(customers.count) klientų", "\(jobs.count) orders, \(customers.count) clients", "\(jobs.count) заказов, \(customers.count) клиентов"))
        analytics.track(.dataExported, screen: "security", role: role, isAllowed: hasConsent(.analytics))
        return text
    }

    /// A client-scoped extract: everything the studio holds about one person.
    func exportClientJSON(customerID: UUID) -> String {
        guard can(.dataExport), let customer = customer(id: customerID) else { return "" }
        guard rateLimiter.allow("export:\(account?.email ?? "")", rule: .dataExport) else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        let clientJobs = jobs(forCustomer: customerID)
        let jobIDs = Set(clientJobs.map(\.id))
        let extract = ClientExtract(
            exportedAt: Date(),
            customer: customer,
            vehicles: vehicles(for: customerID),
            jobs: clientJobs,
            payments: payments.filter { jobIDs.contains($0.jobID) }
        )
        guard let data = try? encoder.encode(extract),
              let text = String(data: data, encoding: .utf8) else { return "" }
        logAudit(.dataExported, object: customer.fullName, details: L10n.t("Kliento duomenų eksportas", "Client data export", "Выгрузка данных клиента"), objectID: customerID)
        return text
    }

    /// Erases a client's personal data while keeping the financial records the
    /// studio is obliged to retain — orders stay, the person becomes anonymous.
    enum CustomerDeletion: Equatable { case deleted, hasOrders(Int), notAllowed }

    /// Deletes a client completely when there is no order history behind them.
    /// A client with orders is bookkeeping (kept 10 years): the caller offers
    /// erasing the personal data instead, which removes them from the list too.
    @discardableResult
    func deleteCustomer(id: UUID) -> CustomerDeletion {
        guard can(.dataPurge), let customer = customer(id: id) else { return .notAllowed }
        let orders = jobs.filter { $0.clientID == id }.count
        guard orders == 0 else { return .hasOrders(orders) }
        customers.removeAll { $0.id == id }
        vehicles.removeAll { $0.customerID == id }
        persistClients()
        logAudit(
            .dataPurged,
            object: customer.fullName,
            details: L10n.t("Klientas pašalintas (užsakymų nebuvo)", "Client deleted (no orders)", "Клиент удалён (заказов не было)"),
            objectID: id
        )
        return .deleted
    }

    /// Clients whose personal data was erased stay only as anonymous rows behind
    /// old orders; they are not shown in the client list.
    static func isErasedClient(_ customer: Customer) -> Bool {
        customer.phone.isEmpty && ["Pašalintas klientas", "Deleted client", "Удалённый клиент"].contains(customer.fullName)
    }

    func anonymizeCustomer(id: UUID) {
        guard can(.dataPurge), let customer = customer(id: id) else { return }
        let label = L10n.t("Pašalintas klientas", "Deleted client", "Удалённый клиент")

        if let index = customers.firstIndex(where: { $0.id == id }) {
            customers[index].fullName = label
            customers[index].phone = ""
            customers[index].email = ""
            customers[index].note = ""
        }
        for index in vehicles.indices where vehicles[index].customerID == id {
            vehicles[index].plate = "—"
        }
        for index in jobs.indices where jobs[index].clientID == id {
            jobs[index].customerName = label
            jobs[index].customerPhone = ""
            jobs[index].plate = "—"
            jobs[index].checkIn?.signature = nil
        }
        persistClients()
        persistJobs()
        logAudit(
            .dataPurged,
            object: customer.fullName,
            details: L10n.t("Asmens duomenys nuasmeninti, finansiniai įrašai išsaugoti", "Personal data anonymised, financial records kept", "Персональные данные обезличены, финансовые записи сохранены"),
            objectID: id
        )
    }

    // MARK: - Data subject request workflow

    var openDataRequests: [DataRequest] {
        dataRequests.filter { $0.status.isOpen }.sorted { $0.createdAt < $1.createdAt }
    }

    var overdueDataRequests: [DataRequest] {
        dataRequests.filter(\.isOverdue)
    }

    var sortedDataRequests: [DataRequest] {
        dataRequests.sorted { lhs, rhs in
            if lhs.status.isOpen != rhs.status.isOpen { return lhs.status.isOpen }
            return lhs.createdAt > rhs.createdAt
        }
    }

    /// Registers an incoming request from a client. The clock starts here, and
    /// the record is what proves the studio answered in time.
    @discardableResult
    func openDataRequest(
        kind: DataRequestKind,
        subjectName: String,
        subjectID: UUID? = nil,
        note: String = ""
    ) throws -> DataRequest {
        guard can(.dataRequestsManage) else { throw OperationError.notAllowed }
        let name = try Validator.text(subjectName, field: L10n.t("Prašytojo vardas", "Requester name", "Имя заявителя"))
        let safeNote = try Validator.text(
            note,
            field: L10n.t("Komentaras", "Note", "Комментарий"),
            required: false,
            limit: Validator.maxLongText
        )

        let request = DataRequest(
            kind: kind,
            subjectName: name,
            subjectID: subjectID,
            createdBy: account?.fullName ?? "",
            note: safeNote
        )
        dataRequests.insert(request, at: 0)
        persistSecurity()
        logAudit(.dataRequestOpened, object: kind.title, details: name, objectID: subjectID)
        pushNotification(
            kind: .security,
            title: L10n.t("Naujas duomenų prašymas", "New data request", "Новое обращение по данным"),
            message: "\(kind.title) · \(name)"
        )
        return request
    }

    func advanceDataRequest(id: UUID, to status: DataRequestStatus, note: String = "") {
        guard can(.dataRequestsManage),
              let index = dataRequests.firstIndex(where: { $0.id == id }) else { return }
        // Only a manager may close a request — reception receives, management decides.
        if !status.isOpen, !can(.dataPurge) { return }

        dataRequests[index].status = status
        if !note.isEmpty {
            dataRequests[index].note = note
        }
        if !status.isOpen {
            dataRequests[index].resolvedAt = Date()
            dataRequests[index].resolvedBy = account?.fullName ?? ""
            logAudit(
                .dataRequestResolved,
                object: dataRequests[index].kind.title,
                details: "\(dataRequests[index].subjectName) · \(status.title)"
            )
        }
        persistSecurity()
    }

    // MARK: - Compliance snapshot

    /// What the manager needs to answer «is the studio in order?» in one glance.
    nonisolated struct ComplianceSummary: Sendable {
        let policyVersion: String
        let consentsGranted: Int
        let consentsRevoked: Int
        let openRequests: Int
        let overdueRequests: Int
        let completedRequests: Int
        let auditEntries: Int
        let retentionDays: Int
        let activeSessions: Int
        let failedSignIns: Int
        let thirdPartyServices: Int
        let environment: AppEnvironment
        let dataResidency: String
    }

    var complianceSummary: ComplianceSummary {
        ComplianceSummary(
            policyVersion: Self.policyVersion,
            consentsGranted: consents.filter(\.isActive).count,
            consentsRevoked: consents.filter { !$0.isActive }.count,
            openRequests: openDataRequests.count,
            overdueRequests: overdueDataRequests.count,
            completedRequests: dataRequests.filter { $0.status == .completed }.count,
            auditEntries: auditEvents.count,
            retentionDays: settings.auditRetentionDays,
            activeSessions: sessions.filter(\.isActive).count,
            failedSignIns: auditEvents.filter { $0.action == .signInFailed }.count,
            // Counted, not guessed: the app links no third-party SDK at all.
            thirdPartyServices: 0,
            environment: environment,
            dataResidency: backend.dataResidency
        )
    }

    /// Deletes the signed-in person's own account: the sign-in identity, the
    /// password credential, the open sessions and the consents.
    ///
    /// This is a real deletion, not a sign-out — after it the address can no
    /// longer be used to sign in, which is exactly what a person asking to
    /// delete their account expects (and what App Review requires of any app
    /// that lets an account be created in the first place).
    ///
    /// Orders, payments and journal entries stay: they are the studio's
    /// business records, not the person's personal data, and several of them
    /// must be retained by law. The person's own name remains on historical
    /// records for that reason, which the deletion screen states plainly.
    func deleteAccountFromDevice() {
        guard let account else { return }

        logAudit(
            .accountDeleted,
            object: account.fullName,
            details: L10n.t(
                "Paskyra ir slaptažodis pašalinti iš įrenginio", "Account and password removed from this device", "Учётная запись и пароль удалены с устройства"
            )
        )

        for index in sessions.indices where sessions[index].accountEmail == account.email && sessions[index].isActive {
            sessions[index].revokedAt = Date()
            sessions[index].endReason = .revoked
        }
        for index in consents.indices where consents[index].accountEmail == account.email && consents[index].isActive {
            consents[index].revokedAt = Date()
        }

        // The login identity itself goes, not just the local session. Without
        // this the address would still open the app — a deletion in name only.
        credentials.remove(email: account.email)
        if let index = staff.firstIndex(where: { $0.id == account.id }) {
            staff[index].isActive = false
            persistStaff()
        }

        settings = AppSettings()
        persistSecurity()
        secureStore.delete(key: "account")
        self.account = nil
        currentSessionID = nil
        requiresPasswordChange = false
        isLocked = false
        L10n.setLanguage(settings.language)
    }

    /// True when deleting this account would leave the studio with no manager.
    /// The deletion still proceeds — a person may always delete their own
    /// account — but the screen warns that the studio device will return to
    /// first-run setup afterwards.
    var isLastManagerAccount: Bool {
        guard let account, account.role == .manager else { return false }
        return staff.filter { $0.role == .manager && $0.isActive && $0.id != account.id }.isEmpty
    }

    // MARK: - Staff directory

    /// Everyone who can still sign in, managers first.
    var activeStaff: [StaffMember] {
        staff
            .filter(\.isActive)
            .sorted { lhs, rhs in
                if lhs.role != rhs.role {
                    return lhs.role.sortOrder < rhs.role.sortOrder
                }
                return lhs.fullName.localizedCaseInsensitiveCompare(rhs.fullName) == .orderedAscending
            }
    }

    var formerStaff: [StaffMember] {
        staff.filter { !$0.isActive }.sorted { $0.fullName < $1.fullName }
    }

    var masters: [StaffMember] {
        activeStaff.filter { $0.role == .master }
    }

    /// Who an order can be assigned to: the technicians, or — in a studio that
    /// has not added any yet — everyone active, so a new order is never unassigned.
    var assignableStaff: [StaffMember] {
        masters.isEmpty ? activeStaff : masters
    }

    func staffMember(id: UUID) -> StaffMember? {
        staff.first { $0.id == id }
    }

    /// Adds a colleague. The manager sets a starting password, which the person
    /// is forced to replace at their first sign-in — so nobody else ever knows
    /// the password that person works under.
    func addStaff(
        fullName: String,
        email: String,
        role: StaffRole,
        initialPassword: String
    ) throws -> StaffMember {
        guard can(.staffManage) else { throw OperationError.notAllowed }

        let name = try Validator.text(fullName, field: L10n.t("Vardas ir pavardė", "Full name", "Имя и фамилия"))
        let address = try Validator.email(email)
        _ = try Validator.password(initialPassword, email: address)

        guard !staff.contains(where: { $0.email == address && $0.isActive }) else {
            throw Validator.ValidationError.duplicateAccount
        }

        let member = StaffMember(
            fullName: name,
            email: address,
            role: role,
            initials: Self.initials(from: name)
        )
        guard credentials.set(email: address, password: initialPassword, mustChange: true) else {
            throw AuthError.credentialStorageFailed
        }

        // A returning colleague reuses their old record, keeping their history.
        staff.removeAll { $0.email == address }
        staff.append(member)
        persistStaff()
        logAudit(.staffAdded, object: name, details: role.title, objectID: member.id)
        return member
    }

    func updateStaffRole(id: UUID, role: StaffRole) throws {
        guard can(.staffManage) else { throw OperationError.notAllowed }
        guard let index = staff.firstIndex(where: { $0.id == id }) else {
            throw OperationError.notFound
        }
        // The studio must never be left without anyone who can manage it.
        if staff[index].role == .manager, role != .manager, remainingManagers(excluding: id) == 0 {
            throw OperationError.lastManager
        }
        guard staff[index].role != role else { return }

        let previous = staff[index].role
        staff[index].role = role
        persistStaff()
        if staff[index].id == account?.id {
            account = staff[index]
            secureStore.save(staff[index], key: "account")
        }
        logAudit(
            .staffRoleChanged,
            object: staff[index].fullName,
            details: "\(previous.title) → \(role.title)",
            objectID: id
        )
    }

    /// Closes a person's access. Their orders, shifts and journal entries stay —
    /// they are the studio's records, not the person's.
    func deactivateStaff(id: UUID) throws {
        guard can(.staffManage) else { throw OperationError.notAllowed }
        guard let index = staff.firstIndex(where: { $0.id == id }) else {
            throw OperationError.notFound
        }
        if staff[index].role == .manager, remainingManagers(excluding: id) == 0 {
            throw OperationError.lastManager
        }

        staff[index].isActive = false
        let email = staff[index].email
        persistStaff()
        credentials.remove(email: email)
        // Closed access closes every way in: passwords and passkeys.
        passkeys.removeAll { $0.email == email.lowercased() }
        store.save(passkeys, key: "passkeys")

        // Any session that person had open dies with their access.
        for sessionIndex in sessions.indices
        where sessions[sessionIndex].accountEmail == email && sessions[sessionIndex].isActive {
            sessions[sessionIndex].revokedAt = Date()
            sessions[sessionIndex].endReason = .revoked
        }
        persistSecurity()
        logAudit(.staffDeactivated, object: staff[index].fullName, objectID: id)

        if account?.id == id { signOut() }
    }

    /// Issues a fresh starting password for someone who forgot theirs. The
    /// manager never learns the password the person will end up using.
    func resetStaffPassword(id: UUID, newPassword: String) throws {
        guard can(.staffManage) else { throw OperationError.notAllowed }
        guard let member = staff.first(where: { $0.id == id && $0.isActive }) else {
            throw OperationError.notFound
        }
        _ = try Validator.password(newPassword, email: member.email)
        guard credentials.set(email: member.email, password: newPassword, mustChange: true) else {
            throw AuthError.credentialStorageFailed
        }
        for sessionIndex in sessions.indices
        where sessions[sessionIndex].accountEmail == member.email && sessions[sessionIndex].isActive {
            sessions[sessionIndex].revokedAt = Date()
            sessions[sessionIndex].endReason = .revoked
        }
        persistSecurity()
        logAudit(.passwordReset, object: member.fullName, objectID: id)

        if account?.id == id { signOut() }
    }

    /// The signed-in person replaces their own password. Requires the current
    /// one, so a borrowed unlocked device cannot be used to take the account.
    func changeOwnPassword(current: String, new: String) throws {
        guard let account else { throw AuthError.invalidCredentials }
        guard credentials.verify(email: account.email, password: current) != nil else {
            throw AuthError.currentPasswordWrong
        }
        guard current != new else { throw AuthError.passwordReused }
        _ = try Validator.password(new, email: account.email)
        guard credentials.set(email: account.email, password: new) else {
            throw AuthError.credentialStorageFailed
        }
        requiresPasswordChange = false
        logAudit(.passwordChanged, object: account.fullName)
        pushNotification(
            kind: .security,
            title: L10n.t("Slaptažodis pakeistas", "Password changed", "Пароль изменён"),
            message: Formatters.historyDate(Date())
        )
    }

    private func remainingManagers(excluding id: UUID) -> Int {
        staff.filter { $0.isActive && $0.role == .manager && $0.id != id }.count
    }

    // MARK: - Static helpers

    /// Password given to the demonstration accounts outside production. It is
    /// never used in a production build, where the directory starts empty.
    static let demoPassword = "unique2026"

    /// The demonstration team, present in development and TestFlight only.
    static let demoStaff: [StaffMember] = [
        StaffMember(fullName: "Mantas Jonaitis", email: "mantas@uniquemotorworks.lt", role: .manager, initials: "MJ"),
        StaffMember(fullName: "Rūta Petrauskienė", email: "ruta@uniquemotorworks.lt", role: .reception, initials: "RP"),
        StaffMember(fullName: "Tomas Kazlauskas", email: "tomas@uniquemotorworks.lt", role: .master, initials: "TK"),
        StaffMember(fullName: "Eglė Vaitkutė", email: "egle@uniquemotorworks.lt", role: .master, initials: "EV"),
        StaffMember(fullName: "Darius Stankevičius", email: "darius@uniquemotorworks.lt", role: .master, initials: "DS"),
    ]

    static func displayName(from email: String) -> String {
        let handle = email.split(separator: "@").first.map(String.init) ?? email
        return handle
            .split(whereSeparator: { $0 == "." || $0 == "_" || $0 == "-" })
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
            .joined(separator: " ")
    }

    static func initials(from name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }
        return letters.joined().uppercased()
    }

    private static func seedNotifications() -> [AppNotification] {
        [
            AppNotification(
                kind: .job,
                title: L10n.t("Rezervacija patvirtinta", "Booking confirmed", "Запись подтверждена"),
                message: "BMW X5 · Detalus automobilio valymas, boksas 2",
                date: Date().addingTimeInterval(-1800)
            ),
            AppNotification(
                kind: .shift,
                title: L10n.t("Pamaina prasideda 09:00", "Shift starts at 09:00", "Смена начинается в 09:00"),
                message: L10n.t("Nepamirškite pažymėti pamainos pradžios", "Don't forget to clock in", "Не забудьте отметиться на смене"),
                date: Date().addingTimeInterval(-5400)
            ),
        ]
    }
}

// MARK: - Studio sync

extension AppStore {
    private typealias Change = (id: String, data: [String: Any]?)

    private func syncList<T: Encodable>(_ items: [T], wireID: (T) -> String) -> [String: [String: Any]] {
        var out: [String: [String: Any]] = [:]
        for item in items {
            if let object = SyncJSON.object(item) { out[wireID(item)] = object }
        }
        return out
    }

    /// Applies remote changes to a list: replace by id, append new, drop tombstones.
    private func syncMerge<T: Codable>(_ items: [T], collection: String, changes: [Change], wireID: (T) -> String) -> [T] {
        var byID: [String: T] = [:]
        var order: [String] = []
        for item in items {
            let id = wireID(item)
            if byID[id] == nil { order.append(id) }
            byID[id] = item
        }
        for change in changes {
            let id = change.id.lowercased()
            guard let data = change.data else {
                byID[id] = nil
                continue
            }
            let existing = byID[id].flatMap { SyncJSON.object($0) }
            let local = codec.fromWire(collection: collection, wire: data, existing: existing)
            guard let value = SyncJSON.decode(T.self, from: local) else {
                print("Sync: could not read \(collection) record")
                continue
            }
            if byID[id] == nil { order.append(id) }
            byID[id] = value
        }
        return order.compactMap { byID[$0] }
    }

    private func listAdapter<T: Codable & Identifiable>(
        _ collection: String,
        key: String,
        read: @escaping (AppStore) -> [T],
        write: @escaping (AppStore, [T]) -> Void
    ) -> SyncAdapter where T.ID == UUID {
        listAdapter(collection, key: key, wireID: { $0.id.uuidString.lowercased() }, read: read, write: write)
    }

    /// Collections keyed by a string id (Senis records: "chat-<person>-<day>").
    private func listAdapter<T: Codable & Identifiable>(
        _ collection: String,
        key: String,
        read: @escaping (AppStore) -> [T],
        write: @escaping (AppStore, [T]) -> Void
    ) -> SyncAdapter where T.ID == String {
        listAdapter(collection, key: key, wireID: { $0.id.lowercased() }, read: read, write: write)
    }

    private func listAdapter<T: Codable>(
        _ collection: String,
        key: String,
        wireID: @escaping (T) -> String,
        read: @escaping (AppStore) -> [T],
        write: @escaping (AppStore, [T]) -> Void
    ) -> SyncAdapter {
        SyncAdapter(
            collection: collection,
            list: { [unowned self] in self.syncList(read(self), wireID: wireID) },
            apply: { [unowned self] changes in
                let next = self.syncMerge(read(self), collection: collection, changes: changes, wireID: wireID)
                write(self, next)
                self.store.save(next, key: key)
            },
            toWire: { [unowned self] record in self.codec.toWire(collection: collection, local: record) }
        )
    }

    func registerSync() {
        sync.register([
            listAdapter("staff", key: "staff", read: { $0.staff }, write: { store, next in
                store.staff = next
                store.reconcileAccountAfterSync()
            }),
            listAdapter("services", key: "services", read: { $0.services }, write: { $0.services = $1 }),
            listAdapter("zones", key: "zones", read: { $0.zones }, write: { store, next in
                store.zones = next
                store.ensureStructure()
            }),
            listAdapter("passkeys", key: "passkeys", read: { $0.passkeys }, write: { $0.passkeys = $1 }),
            listAdapter("offers", key: "offers", read: { $0.offers }, write: { $0.offers = $1 }),
            listAdapter("cashClosings", key: "cashClosings", read: { $0.cashClosings }, write: { $0.cashClosings = $1 }),
            listAdapter("bays", key: "bays", read: { $0.bays }, write: { store, next in
                store.bays = next
                store.ensureStructure()
            }),
            listAdapter("customers", key: "customers", read: { $0.customers }, write: { $0.customers = $1 }),
            listAdapter("vehicles", key: "vehicles", read: { $0.vehicles }, write: { $0.vehicles = $1 }),
            listAdapter("leads", key: "leads", read: { $0.leads }, write: { $0.leads = $1 }),
            listAdapter("inventory", key: "inventory", read: { $0.inventory }, write: { store, next in
                store.inventory = next
                store.refreshStockAlerts()
            }),
            listAdapter("movements", key: "movements", read: { $0.movements }, write: { $0.movements = $1 }),
            listAdapter("jobs", key: "jobs", read: { $0.jobs }, write: { store, next in
                let previous = store.jobs
                store.jobs = next
                store.ensureStructure()
                store.announceRemoteJobChanges(from: previous, to: next)
            }),
            listAdapter("payments", key: "payments", read: { $0.payments }, write: { $0.payments = $1 }),
            listAdapter("shifts", key: "shifts", read: { $0.shifts }, write: { $0.shifts = $1 }),
            listAdapter("audit", key: "audit", read: { $0.auditEvents }, write: { $0.auditEvents = $1 }),
            listAdapter("consents", key: "consents", read: { $0.consents }, write: { $0.consents = $1 }),
            listAdapter("dataRequests", key: "dataRequests", read: { $0.dataRequests }, write: { $0.dataRequests = $1 }),
            listAdapter("senis", key: "senis", read: { $0.senis }, write: { $0.senis = $1 }),
            SyncAdapter(
                collection: "meta",
                list: { [unowned self] in
                    var out: [String: [String: Any]] = ["invoiceCounter": ["value": self.invoiceCounter]]
                    out["studioProfile"] = SyncJSON.object(self.studioProfile)
                    return out
                },
                apply: { [unowned self] changes in
                    for change in changes {
                        guard let data = change.data else { continue }
                        if change.id == "studioProfile" {
                            let local = self.codec.fromWire(collection: "studioProfile", wire: data, existing: SyncJSON.object(self.studioProfile))
                            if let profile = SyncJSON.decode(StudioProfile.self, from: local) {
                                self.studioProfile = profile
                                self.store.save(profile, key: "studioProfile")
                            }
                        } else if change.id == "invoiceCounter" {
                            // Counters only move forward: two devices never reuse a number.
                            let remote = (data["value"] as? NSNumber)?.intValue ?? 0
                            if remote > self.invoiceCounter {
                                self.invoiceCounter = remote
                                self.store.save(remote, key: "invoiceCounter")
                            }
                        }
                    }
                },
                toWire: { [unowned self] record in
                    record["value"] != nil ? record : self.codec.toWire(collection: "studioProfile", local: record)
                }
            ),
            SyncAdapter(
                collection: "credentials",
                list: { [unowned self] in self.credentials.exportWire() },
                apply: { [unowned self] changes in self.credentials.importWire(changes) }
            ),
        ])
    }

    /// Another device deactivated or changed this account: follow it here.
    /// Only a deliberate deactivation signs out; a staff list that does not
    /// (yet) contain this person — a partial pull, an e-mail in other letter
    /// case — never does.
    private func reconcileAccountAfterSync() {
        guard let current = account else { return }
        guard let member = staff.first(where: { $0.id == current.id || $0.email.lowercased() == current.email.lowercased() }) else { return }
        guard member.isActive else {
            signOutSilently(reason: .revoked)
            setSignOutNotice(L10n.t("Vadovas uždarė jūsų prieigą.", "A manager closed your access.", "Руководитель закрыл ваш доступ."))
            return
        }
        if member != current {
            account = member
            secureStore.save(member, key: "account")
        }
    }

    var syncPhase: SyncPhase { sync.config == nil ? .off : sync.phase }

    /// Connects this device to the studio and starts syncing straight away.
    func connectSync(_ config: SyncConfig) {
        sync.configure(config)
        sync.start()
        Task { await sync.sync() }
    }

    /// Joins an existing studio with a pairing code. The studio's data replaces
    /// whatever this device held, so tests or an old install never leak into it.
    func joinStudio(_ config: SyncConfig) {
        sync.stop()
        jobs = []
        customers = []
        vehicles = []
        leads = []
        services = []
        payments = []
        inventory = []
        movements = []
        shifts = []
        staff = []
        auditEvents = []
        consents = []
        dataRequests = []
        senis = []
        zones = []
        bays = []
        passkeys = []
        offers = []
        cashClosings = []
        for key in ["jobs", "customers", "vehicles", "leads", "services", "zones", "bays", "passkeys", "offers", "cashClosings", "payments", "inventory",
                    "movements", "shifts", "staff", "audit", "consents", "dataRequests", "senis"] {
            store.save([String](), key: key)
        }
        credentials.removeAll()
        account = nil
        currentSessionID = nil
        isLocked = false
        secureStore.delete(key: "account")
        refreshStockAlerts()
        connectSync(config)
    }

    func disconnectSync() {
        sync.stop()
        sync.configure(nil)
        sync.start()
    }

    func syncNow() {
        Task {
            await sync.sync()
            ensureStructure()
        }
    }
}

// MARK: - Zones and bays (Zona → Boksas)

extension AppStore {
    /// Defaults the first time, plus a bay for every legacy bay number. Waits
    /// for the first sync on a linked device; converges (writes nothing once
    /// the structure is complete), so it is safe to call after every change.
    func ensureStructure() {
        guard account != nil else { return }
        if sync.config != nil && sync.lastSyncAt == nil { return }
        let initialized = store.load(Bool.self, key: "zonesInitialized") ?? false
        let add = Zones.missingStructure(zones: zones, bays: bays, jobs: jobs, initialized: initialized)
        if !add.zones.isEmpty {
            zones += add.zones.filter { z in !zones.contains { $0.id == z.id } }
            store.save(zones, key: "zones")
        }
        if !add.bays.isEmpty {
            bays += add.bays.filter { b in !bays.contains { $0.id == b.id } }
            store.save(bays, key: "bays")
        }
        if !initialized && !zones.isEmpty { store.save(true, key: "zonesInitialized") }
        if !add.zones.isEmpty || !add.bays.isEmpty { sync.schedulePush() }
    }

    private func saveStructure(_ object: String, _ details: String) {
        store.save(zones, key: "zones")
        store.save(bays, key: "bays")
        logAudit(.structureChanged, object: object, details: details)
    }

    func placeLabel(_ job: Job) -> String { Zones.placeLabel(zones: zones, bays: bays, job: job) }

    /// Bookable bays (active bay of an active zone), zone by zone.
    var bookableBays: [BayOption] { Zones.calendarBays(zones: zones, bays: bays).filter(\.bookable) }

    @discardableResult
    func addZone(_ name: String) -> StructureError? {
        guard can(.structureManage) else { return nil }
        if let error = Zones.zoneNameError(zones, name: name) { return error }
        let zone = Zone(name: name.trimmingCharacters(in: .whitespaces), order: Zones.nextOrder(Zones.visibleZones(zones).map(\.order)))
        zones.append(zone)
        saveStructure(zone.name, L10n.t("Pridėta zona", "Zone added", "Добавлена зона"))
        return nil
    }

    @discardableResult
    func renameZone(_ id: String, to name: String) -> StructureError? {
        guard can(.structureManage), let index = zones.firstIndex(where: { $0.id == id }) else { return nil }
        if let error = Zones.zoneNameError(zones, name: name, except: id) { return error }
        let previous = zones[index].name
        zones[index].name = name.trimmingCharacters(in: .whitespaces)
        saveStructure(zones[index].name, "\(previous) → \(zones[index].name)")
        return nil
    }

    func setZoneActive(_ id: String, _ active: Bool) {
        guard can(.structureManage), let index = zones.firstIndex(where: { $0.id == id }) else { return }
        zones[index].active = active
        saveStructure(zones[index].name, active ? L10n.t("Zona įjungta", "Zone activated", "Зона включена") : L10n.t("Zona išjungta", "Zone deactivated", "Зона отключена"))
    }

    func moveZone(_ id: String, by direction: Int) {
        guard can(.structureManage) else { return }
        var list = Zones.visibleZones(zones)
        guard let index = list.firstIndex(where: { $0.id == id }), list.indices.contains(index + direction) else { return }
        list.swapAt(index, index + direction)
        for (position, zone) in list.enumerated() {
            if let i = zones.firstIndex(where: { $0.id == zone.id }) { zones[i].order = position + 1 }
        }
        store.save(zones, key: "zones")
    }

    func deleteZone(_ id: String) -> DeleteCheck {
        guard can(.structureManage) else { return .blocked(activeJobs: 0) }
        let check = Zones.checkDeleteZone(jobs, bays: bays, zoneID: id)
        guard case .allowed(let archive) = check else { return check }
        let name = zones.first { $0.id == id }?.name ?? ""
        if archive {
            let used = Set(jobs.map(Zones.jobBayID))
            for index in zones.indices where zones[index].id == id {
                zones[index].archived = true
                zones[index].active = false
            }
            bays.removeAll { $0.zoneId == id && !used.contains($0.id) }
            for index in bays.indices where bays[index].zoneId == id {
                bays[index].archived = true
                bays[index].active = false
            }
        } else {
            zones.removeAll { $0.id == id }
            bays.removeAll { $0.zoneId == id }
        }
        saveStructure(name, L10n.t("Zona pašalinta", "Zone deleted", "Зона удалена"))
        return check
    }

    @discardableResult
    func addBays(to zoneID: String, count: Int) -> Int {
        guard can(.structureManage), zones.contains(where: { $0.id == zoneID }) else { return 0 }
        let amount = min(max(count, 0), 200)
        guard amount > 0 else { return 0 }
        let names = Zones.nextBayNames(bays, zoneID: zoneID, count: amount, word: L10n.t("Boksas", "Bay", "Бокс"))
        let base = Zones.nextOrder(Zones.zoneBays(bays, zoneID: zoneID, includeInactive: true).map(\.order))
        for (offset, name) in names.enumerated() {
            bays.append(Bay(zoneId: zoneID, name: name, order: base + offset))
        }
        let zoneName = zones.first { $0.id == zoneID }?.name ?? ""
        saveStructure(zoneName, L10n.t("Pridėta boksų: \(names.count)", "Bays added: \(names.count)", "Добавлено боксов: \(names.count)"))
        return names.count
    }

    @discardableResult
    func renameBay(_ id: String, to name: String) -> StructureError? {
        guard can(.structureManage), let index = bays.firstIndex(where: { $0.id == id }) else { return nil }
        if let error = Zones.bayNameError(bays, zoneID: bays[index].zoneId, name: name, except: id) { return error }
        let previous = bays[index].name
        bays[index].name = name.trimmingCharacters(in: .whitespaces)
        saveStructure(bays[index].name, "\(previous) → \(bays[index].name)")
        return nil
    }

    func setBayActive(_ id: String, _ active: Bool) {
        guard can(.structureManage), let index = bays.firstIndex(where: { $0.id == id }) else { return }
        bays[index].active = active
        saveStructure(bays[index].name, active ? L10n.t("Boksas įjungtas", "Bay activated", "Бокс включён") : L10n.t("Boksas išjungtas", "Bay deactivated", "Бокс отключён"))
    }

    func moveBay(_ id: String, by direction: Int) {
        guard can(.structureManage), let bay = bays.first(where: { $0.id == id }) else { return }
        var list = Zones.zoneBays(bays, zoneID: bay.zoneId, includeInactive: true)
        guard let index = list.firstIndex(where: { $0.id == id }), list.indices.contains(index + direction) else { return }
        list.swapAt(index, index + direction)
        for (position, entry) in list.enumerated() {
            if let i = bays.firstIndex(where: { $0.id == entry.id }) { bays[i].order = position + 1 }
        }
        store.save(bays, key: "bays")
    }

    /// Moves a bay (and its bookings, which follow its id) to another zone.
    @discardableResult
    func moveBay(_ id: String, toZone zoneID: String) -> StructureError? {
        guard can(.structureManage), let index = bays.firstIndex(where: { $0.id == id }), bays[index].zoneId != zoneID else { return nil }
        if let error = Zones.bayNameError(bays, zoneID: zoneID, name: bays[index].name, except: id) { return error }
        let from = zones.first { $0.id == bays[index].zoneId }?.name ?? ""
        let to = zones.first { $0.id == zoneID }?.name ?? ""
        bays[index].order = Zones.nextOrder(Zones.zoneBays(bays, zoneID: zoneID, includeInactive: true).map(\.order))
        bays[index].zoneId = zoneID
        saveStructure(bays[index].name, "\(from) → \(to)")
        return nil
    }

    func deleteBay(_ id: String) -> DeleteCheck {
        guard can(.structureManage) else { return .blocked(activeJobs: 0) }
        let check = Zones.checkDeleteBay(jobs, bayID: id)
        guard case .allowed(let archive) = check else { return check }
        let name = bays.first { $0.id == id }?.name ?? ""
        if archive {
            if let index = bays.firstIndex(where: { $0.id == id }) {
                bays[index].archived = true
                bays[index].active = false
            }
        } else {
            bays.removeAll { $0.id == id }
        }
        saveStructure(name, L10n.t("Boksas pašalintas", "Bay deleted", "Бокс удалён"))
        return check
    }
}


// MARK: - Passkeys

extension AppStore {
    /// Face ID / Touch ID sign-in. Throws a readable error.
    func signInWithPasskey(service: PasskeyService, deviceName: String) async throws {
        if let lockoutUntil, lockoutUntil > Date() {
            throw AuthError.temporarilyLocked(Int(lockoutUntil.timeIntervalSinceNow))
        }
        let record = try await service.signIn(records: passkeys)
        guard let member = staff.first(where: { $0.email.lowercased() == record.email && $0.isActive }) else {
            throw AuthError.invalidCredentials
        }
        if let index = passkeys.firstIndex(where: { $0.id == record.id }) {
            passkeys[index].lastUsedAt = Date()
            store.save(passkeys, key: "passkeys")
        }
        // A passkey proves the person; a temporary password must still be replaced.
        completeSignIn(member, mustChangePassword: credentials.credential(for: member.email)?.mustChangePassword ?? false, deviceName: deviceName, method: "passkey")
    }

    func addPasskey(service: PasskeyService, deviceName: String) async throws {
        guard let account else { return }
        let record = try await service.register(email: account.email, displayName: account.fullName, userID: account.id.uuidString.lowercased(), deviceName: deviceName)
        passkeys.removeAll { $0.id == record.id }
        passkeys.append(record)
        store.save(passkeys, key: "passkeys")
        logAudit(.profileUpdated, object: "Passkey", details: L10n.t("Pridėtas · \(deviceName)", "Added · \(deviceName)", "Добавлен · \(deviceName)"))
    }

    func removePasskey(id: String) {
        guard let account, let record = passkeys.first(where: { $0.id == id }),
              record.email == account.email.lowercased() || can(.staffManage) else { return }
        passkeys.removeAll { $0.id == id }
        store.save(passkeys, key: "passkeys")
        logAudit(.profileUpdated, object: "Passkey", details: L10n.t("Pašalintas · \(record.deviceName)", "Removed · \(record.deviceName)", "Удалён · \(record.deviceName)"))
    }
}
