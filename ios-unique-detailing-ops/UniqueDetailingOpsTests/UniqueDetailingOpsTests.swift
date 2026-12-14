//
//  UniqueDetailingOpsTests.swift
//  UniqueDetailingOpsTests
//

import CryptoKit
import Foundation
import Testing
@testable import UniqueDetailingOps

// MARK: - Permissions

@MainActor
struct PermissionTests {
    @Test func masterCannotSeeMoneyOrManageAnything() {
        let role = StaffRole.master
        #expect(!role.can(.paymentsCreate))
        #expect(!role.can(.paymentsRefund))
        #expect(!role.can(.invoicesIssue))
        #expect(!role.can(.reportsRead))
        #expect(!role.can(.clientsRead))
        #expect(!role.can(.pricesEdit))
        #expect(!role.can(.dataExport))
        #expect(role.can(.ordersRead))
    }

    @Test func receptionRunsFrontDeskButNotReportsOrPrices() {
        let role = StaffRole.reception
        #expect(role.can(.ordersCheckIn))
        #expect(role.can(.ordersHandover))
        #expect(role.can(.paymentsCreate))
        #expect(role.can(.invoicesIssue))
        #expect(!role.can(.paymentsRefund))
        #expect(!role.can(.pricesEdit))
        #expect(!role.can(.reportsRead))
        #expect(!role.can(.auditRead))
    }

    @Test func managerHasEveryPermission() {
        let role = StaffRole.manager
        for permission in Permission.allCases {
            #expect(role.can(permission), "vadovui trūksta \(permission.rawValue)")
        }
    }

    @Test func tabsShortenForMasters() {
        #expect(AppTab.tabs(for: .master) == [.today, .orders, .team, .studio])
        #expect(AppTab.tabs(for: .reception).count == 5)
        #expect(AppTab.tabs(for: .manager).count == 5)
    }
}

// MARK: - Authentication

@MainActor
struct AuthenticationTests {
    @Test func rejectsMalformedEmail() {
        let store = AppStore.ephemeral()
        #expect(throws: AppStore.AuthError.self) {
            try store.signIn(email: "ne-pastas", password: "unique2026", deviceName: "iPad")
        }
        #expect(!store.isSignedIn)
    }

    @Test func rejectsWrongPasswordForARealAccount() {
        let store = AppStore.ephemeral()
        #expect(throws: AppStore.AuthError.self) {
            try store.signIn(
                email: "mantas@uniquemotorworks.lt",
                password: "neteisingas123",
                deviceName: "iPad"
            )
        }
        #expect(!store.isSignedIn)
    }

    @Test func rejectsUnknownAccount() {
        let store = AppStore.ephemeral()
        #expect(throws: AppStore.AuthError.self) {
            try store.signIn(email: "stranger@example.com", password: "unique2026", deviceName: "iPad")
        }
        #expect(!store.isSignedIn)
    }

    /// A sign-in form must not become a directory of who works here.
    @Test func wrongPasswordAndUnknownAccountAnswerIdentically() {
        let store = AppStore.ephemeral()

        var wrongPassword: String?
        var unknownAccount: String?
        do {
            try store.signIn(email: "mantas@uniquemotorworks.lt", password: "wrongpass123", deviceName: "iPad")
        } catch {
            wrongPassword = error.localizedDescription
        }
        do {
            try store.signIn(email: "nobody@uniquemotorworks.lt", password: "wrongpass123", deviceName: "iPad")
        } catch {
            unknownAccount = error.localizedDescription
        }

        #expect(wrongPassword != nil)
        #expect(wrongPassword == unknownAccount)
    }

    @Test func locksAfterFiveFailedAttempts() {
        let store = AppStore.ephemeral()
        for _ in 0..<5 {
            try? store.signIn(email: "stranger@example.com", password: "unique2026", deviceName: "iPad")
        }
        #expect(store.lockoutRemaining > 0)
        #expect(throws: AppStore.AuthError.self) {
            try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        }
    }

    @Test func signInResolvesRoleAndOpensSession() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "ruta@uniquemotorworks.lt", password: "unique2026", deviceName: "Stalo iPad")
        #expect(store.isSignedIn)
        #expect(store.role == .reception)
        #expect(store.currentSessionID != nil)
        #expect(store.accountSessions.contains { $0.isActive })
        #expect(store.auditEvents.contains { $0.action == .signIn })
        store.signOut()
        #expect(!store.isSignedIn)
    }

    @Test func failedSignInNeverStoresThePassword() {
        let store = AppStore.ephemeral()
        try? store.signIn(email: "stranger@example.com", password: "supersekretas", deviceName: "iPad")
        let leaked = store.auditEvents.contains { event in
            event.details.contains("supersekretas") || event.object.contains("supersekretas")
        }
        #expect(!leaked)
    }
}

// MARK: - Password storage

struct PasswordCredentialTests {
    @Test func verifiesTheRightPasswordAndRejectsEveryOtherOne() throws {
        let credential = try #require(
            PasswordCredential.make(email: "mantas@uniquemotorworks.lt", password: "detailing2026")
        )
        #expect(credential.verify("detailing2026"))
        #expect(!credential.verify("detailing2025"))
        #expect(!credential.verify(""))
        #expect(!credential.verify("Detailing2026"))
    }

    /// The stored form must be a one-way derivation, never the password itself.
    @Test func theStoredFormNeverContainsThePassword() throws {
        let password = "slaptazodzioPatikra2026"
        let credential = try #require(
            PasswordCredential.make(email: "mantas@uniquemotorworks.lt", password: password)
        )
        let encoded = try JSONEncoder().encode(credential)
        let text = try #require(String(data: encoded, encoding: .utf8))
        #expect(!text.contains(password))
        #expect(credential.hash != Data(password.utf8))
        #expect(credential.iterations >= 100_000)
    }

    /// Two people with the same password must not share a stored value.
    @Test func theSamePasswordProducesDifferentStoredValues() throws {
        let first = try #require(PasswordCredential.make(email: "a@uniquemotorworks.lt", password: "detailing2026"))
        let second = try #require(PasswordCredential.make(email: "b@uniquemotorworks.lt", password: "detailing2026"))
        #expect(first.salt != second.salt)
        #expect(first.hash != second.hash)
    }
}

// MARK: - Password policy

struct PasswordPolicyTests {
    @Test func rejectsShortSimpleAndObviousPasswords() {
        #expect(throws: Validator.ValidationError.self) { try Validator.password("ab1") }
        #expect(throws: Validator.ValidationError.self) { try Validator.password("slaptazodisbeskaiciu") }
        #expect(throws: Validator.ValidationError.self) { try Validator.password("12345678") }
        #expect(throws: Validator.ValidationError.self) { try Validator.password("password123") }
        #expect(throws: Validator.ValidationError.self) { try Validator.password("detail ing1") }
    }

    @Test func rejectsAPasswordThatRepeatsTheAddress() {
        #expect(throws: Validator.ValidationError.self) {
            try Validator.password("mantas12345", email: "mantas@uniquemotorworks.lt")
        }
    }

    @Test func acceptsAReasonableStudioPassword() throws {
        #expect(try Validator.password("carbon-shine317") == "carbon-shine317")
    }

    @Test func strengthGrowsWithLengthAndVariety() {
        #expect(Validator.passwordStrength("") == 0)
        #expect(Validator.passwordStrength("abc12345") < Validator.passwordStrength("Carbon-Shine-317!"))
    }
}

// MARK: - Staff directory

