import Foundation

/// Where a Studio section leads. Every case is a screen that actually exists and
/// is backed by real studio data — the catalogue never advertises a destination
/// the app cannot open.
nonisolated enum StudioDestination: String, Hashable, Sendable {
    case inventory
    case zones
    case offers
    case onlineBooking
    case giftCards
    case priceList
    case requisites
    case reports
    case finance
    case team
    case permissions
    case security
    case sessions
    case notifications
    case audit
    case compliance
    case dataRequests
    case integrations
    case systemHealth
    case appearance
    case account
    case support
    case sync
}

/// One addressable entry of the Studio control centre.
///
/// Sections are data, not hard-coded rows: the home screen, the search index,
/// the pinned list and the quick actions all read this single catalogue, so a
/// section can never appear in one place and be missing from another.
nonisolated struct StudioSection: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let group: StudioGroup
    let destination: StudioDestination
    /// Permission required to open it. Nil means everyone signed in may.
    let permission: Permission?
    /// Extra words the search understands beyond the title — the person types
    /// "price" and finds "Price list", types "gdpr" and finds "Compliance".
    let keywords: [String]

    /// Matches a free-text query against the title, subtitle, group and keywords.
    func matches(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        let haystack = ([title, subtitle, group.title] + keywords).joined(separator: " ")
        return haystack.localizedStandardContains(needle)
    }
}

/// Top-level grouping of the control centre. Order here is the order on screen.
nonisolated enum StudioGroup: String, CaseIterable, Sendable, Hashable {
    case workspace
    case people
    case finance
    case privacy
    case security
    case system

    var title: String {
        switch self {
        case .workspace: return L10n.t("Studija", "Workspace", "Студия")
        case .people: return L10n.t("Komanda ir prieiga", "Team & access", "Команда и доступ")
        case .finance: return L10n.t("Finansai", "Finance", "Финансы")
        case .privacy: return L10n.t("Privatumas", "Privacy", "Приватность")
        case .security: return L10n.t("Saugumas", "Security", "Безопасность")
        case .system: return L10n.t("Sistema", "System", "Система")
        }
    }
}

