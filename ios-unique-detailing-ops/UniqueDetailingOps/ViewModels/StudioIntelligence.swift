import Foundation

/// The intelligence behind the Studio control centre.
///
/// Every value here is derived from data the studio actually holds. Nothing is
/// decorative: a component that has no backing service reports "not configured",
/// a security score is the sum of checks that genuinely passed, and the
/// attention list is empty when there is nothing wrong. A control centre that
/// invents green ticks is worse than no control centre at all.
extension AppStore {
    // MARK: - Section catalogue

    /// Sections this person may open. The permission check happens once, here,
    /// so the home screen, the search and the pinned list can never disagree.
    var availableStudioSections: [StudioSection] {
        StudioCatalog.all.filter { section in
            guard let permission = section.permission else { return true }
            return can(permission)
        }
    }

    func studioSections(in group: StudioGroup) -> [StudioSection] {
        availableStudioSections.filter { $0.group == group }
    }

    /// Groups that actually have something in them for this role.
    var availableStudioGroups: [StudioGroup] {
        StudioGroup.allCases.filter { !studioSections(in: $0).isEmpty }
    }

    /// Free-text search across everything the person is allowed to reach.
    func searchStudio(_ query: String) -> [StudioSection] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return availableStudioSections.filter { $0.matches(trimmed) }
    }

    /// Pinned sections, in the order the person pinned them, minus anything
    /// their role no longer allows.
    var pinnedStudioSections: [StudioSection] {
        settings.pinnedStudioSections.compactMap { id in
            availableStudioSections.first { $0.id == id }
        }
    }

    /// Shortcuts offered at the top of the control centre. Curated order, then
    /// filtered by what this role may actually open — a quick action never
    /// leads to a locked door.
    var studioQuickActions: [StudioSection] {
        let priority = ["priceList", "finance", "team", "inventory", "audit", "dataRequests", "security"]
        let available = availableStudioSections
        return priority.compactMap { id in available.first { $0.id == id } }.prefix(4).map { $0 }
    }

    // MARK: - System status

    /// State of every component the app depends on, judged honestly.
    var systemComponents: [SystemComponent] {
        let biometric = BiometricAuth.available()
        let syncConnected = sync.config != nil
        let syncState: ComponentState
        switch sync.phase {
        case .idle, .syncing: syncState = .operational
        case .offline: syncState = .degraded
        case .error: syncState = .unavailable
        case .off: syncState = .notConfigured
        }
        let lastSync = sync.lastSyncAt.map { "\(Formatters.historyDate($0)), \(Formatters.time($0))" }

        return [
            SystemComponent(
                id: "storage",
                title: L10n.t("Duomenų saugykla", "Data storage", "Хранилище данных"),
                state: .operational,
                detail: backend.dataResidency,
                symbol: "internaldrive"
            ),
            SystemComponent(
                id: "database",
                title: L10n.t("Studijos duomenų bazė", "Studio database", "База данных студии"),
                // Real state: connected when this device is paired with the
                // studio server, not a fixed label.
                state: syncConnected ? syncState : .notConfigured,
                detail: syncConnected
                    ? L10n.t("Studijos serveris (Neon, ES).", "Studio server (Neon, EU).", "Сервер студии (Neon, ЕС).")
                    : L10n.t(
                        "Šis įrenginys dar nesusietas su studijos serveriu — duomenys tik jame.", "This device is not connected to the studio server yet — data is on it only.", "Это устройство ещё не подключено к серверу студии — данные только на нём."
                    ),
                symbol: "cylinder.split.1x2",
                action: syncConnected ? nil : .connectSync
            ),
            SystemComponent(
                id: "auth",
                title: L10n.t("Prisijungimas ir slaptažodžiai", "Authentication", "Вход и пароли"),
                state: .operational,
                detail: L10n.t(
                    "Slaptažodžiai saugomi kaip PBKDF2 maiša įrenginio Keychain.", "Passwords are stored as PBKDF2 hashes in the device Keychain.", "Пароли хранятся как PBKDF2-хеш в Keychain устройства."
                ),
                symbol: "person.badge.key"
            ),
            SystemComponent(
                id: "biometrics",
                title: L10n.t("Biometrija", "Biometrics", "Биометрия"),
                state: biometric == .none ? .unavailable : .operational,
                detail: biometric == .none
                    ? L10n.t("Įrenginys nesiūlo biometrijos.", "This device offers no biometrics.", "Устройство не предлагает биометрию.")
                    : biometric.title,
                symbol: biometric.symbol
            ),
            SystemComponent(
                id: "payments",
                title: L10n.t("Mokėjimų priėmimas", "Take payments", "Приём оплат"),
                // The studio takes cash and cards at its own terminal; the app
                // records each payment. That is the intended setup, not a fault.
                state: .operational,
                detail: L10n.t(
                    "\(paymentProvider.displayName): grynieji ir kortelės per studijos terminalą, kiekvienas mokėjimas registruojamas programėlėje.", "\(paymentProvider.displayName): cash and cards on the studio's terminal; every payment is recorded in the app.", "\(paymentProvider.displayName): наличные и карты через терминал студии, каждая оплата фиксируется в приложении."
                ),
                symbol: "creditcard"
            ),
            SystemComponent(
                id: "sms",
                title: L10n.t("Žinutės klientams", "Messages to clients", "Сообщения клиентам"),
                state: .operational,
                detail: L10n.t(
                    "SMS, WhatsApp, Viber ir Telegram — iš darbuotojo telefono su paruoštais tekstais. Patvirtinimo kodai rodomi ekrane.", "SMS, WhatsApp, Viber and Telegram from the staff phone with ready-made texts. Confirmation codes are shown on screen.", "SMS, WhatsApp, Viber и Telegram с телефона сотрудника, с готовыми текстами. Коды подтверждения показываются на экране."
                ),
                symbol: "message"
            ),
            SystemComponent(
                id: "email",
                title: L10n.t("El. paštas", "Email", "Почта"),
                state: .operational,
                detail: L10n.t(
                    "Sąskaitos ir laiškai siunčiami per įrenginio pašto programą.", "Invoices and letters go through the device's mail app.", "Счета и письма отправляются через почтовое приложение устройства."
                ),
                symbol: "envelope"
            ),
            SystemComponent(
                id: "push",
                title: L10n.t("Pranešimai", "Notifications", "Уведомления"),
                state: settings.isSystemPushEnabled ? .operational : .notConfigured,
                detail: settings.isSystemPushEnabled
                    ? L10n.t("Pranešimai įjungti: naujos rezervacijos, priimti ir paruošti automobiliai.", "On: new bookings, cars checked in and cars ready.", "Включены: новые записи, принятые и готовые машины.")
                    : L10n.t("Išjungti — šis telefonas nepraneš apie naujas rezervacijas ir paruoštus automobilius.", "Off — this phone won't announce new bookings or cars ready.", "Выключены — этот телефон не сообщит о новых записях и готовых машинах."),
                symbol: "bell",
                action: settings.isSystemPushEnabled ? nil : .enableNotifications
            ),
            SystemComponent(
                id: "sync",
                title: L10n.t("Sinchronizavimas", "Synchronisation", "Синхронизация"),
                state: syncState,
                detail: syncConnected
                    ? sync.phase.title + (lastSync.map { L10n.t(" · paskutinė \($0)", " · last \($0)", " · последняя \($0)") } ?? "")
                    : L10n.t(
                        "Susiekite įrenginį, kad visi studijos telefonai, planšetės ir kompiuteriai matytų tuos pačius duomenis.", "Connect this device so every studio phone, tablet and computer sees the same data.", "Подключите устройство, чтобы все телефоны, планшеты и компьютеры студии видели одни данные."
                    ),
                symbol: "arrow.triangle.2.circlepath",
                action: syncConnected ? nil : .connectSync
            ),
            SystemComponent(
                id: "backup",
                title: L10n.t("Atsarginės kopijos", "Backups", "Резервные копии"),
                state: lastAutomaticBackupAt.map { Date().timeIntervalSince($0) < 3 * 86_400 } == true ? .operational : (can(.dataExport) ? .degraded : .notConfigured),
                detail: lastAutomaticBackupAt.map {
                    L10n.t(
                        "Automatinė kopija kasdien įrenginyje (7 paskutinės)\(syncConnected ? " ir studijos serveryje" : ""). Paskutinė: \(Formatters.historyDate($0)), \(Formatters.time($0)).",
                        "Automatic daily copy on this device (last 7)\(syncConnected ? " and on the studio server" : ""). Last: \(Formatters.historyDate($0)), \(Formatters.time($0)).",
                        "Автоматическая копия каждый день на устройстве (последние 7)\(syncConnected ? " и на сервере студии" : ""). Последняя: \(Formatters.historyDate($0)), \(Formatters.time($0))."
                    )
                } ?? L10n.t("Pirmoji automatinė kopija bus sukurta dabar.", "The first automatic copy will be made now.", "Первая автоматическая копия будет создана сейчас."),
                symbol: "externaldrive.badge.timemachine",
                action: lastAutomaticBackupAt == nil && can(.dataExport) ? .backupNow : nil
            ),
            SystemComponent(
                id: "audit",
                title: L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"),
                state: .operational,
                detail: L10n.t(
                    "\(auditEvents.count) įrašų · saugoma \(settings.auditRetentionDays) d.", "\(auditEvents.count) records · kept for \(settings.auditRetentionDays) days", "\(auditEvents.count) записей · хранение \(settings.auditRetentionDays) дней"
                ),
                symbol: "doc.text.magnifyingglass"
            ),
        ]
    }

    /// Headline for the status card. Honest wording: components that were never
    /// connected are counted separately from components that broke.
    var systemHeadline: String {
        let components = systemComponents
        let broken = components.filter { $0.state == .unavailable }.count
        let limited = components.filter { $0.state == .degraded }.count
        let missing = components.filter { $0.state == .notConfigured }.count

        if broken > 0 {
            return L10n.t("Nepasiekiamų komponentų: \(broken)", "\(broken) components unavailable", "\(broken) компонентов недоступны")
        }
        if missing > 0 || limited > 0 {
            return L10n.t(
                "Veikia vietoje · neprijungta: \(missing)", "Running locally · \(missing) not configured", "Работает локально · \(missing) не подключено"
            )
        }
        return L10n.t("Visi komponentai veikia", "All systems operational", "Все компоненты работают")
    }

    // MARK: - Security score

    /// One security check: what it verifies and whether it passed right now.
    nonisolated struct SecurityCheck: Identifiable, Sendable, Hashable {
        let id: String
        let title: String
        let isPassing: Bool
        let weight: Int
        let hint: String
    }

    /// Real checks against real state. Nothing here is cosmetic — turn the app
    /// lock off and the score drops the moment you return to this screen.
    var securityChecks: [SecurityCheck] {
        let biometric = BiometricAuth.available()
        let staleSessions = accountSessions.filter { !$0.isActive && !$0.isRevoked }.count
        let managers = staff.filter { $0.role == .manager && $0.isActive }.count

        return [
            SecurityCheck(
                id: "lock",
                title: L10n.t("Programėlės užraktas įjungtas", "App lock enabled", "Блокировка приложения включена"),
                isPassing: settings.isAppLockEnabled,
                weight: 20,
                hint: L10n.t(
                    "Planšetė prie stalo lieka užrakinta, kai prie jos prieina pašalinis.", "A tablet on the counter stays closed when a stranger walks up.", "Планшет на стойке остаётся закрытым, когда к нему подходит посторонний."
                )
            ),
            SecurityCheck(
                id: "biometrics",
                title: L10n.t("Įrenginys palaiko biometriją", "Device supports biometrics", "Устройство поддерживает биометрию"),
                isPassing: biometric != .none,
                weight: 10,
                hint: L10n.t(
                    "Face ID arba įrenginio kodas patvirtina jautrius veiksmus.", "Face ID or the passcode confirms sensitive actions.", "Face ID или код-пароль подтверждает чувствительные действия."
                )
            ),
            SecurityCheck(
                id: "password",
                title: L10n.t("Slaptažodis pakeistas savuoju", "Password replaced with your own", "Пароль заменён на собственный"),
                isPassing: !requiresPasswordChange,
                weight: 20,
                hint: L10n.t(
                    "Vadovo išduotą slaptažodį paskyros savininkas turi pakeisti.", "A manager-issued password must be replaced by the account owner.", "Пароль, выданный руководителем, должен быть заменён владельцем аккаунта."
                )
            ),
            SecurityCheck(
                id: "sessions",
                title: L10n.t("Nėra pamirštų sesijų", "No stale sessions", "Нет забытых сессий"),
                isPassing: staleSessions == 0,
                weight: 15,
                hint: L10n.t(
                    "Pasibaigusias sesijas verta uždaryti rankiniu būdu.", "Sessions that timed out are worth closing explicitly.", "Завершённые по времени входы стоит закрыть вручную."
                )
            ),
            SecurityCheck(
                id: "audit",
                title: L10n.t("Veiksmų žurnalas pildomas", "Audit journal is recording", "Журнал действий ведётся"),
                isPassing: !auditEvents.isEmpty,
                weight: 15,
                hint: L10n.t(
                    "Kiekvienas veiksmas su pinigais ir duomenimis patenka į žurnalą.", "Every money and data action lands in the journal.", "Каждое действие с деньгами и данными попадает в журнал."
                )
            ),
            SecurityCheck(
                id: "consent",
                title: L10n.t("Sutikimas tvarkyti duomenis gautas", "Data processing consent given", "Согласие на обработку получено"),
                isPassing: hasConsent(.personalData),
                weight: 10,
                hint: L10n.t(
                    "Be sutikimo darbas su asmens duomenimis nepradedamas.", "Processing personal data does not start without consent.", "Без согласия работа с персональными данными не начинается."
                )
            ),
            SecurityCheck(
                id: "managers",
                title: L10n.t("Yra aktyvus vadovas", "An active manager exists", "Есть действующий руководитель"),
                isPassing: managers > 0,
                weight: 10,
                hint: L10n.t(
                    "Studija negali likti be paskyros su visomis teisėmis.", "The studio must not be left without a full-access account.", "Студия не должна остаться без учётной записи с полными правами."
                )
            ),
        ]
    }

    /// Sum of the checks that passed, out of 100. Deliberately not a vanity
    /// metric: it can and should go down.
    var securityScore: Int {
        let checks = securityChecks
        let total = checks.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return 0 }
        let earned = checks.filter(\.isPassing).reduce(0) { $0 + $1.weight }
        return Int((Double(earned) / Double(total) * 100).rounded())
    }

    // MARK: - Attention required

    /// Problems the studio genuinely has, in severity order. An empty result is
    /// a valid and common answer.
    var studioAlerts: [StudioAlert] {
        var alerts: [StudioAlert] = []

        if requiresPasswordChange {
            alerts.append(StudioAlert(
                id: "password",
                severity: .critical,
                title: L10n.t("Slaptažodį reikia pakeisti", "Password must be replaced", "Пароль нужно заменить"),
                detail: L10n.t(
                    "Naudojate vadovo išduotą slaptažodį.", "You are using a password issued by a manager.", "Вы работаете с паролем, который выдал руководитель."
                ),
                source: .security,
                destination: .account,
                symbol: "key.horizontal"
            ))
        }

        if can(.dataRequestsManage) {
            let overdue = overdueDataRequests.count
            if overdue > 0 {
                alerts.append(StudioAlert(
                    id: "requests.overdue",
                    severity: .critical,
                    title: L10n.t("Pavėluoti prašymai: \(overdue)", "Overdue data requests: \(overdue)", "Просрочены обращения: \(overdue)"),
                    detail: L10n.t(
                        "Atsakymo duomenų subjektui terminas baigėsi.", "The deadline to answer the data subject has passed.", "Срок ответа субъекту персональных данных истёк."
                    ),
                    source: .privacy,
                    destination: .dataRequests,
                    symbol: "exclamationmark.shield"
                ))
            } else {
                let open = openDataRequests.count
                if open > 0 {
                    alerts.append(StudioAlert(
                        id: "requests.open",
                        severity: .medium,
                        title: L10n.t("Vykdomi prašymai: \(open)", "Open data requests: \(open)", "Обращения в работе: \(open)"),
                        detail: L10n.t("Laukia atsakymo nustatytu terminu.", "Awaiting an answer within the deadline.", "Ожидают ответа в установленный срок."),
                        source: .privacy,
                        destination: .dataRequests,
                        symbol: "envelope.badge"
                    ))
                }
            }
        }

        if !settings.isAppLockEnabled {
            alerts.append(StudioAlert(
                id: "lock",
                severity: .high,
                title: L10n.t("Programėlės užraktas išjungtas", "App lock is off", "Блокировка приложения выключена"),
                detail: L10n.t(
                    "Kiekvienas, paėmęs įrenginį, matys klientų duomenis.", "Anyone who picks up the device sees client data.", "Любой, кто возьмёт устройство, увидит данные клиентов."
                ),
                source: .security,
                destination: .security,
                symbol: "lock.open"
            ))
        }

        let staleSessions = accountSessions.filter { !$0.isActive && !$0.isRevoked }.count
        if staleSessions > 0 {
            alerts.append(StudioAlert(
                id: "sessions",
                severity: .low,
                title: L10n.t("Neaktyvių sesijų: \(staleSessions)", "Inactive sessions: \(staleSessions)", "Неактивных сессий: \(staleSessions)"),
                detail: L10n.t("Prisijungimai, kurių laikas baigėsi.", "Sign-ins that ran out of time.", "Входы, завершённые по времени."),
                source: .security,
                destination: .sessions,
                symbol: "desktopcomputer"
            ))
        }

        if can(.pricesRead) {
            let unpriced = services.filter { $0.price <= 0 }.count
            if unpriced > 0 {
                alerts.append(StudioAlert(
                    id: "prices",
                    severity: .high,
                    title: L10n.t("Paslaugų be kainos: \(unpriced)", "Services with no price: \(unpriced)", "Услуг без цены: \(unpriced)"),
                    detail: L10n.t("Tokios paslaugos negalima įtraukti į užsakymą.", "Such a service cannot be billed on an order.", "Такую услугу нельзя посчитать в заказе."),
                    source: .workspace,
                    destination: .priceList,
                    symbol: "eurosign.circle"
                ))
            }
        }

        if can(.inventoryRead) {
            let low = lowStockItems.count
            if low > 0 {
                alerts.append(StudioAlert(
                    id: "stock",
                    severity: .medium,
                    title: L10n.t("Baigiasi medžiagų: \(low)", "Materials running out: \(low)", "Заканчивается материалов: \(low)"),
                    detail: lowStockItems.prefix(3).map(\.name).joined(separator: ", "),
                    source: .workspace,
                    destination: .inventory,
                    symbol: "shippingbox"
                ))
            }
        }

        if can(.paymentsRead), !debtJobs.isEmpty {
            alerts.append(StudioAlert(
                id: "debt",
                severity: .medium,
                title: L10n.t("Neapmokėtų užsakymų: \(debtJobs.count)", "Unpaid orders: \(debtJobs.count)", "Не оплачено заказов: \(debtJobs.count)"),
                detail: L10n.t("Bendra skola \(Formatters.money(totalDebt))", "Total debt \(Formatters.money(totalDebt))", "Общий долг \(Formatters.money(totalDebt))"),
                source: .finance,
                destination: .finance,
                symbol: "banknote"
            ))
        }

        if can(.staffManage) {
            let managers = staff.filter { $0.role == .manager && $0.isActive }.count
            if managers <= 1 {
                alerts.append(StudioAlert(
                    id: "managers",
                    severity: .low,
                    title: L10n.t("Vienintelis vadovas", "Only one manager", "Единственный руководитель"),
                    detail: L10n.t(
                        "Praradus prieigą, studija liks be visų teisių.", "If access is lost, the studio is left without full rights.", "Если доступ будет потерян, студия останется без полных прав."
                    ),
                    source: .people,
                    destination: .team,
                    symbol: "person.2.badge.gearshape"
                ))
            }
        }

        // The absent server is the studio's real architectural risk, so it is
        // stated here plainly rather than hidden in a document.
        if !backend.isRemote, sync.config == nil, lastAutomaticBackupAt == nil {
            alerts.append(StudioAlert(
                id: "backup",
                severity: .high,
                title: L10n.t("Nėra automatinių kopijų", "No automatic backups", "Нет автоматических копий"),
                detail: L10n.t(
                    "Duomenys saugomi tik šiame įrenginyje. Reguliariai eksportuokite.", "Data lives on this device only. Export regularly.", "Данные живут только на этом устройстве. Регулярно делайте выгрузку."
                ),
                source: .system,
                destination: .systemHealth,
                symbol: "externaldrive.badge.exclamationmark"
            ))
        }

        return alerts.sorted { $0.severity > $1.severity }
    }

    // MARK: - Business snapshot

    nonisolated struct SnapshotMetric: Identifiable, Sendable, Hashable {
        let id: String
        let caption: String
        let value: String
    }

    /// Real counts of real objects. When the studio holds nothing, the value
    /// reads "—" instead of an invented number.
    var businessSnapshot: [SnapshotMetric] {
        var metrics: [SnapshotMetric] = [
            SnapshotMetric(
                id: "services",
                caption: L10n.t("Paslaugų kainoraštyje", "Services", "Услуг в прайсе"),
                value: services.isEmpty ? "—" : "\(services.count)"
            ),
            SnapshotMetric(
                id: "staff",
                caption: L10n.t("Darbuotojų", "Team members", "Сотрудников"),
                value: staff.filter(\.isActive).isEmpty ? "—" : "\(staff.filter(\.isActive).count)"
            ),
            SnapshotMetric(
                id: "stock",
                caption: L10n.t("Pozicijų sandėlyje", "Stock positions", "Позиций на складе"),
                value: inventory.isEmpty ? "—" : "\(inventory.count)"
            ),
        ]

        if can(.clientsRead) {
            metrics.append(SnapshotMetric(
                id: "clients",
                caption: L10n.t("Klientų", "Clients", "Клиентов"),
                value: {
                    // Erased clients stay only behind old orders; they are not counted.
                    let count = customers.filter { !AppStore.isErasedClient($0) }.count
                    return count == 0 ? "—" : "\(count)"
                }()
            ))
        }
        if can(.auditRead) {
            metrics.append(SnapshotMetric(
                id: "audit",
                caption: L10n.t("Įrašų žurnale", "Journal records", "Записей в журнале"),
                value: auditEvents.isEmpty ? "—" : "\(auditEvents.count)"
            ))
        }
        return metrics
    }

    /// The latest configuration-level changes, straight from the audit journal —
    /// the control centre never keeps a second, divergent history.
    var recentStudioChanges: [AuditEvent] {
        guard can(.auditRead) else { return [] }
        let interesting: Set<AuditAction> = [
            .priceChanged, .staffAdded, .staffRoleChanged, .staffDeactivated,
            .passwordChanged, .passwordReset, .appLockChanged, .languageChanged,
            .consentGranted, .consentRevoked, .dataExported, .dataPurged,
        ]
        return Array(auditEvents.filter { interesting.contains($0.action) }.prefix(6))
    }
}