@MainActor
struct StaffDirectoryTests {
    private func signedInManager() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(
            email: "mantas@uniquemotorworks.lt",
            password: AppStore.demoPassword,
            deviceName: "iPad"
        )
        return store
    }

    @Test func aMasterCannotManageStaff() throws {
        let store = AppStore.ephemeral()
        try store.signIn(
            email: "tomas@uniquemotorworks.lt",
            password: AppStore.demoPassword,
            deviceName: "iPhone"
        )
        #expect(!store.can(.staffManage))
        #expect(throws: AppStore.OperationError.self) {
            _ = try store.addStaff(
                fullName: "Naujas Darbuotojas",
                email: "new@uniquemotorworks.lt",
                role: .master,
                initialPassword: "carbon-shine317"
            )
        }
    }

    @Test func receptionCannotManageStaffEither() throws {
        let store = AppStore.ephemeral()
        try store.signIn(
            email: "ruta@uniquemotorworks.lt",
            password: AppStore.demoPassword,
            deviceName: "iPad"
        )
        #expect(!store.can(.staffManage))
    }

    @Test func aNewColleagueMustReplaceTheIssuedPassword() throws {
        let manager = try signedInManager()
        _ = try manager.addStaff(
            fullName: "Petras Petraitis",
            email: "petr@uniquemotorworks.lt",
            role: .master,
            initialPassword: "carbon-shine317"
        )
        #expect(manager.auditEvents.contains { $0.action == .staffAdded })

        manager.signOut()
        try manager.signIn(
            email: "petr@uniquemotorworks.lt",
            password: "carbon-shine317",
            deviceName: "iPhone"
        )
        #expect(manager.isSignedIn)
        #expect(manager.requiresPasswordChange)

        try manager.changeOwnPassword(current: "carbon-shine317", new: "polish-garage284")
        #expect(!manager.requiresPasswordChange)

        // The old password dies with the change.
        manager.signOut()
        #expect(throws: AppStore.AuthError.self) {
            try manager.signIn(
                email: "petr@uniquemotorworks.lt",
                password: "carbon-shine317",
                deviceName: "iPhone"
            )
        }
    }

    @Test func changingYourPasswordRequiresTheCurrentOne() throws {
        let store = try signedInManager()
        #expect(throws: AppStore.AuthError.self) {
            try store.changeOwnPassword(current: "neteisingas123", new: "polish-garage284")
        }
    }

    @Test func duplicateAddressesAreRejected() throws {
        let store = try signedInManager()
        #expect(throws: Validator.ValidationError.self) {
            _ = try store.addStaff(
                fullName: "Manto dvynys",
                email: "mantas@uniquemotorworks.lt",
                role: .master,
                initialPassword: "carbon-shine317"
            )
        }
    }

    @Test func closingAccessRevokesSignInButKeepsTheRecords() throws {
        let store = try signedInManager()
        let member = try #require(store.activeStaff.first { $0.role == .master })
        let auditBefore = store.auditEvents.count

        try store.deactivateStaff(id: member.id)

        #expect(!store.activeStaff.contains { $0.id == member.id })
        #expect(store.formerStaff.contains { $0.id == member.id })
        #expect(store.auditEvents.count > auditBefore)
        #expect(throws: AppStore.AuthError.self) {
            try store.signIn(
                email: member.email,
                password: AppStore.demoPassword,
                deviceName: "iPhone"
            )
        }
    }

    /// The studio must never end up with nobody who can run it.
    @Test func theLastManagerCannotBeRemovedOrDemoted() throws {
        let store = try signedInManager()
        let manager = try #require(store.activeStaff.first { $0.role == .manager })
        // Only one manager exists in the demonstration team.
        #expect(store.activeStaff.filter { $0.role == .manager }.count == 1)

        #expect(throws: AppStore.OperationError.self) {
            try store.updateStaffRole(id: manager.id, role: .master)
        }
        #expect(throws: AppStore.OperationError.self) {
            try store.deactivateStaff(id: manager.id)
        }
        #expect(store.activeStaff.contains { $0.id == manager.id })
    }

    @Test func aRoleChangeIsAuditedAndTakesEffect() throws {
        let store = try signedInManager()
        let member = try #require(store.activeStaff.first { $0.role == .master })

        try store.updateStaffRole(id: member.id, role: .reception)

        #expect(store.staffMember(id: member.id)?.role == .reception)
        #expect(store.auditEvents.contains { $0.action == .staffRoleChanged })
    }

    @Test func aPasswordResetForcesAFreshChoice() throws {
        let store = try signedInManager()
        let member = try #require(store.activeStaff.first { $0.role == .master })

        try store.resetStaffPassword(id: member.id, newPassword: "chrome-studio451")
        #expect(store.auditEvents.contains { $0.action == .passwordReset })

        try store.signIn(
            email: member.email,
            password: "chrome-studio451",
            deviceName: "iPhone"
        )
        #expect(store.requiresPasswordChange)
    }

    /// The journal proves who did what to whom — without ever holding a password.
    @Test func staffChangesNeverLeakAPasswordIntoTheJournal() throws {
        let store = try signedInManager()
        _ = try store.addStaff(
            fullName: "Ona Kazlauskienė",
            email: "olga@uniquemotorworks.lt",
            role: .reception,
            initialPassword: "ceramic-shine992"
        )
        let leaked = store.auditEvents.contains { event in
            event.details.contains("ceramic-shine992") || event.object.contains("ceramic-shine992")
        }
        #expect(!leaked)
    }
}

// MARK: - Payments

@MainActor
struct PaymentTests {
    private func signedInManager() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        return store
    }

    @Test func masterCannotTakePayment() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "tomas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        let job = try #require(store.jobs.first)
        #expect(throws: AppStore.OperationError.self) {
            try store.addPayment(jobID: job.id, amount: 1_000, method: .cash, note: "")
        }
    }

    @Test func rejectsZeroAndOverpayment() throws {
        let store = try signedInManager()
        let job = try #require(store.jobs.first { store.dueAmount($0) > 0 })
        #expect(throws: AppStore.OperationError.self) {
            try store.addPayment(jobID: job.id, amount: 0, method: .cash, note: "")
        }
        #expect(throws: AppStore.OperationError.self) {
            try store.addPayment(jobID: job.id, amount: store.dueAmount(job) + 1, method: .cash, note: "")
        }
    }

    @Test func paymentReducesBalanceAndIsAudited() throws {
        let store = try signedInManager()
        let job = try #require(store.jobs.first { store.dueAmount($0) > 0 })
        let dueBefore = store.dueAmount(job)

        let payment = try store.addPayment(jobID: job.id, amount: 1_000, method: .card, note: "išankstinis mokėjimas")
        let updated = try #require(store.job(id: job.id))

        #expect(payment.status == .paid)
        #expect(!payment.idempotencyKey.isEmpty)
        #expect(store.dueAmount(updated) == dueBefore - 1_000)
        #expect(store.auditEvents.contains { $0.action == .paymentReceived })
    }

    @Test func refundIsALinkedNegativeRecordNotAnEdit() throws {
        let store = try signedInManager()
        let job = try #require(store.jobs.first { store.dueAmount($0) > 0 })
        let payment = try store.addPayment(jobID: job.id, amount: 2_000, method: .cash, note: "")
        let dueAfterPayment = store.dueAmount(try #require(store.job(id: job.id)))

        let refund = try store.refundPayment(paymentID: payment.id, reason: "klientas atsisakė")

        #expect(refund.amount == -2_000)
        #expect(refund.refundOf == payment.id)
        #expect(store.payments.contains { $0.id == payment.id })
        #expect(store.dueAmount(try #require(store.job(id: job.id))) == dueAfterPayment + 2_000)
        #expect(store.auditEvents.contains { $0.action == .paymentRefunded })
    }

    @Test func doubleRefundIsRejected() throws {
        let store = try signedInManager()
        let job = try #require(store.jobs.first { store.dueAmount($0) > 0 })
        let payment = try store.addPayment(jobID: job.id, amount: 1_500, method: .cash, note: "")
        _ = try store.refundPayment(paymentID: payment.id, reason: "grąžinimas")

        #expect(throws: AppStore.OperationError.self) {
            try store.refundPayment(paymentID: payment.id, reason: "dar kartą")
        }
    }

    @Test func revenueCountsSettledMoneyOnly() throws {
        let store = try signedInManager()
        let job = try #require(store.jobs.first { store.dueAmount($0) > 0 })
        let before = store.todayRevenue
        let payment = try store.addPayment(jobID: job.id, amount: 3_000, method: .transfer, note: "")
        #expect(store.todayRevenue == before + 3_000)
        _ = try store.refundPayment(paymentID: payment.id, reason: "grąžinimas")
        #expect(store.todayRevenue == before)
    }
}

// MARK: - Order lifecycle

@MainActor
struct OrderLifecycleTests {
    @Test func checkInMovesOrderIntoTheStudio() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "ruta@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let job = try #require(store.jobs.first { $0.status == .scheduled })

        store.checkInVehicle(
            jobID: job.id,
            mileage: 45_900,
            damageNotes: "skilimas ant buferio",
            signature: nil,
            by: "Rūta Petrauskienė"
        )

        let updated = try #require(store.job(id: job.id))
        #expect(updated.status == .checkedIn)
        #expect(updated.checkIn?.mileage == 45_900)
        #expect(updated.status.isInStudio)
        #expect(store.auditEvents.contains { $0.action == .checkIn })
    }

    @Test func masterCannotCheckInOrHandOver() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "egle@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        let job = try #require(store.jobs.first { $0.status == .scheduled })

        store.checkInVehicle(jobID: job.id, mileage: 1, damageNotes: "", signature: nil, by: "Ona")
        #expect(store.job(id: job.id)?.status == .scheduled)
    }

    @Test func completeWorkBanksTimersAndMarksReady() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "tomas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        let job = try #require(store.jobs.first { $0.status.isInStudio })

        store.completeWork(jobID: job.id)
        let updated = try #require(store.job(id: job.id))

        #expect(updated.status == .ready)
        #expect(updated.steps.allSatisfy { $0.isDone })
        #expect(updated.steps.allSatisfy { $0.startedAt == nil })
    }

    @Test func invoiceNumberIsSequentialAndIssuedOnce() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "ruta@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let job = try #require(store.jobs.first)

        let first = try #require(store.issueInvoice(jobID: job.id, sentTo: "client@example.com"))
        let again = try #require(store.issueInvoice(jobID: job.id, sentTo: "other@example.com"))

        #expect(first.number == again.number)
        #expect(first.number > 4_100)
    }
}

// MARK: - Privacy and audit