nonisolated enum StudioCatalog {
    /// The full catalogue. Filtering by permission happens in `AppStore`, so the
    /// rule lives in exactly one place.
    // Computed, not stored: titles follow a language switch.
    static var all: [StudioSection] { [
        StudioSection(
            id: "inventory",
            title: L10n.t("Sandėlis", "Stock", "Склад"),
            subtitle: L10n.t("Medžiagos, nurašymai, judėjimas", "Materials, write-offs, movement", "Материалы, списания, движение"),
            symbol: "UMInventory",
            group: .workspace,
            destination: .inventory,
            permission: .inventoryRead,
            keywords: [L10n.t("medžiaga", "material", "материал"), L10n.t("likutis", "stock", "остаток"), L10n.t("pirkimas", "purchase", "закупка"), "stock", L10n.t("sandėlis", "warehouse", "склад")]
        ),
        StudioSection(
            id: "zones",
            title: L10n.t("Zonos ir boksai", "Zones and bays", "Зоны и боксы"),
            subtitle: L10n.t("Plovykla, Detailingas, Klijavimas ir jų boksai", "Wash, detailing, wrapping and their bays", "Мойка, детейлинг, оклейка и их боксы"),
            symbol: "UMRequisites",
            group: .workspace,
            destination: .zones,
            permission: .ordersRead,
            keywords: [L10n.t("zona", "zone", "зона"), L10n.t("boksas", "bay", "бокс"), "plovykla", "detailingas", "klijavimas"]
        ),
        StudioSection(
            id: "offers",
            title: L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"),
            subtitle: L10n.t("Akcijos, kodai, nuolaidos nuolatiniams klientams", "Promotions, codes, loyalty discounts", "Акции, коды, скидки постоянным клиентам"),
            symbol: "UMPayments",
            group: .workspace,
            destination: .offers,
            permission: .pricesRead,
            keywords: [L10n.t("akcija", "offer", "акция"), L10n.t("nuolaida", "discount", "скидка"), L10n.t("kodas", "code", "код"), "promo"]
        ),
        StudioSection(
            id: "onlineBooking",
            title: L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"),
            subtitle: L10n.t("Nuoroda, QR, studijos puslapis, užklausos", "Link, QR, studio page, requests", "Ссылка, QR, страница студии, заявки"),
            symbol: "UMSync",
            group: .workspace,
            destination: .onlineBooking,
            permission: .ordersRead,
            keywords: [L10n.t("registracija", "booking", "запись"), "online", L10n.t("svetainė", "website", "сайт"), "QR"]
        ),
        StudioSection(
            id: "giftCards",
            title: L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"),
            subtitle: L10n.t("Dovanų kuponai, vizitų abonementai", "Gift cards, prepaid visit packages", "Подарочные сертификаты, абонементы на визиты"),
            symbol: "UMPayments",
            group: .finance,
            destination: .giftCards,
            permission: .paymentsCreate,
            keywords: [L10n.t("kuponas", "gift", "сертификат"), L10n.t("dovana", "present", "подарок"), L10n.t("abonementas", "package", "абонемент")]
        ),
        StudioSection(
            id: "priceList",
            title: L10n.t("Paslaugų kainoraštis", "Service prices", "Прайс услуг"),
            subtitle: L10n.t("Kainos, trukmė, kontroliniai sąrašai", "Prices, duration, checklists", "Цены, длительность, чек-листы"),
            symbol: "UMPrices",
            group: .workspace,
            destination: .priceList,
            permission: .pricesRead,
            keywords: [L10n.t("kaina", "price", "цена"), L10n.t("paslauga", "service", "услуга"), L10n.t("kainoraštis", "price list", "прайс"), "price", "service", L10n.t("vertė", "cost", "стоимость")]
        ),
        StudioSection(
            id: "requisites",
            title: L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии"),
            subtitle: L10n.t("Pavadinimas, juridinis asmuo, kontaktai dokumentuose", "Name, legal entity, document contacts", "Название, юрлицо, контакты в документах"),
            symbol: "UMRequisites",
            group: .workspace,
            destination: .requisites,
            permission: .staffManage,
            keywords: [L10n.t("rekvizitai", "details", "реквизит"), L10n.t("įmonės kodas", "company code", "код предприятия"), L10n.t("pvm", "vat", "ндс"), L10n.t("juridinis", "legal", "юрлицо"), L10n.t("adresas", "address", "адрес"), L10n.t("kontaktas", "contact", "контакт"), L10n.t("sąskaita", "invoice", "счёт"), "requisites", "legal"]
        ),
        StudioSection(
            id: "sync",
            title: L10n.t("Sinchronizavimas", "Sync between devices", "Синхронизация"),
            subtitle: L10n.t("iPhone, Android ir kompiuteriai kartu", "iPhone, Android and computers together", "iPhone, Android и компьютеры вместе"),
            symbol: "UMSync",
            group: .workspace,
            destination: .sync,
            permission: nil,
            keywords: [L10n.t("sinchronizavimas", "sync", "синхронизация"), L10n.t("įrenginys", "device", "устройство"), "android", "iphone", "desktop", "cloud", L10n.t("debesis", "cloud", "облако")]
        ),
        StudioSection(
            id: "appearance",
            title: L10n.t("Išvaizda", "Appearance", "Оформление"),
            subtitle: L10n.t("Tema, kalba, prieinamumas", "Theme, language, accessibility", "Тема, язык, доступность"),
            symbol: "UMAppearance",
            group: .workspace,
            destination: .appearance,
            permission: nil,
            keywords: [L10n.t("tema", "theme", "тема"), L10n.t("tamsi", "dark", "тёмная"), L10n.t("šviesi", "light", "светлая"), L10n.t("kalba", "language", "язык"), "theme", "dark", "light", L10n.t("kalba", "language", "язык")]
        ),
        StudioSection(
            id: "team",
            title: L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"),
            subtitle: L10n.t("Paskyros, rolės, slaptažodžiai", "Accounts, roles, passwords", "Учётные записи, роли, пароли"),
            symbol: "UMStaff",
            group: .people,
            destination: .team,
            permission: .staffManage,
            keywords: [L10n.t("darbuotojas", "staff", "сотрудник"), L10n.t("rolė", "role", "роль"), L10n.t("slaptažodis", "password", "пароль"), "staff", "team", L10n.t("prieiga", "access", "доступ")]
        ),
        StudioSection(
            id: "permissions",
            title: L10n.t("Rolių teisės", "Role permissions", "Права ролей"),
            subtitle: L10n.t("Matrica: kas ką gali", "Matrix: who may do what", "Матрица: кто что может"),
            symbol: "UMPermissions",
            group: .people,
            destination: .permissions,
            permission: .staffManage,
            keywords: [L10n.t("teisės", "permissions", "права"), L10n.t("rolė", "role", "роль"), L10n.t("matrica", "matrix", "матрица"), "rbac", "permission", L10n.t("prieiga", "access", "доступ")]
        ),
        StudioSection(
            id: "account",
            title: L10n.t("Paskyra", "Account", "Аккаунт"),
            subtitle: L10n.t("Profilis, slaptažodžio keitimas, atsijungimas", "Profile, password, sign out", "Профиль, смена пароля, выход"),
            symbol: "UMAccount",
            group: .people,
            destination: .account,
            permission: nil,
            keywords: [L10n.t("profilis", "profile", "профиль"), L10n.t("paskyra", "account", "аккаунт"), L10n.t("slaptažodis", "password", "пароль"), L10n.t("atsijungti", "sign out", "выход"), "account", "profile"]
        ),
        StudioSection(
            id: "reports",
            title: L10n.t("Ataskaitos", "Reports", "Отчёты"),
            subtitle: L10n.t("Pajamos, skolos, našumas", "Revenue, debts, output", "Выручка, долги, выработка"),
            symbol: "UMReports",
            group: .finance,
            destination: .reports,
            permission: .reportsRead,
            keywords: [L10n.t("pajamos", "revenue", "выручка"), L10n.t("ataskaita", "report", "отчёт"), L10n.t("skola", "debt", "долг"), "report", "revenue", L10n.t("pinigai", "money", "деньги")]
        ),
        StudioSection(
            id: "finance",
            title: L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты"),
            subtitle: L10n.t("Pajamos, grąžinimai, sąskaitos", "Income, refunds, invoices", "Приход, возвраты, счета"),
            symbol: "UMPayments",
            group: .finance,
            destination: .finance,
            permission: .paymentsRead,
            keywords: [L10n.t("mokėjimas", "payment", "оплата"), L10n.t("grąžinimas", "refund", "возврат"), L10n.t("sąskaita", "invoice", "счёт"), "payment", "refund", "invoice", L10n.t("kasa", "till", "касса")]
        ),
        StudioSection(
            id: "compliance",
            title: L10n.t("Atitiktis", "Compliance", "Соответствие"),
            subtitle: L10n.t("Pasirengimas pagal BDAR", "GDPR readiness", "Готовность по GDPR"),
            symbol: "UMCompliance",
            group: .privacy,
            destination: .compliance,
            permission: .complianceRead,
            keywords: ["gdpr", "bdar", L10n.t("bdar", "gdpr", "gdpr"), L10n.t("atitiktis", "compliance", "соответствие"), L10n.t("privatumas", "privacy", "приватность"), "compliance", L10n.t("vdai", "dpa", "надзор")]
        ),
        StudioSection(
            id: "dataRequests",
            title: L10n.t("Duomenų prašymai", "Data requests", "Обращения по данным"),
            subtitle: L10n.t("Eksportas, taisymas, ištrynimas", "Export, correction, deletion", "Выгрузка, исправление, удаление"),
            symbol: "UMRequests",
            group: .privacy,
            destination: .dataRequests,
            permission: .dataRequestsManage,
            keywords: [L10n.t("prašymas", "request", "обращение"), L10n.t("subjektas", "subject", "субъект"), L10n.t("ištrynimas", "deletion", "удаление"), L10n.t("eksportas", "export", "выгрузка"), "request", "gdpr"]
        ),
        StudioSection(
            id: "security",
            title: L10n.t("Saugumo centras", "Security centre", "Центр безопасности"),
            subtitle: L10n.t("Užraktas, sutikimai, duomenys", "Lock, consents, data", "Блокировка, согласия, данные"),
            symbol: "UMSecurity",
            group: .security,
            destination: .security,
            permission: nil,
            keywords: [L10n.t("saugumas", "security", "безопасность"), "face id", L10n.t("užraktas", "lock", "блокировка"), "security", L10n.t("slaptažodis", "password", "пароль"), L10n.t("sutikimas", "consent", "согласие")]
        ),
        StudioSection(
            id: "sessions",
            title: L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии"),
            subtitle: L10n.t("Įrenginiai ir prisijungimai", "Devices and sign-ins", "Устройства и входы"),
            symbol: "UMSessions",
            group: .security,
            destination: .sessions,
            permission: nil,
            keywords: [L10n.t("sesija", "session", "сессия"), L10n.t("įrenginys", "device", "устройство"), L10n.t("prisijungimas", "sign-in", "вход"), "session", "device"]
        ),
        StudioSection(
            id: "notifications",
            title: L10n.t("Pranešimai", "Notifications", "Уведомления"),
            subtitle: L10n.t("Kategorijos ir pristatymo būdas", "Categories and delivery", "Категории и способ доставки"),
            symbol: "UMNotifications",
            group: .security,
            destination: .notifications,
            permission: nil,
            keywords: [L10n.t("pranešimas", "notification", "уведомление"), "push", L10n.t("įspėjimas", "alert", "оповещение"), "notification", "alert"]
        ),
        StudioSection(
            id: "audit",
            title: L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"),
            subtitle: L10n.t("Kas, ką ir kada padarė", "Who did what, and when", "Кто, что и когда сделал"),
            symbol: "UMAudit",
            group: .security,
            destination: .audit,
            permission: .auditRead,
            keywords: [L10n.t("žurnalas", "journal", "журнал"), L10n.t("auditas", "audit", "аудит"), L10n.t("istorija", "history", "история"), "audit", "log", L10n.t("veiksmai", "actions", "действия")]
        ),
        StudioSection(
            id: "integrations",
            title: L10n.t("Integracijos", "Integrations", "Интеграции"),
            subtitle: L10n.t("Mokėjimai, SMS, paštas, pranešimai", "Payments, SMS, mail, alerts", "Оплаты, SMS, почта, уведомления"),
            symbol: "UMIntegrations",
            group: .system,
            destination: .integrations,
            permission: nil,
            keywords: [L10n.t("integracija", "integration", "интеграция"), L10n.t("tiekėjas", "provider", "провайдер"), "sms", L10n.t("paštas", "mail", "почта"), L10n.t("mokėjimas", "payment", "оплата"), "integration"]
        ),
        StudioSection(
            id: "systemHealth",
            title: L10n.t("Sistemos būklė", "System health", "Состояние системы"),
            subtitle: L10n.t("Komponentai, diagnostika, versija", "Components, diagnostics, version", "Компоненты, диагностика, версия"),
            symbol: "UMSystem",
            group: .system,
            destination: .systemHealth,
            permission: nil,
            keywords: [L10n.t("būklė", "health", "состояние"), L10n.t("diagnostika", "diagnostics", "диагностика"), L10n.t("versija", "version", "версия"), "health", "status", L10n.t("atsarginė", "backup", "резерв")]
        ),
        StudioSection(
            id: "support",
            title: L10n.t("Pagalba", "Support", "Поддержка"),
            subtitle: L10n.t("Dokumentai, pagalba, apie programėlę", "Documents, help, about", "Документы, помощь, о приложении"),
            symbol: "UMSupport",
            group: .system,
            destination: .support,
            permission: nil,
            keywords: [L10n.t("pagalba", "help", "помощь"), L10n.t("palaikymas", "support", "поддержка"), L10n.t("politika", "policy", "политика"), "支持", "support", "help", L10n.t("dokumentas", "document", "документ")]
        ),
    ] }
}