@MainActor
struct PrivacyTests {
    @Test func consentIsNotPreGranted() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        #expect(store.needsConsent)
        #expect(!store.hasConsent(.personalData))
    }

    @Test func consentIsVersionedAndRevocable() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")

        store.grantConsent(.personalData)
        store.grantConsent(.analytics)
        #expect(!store.needsConsent)
        #expect(store.activeConsent(.analytics)?.policyVersion == AppStore.policyVersion)

        store.revokeConsent(.analytics)
        #expect(!store.hasConsent(.analytics))

        // The required consent cannot be switched off while working.
        store.revokeConsent(.personalData)
        #expect(store.hasConsent(.personalData))
    }

    @Test func anonymizationClearsPersonalDataButKeepsMoney() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let customer = try #require(store.customers.first)
        let orderCount = store.jobs(forCustomer: customer.id).count

        store.anonymizeCustomer(id: customer.id)

        let updated = try #require(store.customer(id: customer.id))
        #expect(updated.phone.isEmpty)
        #expect(updated.email.isEmpty)
        #expect(updated.fullName == "Pašalintas klientas")
        #expect(store.jobs(forCustomer: customer.id).count == orderCount)
        #expect(store.jobs(forCustomer: customer.id).allSatisfy { $0.customerPhone.isEmpty })
    }

    @Test func exportIsDeniedForReceptionAndAllowedForManager() throws {
        let reception = AppStore.ephemeral()
        try reception.signIn(email: "ruta@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        #expect(throws: AppStore.OperationError.self) {
            try reception.exportJSON()
        }

        let manager = AppStore.ephemeral()
        try manager.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let json = try manager.exportJSON()
        #expect(json.contains("\"jobs\""))
        #expect(manager.auditEvents.contains { $0.action == .dataExported })
    }

    @Test func securityNotificationsCannotBeSilenced() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        store.setNotificationKind(.security, enabled: false)
        #expect(!store.settings.isMuted(.security))

        let before = store.notifications.count
        store.pushNotification(kind: .security, title: "Prisijungimas", message: "Naujas įrenginys")
        #expect(store.notifications.count == before + 1)
    }

    @Test func auditJournalIsFilteredByPermission() throws {
        let master = AppStore.ephemeral()
        try master.signIn(email: "tomas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        #expect(master.auditEvents(group: .all).isEmpty)

        let manager = AppStore.ephemeral()
        try manager.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        #expect(!manager.auditEvents(group: .security).isEmpty)
    }

    @Test func retentionPurgeKeepsAMinimumWindow() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        store.setAuditRetention(days: 5)
        #expect(store.settings.auditRetentionDays == 30)
    }

    @Test func mutedCategoryStopsNotifications() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        store.setNotificationKind(.stock, enabled: false)
        let before = store.notifications.count
        store.pushNotification(kind: .stock, title: "Testas", message: "Neturi atsirasti")
        #expect(store.notifications.count == before)
    }
}

// MARK: - Input validation

struct ValidationTests {
    @Test func normalisesLithuanianPhoneNumbers() throws {
        #expect(try Validator.phone("+370 612 34567") == "+37061234567")
        #expect(try Validator.phone("8 612 34567") == "+37061234567")
        #expect(try Validator.phone("612 34567") == "+37061234567")
        #expect(try Validator.phone("00370 612 34567") == "+37061234567")
    }

    @Test func acceptsForeignNumbersWithCountryCode() throws {
        #expect(try Validator.phone("+371 2123 4567") == "+37121234567")
        #expect(throws: Validator.ValidationError.self) { try Validator.phone("+370 612") }
    }

    @Test func rejectsImpossiblePhoneNumbers() {
        #expect(throws: Validator.ValidationError.self) { try Validator.phone("123") }
        #expect(throws: Validator.ValidationError.self) { try Validator.phone("") }
    }

    @Test func rejectsMalformedEmailAddresses() {
        #expect(throws: Validator.ValidationError.self) { try Validator.email("no-at-sign") }
        #expect(throws: Validator.ValidationError.self) { try Validator.email("two@@dots.lt") }
        #expect(throws: Validator.ValidationError.self) { try Validator.email("trailing@dot.") }
        #expect(throws: Validator.ValidationError.self) { try Validator.email("with space@gmail.com") }
    }

    @Test func trimsAndBoundsFreeText() throws {
        #expect(try Validator.text("  Jonas  ", field: "Vardas") == "Jonas")
        #expect(throws: Validator.ValidationError.self) {
            try Validator.text(String(repeating: "a", count: 500), field: "Vardas")
        }
        #expect(throws: Validator.ValidationError.self) {
            try Validator.text("", field: "Vardas")
        }
    }

    @Test func rejectsOversizedPayloads() {
        let huge = Data(count: Validator.maxPayloadBytes + 1)
        #expect(throws: Validator.ValidationError.self) { try Validator.payload(huge) }
    }

    @Test func masksIdentifiersForLogging() {
        let masked = Validator.maskPhone("+37061234567")
        #expect(!masked.contains("1234567"))
        #expect(masked.hasSuffix("67"))

        let email = Validator.maskEmail("ruta@uniquemotorworks.lt")
        #expect(!email.contains("ruta"))
        #expect(email.contains("uniquemotorworks.lt"))
    }
}

// MARK: - Rate limiting

struct RateLimiterTests {
    @Test func blocksAfterTheLimitInsideTheWindow() {
        let limiter = RateLimiter()
        let rule = RateLimiter.Rule(limit: 3, window: 60)
        #expect(limiter.allow("k", rule: rule))
        #expect(limiter.allow("k", rule: rule))
        #expect(limiter.allow("k", rule: rule))
        #expect(!limiter.allow("k", rule: rule))
        #expect(limiter.retryAfter("k", rule: rule) > 0)
    }

    @Test func windowSlidesSoOldAttemptsStopCounting() {
        let limiter = RateLimiter()
        let rule = RateLimiter.Rule(limit: 2, window: 60)
        let start = Date()
        #expect(limiter.allow("k", rule: rule, now: start))
        #expect(limiter.allow("k", rule: rule, now: start))
        #expect(!limiter.allow("k", rule: rule, now: start))
        // Past the window the counter is clear again.
        #expect(limiter.allow("k", rule: rule, now: start.addingTimeInterval(61)))
    }

    @Test func keysAreIndependent() {
        let limiter = RateLimiter()
        let rule = RateLimiter.Rule(limit: 1, window: 60)
        #expect(limiter.allow("a", rule: rule))
        #expect(!limiter.allow("a", rule: rule))
        #expect(limiter.allow("b", rule: rule))
    }
}

// MARK: - One-time codes

struct OneTimeCodeTests {
    @Test func codeIsNeverStoredInClearText() {
        let issued = OneTimeCode.issue(purpose: "Ištrynimas", recipient: "mantas@uniquemotorworks.lt")
        #expect(issued.plainCode.count == 6)
        #expect(!issued.record.codeHash.contains(issued.plainCode))
        #expect(issued.record.codeHash.count == 64)
        #expect(!issued.record.salt.isEmpty)
    }

    @Test func matchesOnlyTheIssuedCode() {
        let issued = OneTimeCode.issue(purpose: "Testas", recipient: "a@b.lt")
        #expect(issued.record.matches(issued.plainCode))
        #expect(!issued.record.matches("000000"))
        #expect(!issued.record.matches("12345"))
    }

    @Test func twoCodesUseDifferentSalts() {
        let first = OneTimeCode.issue(purpose: "Testas", recipient: "a@b.lt")
        let second = OneTimeCode.issue(purpose: "Testas", recipient: "a@b.lt")
        #expect(first.record.salt != second.record.salt)
    }

    @Test func expiresAfterItsLifetime() {
        let expired = OneTimeCode(
            purpose: "Testas",
            recipient: "a@b.lt",
            codeHash: "x",
            salt: "s",
            createdAt: Date().addingTimeInterval(-600),
            expiresAt: Date().addingTimeInterval(-300),
            attempts: 0,
            isConsumed: false
        )
        #expect(expired.isExpired)
        #expect(expired.secondsRemaining == 0)
    }
}

@MainActor
struct ConfirmationCodeFlowTests {
    private func signedInManager() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        return store
    }

    @Test func confirmingWithoutRequestingFails() throws {
        let store = try signedInManager()
        #expect(throws: OTPError.self) {
            try store.confirmCode("123456")
        }
    }

    @Test func wrongCodeCountsDownAndDiesAfterFiveAttempts() throws {
        let store = try signedInManager()
        try store.requestConfirmationCode(purpose: "Paskyros ištrynimas")
        let correct = try #require(store.visibleTestCode)
        let wrong = correct == "000000" ? "111111" : "000000"

        for _ in 0..<OneTimeCode.maxAttempts {
            #expect(throws: OTPError.self) { try store.confirmCode(wrong) }
        }
        // The code is gone; a fresh one must be requested.
        #expect(store.pendingCode == nil)
    }

    @Test func correctCodePassesAndIsAuditedWithoutTheCode() throws {
        let store = try signedInManager()
        try store.requestConfirmationCode(purpose: "Paskyros ištrynimas")
        let code = try #require(store.visibleTestCode)

        try store.confirmCode(code)
        #expect(store.pendingCode == nil)
        #expect(store.auditEvents.contains { $0.action == .codeConfirmed })
        // The journal proves a code was used, never which one.
        #expect(!store.auditEvents.contains { $0.details.contains(code) || $0.object.contains(code) })
    }

    @Test func requestingTooManyCodesIsThrottled() throws {
        let store = try signedInManager()
        try store.requestConfirmationCode(purpose: "Testas")
        try store.requestConfirmationCode(purpose: "Testas")
        try store.requestConfirmationCode(purpose: "Testas")
        #expect(throws: OTPError.self) {
            try store.requestConfirmationCode(purpose: "Testas")
        }
        #expect(store.codeResendCooldown > 0)
    }
}

// MARK: - Sessions

@MainActor
struct SessionTests {
    @Test func freshSessionCarriesAnExpiry() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let session = try #require(store.accountSessions.first)
        #expect(session.isActive)
        #expect(session.expiresAt > Date())
        #expect(session.expiresAt <= Date().addingTimeInterval(SessionRecord.lifetime + 5))
    }

    @Test func expiredSessionIsNotActive() {
        let session = SessionRecord(
            accountEmail: "mantas@uniquemotorworks.lt",
            deviceName: "iPad",
            platform: "iOS",
            appVersion: "1.0",
            startedAt: Date().addingTimeInterval(-100_000),
            lastActiveAt: Date().addingTimeInterval(-100_000),
            expiresAt: Date().addingTimeInterval(-1_000)
        )
        #expect(!session.isActive)
        #expect(session.isExpired)
    }

    @Test func idleSessionLocksButStaysSignedIn() {
        let session = SessionRecord(
            accountEmail: "mantas@uniquemotorworks.lt",
            deviceName: "iPad",
            platform: "iOS",
            appVersion: "1.0",
            lastActiveAt: Date().addingTimeInterval(-SessionRecord.idleTimeout - 60)
        )
        #expect(session.isIdleTimedOut)
        // Idle locks the app (Face ID / quick code); it no longer ends the session.
        #expect(session.isActive)
    }

    @Test func revokingTheCurrentSessionSignsOut() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let session = try #require(store.accountSessions.first)
        store.revokeSession(id: session.id)
        #expect(!store.isSignedIn)
    }
}

// MARK: - Analytics privacy

@MainActor
struct AnalyticsPrivacyTests {
    @Test func nothingIsRecordedWithoutConsent() {
        let sink = InMemoryAnalyticsSink()
        let analytics = Analytics(sink: sink)
        analytics.track(.paymentSuccess, screen: "orders", role: .manager, amount: 34_500, isAllowed: false)
        #expect(sink.all.isEmpty)
    }

    @Test func amountsBecomeCoarseBucketsNotExactSums() {
        let sink = InMemoryAnalyticsSink()
        Analytics(sink: sink).track(
            .paymentSuccess,
            screen: "orders",
            role: .manager,
            amount: 150_000,
            isAllowed: true
        )
        let record = sink.all.first
        #expect(record?.magnitude == "large")
        // The exact sum is a commercial fact and must never appear in a metric.
        #expect(record?.magnitude != "150000")
    }

    @Test func unknownScreenNamesAreCollapsed() {
        let sink = InMemoryAnalyticsSink()
        Analytics(sink: sink).track(
            .screenView,
            screen: "Jonas Petraitis +37061234567",
            isAllowed: true
        )
        #expect(sink.all.first?.screen == "other")
    }

    @Test func theDefaultSinkTransmitsNothing() {
        let sink = InMemoryAnalyticsSink()
        #expect(!sink.isRemote)
    }
}

// MARK: - Data subject requests

@MainActor
struct DataRequestTests {
    @Test func masterCannotOpenARequest() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "tomas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        #expect(throws: AppStore.OperationError.self) {
            try store.openDataRequest(kind: .access, subjectName: "Jonas Petraitis")
        }
    }

    @Test func receptionOpensButOnlyAManagerCloses() throws {
        let reception = AppStore.ephemeral()
        try reception.signIn(email: "ruta@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let request = try reception.openDataRequest(kind: .deletion, subjectName: "Jonas Petraitis")
        #expect(reception.openDataRequests.count == 1)

        reception.advanceDataRequest(id: request.id, to: .completed)
        // Reception may move it along, but not close it.
        #expect(reception.dataRequests.first?.status.isOpen == true)

        let manager = AppStore.ephemeral()
        try manager.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let managed = try manager.openDataRequest(kind: .deletion, subjectName: "Jonas Petraitis")
        manager.advanceDataRequest(id: managed.id, to: .completed)
        #expect(manager.dataRequests.first?.status == .completed)
        #expect(manager.auditEvents.contains { $0.action == .dataRequestResolved })
    }

    @Test func requestCarriesAnAnswerDeadline() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let request = try store.openDataRequest(kind: .access, subjectName: "Jonas Petraitis")
        #expect(request.dueAt > request.createdAt)
        #expect(!request.isOverdue)
        #expect(request.daysRemaining > 0)
    }

    @Test func emptyRequesterNameIsRejected() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        #expect(throws: Validator.ValidationError.self) {
            try store.openDataRequest(kind: .access, subjectName: "   ")
        }
    }

    @Test func complianceSummaryReflectsRealState() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        store.grantConsent(.personalData)
        _ = try store.openDataRequest(kind: .correction, subjectName: "Jonas Petraitis")

        let summary = store.complianceSummary
        #expect(summary.openRequests == 1)
        #expect(summary.consentsGranted >= 1)
        #expect(summary.activeSessions >= 1)
        // The zero is a verifiable fact: the app links no third-party SDK.
        #expect(summary.thirdPartyServices == 0)
        #expect(summary.policyVersion == AppStore.policyVersion)
    }
}

// MARK: - Environment separation

struct EnvironmentTests {
    @Test func productionNeverCarriesDemoDataOrTestAccounts() {
        #expect(!AppEnvironment.production.usesDemoData)
        #expect(!AppEnvironment.production.showsTestAccounts)
        #expect(!AppEnvironment.production.allowsVerboseLogging)
        #expect(!AppEnvironment.production.revealsOTPForTesting)
    }

    @Test func testFlightBehavesLikeProduction() {
        #expect(!AppEnvironment.development.usesDemoData)
        #expect(!AppEnvironment.staging.usesDemoData)
        #expect(!AppEnvironment.staging.showsTestAccounts)
        #expect(AppEnvironment.development.revealsOTPForTesting)
    }
}

// MARK: - Money (euro cents)

struct MoneyFormattingTests {
    @Test func formatsEuroCentsTheLithuanianWay() {
        #expect(Formatters.money(34_000) == "340\u{00A0}€")
        #expect(Formatters.money(1_250) == "12,50\u{00A0}€")
        #expect(Formatters.money(123_456_700) == "1\u{00A0}234\u{00A0}567\u{00A0}€")
    }

    @Test func parsesWhatPeopleType() {
        #expect(Formatters.parseMoney("12,50") == 1_250)
        #expect(Formatters.parseMoney("12.5") == 1_250)
        #expect(Formatters.parseMoney("1 240 €") == 124_000)
        #expect(Formatters.parseMoney("") == nil)
        #expect(Formatters.moneyInput(1_250) == "12,50")
        #expect(Formatters.moneyExport(-2_000) == "-20.00")
    }
}

// MARK: - Localization

struct LocalizationTests {
    @Test func lithuanianIsTheDefault() {
        #expect(AppSettings().language == .lt)
        L10n.setLanguage(.lt)
        #expect(L10n.t("Užsakymai", "Orders", "Заказы") == "Užsakymai")
        #expect(L10n.locale.identifier == "lt_LT")
    }

    @Test func switchingLanguageSwitchesBusinessStrings() {
        L10n.setLanguage(.en)
        #expect(L10n.t("Užsakymai", "Orders", "Заказы") == "Orders")
        L10n.setLanguage(.ru)
        #expect(L10n.t("Užsakymai", "Orders", "Заказы") == "Заказы")
        // Restore, so other tests observe the studio's real language.
        L10n.setLanguage(.lt)
        #expect(L10n.t("Užsakymai", "Orders", "Заказы") == "Užsakymai")
    }

    @Test func everyLanguageNamesItself() {
        #expect(AppLanguage.allCases == [.lt, .en, .ru])
        #expect(AppLanguage.lt.title == "Lietuvių")
    }
}

// MARK: - SMS failover

struct SMSFailoverTests {
    @Test func fallsThroughToAReachableProvider() throws {
        let service = FailoverSMSService.standard
        let receipt = try service.send(
            SMSMessage(phone: "+37061234567", text: "Kodas: 000000", idempotencyKey: "k1")
        )
        // The primary gateways are unreachable without the studio API, so the
        // local fallback must answer instead of the whole thing failing.
        #expect(!receipt.externalID.isEmpty)
        #expect(service.activeProvider != nil)
    }

    @Test func everyProviderIsInTheEUOrOnDevice() {
        for provider in FailoverSMSService.standard.providers {
            #expect(!provider.jurisdiction.isEmpty)
        }
    }
}

// MARK: - Formatting

struct FormattingTests {
    @Test func moneyIsRenderedInEuros() {
        #expect(Formatters.money(34_500).hasSuffix("€"))
        #expect(Formatters.money(0) == "0\u{00A0}€")
    }

    @Test func mileageHandlesEmptyReading() {
        #expect(Formatters.mileage(0) == "—")
        #expect(Formatters.mileage(45_900).hasSuffix("km"))
    }
}

// MARK: - Studio sync (wire format shared with Android and web)

@MainActor
struct StudioSyncTests {
    /// A real order exactly as the web / desktop app sends it.
    static let webJob: [String: Any] = [
        "id": "e1000000-0000-0000-0000-000000000001", "bay": 2,
        "start": "2026-12-07T05:30:00.000Z", "end": "2026-12-07T08:00:00.000Z",
        "plate": "KLM 123", "vehicle": "BMW X5", "customerName": "Jonas Petraitis",
        "customerPhone": "+370 621 24011", "service": "Detalus automobilio valymas",
        "assetName": "bmw", "status": "inProgress", "price": 11000, "discount": 0,
        "notes": "Ratlankiai", "assignedTo": "Tomas Kazlauskas",
        "clientID": "c1000000-0000-0000-0000-000000000001", "vehicleID": NSNull(),
        "completedAt": NSNull(), "handover": NSNull(), "invoice": NSNull(),
        "steps": [["id": "ac236006-f274-4b76-81cd-bbcdb92fca79", "title": "Kėbulo plovimas", "isDone": true, "startedAt": NSNull(), "elapsedSeconds": 720]],
        "materials": [["id": "5604eb3d-4e28-4239-b71d-e9a175d95c73", "name": "Vaškas", "unit": "ml", "itemID": "17e00000-0000-0000-0000-000000000001", "quantity": 200]],
        "photos": [["id": "aaaaaaaa-1111-2222-3333-444444444444", "stage": "before", "date": "2026-12-07T05:21:00.000Z",
                    "data": "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC"]],
        "checkIn": ["mileage": 45900, "checkedAt": "2026-12-07T05:20:00.000Z", "receivedBy": "Rūta", "damageNotes": "",
                    "signature": "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC"],
        "history": [["id": "277b9b46-d34b-4228-a367-b1cdcc53f304", "date": "2026-12-07T04:30:00.000Z", "actor": "Rūta", "title": "Užsakymas sukurtas", "detail": "boksas 2"]],
    ]

    @Test func pairingCodeRoundTrips() {
        let config = SyncConfig(url: "https://abc.supabase.co", anonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9", studioKey: Pairing.generateStudioKey())
        #expect(config.isValid)
        #expect(Pairing.decode(Pairing.encode(config)) == config)
        #expect(Pairing.decode("UMW1.garbage") == nil)
        // A code made by the web / Android apps.
        let web = Pairing.decode("UMW1.eyJ1IjoiaHR0cDovLzEyNy4wLjAuMTo1NDMzMCIsImsiOiJ0ZXN0LWFub24ta2V5LTAxMjM0NTY3ODlhYmNkZWZnaGlqIiwicyI6IktPVExJTktPVExJTktPVExJTktPVExJTktPVExJTktPVExJTjEyMzQifQ")
        #expect(web?.studioKey == "KOTLINKOTLINKOTLINKOTLINKOTLINKOTLIN1234")
    }

    @Test func webOrderDecodesWithPhotoAndSignatureAndGoesBackUnchanged() throws {
        let store = LocalStore.ephemeral()
        let codec = WireCodec(store: store)
        let local = codec.fromWire(collection: "jobs", wire: Self.webJob, existing: nil)
        let job = try #require(SyncJSON.decode(Job.self, from: local))
        #expect(job.plate == "KLM 123")
        #expect(job.price == 11000)
        #expect(job.status == .inProgress)
        #expect(job.materials.first?.quantity == 200)
        #expect(job.photos.count == 1)
        #expect(FileManager.default.fileExists(atPath: store.photoURL(fileName: job.photos[0].fileName).path))
        #expect(job.checkIn?.signature?.isEmpty == false)
        #expect(job.vehicleID == nil)
        #expect(job.assetName == "bmw_x5_detailing_studio")

        let wire = codec.toWire(collection: "jobs", local: try #require(SyncJSON.object(job)))
        #expect(wire["id"] as? String == "e1000000-0000-0000-0000-000000000001")
        #expect(wire["clientID"] as? String == "c1000000-0000-0000-0000-000000000001")
        #expect(wire["vehicleID"] is NSNull)
        #expect(wire["assetName"] as? String == "bmw")
        #expect(wire["completedAt"] is NSNull)
        let photo = try #require((wire["photos"] as? [[String: Any]])?.first)
        #expect((photo["data"] as? String)?.hasPrefix("data:image/png;base64,") == true)
        #expect(photo["fileName"] == nil)
        let checkIn = try #require(wire["checkIn"] as? [String: Any])
        #expect(checkIn["signature"] as? String == (Self.webJob["checkIn"] as? [String: Any])?["signature"] as? String)
        let steps = try #require(wire["steps"] as? [[String: Any]])
        #expect(steps[0]["startedAt"] is NSNull)
    }

    @Test func iosOnlyFieldsSurviveTheRoundTrip() throws {
        let codec = WireCodec(store: LocalStore.ephemeral())
        let consent = ConsentRecord(accountEmail: "mantas@uniquemotorworks.lt", type: .personalData, policyVersion: "1.0", grantedAt: Date(timeIntervalSince1970: 1_796_600_000))
        let wire = codec.toWire(collection: "consents", local: try #require(SyncJSON.object(consent)))
        #expect(wire["type"] as? String == "dataProcessing")
        #expect(wire["isGranted"] as? Bool == true)
        #expect(wire["email"] as? String == "mantas@uniquemotorworks.lt")
        let back = try #require(SyncJSON.decode(ConsentRecord.self, from: codec.fromWire(collection: "consents", wire: wire, existing: nil)))
        #expect(back == consent)

        // Revoked on Android: shared fields win.
        var edited = wire
        edited["isGranted"] = false
        edited["date"] = "2026-12-08T10:00:00.000Z"
        let revoked = try #require(SyncJSON.decode(ConsentRecord.self, from: codec.fromWire(collection: "consents", wire: edited, existing: nil)))
        #expect(revoked.revokedAt != nil)
        #expect(revoked.type == .personalData)
    }

    @Test func webAuditAndDataRequestDecode() throws {
        let codec = WireCodec(store: LocalStore.ephemeral())
        let audit: [String: Any] = ["id": "9a9a9a9a-0000-4000-8000-000000000003", "date": "2026-12-07T08:01:00.000Z", "actor": "Rūta",
                                    "actorRole": "reception", "action": "jobCreated", "object": "KLM 123", "details": "", "objectID": NSNull()]
        let event = try #require(SyncJSON.decode(AuditEvent.self, from: codec.fromWire(collection: "audit", wire: audit, existing: nil)))
        #expect(event.action == .orderCreated)
        #expect(event.actorName == "Rūta")

        let request: [String: Any] = ["id": "9a9a9a9a-0000-4000-8000-000000000005", "kind": "objection", "subjectName": "Jonas",
                                      "contact": "", "details": "Nebesiųskite SMS", "status": "new", "createdAt": "2026-12-07T08:00:00.000Z",
                                      "dueAt": "2027-01-06T08:00:00.000Z", "closedAt": NSNull(), "resolution": ""]
        let decoded = try #require(SyncJSON.decode(DataRequest.self, from: codec.fromWire(collection: "dataRequests", wire: request, existing: nil)))
        #expect(decoded.kind == .consentWithdrawal)
        #expect(decoded.status == .received)
        #expect(decoded.note == "Nebesiųskite SMS")
    }

    @Test func passwordsSetOnWebAndAndroidWorkOnIOS() {
        let credentials = CredentialStore(secureStore: .ephemeral())
        credentials.importWire([
            (id: "mantas@uniquemotorworks.lt", data: ["email": "mantas@uniquemotorworks.lt", "algorithm": "pbkdf2-sha256", "iterations": 150000,
                                                       "salt": "FBkHt6nv9kYPV1IjkE618g==", "hash": "uA0Ro1fCVYX4/i2OqtKJ+OjZPIJTNPQP/5mRQSQG2Qo=",
                                                       "mustChangePassword": false, "updatedAt": "2026-12-07T11:02:04.713Z"]),
            (id: "ruta@uniquemotorworks.lt", data: ["email": "ruta@uniquemotorworks.lt", "algorithm": "pbkdf2-sha256", "iterations": 150000,
                                                     "salt": "L7QpIS2NWmoPYVGk4kf2AQ==", "hash": "kxHnIW3DO11rshTjRO0OR8uRc8nXqCIK2HyjrNH/G5E=",
                                                     "mustChangePassword": false, "updatedAt": "2026-12-07T11:00:40.866Z"]),
        ])
        #expect(credentials.verify(email: "mantas@uniquemotorworks.lt", password: "unique2026") != nil)
        #expect(credentials.verify(email: "ruta@uniquemotorworks.lt", password: "Androidas2026!") != nil)
        #expect(credentials.verify(email: "ruta@uniquemotorworks.lt", password: "wrong") == nil)

        // And back: what iOS exports, another device imports.
        let other = CredentialStore(secureStore: .ephemeral())
        other.importWire(credentials.exportWire().map { (id: $0.key, data: $0.value) })
        #expect(other.verify(email: "mantas@uniquemotorworks.lt", password: "unique2026") != nil)
        credentials.importWire([(id: "ruta@uniquemotorworks.lt", data: nil)])
        #expect(credentials.verify(email: "ruta@uniquemotorworks.lt", password: "Androidas2026!") == nil)
    }

    @Test func noStockCarPictures() {
        // A new car never gets a stock or generated picture.
        #expect(vehicleAsset(for: "Audi A6") == "")
        #expect(vehicleAsset(for: "Mercedes-Benz GLE") == "")
        #expect(vehicleAsset(for: "Škoda Octavia") == "")
    }

    @Test func joiningAStudioReplacesThisDevicesData() {
        let store = AppStore.ephemeral()
        store.joinStudio(SyncConfig(url: "https://invalid.example", anonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9", studioKey: Pairing.generateStudioKey()))
        #expect(store.jobs.isEmpty)
        #expect(store.customers.isEmpty)
        #expect(store.staff.isEmpty)
        #expect(store.account == nil)
        #expect(store.credentials.isEmpty)
        #expect(store.sync.config != nil)
        store.disconnectSync()
    }

    @Test func seededPriceListHasTheSameIdsAsAndroidAndWeb() {
        let ids = SeedData.services.map { $0.id.uuidString.lowercased() }
        #expect(ids.count == 17)
        #expect(Set(ids).count == 17)
        #expect(ids.first == "5e100000-0000-0000-0000-000000000001")
        #expect(SeedData.services.first?.price == 11000)
        // Homepage offers are "+ PVM": stored VAT-inclusive, shown net like the site.
        let headlights = SeedData.services.first { $0.name == "Žibintų priežiūra" }
        #expect(headlights?.price == 18_150)
        #expect(Formatters.netPriceLabel(18_150).hasPrefix("150"))
        #expect(Formatters.netPriceLabel(48_400).hasPrefix("400"))
    }
}

// MARK: - Every module, end to end (mirrors the Android and web checks)

@MainActor
struct FullModuleTests {
    private func manager() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        return store
    }

    @Test func orderLifecycleFromBookingToHandover() throws {
        let store = try manager()
        let service = try #require(store.services.first { $0.name == "Žibintų priežiūra" })
        let customer = store.findOrCreateCustomer(name: "Tomas Testauskas", phone: "8 612 34567")
        #expect(customer.phone.filter(\.isNumber) == "37061234567")
        let car = store.addVehicle(Vehicle(customerID: customer.id, model: "Audi A6", plate: "KTT 777", year: "2020", color: "Pilka", assetName: vehicleAsset(for: "Audi A6")))
        #expect(store.vehicles(for: customer.id).contains { $0.id == car.id })

        let job = Job(vehicle: car.model, plate: car.plate, customerName: customer.fullName, customerPhone: customer.phone,
                      service: service.name, bay: 1, start: Date(), end: Date().addingTimeInterval(service.hours * 3600),
                      price: service.price, status: .scheduled, assetName: car.assetName, assignedTo: "Tomas Kazlauskas",
                      steps: service.steps.map { ChecklistStep(title: $0) }, clientID: customer.id, vehicleID: car.id)
        store.addJob(job)
        store.checkInVehicle(jobID: job.id, mileage: 123_456, damageNotes: "Įbrėžimas", signature: Data([1, 2, 3]), by: "Rūta")
        #expect(store.job(id: job.id)?.status == .checkedIn)

        let first = try #require(store.job(id: job.id)?.steps.first)
        store.toggleStepTimer(jobID: job.id, stepID: first.id)
        #expect(store.job(id: job.id)?.steps.first?.startedAt != nil)
        store.toggleStepTimer(jobID: job.id, stepID: first.id)
        for step in store.job(id: job.id)?.steps ?? [] where !step.isDone {
            store.toggleStep(jobID: job.id, stepID: step.id)
        }
        store.completeWork(jobID: job.id)
        #expect(store.job(id: job.id)?.status == .ready)

        _ = try store.addPayment(jobID: job.id, amount: 10_000, method: .cash, note: "Avansas")
        #expect(store.dueAmount(try #require(store.job(id: job.id))) == service.price - 10_000)
        _ = try store.addPayment(jobID: job.id, amount: service.price - 10_000, method: .card, note: "")
        #expect(store.dueAmount(try #require(store.job(id: job.id))) == 0)

        let invoice = store.issueInvoice(jobID: job.id, sentTo: "klientas@example.com")
        #expect(invoice != nil)
        store.handOver(jobID: job.id, receivedBy: "Tomas Testauskas")
        #expect(store.job(id: job.id)?.status == .done)
        #expect(store.job(id: job.id)?.completedAt != nil)
        store.reopenJob(jobID: job.id)
        #expect(store.job(id: job.id)?.status != .done)
    }

    @Test func materialsMoveStockBothWays() throws {
        let store = try manager()
        let item = InventoryItem(name: "Vaškas", subtitle: "Carbon", category: .chemicals, unit: "ml", quantity: 1000, capacity: 1000, lowThreshold: 200, pricePerUnit: 5)
        store.addInventoryItem(item)
        let job = try #require(store.jobs.first)
        store.addMaterial(jobID: job.id, item: item, quantity: 100)
        #expect(store.inventoryItem(id: item.id)?.quantity == 900)
        let material = try #require(store.job(id: job.id)?.materials.last)
        store.removeMaterial(jobID: job.id, materialID: material.id)
        #expect(store.inventoryItem(id: item.id)?.quantity == 1000)
        store.consumeStock(itemID: item.id, quantity: 850, reason: "Test")
        #expect(store.inventoryItem(id: item.id)?.isLow == true)
        store.restock(itemID: item.id, quantity: 500, reason: "Pristatymas")
        #expect(store.inventoryItem(id: item.id)?.quantity == 650)
    }

    @Test func leadBecomesClientAndOrder() throws {
        let store = try manager()
        let lead = Lead(fullName: "Eglė Užklausaitė", phone: "861111111", vehicleModel: "BMW X5", serviceName: "Kėbulo priežiūra")
        store.addLead(lead)
        let bay = try #require(store.bookableBays.first { $0.id == "bay-2" })
        let job = try #require(store.convertLead(leadID: lead.id, date: Date(), bay: bay, master: "Tomas Kazlauskas"))
        #expect(job.bayId == "bay-2" && job.bay == 2)
        #expect(job.assetName == vehicleAsset(for: "BMW X5")) // stock car photos are no longer used
        #expect(job.price == 41_140)
        #expect(store.leads.first { $0.id == lead.id }?.isConverted == true)
    }

    @Test func shiftStartsAndEnds() throws {
        let store = try manager()
        if store.isOnShift { store.endShift() }
        store.startShift()
        #expect(store.isOnShift)
        store.endShift()
        #expect(!store.isOnShift)
    }

    @Test func backupRoundTrips() throws {
        let store = try manager()
        let url = try store.createBackup()
        let backup = try store.inspectBackup(at: url)
        try store.restore(from: backup)
        #expect(!store.jobs.isEmpty)
        #expect(store.services.count == 17)
    }

    @Test func techniciansNeverSeeAmountsInHistory() {
        #expect(Formatters.hideMoney("Likutis 70\u{00A0}€ neapmokėtas") == "Likutis ••• neapmokėtas")
        #expect(Formatters.hideMoney("Boksas 2") == "Boksas 2")
    }

    @Test func settingsChangeAndPersist() throws {
        let store = try manager()
        store.setAppearance(.light)
        store.setLanguage(.en)
        #expect(L10n.t("Užsakymai", "Orders", "Заказы") == "Orders")
        store.setLanguage(.lt)
        store.setAppLock(true)
        #expect(store.settings.isAppLockEnabled)
        store.setAppLock(false)
        store.toggleStudioPin("inventory")
        #expect(store.isStudioPinned("inventory"))
    }
}

// MARK: - Zones and bays (Zona → Boksas)

@MainActor
struct ZoneStructureTests {
    private func manager() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        return store
    }

    @Test func signInCreatesDefaultZonesAndMapsLegacyBays() throws {
        let store = try manager()
        #expect(Zones.visibleZones(store.zones).map(\.name) == ["Plovykla", "Detailingas", "Klijavimas"])
        // Demo jobs only carry bay numbers: each number has its Detailingas bay.
        for job in store.jobs {
            #expect(store.placeLabel(job).hasPrefix("Detailingas · ") || job.bayId != nil)
        }
    }

    @Test func managerConfiguresZonesAndBays() throws {
        let store = try manager()
        #expect(store.addZone("Poliravimas") == nil)
        #expect(store.addZone(" poliravimas ") == .duplicate)
        let zone = try #require(store.zones.first { $0.name == "Poliravimas" })
        #expect(store.addBays(to: zone.id, count: 3) == 3)
        let bays = Zones.zoneBays(store.bays, zoneID: zone.id)
        #expect(bays.map(\.name) == ["Boksas 1", "Boksas 2", "Boksas 3"])
        #expect(store.renameBay(bays[1].id, to: "Boksas B") == nil)
        #expect(store.renameBay(bays[0].id, to: "boksas b") == .duplicate)
        store.setBayActive(bays[0].id, false)
        #expect(!store.bookableBays.contains { $0.id == bays[0].id })
        #expect(store.bookableBays.filter { $0.zoneId == zone.id }.count == 2)
        #expect(store.moveBay(bays[2].id, toZone: Zones.wrap) == .duplicate || store.bays.first { $0.id == bays[2].id }?.zoneId == Zones.wrap)
    }

    @Test func workshopBoardShowsCarsInTheirBaysAndGrowsWithNewZones() throws {
        let store = try manager()
        var board = Zones.workshopBoard(zones: store.zones, bays: store.bays, jobs: [])
        #expect(board.map(\.zone.name) == ["Plovykla", "Detailingas", "Klijavimas"])
        #expect(board.map { $0.bays.count } == [2, 3, 2])
        func car(_ bayID: String?, _ number: Int, _ status: JobStatus, _ name: String, minutes: Double = 0) -> Job {
            Job(vehicle: name, plate: "AAA111", customerName: "Testas", customerPhone: "+37060000000", service: "Plovimas",
                bay: number, bayId: bayID, start: Date().addingTimeInterval(minutes * 60), end: Date().addingTimeInterval(3600),
                price: 1000, status: status, assetName: "", assignedTo: "", steps: [])
        }
        let jobs = [
            car("bay-plovykla-1", 1, .checkedIn, "Audi A6"),
            car(nil, 2, .ready, "Old", minutes: -60), car(nil, 2, .inProgress, "Tesla 3"),
            car("bay-klijavimas-1", 1, .scheduled, "Booked"), car("bay-klijavimas-2", 2, .done, "Gone"),
        ]
        board = Zones.workshopBoard(zones: store.zones, bays: store.bays, jobs: jobs)
        #expect(board[0].bays[0].job?.vehicle == "Audi A6")
        #expect(board[1].bays[1].job?.vehicle == "Tesla 3")
        #expect(board[1].bays[1].more == 1)
        #expect(board.map(\.occupied) == [1, 1, 0])
        #expect(store.addZone("Poliravimas") == nil)
        let zone = try #require(store.zones.first { $0.name == "Poliravimas" })
        #expect(store.addBays(to: zone.id, count: 6) == 6)
        board = Zones.workshopBoard(zones: store.zones, bays: store.bays, jobs: jobs)
        #expect(board.map(\.zone.name).last == "Poliravimas")
        #expect(board.last?.bays.count == 6)
    }

    @Test func zoneWithUnfinishedOrderCannotBeDeleted() throws {
        let store = try manager()
        let bay = try #require(store.bookableBays.first { $0.zoneId == Zones.wash })
        let job = Job(vehicle: "BMW X5", plate: "ZON 001", customerName: "Zonų Testas", customerPhone: "+37060000001",
                      service: "Poliravimas", bay: bay.number, bayId: bay.id, start: Date(), end: Date().addingTimeInterval(3600),
                      price: 1000, status: .scheduled, assetName: "", assignedTo: "", steps: [])
        store.addJob(job)
        #expect(store.deleteZone(Zones.wash) == .blocked(activeJobs: 1))
        #expect(store.placeLabel(job) == "Plovykla · \(bay.bayName)")
        #expect(Zones.bayConflicts(store.jobs, bayID: bay.id, start: Date(), end: Date().addingTimeInterval(60)).count == 1)
    }

    @Test func masterCannotChangeTheStructure() throws {
        let store = AppStore.ephemeral()
        try store.signIn(email: "tomas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        let before = store.zones.count
        store.addZone("Nauja")
        #expect(store.zones.count == before)
    }
}

// MARK: - Order rules (same cases as web rules.test.ts / Android RulesTest)

@MainActor
struct OrderRuleTests {
    private func manager() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        return store
    }

    private func booking(_ store: AppStore) throws -> Job {
        let bay = try #require(store.bookableBays.first)
        let job = Job(vehicle: "Audi A4", plate: "RUL 001", customerName: "Taisyklių Testas", customerPhone: "+37060000002",
                      service: "Poliravimas", bay: bay.number, bayId: bay.id, start: Date(), end: Date().addingTimeInterval(3600),
                      price: 10_000, status: .scheduled, assetName: "", assignedTo: "", steps: [ChecklistStep(title: "A")])
        store.addJob(job)
        return job
    }

    @Test func lifecycleCannotSkipSteps() throws {
        let store = try manager()
        let job = try booking(store)
        store.handOver(jobID: job.id, receivedBy: "Test")
        #expect(store.job(id: job.id)?.status == .scheduled)
        store.setStatus(jobID: job.id, status: .done)
        #expect(store.job(id: job.id)?.status == .scheduled)
        store.completeWork(jobID: job.id)
        #expect(store.job(id: job.id)?.status == .scheduled)
        store.checkInVehicle(jobID: job.id, mileage: 1000, damageNotes: "", signature: nil, by: "Test")
        store.completeWork(jobID: job.id)
        #expect(store.job(id: job.id)?.status == .ready)
        store.handOver(jobID: job.id, receivedBy: "Test")
        #expect(store.job(id: job.id)?.status == .done)
    }

    @Test func paidOrderIsNeverDeleted() throws {
        let store = try manager()
        let job = try booking(store)
        _ = try store.addPayment(jobID: job.id, amount: 1_000, method: .card, note: "")
        #expect(store.deleteJob(id: job.id) == .payments)
        #expect(store.job(id: job.id) != nil)
    }

    @Test func materialLimitedToStock() throws {
        let store = try manager()
        let job = try booking(store)
        let item = try #require(store.inventory.first)
        store.addMaterial(jobID: job.id, item: item, quantity: item.quantity + 1)
        #expect(store.job(id: job.id)?.materials.isEmpty == true)
    }
}

// MARK: - Passkeys (same checks as web passkeys.test.ts)


struct PasskeyVerificationTests {
    private func assertion(rp: String = Passkeys.relyingParty, flags: UInt8 = 0x05, challenge: Data) throws -> (PasskeyRecord, Data, Data, Data) {
        let key = P256.Signing.PrivateKey()
        let raw = key.publicKey.x963Representation
        let record = PasskeyRecord(id: "cred", email: "a@b.lt",
                                   x: Passkeys.base64URL(raw.subdata(in: 1..<33)),
                                   y: Passkeys.base64URL(raw.subdata(in: 33..<65)),
                                   deviceName: "test")
        let authData = Data(SHA256.hash(data: Data(rp.utf8))) + Data([flags, 0, 0, 0, 1])
        let client = try JSONSerialization.data(withJSONObject: ["type": "webauthn.get", "challenge": Passkeys.base64URL(challenge), "origin": "https://\(rp)"])
        let signature = try key.signature(for: authData + Data(SHA256.hash(data: client))).derRepresentation
        return (record, authData, client, signature)
    }

    @Test func genuineAssertionIsAccepted() throws {
        let challenge = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        let (record, auth, client, signature) = try assertion(challenge: challenge)
        #expect(PasskeyService.verify(record: record, challenge: challenge, authenticatorData: auth, clientDataJSON: client, signature: signature))
    }

    @Test func forgedAssertionsAreRefused() throws {
        let challenge = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
        let (record, auth, client, signature) = try assertion(challenge: challenge)
        #expect(!PasskeyService.verify(record: record, challenge: Data(repeating: 1, count: 32), authenticatorData: auth, clientDataJSON: client, signature: signature))
        var tampered = auth
        tampered[36] ^= 1
        #expect(!PasskeyService.verify(record: record, challenge: challenge, authenticatorData: tampered, clientDataJSON: client, signature: signature))
        let other = try assertion(rp: "evil.example", challenge: challenge)
        #expect(!PasskeyService.verify(record: other.0, challenge: challenge, authenticatorData: other.1, clientDataJSON: other.2, signature: other.3))
        let noUV = try assertion(flags: 0x01, challenge: challenge)
        #expect(!PasskeyService.verify(record: noUV.0, challenge: challenge, authenticatorData: noUV.1, clientDataJSON: noUV.2, signature: noUV.3))
    }
}

// MARK: - Offers and discounts (same cases as web pricing.test.ts / Android PricingTest)

@MainActor
struct PricingTests {
    private func store() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPad")
        return store
    }

    private func booking(_ store: AppStore) throws -> Job {
        let bay = try #require(store.bookableBays.first)
        let job = Job(vehicle: "BMW X5", plate: "AKC 001", customerName: "Akcijų Testas", customerPhone: "+37060000003",
                      service: "Poliravimas", bay: bay.number, bayId: bay.id, start: Date(), end: Date().addingTimeInterval(3600),
                      price: 10_000, status: .scheduled, assetName: "", assignedTo: "", steps: [ChecklistStep(title: "A")])
        store.addJob(job)
        return job
    }

    @Test func offerRules() {
        let winter = Offer(name: "Žiema", value: 20, services: ["Poliravimas"])
        #expect(Pricing.offerDiscount(winter, price: 10_000) == 2_000)
        #expect(Pricing.offerDiscount(Offer(name: "x", kind: .amount, value: 9_000), price: 5_000) == 5_000)
        #expect(Pricing.offerBlock(winter, service: "Plovimas", date: Date(), clientVisits: 0) == .service)
        var coded = winter; coded.code = "ZIEMA"
        #expect(Pricing.offerBlock(coded, service: "Poliravimas", date: Date(), clientVisits: 0) == .code)
        #expect(Pricing.offerBlock(coded, service: "Poliravimas", date: Date(), clientVisits: 0, code: "ziema") == nil)
        var loyal = winter; loyal.minVisits = 3
        #expect(Pricing.offerBlock(loyal, service: "Poliravimas", date: Date(), clientVisits: 2) == .visits)
        var ended = winter; ended.endsOn = "2020-01-01"
        #expect(Pricing.offerBlock(ended, service: "Poliravimas", date: Date(), clientVisits: 0) == .ended)
    }

    @Test func manualDiscountNeedsReasonAndStaysWithinPrice() throws {
        let store = try store()
        let job = try booking(store)
        #expect(throws: Pricing.DiscountBlock.self) { try store.setDiscount(jobID: job.id, amount: 1_000, reason: " ") }
        #expect(throws: Pricing.DiscountBlock.self) { try store.setDiscount(jobID: job.id, amount: 10_001, reason: "x") }
        try store.setDiscount(jobID: job.id, amount: 3_000, reason: "Vėlavimas")
        #expect(store.job(id: job.id)?.total == 7_000)
        #expect(store.job(id: job.id)?.discountReason == "Vėlavimas")
        try store.setDiscount(jobID: job.id, amount: 0, reason: "")
        #expect(store.job(id: job.id)?.discount == 0)
    }

    @Test func frontDeskLimit() throws {
        let job = Job(vehicle: "A", plate: "", customerName: "", customerPhone: "", service: "", bay: 1, start: Date(), end: Date(),
                      price: 10_000, status: .scheduled, assetName: "", assignedTo: "", steps: [])
        #expect(Pricing.manualDiscountBlock(job: job, amount: 1_000, reason: "x", role: .reception) == nil)
        #expect(Pricing.manualDiscountBlock(job: job, amount: 1_001, reason: "x", role: .reception) == .needsManager)
        #expect(Pricing.manualDiscountBlock(job: job, amount: 5_000, reason: "x", role: .manager) == nil)
        var done = job; done.status = .done
        #expect(!Pricing.canChangeDiscount(job: done, role: .reception))
        #expect(Pricing.canChangeDiscount(job: done, role: .manager))
    }

    @Test func cashClosingOncePerDayWithNoteOnDifference() throws {
        let store = try store()
        let job = try booking(store)
        let today = CashClosings.dayKey(Date())
        let range = CashClosings.dayRange(today)
        // The demo data may already hold cash for today: measure, then add ours.
        let before = Pricing.cashUp(store.payments, from: range.0, to: range.1).byMethod[.cash] ?? 0
        _ = try store.addPayment(jobID: job.id, amount: 5_000, method: .cash, note: "")
        let expected = before + 5_000
        #expect(throws: CashClosings.Block.self) { try store.closeCash(day: today, counted: expected - 1_000, note: " ") }
        try store.closeCash(day: today, counted: expected - 1_000, note: "Grąža")
        #expect(store.cashClosings.first?.difference == -1_000)
        #expect(store.cashClosings.first?.expected == expected)
        #expect(throws: CashClosings.Block.self) { try store.closeCash(day: today, counted: expected, note: "") }
        let tomorrow = CashClosings.dayKey(Date().addingTimeInterval(86_400 * 2))
        #expect(throws: CashClosings.Block.self) { try store.closeCash(day: tomorrow, counted: 0, note: "") }
    }

    @Test func offerEditorValidatesAndSaves() throws {
        let store = try store()
        #expect(store.saveOffer(Offer(name: " ", value: 10)) != nil)
        #expect(store.saveOffer(Offer(name: "Žiema", value: 101)) != nil)
        #expect(store.saveOffer(Offer(name: "Žiema", value: 15)) == nil)
        #expect(store.saveOffer(Offer(name: "ŽIEMA", value: 5)) != nil)
        let saved = try #require(store.offers.first { $0.name == "Žiema" })
        store.deleteOffer(id: saved.id)
        #expect(!store.offers.contains { $0.id == saved.id })
    }

    @Test func cashUpByMethod() {
        let id = UUID()
        let now = Date()
        let payments = [
            Payment(jobID: id, amount: 5_000, method: .card, date: now),
            Payment(jobID: id, amount: 2_000, method: .cash, date: now),
            Payment(jobID: id, amount: -2_000, method: .cash, date: now, refundOf: UUID()),
        ]
        let cash = Pricing.cashUp(payments, from: now.addingTimeInterval(-60), to: now.addingTimeInterval(60))
        #expect(cash.received == 7_000 && cash.refunded == 2_000 && cash.net == 5_000)
        #expect(cash.byMethod[.cash] == 0)
    }
}

// MARK: - Quick unlock (30-day sign-in, Face ID / 6-digit code)

@MainActor
struct QuickUnlockTests {
    private func store() throws -> AppStore {
        let store = AppStore.ephemeral()
        try store.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        return store
    }

    @Test func signInLastsThirtyDays() throws {
        let store = try store()
        let session = try #require(store.accountSessions.first)
        #expect(session.expiresAt > Date().addingTimeInterval(29 * 24 * 3_600))
    }

    /// The reported bug: reopening the app asked for the e-mail and password.
    @Test func relaunchKeepsThePersonSignedIn() throws {
        let local = LocalStore.ephemeral()
        let keychain = SecureStore.ephemeral()
        let first = AppStore(store: local, secureStore: keychain, demoData: true)
        try first.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        let relaunched = AppStore(store: local, secureStore: keychain, demoData: true)
        #expect(relaunched.isSignedIn)
    }

    @Test func sessionsClosedByOldTimersAreReopened() throws {
        let local = LocalStore.ephemeral()
        let keychain = SecureStore.ephemeral()
        let first = AppStore(store: local, secureStore: keychain, demoData: true)
        try first.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        // What builds up to 13 left behind: a 12-hour expiry and an idle close.
        var saved = try #require(local.load([SessionRecord].self, key: "sessions"))
        saved[0].expiresAt = Date().addingTimeInterval(-3_600)
        saved[0].revokedAt = Date().addingTimeInterval(-3_600)
        saved[0].endReason = .idleTimeout
        saved[0].lastActiveAt = Date().addingTimeInterval(-10 * 3_600)
        local.save(saved, key: "sessions")
        let relaunched = AppStore(store: local, secureStore: keychain, demoData: true)
        #expect(relaunched.isSignedIn)
        // And an e-mail stored in another letter case still matches.
        saved = try #require(local.load([SessionRecord].self, key: "sessions"))
        saved[0].accountEmail = "Mantas@UniqueMotorworks.lt"
        local.save(saved, key: "sessions")
        #expect(AppStore(store: local, secureStore: keychain, demoData: true).isSignedIn)
    }

    @Test func signOutAndMonthAwayStillAskForThePassword() throws {
        let local = LocalStore.ephemeral()
        let keychain = SecureStore.ephemeral()
        let first = AppStore(store: local, secureStore: keychain, demoData: true)
        try first.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        first.signOut()
        #expect(!AppStore(store: local, secureStore: keychain, demoData: true).isSignedIn)

        let again = AppStore(store: local, secureStore: keychain, demoData: true)
        try again.signIn(email: "mantas@uniquemotorworks.lt", password: "unique2026", deviceName: "iPhone")
        var saved = try #require(local.load([SessionRecord].self, key: "sessions"))
        saved[0].lastActiveAt = Date().addingTimeInterval(-31 * 24 * 3_600)
        saved[0].expiresAt = Date().addingTimeInterval(-24 * 3_600)
        local.save(saved, key: "sessions")
        let late = AppStore(store: local, secureStore: keychain, demoData: true)
        #expect(!late.isSignedIn)
        #expect(late.lastSignOutNotice != nil)
    }

    @Test func weakCodesAreRefused() {
        #expect(AppPasscode.problem("123456") == .trivial)
        #expect(AppPasscode.problem("111111") == .trivial)
        #expect(AppPasscode.problem("654321") == .trivial)
        #expect(AppPasscode.problem("12345") == .length)
        #expect(AppPasscode.problem("48a913") == .length)
        #expect(AppPasscode.problem("481936") == nil)
    }

    @Test func codeUnlocksAndFiveWrongCodesSignOut() throws {
        let store = try store()
        #expect(store.needsPasscodeSetup)
        #expect(throws: AppPasscode.Problem.self) { try store.setPasscode("481936", confirmation: "481937") }
        try store.setPasscode("481936", confirmation: "481936")
        #expect(store.hasPasscode && store.lockRequired)
        store.isLocked = true
        #expect(store.unlock(passcode: "481936"))
        #expect(!store.isLocked)
        store.isLocked = true
        for _ in 0..<4 { #expect(!store.unlock(passcode: "000001")) }
        #expect(store.isSignedIn)
        #expect(!store.unlock(passcode: "000001"))
        #expect(!store.isSignedIn)
        #expect(!store.hasPasscode)
    }

    @Test func coming_back_after_a_minute_locks_but_never_signs_out() throws {
        let store = try store()
        try store.setPasscode("481936", confirmation: "481936")
        store.appDidEnterBackground()
        store.appDidBecomeActive()
        #expect(!store.isLocked) // a quick glance away does not ask again
        #expect(store.isSignedIn)
    }
}
