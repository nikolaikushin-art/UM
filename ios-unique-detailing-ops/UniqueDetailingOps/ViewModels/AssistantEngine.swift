import Foundation

/// The studio assistant — an agent that runs entirely on the device.
///
/// No external AI service, no API keys, nothing leaves the studio. Same intents,
/// replies and safety rules as the web (assistant.ts) and Android
/// (AssistantEngine.kt): it reads the studio's data, remembers which car or
/// client the conversation is about, and operates the whole system — every
/// change is a proposal the person confirms, checked against the role.

enum AssistantTone { case ok, warn, accent }
enum AssistantActionKind { case confirm, open, copy }

struct AssistantItem: Identifiable {
    let id = UUID()
    var title: String
    var detail: String = ""
    var tone: AssistantTone?
    var jobID: UUID?
}

struct AssistantAction: Identifiable {
    let id = UUID()
    let label: String
    let kind: AssistantActionKind
    let run: () -> AssistantReply?
}

struct AssistantReply {
    var text: String
    var items: [AssistantItem] = []
    var actions: [AssistantAction] = []
    var suggestions: [String] = []
    var supplierOrders: [SupplierOrder] = []
    /// Facts-only replies (serious matters, refusals) never get Senis's openers.
    var plain: Bool = false
    /// The device engine didn't understand: the app may ask the server AI (Senis' big brain).
    var unknown: Bool = false
}

final class AssistantSession {
    var lastJobID: UUID?
    var lastCustomerID: UUID?
    var lastTaskID: String?
    var turn: Int = 0
    /// Critical issues Senis already raised on his own in this conversation.
    var nudged: [String] = []
}

struct AssistantContext {
    let store: AppStore
    let session: AssistantSession
    let openJob: (UUID) -> Void
    /// Opens a tab or studio section; false when the role cannot see it.
    let navigate: (String) -> Bool
    let copy: (String) -> Void
    var now: Date = Date()

    var money: Bool { store.role.canSeeMoney }
}

enum AssistantEngine {

    private static func T(_ lt: String, _ en: String, _ ru: String) -> String { L10n.t(lt, en, ru) }

    // MARK: - Helpers

    private static let gridStart = 8
    private static let gridEnd = 21
    private static var calendar: Calendar { Calendar.current }

    static func startOfDay(_ now: Date, _ offset: Int = 0) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
    }
    static func endOfDay(_ now: Date, _ offset: Int = 0) -> Date { startOfDay(now, offset + 1).addingTimeInterval(-0.001) }
    private static func startOfWeek(_ now: Date) -> Date { startOfDay(now, -((calendar.component(.weekday, from: now) + 5) % 7)) }
    private static func monthStart(_ now: Date, _ delta: Int) -> Date {
        let first = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        return calendar.date(byAdding: .month, value: delta, to: first) ?? first
    }
    private static func yearStart(_ now: Date, _ delta: Int) -> Date {
        let first = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
        return calendar.date(byAdding: .year, value: delta, to: first) ?? first
    }

    struct Span { let from: Date; let to: Date; let label: String }

    static func periodRange(_ kind: String, _ now: Date) -> (current: Span, previous: Span) {
        let week = 7 * 86_400.0
        switch kind {
        case "yesterday":
            return (Span(from: startOfDay(now, -1), to: endOfDay(now, -1), label: T("vakar", "yesterday", "вчера")),
                    Span(from: startOfDay(now, -2), to: endOfDay(now, -2), label: T("užvakar", "the day before", "позавчера")))
        case "week":
            let from = startOfWeek(now)
            return (Span(from: from, to: endOfDay(now), label: T("šią savaitę", "this week", "на этой неделе")),
                    Span(from: from.addingTimeInterval(-week), to: from.addingTimeInterval(-0.001), label: T("praeitą savaitę", "last week", "на прошлой неделе")))
        case "lastWeek":
            let from = startOfWeek(now).addingTimeInterval(-week)
            return (Span(from: from, to: from.addingTimeInterval(week - 0.001), label: T("praeitą savaitę", "last week", "на прошлой неделе")),
                    Span(from: from.addingTimeInterval(-week), to: from.addingTimeInterval(-0.001), label: T("užpraeitą savaitę", "the week before", "на позапрошлой неделе")))
        case "month":
            return (Span(from: monthStart(now, 0), to: endOfDay(now), label: T("šį mėnesį", "this month", "в этом месяце")),
                    Span(from: monthStart(now, -1), to: monthStart(now, 0).addingTimeInterval(-0.001), label: T("praeitą mėnesį", "last month", "в прошлом месяце")))
        case "lastMonth":
            return (Span(from: monthStart(now, -1), to: monthStart(now, 0).addingTimeInterval(-0.001), label: T("praeitą mėnesį", "last month", "в прошлом месяце")),
                    Span(from: monthStart(now, -2), to: monthStart(now, -1).addingTimeInterval(-0.001), label: T("užpraeitą mėnesį", "the month before", "в позапрошлом месяце")))
        case "year":
            return (Span(from: yearStart(now, 0), to: endOfDay(now), label: T("šiais metais", "this year", "в этом году")),
                    Span(from: yearStart(now, -1), to: yearStart(now, 0).addingTimeInterval(-0.001), label: T("praeitais metais", "last year", "в прошлом году")))
        case "lastYear":
            return (Span(from: yearStart(now, -1), to: yearStart(now, 0).addingTimeInterval(-0.001), label: T("praeitais metais", "last year", "в прошлом году")),
                    Span(from: yearStart(now, -2), to: yearStart(now, -1).addingTimeInterval(-0.001), label: T("užpraeitais metais", "the year before", "в позапрошлом году")))
        default:
            return (Span(from: startOfDay(now), to: endOfDay(now), label: T("šiandien", "today", "сегодня")),
                    Span(from: startOfDay(now, -1), to: endOfDay(now, -1), label: T("vakar", "yesterday", "вчера")))
        }
    }

    private static func dayLabel(_ offset: Int, _ now: Date) -> String {
        switch offset {
        case 0: return T("šiandien", "today", "сегодня")
        case 1: return T("rytoj", "tomorrow", "завтра")
        case 2: return T("poryt", "the day after tomorrow", "послезавтра")
        case -1: return T("vakar", "yesterday", "вчера")
        default:
            let date = startOfDay(now, offset)
            return "\(Formatters.weekdayName(date)), \(Formatters.longDate(date))"
        }
    }

    private static func change(_ current: Int, _ previous: Int) -> String {
        guard previous > 0 else { return current > 0 ? T("naujai", "new", "впервые") : "—" }
        let pct = Int((Double(current - previous) * 100 / Double(previous)).rounded())
        return "\(pct > 0 ? "+" : "")\(pct) %"
    }

    static func firstName(_ full: String) -> String { full.split(separator: " ").first.map(String.init) ?? full }
    static func tail(_ phone: String) -> String { String(phone.filter(\.isNumber).suffix(8)) }
    private static func quantity(_ value: Double, _ unit: String) -> String { "\(Formatters.decimal(value)) \(unit)" }
    private static func hoursText(_ hours: Double) -> String { Formatters.decimal(hours) }

    static func deny() -> AssistantReply {
        AssistantReply(text: T("Jūsų rolė neturi teisės šiam veiksmui. Paprašykite vadovo.", "Your role is not allowed to do this. Ask the manager.", "У вашей роли нет права на это действие. Обратитесь к руководителю."), plain: true)
    }

    private static func suggest() -> [String] {
        [T("Dienos santrauka", "Today's summary", "Сводка дня"),
         T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"),
         T("Pajamos šį mėnesį", "Revenue this month", "Выручка за месяц"),
         T("Ko trūksta sandėlyje?", "What is low in stock?", "Чего не хватает на складе?")]
    }

    private static func methodTitle(_ method: PaymentMethod) -> String {
        switch method {
        case .cash: return T("grynais", "cash", "наличными")
        case .card: return T("kortele", "card", "картой")
        case .transfer: return T("pavedimu", "transfer", "переводом")
        case .online: return T("internetu", "online", "онлайн")
        }
    }

    static func priceText(_ job: Job) -> String { job.total > 0 ? Formatters.money(job.total) : Formatters.servicePrice(0) }

    static func jobLine(_ ctx: AssistantContext, _ job: Job) -> AssistantItem {
        let due = ctx.store.dueAmount(job)
        var price = ""
        if ctx.money {
            price = due > 0 && job.status == .done ? " · \(T("skola", "due", "долг")) \(Formatters.money(due))" : " · \(priceText(job))"
        }
        return AssistantItem(
            title: "\(job.plate.isEmpty ? "—" : job.plate) · \(job.vehicle)",
            detail: "\(job.status.title) · \(job.service)\(job.assignedTo.isEmpty ? "" : " · \(job.assignedTo)")\(price)",
            tone: job.status == .ready ? .ok : (due > 0 && job.status == .done ? .warn : nil),
            jobID: job.id
        )
    }

    private static func tagOf(_ job: Job) -> String { job.plate.isEmpty ? job.vehicle : job.plate }

    private static func timeLine(_ ctx: AssistantContext, _ job: Job) -> AssistantItem {
        var item = jobLine(ctx, job)
        item.title = "\(Formatters.time(job.start))–\(Formatters.time(job.end)) · \(tagOf(job))"
        item.detail = "\(job.vehicle) · \(job.service) · \(job.assignedTo.isEmpty ? "—" : job.assignedTo) · \(ctx.store.placeLabel(job))"
        return item
    }

    static func normPlate(_ plate: String) -> String {
        plate.filter { !$0.isWhitespace && $0 != "-" }.uppercased()
    }

    static func findJobByPlate(_ ctx: AssistantContext, _ plate: String) -> Job? {
        ctx.store.jobs.filter { normPlate($0.plate) == plate }
            .sorted { a, b in
                let ad = a.status == .done ? 1 : 0, bd = b.status == .done ? 1 : 0
                return ad != bd ? ad < bd : a.start > b.start
            }
            .first
    }

    // MARK: - Schedule

    /// Bookable bays from Studio → Zones and bays, zone by zone.
    private static func bayList(_ ctx: AssistantContext) -> [BayOption] { ctx.store.bookableBays }

    struct Slot { let bay: BayOption; let start: Date; let end: Date }

    /// Free windows in the bay schedule (the app's schedule grid runs 8:00–21:00).
    private static func freeSlots(_ ctx: AssistantContext, _ offset: Int, _ hours: Double, _ now: Date) -> [Slot] {
        let day = startOfDay(now, offset)
        let jobs = ctx.store.jobs(on: day)
        var open = day.addingTimeInterval(Double(gridStart) * 3_600)
        let close = day.addingTimeInterval(Double(gridEnd) * 3_600)
        if offset == 0 {
            let half = 1_800.0
            open = max(open, Date(timeIntervalSince1970: (now.timeIntervalSince1970 / half).rounded(.up) * half))
        }
        let need = max(0.5, hours) * 3_600
        var slots: [Slot] = []
        for bay in bayList(ctx) {
            var cursor = open
            for job in jobs.filter({ Zones.jobBayID($0) == bay.id }).sorted(by: { $0.start < $1.start }) {
                if job.start.timeIntervalSince(cursor) >= need { slots.append(Slot(bay: bay, start: cursor, end: job.start)) }
                cursor = max(cursor, job.end)
            }
            if close.timeIntervalSince(cursor) >= need { slots.append(Slot(bay: bay, start: cursor, end: close)) }
        }
        return slots.sorted { $0.start < $1.start }
    }

    private static func conflictAt(_ ctx: AssistantContext, _ bay: BayOption, _ start: Date, _ end: Date) -> Job? {
        Zones.bayConflicts(ctx.store.jobs(on: start), bayID: bay.id, start: start, end: end).first
    }

    // MARK: - Intents

    private static func help() -> AssistantReply {
        AssistantReply(
            text: T("Aš — Senis. Žinau visą studiją ir galiu ją valdyti. Rašyk paprastai, kaip kolegai:", "I'm Senis. I know the whole studio and can run it. Write plainly, like to a colleague:", "Я — Сенис. Знаю всю студию и могу ей управлять. Пиши просто, как коллеге:"),
            items: [
                AssistantItem(title: T("Diena ir grafikas", "Day and schedule", "День и расписание"), detail: T("„Dienos santrauka“, „Grafikas rytoj“, „Laisvas laikas penktadienį“", "“Today's summary”, “Schedule tomorrow”, “Free time on Friday”", "«Сводка дня», «Расписание на завтра», «Свободное время в пятницу»")),
                AssistantItem(title: T("Užsakymai", "Orders", "Заказы"), detail: T("„ABC 123“, „ABC 123 paruošta“, „apmokėjo 180 kortele“, „priskirk Tomui“, „pastaba: …“, „išrašyk sąskaitą“", "“ABC 123”, “ABC 123 ready”, “paid 180 by card”, “assign to Tomas”, “note: …”, “issue invoice”", "«ABC 123», «ABC 123 готово», «оплатил 180 картой», «назначь Томасу», «заметка: …», «выставь счёт»")),
                AssistantItem(title: T("Rezervacija", "Booking", "Запись"), detail: T("„Rezervacija Jonas Petraitis +37061234567 BMW X5 ABC123 poliravimas rytoj 10:00“ — be laiko parinksiu laisvą", "“Book Jonas Petraitis +37061234567 BMW X5 ABC123 polishing tomorrow 10:00” — without a time I pick a free slot", "«Запиши Jonas Petraitis +37061234567 BMW X5 ABC123 полировка завтра 10:00» — без времени подберу свободное")),
                AssistantItem(title: T("Klientai ir užklausos", "Clients and enquiries", "Клиенты и заявки"), detail: T("„Klientas Petraitis“, „Naujas klientas …“, „Nauja užklausa …“, „Kam perskambinti?“, „Kam priminti?“", "“Client Petraitis”, “New client …”, “New lead …”, “Who to call back?”, “Who to remind?”", "«Клиент Petraitis», «Новый клиент …», «Новая заявка …», «Кому перезвонить?», «Кому напомнить?»")),
                AssistantItem(title: T("Pinigai ir ataskaitos", "Money and reports", "Деньги и отчёты"), detail: T("„Pajamos šį mėnesį“, „Skolos“, „Ataskaita už savaitę“, „Populiariausios paslaugos“", "“Revenue this month”, “Debts”, “Report for the week”, “Top services”", "«Выручка за месяц», «Долги», «Отчёт за неделю», «Популярные услуги»")),
                AssistantItem(title: T("Sandėlis ir kainos", "Warehouse and prices", "Склад и цены"), detail: T("„Ko trūksta?“, „Kiek liko Koch?“, „Gavome 5 l …“, „Užsakyk tiekėjams“, „Kiek kainuoja PPF?“", "“What is low?”, “How much Koch is left?”, “Received 5 l …”, “Order from suppliers”, “Price of PPF?”", "«Чего не хватает?», «Сколько осталось Koch?», «Получили 5 л …», «Закажи у поставщиков», «Сколько стоит PPF?»")),
                AssistantItem(title: T("Komanda", "Team", "Команда"), detail: T("„Kas dirba?“, „Kiek atliko Tomas šią savaitę?“, „Pradėk pamainą“", "“Who is working?”, “How much did Tomas do this week?”, “Start shift”", "«Кто на смене?», «Сколько сделал Томас за неделю?», «Начни смену»")),
                AssistantItem(title: T("Sistema", "System", "Система"), detail: T("„Atidaryk sandėlį“, „Sinchronizuok“, „Kalba anglų“, „Tamsi tema“, „Užrakink“", "“Open warehouse”, “Sync”, “Language Russian”, “Dark theme”, “Lock”", "«Открой склад», «Синхронизируй», «Язык английский», «Тёмная тема», «Заблокируй»")),
                AssistantItem(title: T("Sargas", "Guard", "Охрана"), detail: T("„Ką daryti dabar?“, „Kas negerai?“, „Kas vėluoja?“, „Didžiausia problema“, „Kas šiandien nebaigta?“", "“What should I do now?”, “What's wrong?”, “What's late?”, “Biggest problem”, “What's unfinished today?”", "«Что делать сейчас?», «Что не так?», «Что просрочено?», «Главная проблема», «Что не закончено сегодня?»")),
                AssistantItem(title: T("Užduotys ir priminimai", "Tasks and reminders", "Задачи и напоминания"), detail: T("„Sukurk užduotį Tomui …“, „Mano užduotys“, „Primink rytoj 9:00 …“, „Atlikta“", "“Create a task for Tomas …”, “My tasks”, “Remind me tomorrow 9:00 …”, “Done”", "«Создай задачу Томасу …», «Мои задачи», «Напомни завтра в 9:00 …», «Готово»")),
                AssistantItem(title: T("Atmintis", "Memory", "Память"), detail: T("„Atsimink, kad …“, „Sutarėm, kad …“, „Ką vakar sutarėm?“, „Kas paskutinis tvarkė ABC123?“", "“Remember that …”, “We agreed that …”, “What did we agree yesterday?”, “Who last handled ABC123?”", "«Запомни, что …», «Договорились, что …», «О чём договорились вчера?», «Кто последним занимался ABC123?»")),
                AssistantItem(title: T("Vadovui", "For the manager", "Руководителю"), detail: T("„Darbo krūvis“, „Kur prarandam laiką?“, „Išlaidos šį mėnesį“, „Ką kurti kitam etapui?“", "“Workload”, “Where are we losing time?”, “Expenses this month”, “What should we build next?”", "«Загрузка», «Где теряем время?», «Расходы за месяц», «Что строить дальше?»")),
            ],
            suggestions: suggest()
        )
    }

    private static func summary(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let store = ctx.store
        let today = store.jobs(on: now)
        var items = [
            AssistantItem(title: T("Šiandien užsakymų", "Orders today", "Заказов сегодня"), detail: "\(today.count) · \(T("laukia", "upcoming", "ожидают")) \(today.filter { $0.status == .scheduled }.count) · \(T("vykdoma", "in progress", "в работе")) \(today.filter { $0.status == .inProgress }.count)"),
            AssistantItem(title: T("Studijoje dabar", "In the studio now", "В студии сейчас"), detail: "\(store.jobsInStudio.count) · \(T("paruošta atsiimti", "ready for pickup", "готово к выдаче")) \(store.readyJobs.count)", tone: store.readyJobs.isEmpty ? nil : .ok),
        ]
        if ctx.money {
            items.append(AssistantItem(title: T("Pajamos šiandien", "Revenue today", "Выручка сегодня"), detail: "\(Formatters.money(store.todayRevenue)) · \(T("mėnesį", "month", "за месяц")) \(Formatters.money(store.revenueThisMonth))"))
            if store.totalDebt > 0 { items.append(AssistantItem(title: T("Neapmokėta", "Unpaid", "Не оплачено"), detail: "\(Formatters.money(store.totalDebt)) · \(store.debtJobs.count)", tone: .warn)) }
        }
        if let account = store.account, store.role == .master {
            items.append(AssistantItem(title: T("Mano darbai šiandien", "My jobs today", "Мои работы сегодня"), detail: "\(today.filter { $0.assignedTo == account.fullName }.count)", tone: .accent))
        }
        if store.can(.inventoryRead), !store.lowStockItems.isEmpty {
            items.append(AssistantItem(title: T("Baigiasi sandėlyje", "Running low", "Заканчивается"), detail: store.lowStockItems.prefix(3).map(\.name).joined(separator: ", "), tone: .warn))
        }
        let waiting = store.leadsAwaitingCallback
        let overdue = waiting.filter { ($0.callbackAt ?? .distantFuture) < now }.count
        if !waiting.isEmpty {
            items.append(AssistantItem(title: T("Laukia skambučio", "Awaiting a call", "Ждут звонка"), detail: "\(waiting.count)\(overdue > 0 ? " · \(T("vėluoja", "overdue", "просрочено")) \(overdue)" : "")", tone: overdue > 0 ? .warn : .accent))
        }
        if let next = today.filter({ $0.status == .scheduled && $0.start >= now.addingTimeInterval(-3_600) }).min(by: { $0.start < $1.start }) {
            var line = timeLine(ctx, next)
            line.title = "\(T("Kitas", "Next", "Следующий")): \(Formatters.time(next.start)) · \(tagOf(next))"
            items.append(line)
        }
        items.append(AssistantItem(title: T("Mano pamaina", "My shift", "Моя смена"), detail: store.isOnShift ? Formatters.duration(seconds: store.shiftSeconds) : T("nepradėta", "not started", "не начата")))
        let myTasks = store.senis.filter { $0.kind == "task" && $0.status == "open" && $0.assignee == store.account?.fullName }.count
        if myTasks > 0 { items.append(AssistantItem(title: T("Mano užduotys", "My tasks", "Мои задачи"), detail: "\(myTasks)", tone: .accent)) }
        if let nudge = SenisCore.nudge(ctx, now) { items.append(nudge) }
        let quiet = today.isEmpty && store.jobsInStudio.isEmpty
        return AssistantReply(
            text: quiet ? T("Šiandien užsakymų dar nėra.", "No orders today yet.", "Сегодня заказов пока нет.") : T("Štai kaip atrodo diena:", "Here is the day at a glance:", "Вот день в цифрах:"),
            items: items,
            suggestions: [T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"), T("Kas paruošta atsiimti?", "What is ready for pickup?", "Что готово к выдаче?"), T("Kam perskambinti?", "Who to call back?", "Кому перезвонить?")]
        )
    }

    private static func schedule(_ ctx: AssistantContext, _ offset: Int, _ now: Date) -> AssistantReply {
        let jobs = ctx.store.jobs(on: startOfDay(now, offset)).sorted { $0.start < $1.start }
        let label = dayLabel(offset, now)
        let chip = T("Laisvas laikas \(label)", "Free time \(label)", "Свободное время \(label)")
        guard !jobs.isEmpty else { return AssistantReply(text: T("\(label): užsakymų nesuplanuota.", "\(label): nothing scheduled.", "\(label): ничего не запланировано."), suggestions: [chip]) }
        let hours = Int(jobs.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / 3_600 }.rounded())
        return AssistantReply(
            text: T("\(label): \(jobs.count) užs., ~\(hours) val. darbo.", "\(label): \(jobs.count) orders, ~\(hours) h of work.", "\(label): \(jobs.count) заказ(ов), ~\(hours) ч работы."),
            items: jobs.map { timeLine(ctx, $0) },
            suggestions: [chip]
        )
    }

    private static func slotsReply(_ ctx: AssistantContext, _ offset: Int, _ service: ServiceItem?, _ now: Date) -> AssistantReply {
        let hours = service?.hours ?? 1
        let slots = freeSlots(ctx, offset, hours, now)
        let label = dayLabel(offset, now)
        let h = hoursText(hours)
        guard !slots.isEmpty else {
            return AssistantReply(text: T("\(label) laisvo laiko \(h) val. nėra.", "No free \(h) h window \(label).", "\(label) нет свободного окна на \(h) ч."), suggestions: [T("Laisvas laikas rytoj", "Free time tomorrow", "Свободное время завтра")])
        }
        let extra = service.map { T(" (\($0.name), \(h) val.)", " (\($0.name), \(h) h)", " (\($0.name), \(h) ч)") } ?? ""
        return AssistantReply(
            text: T("Laisvas laikas \(label)\(extra):", "Free time \(label)\(extra):", "Свободно \(label)\(extra):"),
            items: slots.prefix(8).map { AssistantItem(title: "\(Formatters.time($0.start))–\(Formatters.time($0.end))", detail: $0.bay.label, tone: .ok) }
        )
    }

    private static func revenue(_ ctx: AssistantContext, _ period: String, _ now: Date) -> AssistantReply {
        guard ctx.money else { return deny() }
        let store = ctx.store
        let (current, previous) = periodRange(period, now)
        let total = store.revenue(from: current.from, to: current.to)
        let before = store.revenue(from: previous.from, to: previous.to)
        let done = store.jobsCompleted(from: current.from, to: current.to)
        let average = done.isEmpty ? 0 : Int((Double(done.reduce(0) { $0 + $1.total }) / Double(done.count)).rounded())
        var byMethod: [(PaymentMethod, Int)] = []
        for payment in store.payments where payment.status == .paid && payment.date >= current.from && payment.date <= current.to {
            if let index = byMethod.firstIndex(where: { $0.0 == payment.method }) { byMethod[index].1 += payment.amount } else { byMethod.append((payment.method, payment.amount)) }
        }
        var items = [
            AssistantItem(title: T("Palyginti su: \(previous.label)", "Compared with \(previous.label)", "По сравнению: \(previous.label)"), detail: "\(Formatters.money(before)) · \(change(total, before))", tone: total >= before ? .ok : .warn),
            // Payments (money in) and handed-over order value are different numbers: say which is which.
            AssistantItem(title: T("Atiduota užsakymų", "Orders handed over", "Выдано заказов"), detail: done.isEmpty ? "0" : "\(done.count) · \(T("už", "worth", "на")) \(Formatters.money(done.reduce(0) { $0 + $1.total }))"),
        ]
        if average > 0 { items.append(AssistantItem(title: T("Vidutinis čekis", "Average order", "Средний чек"), detail: Formatters.money(average))) }
        for (method, amount) in byMethod where amount != 0 { items.append(AssistantItem(title: methodTitle(method), detail: Formatters.money(amount))) }
        if store.totalDebt > 0 { items.append(AssistantItem(title: T("Dar neapmokėta (visa)", "Still unpaid (all)", "Ещё не оплачено (всего)"), detail: Formatters.money(store.totalDebt), tone: .warn)) }
        return AssistantReply(
            text: T("Gauta mokėjimų \(current.label): \(Formatters.money(total)).", "Payments received \(current.label): \(Formatters.money(total)).", "Получено оплат \(current.label): \(Formatters.money(total))."),
            items: items,
            suggestions: [T("Ataskaita už mėnesį", "Report for the month", "Отчёт за месяц"), T("Skolos", "Debts", "Долги")]
        )
    }

    private static func debts(_ ctx: AssistantContext) -> AssistantReply {
        guard ctx.money else { return deny() }
        let store = ctx.store
        let jobs = store.debtJobs.sorted { store.dueAmount($0) > store.dueAmount($1) }
        guard !jobs.isEmpty else { return AssistantReply(text: T("Skolų nėra — visi atiduoti užsakymai apmokėti.", "No debts — every handed-over order is paid.", "Долгов нет — все выданные заказы оплачены.")) }
        return AssistantReply(
            text: T("Neapmokėta \(Formatters.money(store.totalDebt)) (\(jobs.count)).", "\(Formatters.money(store.totalDebt)) unpaid (\(jobs.count)).", "Не оплачено \(Formatters.money(store.totalDebt)) (\(jobs.count))."),
            items: jobs.prefix(10).map { job in
                var line = jobLine(ctx, job)
                line.detail = "\(job.customerName) · \(job.customerPhone) · \(T("skola", "due", "долг")) \(Formatters.money(store.dueAmount(job)))"
                return line
            }
        )
    }

    private static func ready(_ ctx: AssistantContext) -> AssistantReply {
        let store = ctx.store
        let jobs = store.readyJobs
        guard !jobs.isEmpty else { return AssistantReply(text: T("Šiuo metu paruoštų atsiimti nėra.", "Nothing is ready for pickup right now.", "Сейчас готовых к выдаче нет.")) }
        return AssistantReply(
            text: T("Paruošta atsiimti: \(jobs.count).", "Ready for pickup: \(jobs.count).", "Готово к выдаче: \(jobs.count)."),
            items: jobs.map { job in
                var line = jobLine(ctx, job)
                let due = store.dueAmount(job)
                line.detail = "\(job.customerName) · \(job.customerPhone)\(ctx.money && due > 0 ? " · \(T("mokėti", "to pay", "к оплате")) \(Formatters.money(due))" : "")"
                return line
            }
        )
    }

    private static func inStudio(_ ctx: AssistantContext) -> AssistantReply {
        let jobs = ctx.store.jobsInStudio
        guard !jobs.isEmpty else { return AssistantReply(text: T("Studijoje automobilių nėra.", "There are no cars in the studio.", "В студии нет автомобилей.")) }
        return AssistantReply(
            text: T("Studijoje: \(jobs.count).", "In the studio: \(jobs.count).", "В студии: \(jobs.count)."),
            items: jobs.map { job in
                var line = jobLine(ctx, job)
                line.detail = "\(job.status.title) · \(Int((job.progress * 100).rounded())) % · \(job.assignedTo.isEmpty ? "—" : job.assignedTo) · \(T("iki", "until", "до")) \(Formatters.time(job.end))"
                return line
            }
        )
    }

    private static func supplierOrder(_ ctx: AssistantContext) -> AssistantReply {
        guard ctx.store.can(.inventoryManage) else { return deny() }
        let orders = ctx.store.reorderLowStock()
        guard !orders.isEmpty else { return AssistantReply(text: T("Šiuo metu nieko nereikia užsakyti.", "Nothing needs ordering right now.", "Сейчас ничего заказывать не нужно.")) }
        return AssistantReply(text: T("Laiškai tiekėjams paruošti — peržiūrėkite ir išsiųskite.", "Supplier e-mails are ready — review and send.", "Письма поставщикам готовы — проверьте и отправьте."), supplierOrders: orders)
    }

    private static func stock(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let store = ctx.store
        guard store.can(.inventoryRead) else { return deny() }
        if store.inventory.indices.contains(parsed.item) {
            let item = store.inventory[parsed.item]
            var items = [AssistantItem(title: T("Talpa / minimumas", "Capacity / minimum", "Ёмкость / минимум"), detail: "\(quantity(item.capacity, item.unit)) / \(quantity(item.lowThreshold, item.unit))", tone: item.isLow ? .warn : .ok)]
            if let supplier = item.supplier, !supplier.isEmpty {
                let email = item.supplierEmail ?? ""
                items.append(AssistantItem(title: T("Tiekėjas", "Supplier", "Поставщик"), detail: "\(supplier)\(email.isEmpty ? "" : " · \(email)")"))
            }
            let left = quantity(item.quantity, item.unit)
            return AssistantReply(
                text: T("\(item.name): liko \(left).", "\(item.name): \(left) left.", "\(item.name): осталось \(left)."),
                items: items,
                suggestions: [T("Gavome 1 \(item.unit) \(item.name)", "Received 1 \(item.unit) \(item.name)", "Получили 1 \(item.unit) \(item.name)")]
            )
        }
        let low = store.lowStockItems
        let count = store.inventory.count
        guard !low.isEmpty else { return AssistantReply(text: T("Sandėlyje viskas gerai (\(count) poz.).", "Stock is fine (\(count) items).", "На складе всё в порядке (\(count) поз.).")) }
        return AssistantReply(
            text: T("Baigiasi: \(low.count).", "Running low: \(low.count).", "Заканчивается: \(low.count)."),
            items: low.map { AssistantItem(title: $0.name, detail: "\(quantity($0.quantity, $0.unit)) / \(quantity($0.capacity, $0.unit))\(($0.supplier ?? "").isEmpty ? "" : " · \($0.supplier ?? "")")", tone: .warn) },
            actions: store.can(.inventoryManage) ? [AssistantAction(label: T("Paruošti užsakymus tiekėjams", "Prepare supplier orders", "Подготовить заказы поставщикам"), kind: .open) { supplierOrder(ctx) }] : []
        )
    }

    private static func receipt(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let store = ctx.store
        guard store.can(.inventoryManage) else { return deny() }
        guard store.inventory.indices.contains(parsed.item) else {
            return AssistantReply(text: T("Kurią prekę gavote? Pvz. „Gavome 5 l Koch Gsf“.", "Which item arrived? E.g. “Received 5 l Koch Gsf”.", "Что пришло? Напр. «Получили 5 л Koch Gsf»."))
        }
        let item = store.inventory[parsed.item]
        guard let amount = parsed.amount, amount > 0 else { return AssistantReply(text: T("Kiek gavote: \(item.name)?", "How much \(item.name) arrived?", "Сколько пришло: \(item.name)?")) }
        let q = quantity(amount, item.unit)
        return AssistantReply(
            text: T("Užregistruoti gavimą: \(item.name) +\(q)?", "Record receipt: \(item.name) +\(q)?", "Записать поступление: \(item.name) +\(q)?"),
            items: [AssistantItem(title: T("Bus likutis", "New stock", "Станет остаток"), detail: quantity(item.quantity + amount, item.unit))],
            actions: [AssistantAction(label: T("Patvirtinti gavimą", "Confirm receipt", "Подтвердить поступление"), kind: .confirm) {
                store.restock(itemID: item.id, quantity: amount, reason: T("Gavimas (asistentas)", "Receipt (assistant)", "Поступление (ассистент)"))
                return AssistantReply(text: T("\(item.name): likutis atnaujintas.", "\(item.name): stock updated.", "\(item.name): остаток обновлён."))
            }]
        )
    }

    private static func team(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ now: Date) -> AssistantReply {
        let store = ctx.store
        let active = store.staff.filter(\.isActive)
        let period = parsed.period ?? "day"
        let current = periodRange(period, now).current
        let shiftPeriod: AppStore.ShiftPeriod = ["week", "lastWeek"].contains(period) ? .week : (["month", "lastMonth"].contains(period) ? .month : .day)
        let completed = store.jobsCompleted(from: current.from, to: current.to)
        func doneBy(_ name: String) -> [Job] { completed.filter { $0.assignedTo == name } }
        if store.staff.indices.contains(parsed.staff) {
            let member = store.staff[parsed.staff]
            let done = doneBy(member.fullName)
            var items = [
                AssistantItem(title: T("Atlikta", "Completed", "Выполнено"), detail: "\(done.count)\(ctx.money ? " · \(Formatters.money(done.reduce(0) { $0 + $1.total }))" : "")"),
                AssistantItem(title: T("Pamainose", "On shift", "На сменах"), detail: Formatters.duration(seconds: store.shiftSeconds(for: member.id, period: shiftPeriod))),
            ]
            for job in store.jobs where job.assignedTo == member.fullName && job.status == .inProgress {
                var line = jobLine(ctx, job)
                line.title = "\(T("Dabar", "Now", "Сейчас")): \(tagOf(job))"
                items.append(line)
            }
            return AssistantReply(text: "\(member.fullName) · \(current.label)", items: items)
        }
        let onShift = Set(store.shifts.filter { $0.end == nil }.compactMap(\.staffID))
        let working = active.filter { onShift.contains($0.id) }.count
        return AssistantReply(
            text: T("Komandoje \(active.count), pamainoje dabar \(working).", "\(active.count) in the team, \(working) on shift now.", "В команде \(active.count), на смене сейчас \(working)."),
            items: active.map { member in
                AssistantItem(title: member.fullName, detail: "\(T("atlikta", "done", "сделано")) \(current.label): \(doneBy(member.fullName).count) · \(Formatters.duration(seconds: store.shiftSeconds(for: member.id, period: shiftPeriod)))", tone: onShift.contains(member.id) ? .ok : nil)
            }
        )
    }

    private static func topServices(_ ctx: AssistantContext, _ period: String?, _ now: Date) -> AssistantReply {
        var rows: [(name: String, count: Int, revenue: Int)]
        var label = T("per visą laiką", "all time", "за всё время")
        if let period {
            let current = periodRange(period, now).current
            label = current.label
            var map: [String: (count: Int, revenue: Int)] = [:]
            for job in ctx.store.jobsCompleted(from: current.from, to: current.to) {
                let row = map[job.service] ?? (0, 0)
                map[job.service] = (row.count + 1, row.revenue + job.total)
            }
            rows = map.map { (name: $0.key, count: $0.value.count, revenue: $0.value.revenue) }
                .sorted { $0.count != $1.count ? $0.count > $1.count : $0.revenue > $1.revenue }
            rows = Array(rows.prefix(5))
        } else {
            rows = ctx.store.topServices(limit: 5)
        }
        guard !rows.isEmpty else { return AssistantReply(text: T("Atliktų užsakymų (\(label)) dar nėra.", "No completed orders (\(label)) yet.", "Выполненных заказов (\(label)) пока нет.")) }
        return AssistantReply(
            text: T("Populiariausios paslaugos (\(label)):", "Top services (\(label)):", "Популярные услуги (\(label)):"),
            items: rows.map { AssistantItem(title: $0.name, detail: "\($0.count)×\(ctx.money ? " · \(Formatters.money($0.revenue))" : "")") }
        )
    }

    private static func leads(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let list = ctx.store.openLeads.sorted { ($0.callbackAt ?? .distantFuture) < ($1.callbackAt ?? .distantFuture) }
        guard !list.isEmpty else { return AssistantReply(text: T("Atvirų užklausų nėra.", "No open enquiries.", "Открытых заявок нет.")) }
        return AssistantReply(
            text: T("Atviros užklausos: \(list.count).", "Open enquiries: \(list.count).", "Открытые заявки: \(list.count)."),
            items: list.prefix(10).map { lead in
                let overdue = (lead.callbackAt ?? .distantFuture) < now
                var when = ""
                if let at = lead.callbackAt { when = " · \(overdue ? T("vėluoja nuo", "overdue since", "просрочено с") : T("skambinti", "call", "звонок")) \(Formatters.historyDate(at))" }
                let what = [lead.vehicleModel, lead.serviceName].filter { !$0.isEmpty }.joined(separator: " · ")
                return AssistantItem(title: "\(lead.fullName) · \(lead.phone)", detail: "\(what.isEmpty ? "—" : what)\(when)", tone: overdue ? .warn : .accent)
            }
        )
    }

    private static func priceReply(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let store = ctx.store
        guard store.can(.pricesRead) else { return deny() }
        let unit = T("val.", "h", "ч")
        if store.services.indices.contains(parsed.service) {
            let service = store.services[parsed.service]
            var items = [AssistantItem(title: T("Trukmė", "Duration", "Длительность"), detail: "\(hoursText(service.hours)) \(unit)")]
            if !service.steps.isEmpty { items.append(AssistantItem(title: T("Darbai", "Steps", "Этапы"), detail: service.steps.joined(separator: " · "))) }
            if let months = service.repeatMonths { items.append(AssistantItem(title: T("Kartoti po", "Repeat after", "Повтор через"), detail: "\(months) \(T("mėn.", "months", "мес."))")) }
            return AssistantReply(text: "\(service.name): \(Formatters.servicePrice(service.price)).", items: items, suggestions: [T("Laisvas laikas rytoj \(service.name)", "Free time tomorrow \(service.name)", "Свободное время завтра \(service.name)")])
        }
        return AssistantReply(
            text: T("Kainoraštis (\(store.services.count)):", "Price list (\(store.services.count)):", "Прайс (\(store.services.count)):"),
            items: store.services.map { AssistantItem(title: $0.name, detail: "\(Formatters.servicePrice($0.price)) · \(hoursText($0.hours)) \(unit)") }
        )
    }

    private static func clientProfile(_ ctx: AssistantContext, _ customer: Customer) -> AssistantReply {
        let store = ctx.store
        ctx.session.lastCustomerID = customer.id
        let loose = store.jobs.filter { $0.clientID == nil && !$0.customerPhone.isEmpty && tail($0.customerPhone) == tail(customer.phone) }
        let jobs = (store.jobs(forCustomer: customer.id) + loose).sorted { $0.start > $1.start }
        let paid = jobs.reduce(0) { $0 + store.paidAmount($1) }
        let balance = store.clientBalance(customer.id)
        var cars: [String] = []
        for car in store.vehicles(for: customer.id).map({ "\($0.model) \($0.plate)".trimmingCharacters(in: .whitespaces) }) + jobs.map({ "\($0.vehicle) \($0.plate)".trimmingCharacters(in: .whitespaces) }) where !cars.contains(car) {
            cars.append(car)
        }
        let open = jobs.filter { $0.status != .done }
        let contacts = [customer.phone, customer.email].filter { !$0.isEmpty }.joined(separator: " · ")
        var items = [
            AssistantItem(title: T("Kontaktai", "Contacts", "Контакты"), detail: contacts.isEmpty ? "—" : contacts),
            AssistantItem(title: T("Apsilankymai", "Visits", "Визиты"), detail: "\(jobs.count)\(jobs.first.map { " · \(T("paskutinis", "last", "последний")) \(Formatters.longDate($0.start))" } ?? "")"),
        ]
        if ctx.money { items.append(AssistantItem(title: T("Sumokėjo iš viso", "Paid in total", "Оплатил всего"), detail: Formatters.money(paid))) }
        if ctx.money, balance > 0 { items.append(AssistantItem(title: T("Skola", "Owes", "Долг"), detail: Formatters.money(balance), tone: .warn)) }
        if !cars.isEmpty { items.append(AssistantItem(title: T("Automobiliai", "Cars", "Автомобили"), detail: cars.joined(separator: ", "))) }
        if !customer.note.isEmpty { items.append(AssistantItem(title: T("Pastaba", "Note", "Заметка"), detail: customer.note)) }
        for job in open.prefix(3) { items.append(jobLine(ctx, job)) }
        if let first = open.first { ctx.session.lastJobID = first.id }
        return AssistantReply(text: customer.fullName, items: items)
    }

    private static func findClients(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> [Customer] {
        let customers = ctx.store.customers
        if let phone = parsed.phone {
            let byPhone = customers.filter { tail($0.phone) == tail(phone) }
            if !byPhone.isEmpty { return byPhone }
        }
        return parsed.customers.compactMap { customers.indices.contains($0) ? customers[$0] : nil }
    }

    private static func clientList(_ ctx: AssistantContext, _ matches: [Customer]) -> AssistantReply {
        if matches.count == 1 { return clientProfile(ctx, matches[0]) }
        return AssistantReply(
            text: T("Radau \(matches.count) klientus — kurį?", "Found \(matches.count) clients — which one?", "Нашёл \(matches.count) клиентов — какого?"),
            items: matches.prefix(8).map { AssistantItem(title: $0.fullName, detail: $0.phone) },
            suggestions: matches.prefix(4).map { "\(T("Klientas", "Client", "Клиент")) \($0.fullName)" }
        )
    }

    struct RepeatRow { let name: String; let phone: String; let service: String; let due: Date; let vehicle: String }

    static func repeatDue(_ ctx: AssistantContext, _ now: Date) -> [RepeatRow] {
        let store = ctx.store
        var rows: [RepeatRow] = []
        var seen = Set<String>()
        for job in store.jobs.filter({ $0.completedAt != nil }).sorted(by: { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }) {
            guard let months = store.services.first(where: { $0.name == job.service })?.repeatMonths, let completed = job.completedAt else { continue }
            let key = "\(tail(job.customerPhone))|\(job.service)"
            guard seen.insert(key).inserted else { continue }
            guard let due = calendar.date(byAdding: .month, value: months, to: calendar.startOfDay(for: completed)) else { continue }
            let days = due.timeIntervalSince(now) / 86_400
            if days > 30 || days < -90 { continue }
            let already = store.jobs.contains { tail($0.customerPhone) == tail(job.customerPhone) && $0.service == job.service && $0.start > job.start }
            let asked = store.leads.contains { tail($0.phone) == tail(job.customerPhone) && $0.serviceName == job.service && !$0.isConverted }
            if !already && !asked { rows.append(RepeatRow(name: job.customerName, phone: job.customerPhone, service: job.service, due: due, vehicle: job.vehicle)) }
        }
        return rows.sorted { $0.due < $1.due }
    }

    private static func repeatReply(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let rows = repeatDue(ctx, now)
        guard !rows.isEmpty else { return AssistantReply(text: T("Šiuo metu priminti nereikia niekam.", "Nobody needs a reminder right now.", "Сейчас напоминать никому не нужно.")) }
        let store = ctx.store
        return AssistantReply(
            text: T("Laikas pakartoti paslaugą: \(rows.count).", "Due for a repeat service: \(rows.count).", "Пора повторить услугу: \(rows.count)."),
            items: rows.prefix(10).map { AssistantItem(title: "\($0.name) · \($0.phone)", detail: "\($0.service) · \($0.vehicle) · \(Formatters.longDate($0.due))", tone: $0.due < now ? .warn : .accent) },
            actions: store.can(.clientsCreate) ? [AssistantAction(label: T("Sukurti priminimus (\(rows.count))", "Create reminders (\(rows.count))", "Создать напоминания (\(rows.count))"), kind: .confirm) {
                let callback = startOfDay(now, 1).addingTimeInterval(10 * 3_600)
                for row in rows {
                    store.addLead(Lead(fullName: row.name, phone: row.phone, vehicleModel: row.vehicle, serviceName: row.service, source: .repeatVisit, callbackAt: callback, note: T("Pakartotinė paslauga (asistentas)", "Repeat service (assistant)", "Повторная услуга (ассистент)")))
                }
                return AssistantReply(text: T("Sukurta užklausų: \(rows.count). Skambinti rytoj 10:00.", "\(rows.count) enquiries created. Call tomorrow at 10:00.", "Создано заявок: \(rows.count). Звонок завтра в 10:00."))
            }] : []
        )
    }

    private static func report(_ ctx: AssistantContext, _ period: String, _ now: Date) -> AssistantReply {
        let store = ctx.store
        guard store.can(.reportsRead) else { return deny() }
        let (current, previous) = periodRange(period, now)
        func inRange(_ date: Date) -> Bool { date >= current.from && date <= current.to }
        let total = store.revenue(from: current.from, to: current.to)
        let before = store.revenue(from: previous.from, to: previous.to)
        let done = store.jobsCompleted(from: current.from, to: current.to)
        let average = done.isEmpty ? 0 : Int((Double(done.reduce(0) { $0 + $1.total }) / Double(done.count)).rounded())
        let created = store.jobs.filter { $0.history.first.map { inRange($0.date) } ?? false }.count
        let newClients = store.customers.filter { inRange($0.createdAt) }.count
        let newLeads = store.leads.filter { inRange($0.createdAt) }.count
        var serviceCounts: [(String, Int)] = []
        var masterCounts: [(String, Int)] = []
        for job in done {
            if let index = serviceCounts.firstIndex(where: { $0.0 == job.service }) { serviceCounts[index].1 += 1 } else { serviceCounts.append((job.service, 1)) }
            if !job.assignedTo.isEmpty {
                if let index = masterCounts.firstIndex(where: { $0.0 == job.assignedTo }) { masterCounts[index].1 += 1 } else { masterCounts.append((job.assignedTo, 1)) }
            }
        }
        let top = serviceCounts.sorted { $0.1 > $1.1 }.prefix(3)
        var rows: [(String, String)] = [
            (T("Pajamos", "Revenue", "Выручка"), "\(Formatters.money(total)) (\(previous.label): \(Formatters.money(before)), \(change(total, before)))"),
            (T("Atlikta užsakymų", "Orders completed", "Выполнено заказов"), "\(done.count)\(average > 0 ? " · \(T("vidutinis čekis", "average", "средний чек")) \(Formatters.money(average))" : "")"),
            (T("Nauji", "New", "Новые"), "\(T("užsakymai", "orders", "заказы")) \(created) · \(T("klientai", "clients", "клиенты")) \(newClients) · \(T("užklausos", "enquiries", "заявки")) \(newLeads)"),
            (T("Neapmokėta", "Unpaid", "Не оплачено"), "\(Formatters.money(store.totalDebt)) (\(store.debtJobs.count))"),
        ]
        if !top.isEmpty { rows.append((T("Populiariausios paslaugos", "Top services", "Популярные услуги"), top.map { "\($0.0) \($0.1)×" }.joined(separator: "; "))) }
        if !masterCounts.isEmpty { rows.append((T("Meistrai", "Masters", "Мастера"), masterCounts.map { "\($0.0) \($0.1)" }.joined(separator: "; "))) }
        if !store.lowStockItems.isEmpty { rows.append((T("Baigiasi sandėlyje", "Running low", "Заканчивается"), store.lowStockItems.map(\.name).joined(separator: ", "))) }
        let name = store.studioProfile.displayName.isEmpty ? "Unique Motorworks" : store.studioProfile.displayName
        let title = "\(name) — \(T("ataskaita", "report", "отчёт")) (\(Formatters.longDate(current.from)) – \(Formatters.longDate(current.to)))"
        let text = ([title] + rows.map { "\($0.0): \($0.1)" }).joined(separator: "\n")
        return AssistantReply(
            text: T("Ataskaita \(current.label) paruošta.", "Report \(current.label) is ready.", "Отчёт \(current.label) готов."),
            items: rows.map { AssistantItem(title: $0.0, detail: $0.1) },
            actions: [AssistantAction(label: T("Kopijuoti ataskaitą", "Copy report", "Копировать отчёт"), kind: .copy) {
                ctx.copy(text)
                return AssistantReply(text: T("Ataskaita nukopijuota.", "Report copied.", "Отчёт скопирован."))
            }],
            suggestions: [T("Ataskaita už mėnesį", "Report for the month", "Отчёт за месяц"), T("Ataskaita už praeitą mėnesį", "Report for last month", "Отчёт за прошлый месяц")]
        )
    }

    // MARK: - Creating

    static func nluData(_ store: AppStore) -> AssistantNlu.DataSet {
        AssistantNlu.DataSet(
            services: store.services.map(\.name),
            staff: store.staff.map(\.fullName),
            customers: store.customers.map(\.fullName),
            items: store.inventory.map(\.name)
        )
    }

    private static func booking(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ now: Date) -> AssistantReply {
        let store = ctx.store
        guard store.can(.ordersCreate) else { return deny() }
        var name = AssistantNlu.findPersonName(parsed.raw, data: nluData(store))
        var phone = parsed.phone ?? ""
        let known: Customer? = parsed.customers.count == 1 && store.customers.indices.contains(parsed.customers[0]) ? store.customers[parsed.customers[0]] : nil
        let byPhone: Customer? = phone.isEmpty ? nil : store.customers.first { tail($0.phone) == tail(phone) }
        if phone.isEmpty, let known { phone = known.phone }
        if name.isEmpty { name = byPhone?.fullName ?? known?.fullName ?? "" }
        var vehicle = AssistantNlu.findVehicle(parsed.raw)
        let plate = parsed.plate ?? ""
        if vehicle.isEmpty, !plate.isEmpty { vehicle = store.jobs.first { normPlate($0.plate) == plate }?.vehicle ?? "" }
        let chosen: ServiceItem? = store.services.indices.contains(parsed.service) ? store.services[parsed.service] : nil
        var missing: [String] = []
        if name.isEmpty { missing.append(T("kliento vardas", "client name", "имя клиента")) }
        if phone.isEmpty { missing.append(T("telefonas", "phone", "телефон")) }
        if vehicle.isEmpty { missing.append(T("automobilis", "car", "автомобиль")) }
        if chosen == nil { missing.append(T("paslauga", "service", "услуга")) }
        guard missing.isEmpty, let service = chosen else {
            let list = missing.joined(separator: ", ")
            return AssistantReply(
                text: T("Rezervacijai trūksta: \(list).", "For the booking I still need: \(list).", "Для записи не хватает: \(list)."),
                items: [AssistantItem(title: T("Pavyzdys", "Example", "Пример"), detail: T("Rezervacija Jonas Petraitis +37061234567 BMW X5 ABC123 poliravimas rytoj 10:00", "Book Jonas Petraitis +37061234567 BMW X5 ABC123 polishing tomorrow 10:00", "Запиши Jonas Petraitis +37061234567 BMW X5 ABC123 полировка завтра 10:00"))]
            )
        }
        let hours = max(0.5, service.hours)
        let h = hoursText(hours)
        var offset = parsed.dayOffset ?? 0
        var start: Date
        let options = bayList(ctx)
        guard var bay = options.first else {
            return AssistantReply(text: T("Nėra aktyvių boksų. Juos pridėkite: Studija → Zonos ir boksai.", "There are no active bays. Add them in Studio → Zones and bays.", "Нет активных боксов. Добавьте их: Студия → Зоны и боксы."))
        }
        var note = ""
        if let hour = parsed.hour {
            let wanted = startOfDay(now, offset).addingTimeInterval(Double(hour * 60 + (parsed.minute ?? 0)) * 60)
            start = wanted
            let end = wanted.addingTimeInterval(hours * 3_600)
            if let free = options.first(where: { conflictAt(ctx, $0, wanted, end) == nil }) {
                bay = free
            } else {
                let all = freeSlots(ctx, offset, hours, now)
                guard let next = all.first(where: { $0.start >= wanted }) ?? all.first else {
                    return AssistantReply(
                        text: T("\(Formatters.time(wanted)) visi boksai užimti, o tą dieną laisvo laiko \(h) val. nėra.", "All bays are busy at \(Formatters.time(wanted)) and there is no free \(h) h window that day.", "В \(Formatters.time(wanted)) все боксы заняты, и свободного окна на \(h) ч в этот день нет."),
                        suggestions: [T("Laisvas laikas rytoj", "Free time tomorrow", "Свободное время завтра")]
                    )
                }
                note = T("\(Formatters.time(wanted)) užimta — siūlau artimiausią laisvą laiką.", "\(Formatters.time(wanted)) is taken — offering the nearest free time.", "\(Formatters.time(wanted)) занято — предлагаю ближайшее свободное время.")
                start = next.start
                bay = next.bay
            }
        } else {
            var candidate = freeSlots(ctx, offset, hours, now).first
            if candidate == nil, parsed.dayOffset == nil {
                offset = 1
                candidate = freeSlots(ctx, offset, hours, now).first
            }
            guard let slot = candidate else {
                let label = dayLabel(offset, now)
                return AssistantReply(text: T("\(label) laisvo laiko \(h) val. nėra.", "No free \(h) h window \(label).", "\(label) нет свободного окна на \(h) ч."))
            }
            start = slot.start
            bay = slot.bay
            note = T("Laiko nenurodėte — parinkau artimiausią laisvą.", "No time given — I picked the nearest free slot.", "Время не указано — подобрал ближайшее свободное.")
        }
        let end = start.addingTimeInterval(hours * 3_600)
        let master = (store.staff.indices.contains(parsed.staff) ? store.staff[parsed.staff].fullName : nil)
            ?? store.staff.first(where: { $0.role == .master && $0.isActive })?.fullName
            ?? store.account?.fullName ?? ""
        let existing = byPhone ?? known
        let finalStart = start
        let finalBay = bay
        return AssistantReply(
            text: "\(note.isEmpty ? "" : "\(note) ")\(T("Sukurti rezervaciją?", "Create this booking?", "Создать запись?"))",
            items: [
                AssistantItem(title: name, detail: "\(phone) · \(existing != nil ? T("esamas klientas", "existing client", "существующий клиент") : T("naujas klientas", "new client", "новый клиент"))"),
                AssistantItem(title: "\(vehicle)\(plate.isEmpty ? "" : " · \(plate)")", detail: "\(service.name)\(ctx.money ? " · \(Formatters.servicePrice(service.price))" : "")"),
                AssistantItem(title: "\(Formatters.weekdayName(start)), \(Formatters.longDate(start)) · \(Formatters.time(start))–\(Formatters.time(end))", detail: "\(bay.label) · \(master.isEmpty ? "—" : master)"),
            ],
            actions: [AssistantAction(label: T("Sukurti rezervaciją", "Create booking", "Создать запись"), kind: .confirm) {
                let customer = store.findOrCreateCustomer(name: name, phone: phone)
                var job = Job(
                    vehicle: vehicle,
                    plate: plate,
                    customerName: customer.fullName,
                    customerPhone: customer.phone,
                    service: service.name,
                    bay: finalBay.number,
                    bayId: finalBay.id,
                    start: finalStart,
                    end: end,
                    price: service.price,
                    status: .scheduled,
                    assetName: vehicleAsset(for: vehicle),
                    assignedTo: master,
                    steps: service.steps.map { ChecklistStep(title: $0) },
                    clientID: customer.id
                )
                job.history = [JobEvent(title: T("Užsakymas sukurtas", "Order created", "Заказ создан"), detail: "\(service.name), \(finalBay.label) · \(T("asistentas", "assistant", "ассистент"))", actor: store.account?.fullName ?? "")]
                store.addJob(job)
                ctx.session.lastJobID = job.id
                ctx.session.lastCustomerID = customer.id
                let label = plate.isEmpty ? vehicle : plate
                let jobID = job.id
                return AssistantReply(
                    text: T("Rezervacija sukurta: \(label), \(Formatters.longDate(finalStart)) \(Formatters.time(finalStart)).", "Booked: \(label), \(Formatters.longDate(finalStart)) \(Formatters.time(finalStart)).", "Запись создана: \(label), \(Formatters.longDate(finalStart)) \(Formatters.time(finalStart))."),
                    actions: [AssistantAction(label: T("Atidaryti užsakymą", "Open order", "Открыть заказ"), kind: .open) { ctx.openJob(jobID); return nil }]
                )
            }]
        )
    }

    private static func newClient(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let store = ctx.store
        guard store.can(.clientsCreate) else { return deny() }
        let name = AssistantNlu.findPersonName(parsed.raw, data: nluData(store))
        let phone = parsed.phone ?? ""
        // "Naujas klientas Jonas Jonaitis +370… BMW X5 ABC123" also registers the car.
        let model = AssistantNlu.findVehicle(parsed.raw)
        let plate = parsed.plate ?? ""
        let carModel = model.isEmpty ? plate : model
        let carText = carModel.isEmpty ? "" : " · \(carModel)\(plate.isEmpty || plate == carModel ? "" : " \(plate)")"
        func attach(_ customerID: UUID) {
            guard !carModel.isEmpty else { return }
            let owned = store.vehicles(for: customerID).contains {
                plate.isEmpty ? $0.model == carModel : $0.plate.replacingOccurrences(of: " ", with: "").uppercased() == plate
            }
            if !owned { _ = store.addVehicle(Vehicle(customerID: customerID, model: carModel, plate: plate)) }
        }
        guard !name.isEmpty, !phone.isEmpty else {
            return AssistantReply(text: T("Nurodykite vardą ir telefoną, pvz. „Naujas klientas Marius Kairys +37064444444 BMW X5 ABC123“.", "Give a name and phone, e.g. “New client Marius Kairys +37064444444 BMW X5 ABC123”.", "Укажите имя и телефон, напр. «Новый клиент Marius Kairys +37064444444 BMW X5 ABC123»."))
        }
        if let existing = store.customers.first(where: { tail($0.phone) == tail(phone) }) {
            var reply = clientProfile(ctx, existing)
            guard !carModel.isEmpty, store.can(.clientsUpdate) else {
                reply.text = T("Toks klientas jau yra: \(existing.fullName).", "This client already exists: \(existing.fullName).", "Такой клиент уже есть: \(existing.fullName).")
                return reply
            }
            reply.text = T("Klientas jau yra: \(existing.fullName). Pridėti automobilį\(carText)?", "Client already exists: \(existing.fullName). Add the car\(carText)?", "Клиент уже есть: \(existing.fullName). Добавить авто\(carText)?")
            reply.actions.insert(AssistantAction(label: T("Pridėti automobilį", "Add car", "Добавить авто"), kind: .confirm) {
                attach(existing.id)
                ctx.session.lastCustomerID = existing.id
                return AssistantReply(text: T("Automobilis pridėtas: \(existing.fullName)\(carText).", "Car added: \(existing.fullName)\(carText).", "Авто добавлено: \(existing.fullName)\(carText)."))
            }, at: 0)
            return reply
        }
        return AssistantReply(
            text: T("Sukurti klientą?", "Create this client?", "Создать клиента?"),
            items: [AssistantItem(title: name, detail: phone + carText)],
            actions: [AssistantAction(label: T("Sukurti klientą", "Create client", "Создать клиента"), kind: .confirm) {
                let customer = store.findOrCreateCustomer(name: name, phone: phone)
                attach(customer.id)
                ctx.session.lastCustomerID = customer.id
                return AssistantReply(text: T("Klientas sukurtas: \(customer.fullName)\(carText).", "Client created: \(customer.fullName)\(carText).", "Клиент создан: \(customer.fullName)\(carText)."))
            }]
        )
    }

    private static func addLead(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ now: Date) -> AssistantReply {
        let store = ctx.store
        guard store.can(.clientsCreate) else { return deny() }
        let name = AssistantNlu.findPersonName(parsed.raw, data: nluData(store))
        let phone = parsed.phone ?? ""
        guard !name.isEmpty, !phone.isEmpty else {
            return AssistantReply(text: T("Užklausai reikia vardo ir telefono, pvz. „Nauja užklausa Petras +37063333333 nori keramikos“.", "An enquiry needs a name and phone, e.g. “New lead Petras +37063333333 wants ceramic”.", "Для заявки нужны имя и телефон, напр. «Новая заявка Petras +37063333333 хочет керамику»."))
        }
        let service: ServiceItem? = store.services.indices.contains(parsed.service) ? store.services[parsed.service] : nil
        let vehicle = AssistantNlu.findVehicle(parsed.raw)
        var callback: Date?
        if parsed.dayOffset != nil || parsed.hour != nil {
            let minutes: Int = (parsed.hour ?? 10) * 60 + (parsed.minute ?? 0)
            callback = startOfDay(now, parsed.dayOffset ?? 0).addingTimeInterval(Double(minutes) * 60)
        }
        var items = [
            AssistantItem(title: name, detail: phone),
            AssistantItem(title: service?.name ?? T("Paslauga nenurodyta", "Service not given", "Услуга не указана"), detail: vehicle.isEmpty ? "—" : vehicle),
        ]
        if let callback { items.append(AssistantItem(title: T("Perskambinti", "Call back", "Перезвонить"), detail: "\(Formatters.longDate(callback)) \(Formatters.time(callback))")) }
        let raw = parsed.raw
        return AssistantReply(
            text: T("Užregistruoti užklausą?", "Register this enquiry?", "Зарегистрировать заявку?"),
            items: items,
            actions: [AssistantAction(label: T("Užregistruoti", "Register", "Зарегистрировать"), kind: .confirm) {
                store.addLead(Lead(fullName: name, phone: phone, vehicleModel: vehicle, serviceName: service?.name ?? "", source: .phone, callbackAt: callback, note: raw))
                return AssistantReply(text: T("Užklausa užregistruota: \(name).", "Enquiry registered: \(name).", "Заявка зарегистрирована: \(name)."))
            }]
        )
    }

    // MARK: - One order

    static func openJobAction(_ ctx: AssistantContext, _ job: Job) -> AssistantAction {
        let id = job.id
        return AssistantAction(label: T("Atidaryti užsakymą", "Open order", "Открыть заказ"), kind: .open) { ctx.openJob(id); return nil }
    }

    private static func status(_ key: String?) -> JobStatus? {
        switch key ?? "" {
        case "done": return .done
        case "ready": return .ready
        case "inProgress": return .inProgress
        case "checkedIn": return .checkedIn
        case "pending": return .pending
        default: return nil
        }
    }

    private static func method(_ key: String?) -> PaymentMethod {
        switch key ?? "" {
        case "card": return .card
        case "transfer": return .transfer
        case "online": return .online
        default: return .cash
        }
    }

    static func orderActions(_ ctx: AssistantContext, _ job: Job, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let store = ctx.store
        ctx.session.lastJobID = job.id
        let due = store.dueAmount(job)
        let tag = tagOf(job)
        let jobID = job.id

        switch parsed.verb ?? "" {
        case "payment":
            guard store.can(.paymentsCreate) else { return deny() }
            let amount = parsed.amount.map { Int(($0 * 100).rounded()) } ?? due
            guard amount > 0 else { return AssistantReply(text: T("\(tag): skolos nėra. Nurodykite sumą, jei tai avansas.", "\(tag): nothing is due. Give an amount for a deposit.", "\(tag): долга нет. Укажите сумму, если это аванс.")) }
            let m = method(parsed.method)
            var items = [jobLine(ctx, job)]
            if due > 0, amount > due { items.append(AssistantItem(title: T("Dėmesio", "Note", "Внимание"), detail: T("Daugiau nei skola (\(Formatters.money(due)))", "More than due (\(Formatters.money(due)))", "Больше долга (\(Formatters.money(due)))"), tone: .warn)) }
            return AssistantReply(
                text: T("Užregistruoti \(Formatters.money(amount)) (\(methodTitle(m))) už \(tag)?", "Record \(Formatters.money(amount)) (\(methodTitle(m))) for \(tag)?", "Записать \(Formatters.money(amount)) (\(methodTitle(m))) за \(tag)?"),
                items: items,
                actions: [AssistantAction(label: T("Patvirtinti mokėjimą", "Confirm payment", "Подтвердить оплату"), kind: .confirm) {
                    do {
                        _ = try store.addPayment(jobID: jobID, amount: amount, method: m, note: T("Per asistentą", "Via assistant", "Через ассистента"))
                        return AssistantReply(text: T("Mokėjimas \(Formatters.money(amount)) užregistruotas.", "Payment of \(Formatters.money(amount)) recorded.", "Оплата \(Formatters.money(amount)) записана."))
                    } catch {
                        return AssistantReply(text: error.localizedDescription)
                    }
                }]
            )
        case "note":
            let text = AssistantNlu.findNoteText(parsed.raw)
            guard !text.isEmpty else { return AssistantReply(text: T("Kokią pastabą įrašyti? Pvz. „pastaba: nepoliruoti stogo“.", "What note? E.g. “note: don't polish the roof”.", "Какую заметку записать? Напр. «заметка: не полировать крышу».")) }
            return AssistantReply(
                text: T("Įrašyti pastabą prie \(tag)?", "Add a note to \(tag)?", "Добавить заметку к \(tag)?"),
                items: [AssistantItem(title: T("Pastaba", "Note", "Заметка"), detail: text)],
                actions: [AssistantAction(label: T("Įrašyti", "Save", "Сохранить"), kind: .confirm) {
                    let notes = store.job(id: jobID)?.notes ?? job.notes
                    store.updateNotes(jobID: jobID, notes: notes.isEmpty ? text : "\(notes)\n\(text)")
                    return AssistantReply(text: T("Pastaba įrašyta.", "Note saved.", "Заметка сохранена."))
                }]
            )
        case "assign":
            guard store.can(.ordersCreate) else { return deny() }
            guard store.staff.indices.contains(parsed.staff) else {
                return AssistantReply(text: T("Kuriam meistrui priskirti?", "Assign to which master?", "Какому мастеру назначить?"), suggestions: store.staff.filter(\.isActive).prefix(4).map { "\(job.plate) \(T("priskirk", "assign to", "назначь")) \(firstName($0.fullName))" })
            }
            let member = store.staff[parsed.staff]
            return AssistantReply(
                text: T("Priskirti \(tag) meistrui \(member.fullName)?", "Assign \(tag) to \(member.fullName)?", "Назначить \(tag) мастеру \(member.fullName)?"),
                items: [jobLine(ctx, job)],
                actions: [AssistantAction(label: T("Priskirti", "Assign", "Назначить"), kind: .confirm) {
                    var fresh = store.job(id: jobID) ?? job
                    fresh.assignedTo = member.fullName
                    store.updateJob(fresh)
                    return AssistantReply(text: T("\(tag) priskirtas: \(member.fullName).", "\(tag) assigned to \(member.fullName).", "\(tag) назначен: \(member.fullName)."))
                }]
            )
        case "invoice":
            guard store.can(.invoicesIssue) else { return deny() }
            if let invoice = job.invoice {
                return AssistantReply(text: T("Sąskaita jau išrašyta: Nr. \(invoice.number).", "Invoice already issued: No. \(invoice.number).", "Счёт уже выставлен: № \(invoice.number)."), actions: [openJobAction(ctx, job)])
            }
            let email = job.clientID.flatMap { store.customer(id: $0)?.email } ?? ""
            return AssistantReply(
                text: T("Išrašyti sąskaitą už \(tag)?", "Issue an invoice for \(tag)?", "Выставить счёт за \(tag)?"),
                items: [jobLine(ctx, job)],
                actions: [AssistantAction(label: T("Išrašyti sąskaitą", "Issue invoice", "Выставить счёт"), kind: .confirm) {
                    _ = store.issueInvoice(jobID: jobID, sentTo: email)
                    return AssistantReply(text: T("Sąskaita išrašyta — ją rasite užsakyme.", "Invoice issued — find it in the order.", "Счёт выставлен — он в заказе."), actions: [openJobAction(ctx, job)])
                }]
            )
        case "reopen":
            guard store.can(.ordersReopen) else { return deny() }
            guard job.status == .done else { return AssistantReply(text: T("\(tag) dar neatiduotas — atnaujinti nereikia.", "\(tag) is not handed over — nothing to reopen.", "\(tag) ещё не выдан — открывать заново не нужно.")) }
            return AssistantReply(text: T("Grąžinti \(tag) į darbą?", "Reopen \(tag)?", "Вернуть \(tag) в работу?"), actions: [AssistantAction(label: T("Grąžinti", "Reopen", "Вернуть"), kind: .confirm) {
                store.reopenJob(jobID: jobID)
                return AssistantReply(text: T("\(tag) grąžintas į darbą.", "\(tag) reopened.", "\(tag) возвращён в работу."))
            }])
        default:
            break
        }

        if let target = status(parsed.status) {
            let needed: Permission = target == .done ? .ordersHandover : (target == .checkedIn ? .ordersCheckIn : .ordersRead)
            guard store.can(needed) else { return deny() }
            if job.status == target {
                return AssistantReply(text: T("\(tag) jau: „\(target.title)“.", "\(tag) is already “\(target.title)”.", "\(tag) уже: «\(target.title)»."), items: [jobLine(ctx, job)])
            }
            var items = [jobLine(ctx, job)]
            if target == .done, due > 0, ctx.money { items.append(AssistantItem(title: T("Dėmesio", "Note", "Внимание"), detail: T("Liko sumokėti \(Formatters.money(due))", "\(Formatters.money(due)) still to pay", "Осталось оплатить \(Formatters.money(due))"), tone: .warn)) }
            let plate = job.plate
            let receivedBy = job.customerName
            return AssistantReply(
                text: T("Pakeisti \(tag) būseną į „\(target.title)“?", "Change \(tag) to “\(target.title)”?", "Перевести \(tag) в «\(target.title)»?"),
                items: items,
                actions: [AssistantAction(label: T("Patvirtinti", "Confirm", "Подтвердить"), kind: .confirm) {
                    switch target {
                    case .done: store.handOver(jobID: jobID, receivedBy: receivedBy, finishFirst: true)
                    case .ready: store.completeWork(jobID: jobID)
                    default: store.setStatus(jobID: jobID, status: target)
                    }
                    return AssistantReply(
                        text: T("\(tag): „\(target.title)“.", "\(tag): “\(target.title)”.", "\(tag): «\(target.title)»."),
                        suggestions: target == .done && due > 0 ? ["\(plate) \(T("apmokėjo", "paid", "оплатил")) \(Formatters.moneyInput(due))"] : []
                    )
                }]
            )
        }

        // Details of the order.
        let doneSteps = job.steps.filter(\.isDone).count
        let nextStep = job.steps.first { !$0.isDone }
        var items = [
            jobLine(ctx, job),
            AssistantItem(title: T("Klientas", "Client", "Клиент"), detail: "\(job.customerName) · \(job.customerPhone)"),
            AssistantItem(title: T("Laikas", "Time", "Время"), detail: "\(Formatters.longDate(job.start)) \(Formatters.time(job.start))–\(Formatters.time(job.end)) · \(ctx.store.placeLabel(job))"),
            AssistantItem(title: T("Eiga", "Progress", "Ход работ"), detail: "\(Int((job.progress * 100).rounded())) % · \(doneSteps)/\(job.steps.count)\(nextStep.map { " · \(T("toliau", "next", "далее")): \($0.title)" } ?? "")"),
        ]
        if ctx.money {
            items.append(AssistantItem(title: T("Apmokėta", "Paid", "Оплачено"), detail: "\(Formatters.money(store.paidAmount(job))) / \(priceText(job))\(due > 0 ? " · \(T("liko", "due", "осталось")) \(Formatters.money(due))" : "")", tone: due > 0 ? .warn : .ok))
        }
        if !job.notes.isEmpty { items.append(AssistantItem(title: T("Pastabos", "Notes", "Заметки"), detail: job.notes)) }
        let next: String
        switch job.status {
        case .scheduled: next = T("priimtas", "checked in", "принят")
        case .checkedIn, .pending: next = T("į darbą", "in progress", "в работу")
        case .inProgress: next = T("paruošta", "ready", "готово")
        case .ready: next = T("atiduota", "handed over", "выдан")
        case .done: next = T("išrašyk sąskaitą", "issue invoice", "выставь счёт")
        }
        var chips = ["\(job.plate) \(next)"]
        if due > 0 { chips.append("\(job.plate) \(T("apmokėjo", "paid", "оплатил")) \(Formatters.moneyInput(due))") }
        return AssistantReply(text: "\(tag):", items: items, actions: [openJobAction(ctx, job)], suggestions: chips)
    }

    // MARK: - System

    private static func sectionTitle(_ id: String) -> String {
        switch id {
        case "today": return T("Šiandien", "Today", "Сегодня")
        case "orders": return T("Užsakymai", "Orders", "Заказы")
        case "clients": return T("Klientai", "Clients", "Клиенты")
        case "team": return T("Komanda", "Team", "Команда")
        case "studio": return T("Studija", "Studio", "Студия")
        case "inventory": return T("Sandėlis", "Stock", "Склад")
        case "prices": return T("Paslaugų kainoraštis", "Service prices", "Прайс услуг")
        case "requisites": return T("Studijos rekvizitai", "Studio details", "Реквизиты студии")
        case "sync": return T("Sinchronizavimas", "Sync", "Синхронизация")
        case "appearance": return T("Išvaizda", "Appearance", "Оформление")
        case "staff": return T("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ")
        case "permissions": return T("Rolių teisės", "Role permissions", "Права ролей")
        case "account": return T("Paskyra", "Account", "Аккаунт")
        case "reports": return T("Ataskaitos", "Reports", "Отчёты")
        case "payments": return T("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты")
        case "compliance": return T("Atitiktis", "Compliance", "Соответствие")
        case "requests": return T("Duomenų prašymai", "Data requests", "Обращения по данным")
        case "security": return T("Saugumo centras", "Security centre", "Центр безопасности")
        case "sessions": return T("Aktyvios sesijos", "Active sessions", "Активные сессии")
        case "notifications": return T("Pranešimai", "Notifications", "Уведомления")
        case "audit": return T("Veiksmų žurnalas", "Audit journal", "Журнал действий")
        case "integrations": return T("Integracijos", "Integrations", "Интеграции")
        case "system": return T("Sistemos būklė", "System health", "Состояние системы")
        case "support": return T("Pagalba", "Support", "Поддержка")
        default: return id
        }
    }

    private static func openSection(_ ctx: AssistantContext, _ section: String?) -> AssistantReply {
        guard let section else {
            return AssistantReply(text: T("Kurią skiltį atidaryti?", "Which section should I open?", "Какой раздел открыть?"), suggestions: [T("Atidaryk sandėlį", "Open warehouse", "Открой склад"), T("Atidaryk ataskaitas", "Open reports", "Открой отчёты"), T("Atidaryk užsakymus", "Open orders", "Открой заказы")])
        }
        guard ctx.navigate(section) else { return deny() }
        let title = sectionTitle(section)
        return AssistantReply(text: T("Atidarau: \(title).", "Opening: \(title).", "Открываю: \(title)."))
    }

    private static func shift(_ ctx: AssistantContext, start: Bool) -> AssistantReply {
        let store = ctx.store
        let time = Formatters.duration(seconds: store.shiftSeconds)
        if start, store.isOnShift { return AssistantReply(text: T("Pamaina jau vyksta: \(time).", "Your shift is already running: \(time).", "Смена уже идёт: \(time).")) }
        if !start, !store.isOnShift { return AssistantReply(text: T("Pamaina nepradėta.", "No shift is running.", "Смена не начата.")) }
        return AssistantReply(
            text: start ? T("Pradėti pamainą?", "Start your shift?", "Начать смену?") : T("Baigti pamainą (\(time))?", "End your shift (\(time))?", "Закончить смену (\(time))?"),
            actions: [AssistantAction(label: start ? T("Pradėti", "Start", "Начать") : T("Baigti", "End", "Закончить"), kind: .confirm) {
                if start { store.startShift() } else { store.endShift() }
                return AssistantReply(text: start ? T("Pamaina pradėta.", "Shift started.", "Смена начата.") : T("Pamaina baigta.", "Shift ended.", "Смена закончена."))
            }]
        )
    }

    private static func sync(_ ctx: AssistantContext) -> AssistantReply {
        guard ctx.store.sync.config != nil else {
            return AssistantReply(text: T("Įrenginys nesusietas su studija — sinchronizuoti nėra su kuo.", "This device is not linked to the studio — nothing to sync with.", "Устройство не привязано к студии — синхронизировать не с чем."))
        }
        ctx.store.syncNow()
        return AssistantReply(text: T("Sinchronizuoju su kitais įrenginiais…", "Syncing with the other devices…", "Синхронизирую с другими устройствами…"))
    }

    private static func language(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        guard let key = parsed.language, let target = AppLanguage(rawValue: key) else {
            return AssistantReply(text: T("Kokia kalba? Lietuvių, anglų ar rusų.", "Which language? Lithuanian, English or Russian.", "Какой язык? Литовский, английский или русский."), suggestions: ["Kalba lietuvių", "Language English", "Язык русский"])
        }
        ctx.store.setLanguage(target)
        switch target {
        case .lt: return AssistantReply(text: "Kalba pakeista į lietuvių.")
        case .en: return AssistantReply(text: "Language switched to English.")
        case .ru: return AssistantReply(text: "Язык переключён на русский.")
        }
    }

    private static func theme(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let target: AppAppearance
        let title: String
        switch parsed.theme ?? "" {
        case "light": target = .light; title = T("šviesi", "light", "светлая")
        case "dark": target = .dark; title = T("tamsi", "dark", "тёмная")
        case "system": target = .system; title = T("pagal sistemą", "system", "системная")
        case "hybrid":
            return AssistantReply(text: T("Pusiau tamsi tema yra kompiuterio versijoje. Telefone galima šviesi, tamsi arba pagal sistemą.", "The half-dark theme is on the computer version. On the phone choose light, dark or system.", "Полутёмная тема есть в версии для компьютера. На телефоне — светлая, тёмная или системная."))
        default:
            return AssistantReply(text: T("Kokia tema? Šviesi, tamsi ar pagal sistemą.", "Which theme? Light, dark or system.", "Какая тема? Светлая, тёмная или системная."))
        }
        ctx.store.setAppearance(target)
        return AssistantReply(text: T("Tema: \(title).", "Theme: \(title).", "Тема: \(title)."))
    }

    private static func lock(_ ctx: AssistantContext) -> AssistantReply {
        AssistantReply(
            text: T("Užrakinti programėlę? Atrakinti reikės slaptažodžiu.", "Lock the app? You will need your password to unlock.", "Заблокировать приложение? Для разблокировки понадобится пароль."),
            actions: [AssistantAction(label: T("Užrakinti", "Lock", "Заблокировать"), kind: .confirm) {
                ctx.store.isLocked = true
                return AssistantReply(text: T("Užrakinta.", "Locked.", "Заблокировано."))
            }]
        )
    }

    // MARK: - Dispatcher

    static func welcome(_ ctx: AssistantContext) -> AssistantReply { SenisCore.greet(ctx, ctx.now) }

    /// Commands that are never about one specific car, even when a plate appears.
    private static let commands: Set<String> = [
        "booking", "newClient", "addLead", "receipt", "supplierOrder", "openSection", "shiftStart", "shiftEnd", "sync", "language", "theme", "lock", "report",
        "task", "taskDone", "reminders", "remind", "recall", "remember", "decision", "forget", "biggestProblem", "recommend", "workload", "efficiency", "expenses", "approval", "history",
    ]
    private static let problemIntents: Set<String> = ["problems", "overdue", "biggestProblem", "approval"]
    /// Order verbs that only ever mean "do this to the car we're talking about".
    private static let orderOnly: Set<String> = ["payment", "note", "assign", "invoice", "reopen"]

    /// Commands whose free text may contain "ir" / "and" — never split.
    private static let freeText: Set<String> = ["booking", "newClient", "addLead", "task", "remind", "remember", "decision", "forget", "receipt"]
    // Built once; the pattern is a constant, so try! cannot fail at run time.
    nonisolated(unsafe) private static let splitRE = try! NSRegularExpression(pattern: #"\s*(?:[;?!]+|\.(?=\s)|\s(?:ir|bei|taip pat|and|also|и|а также|plius)\s)\s*"#, options: [.caseInsensitive])

    private static func splitParts(_ text: String) -> [String] {
        let ns = text as NSString
        var parts: [String] = []
        var cursor = 0
        for match in splitRE.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            parts.append(ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor)))
            cursor = match.range.location + match.range.length
        }
        parts.append(ns.substring(from: cursor))
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 1 }
    }

    /// "ABC123 paruošta ir apmokėjo 100 kortele", "Kas negerai? Kas vėluoja?" — several requests in one message.
    private static func compoundParts(_ ctx: AssistantContext, _ text: String, _ parsed: AssistantNlu.Parsed) -> [String]? {
        if let intent = parsed.intent, freeText.contains(intent), parsed.intentScore >= 2 { return nil }
        let parts = splitParts(text)
        guard parts.count >= 2, parts.count <= 4 else { return nil }
        let data = nluData(ctx.store)
        let meaningful = parts.allSatisfy { part in
            let p = AssistantNlu.understand(part, data: data, now: ctx.now)
            if let intent = p.intent, p.intentScore >= 1, intent != "greet", intent != "thanks" { return true }
            return p.plate != nil || p.status != nil || p.verb != nil
        }
        return meaningful ? parts : nil
    }

    private static func merge(_ replies: [AssistantReply]) -> AssistantReply {
        var out = replies[0]
        for reply in replies.dropFirst() {
            out.items.append(AssistantItem(title: reply.text, tone: .accent))
            out.items += reply.items
            out.actions += reply.actions
            out.supplierOrders += reply.supplierOrders
        }
        out.suggestions = replies[replies.count - 1].suggestions
        out.plain = replies.contains { $0.plain }
        return out
    }

    private static let ltWords: Set<String> = ["kas", "kiek", "kaip", "kokia", "koks", "kokie", "kur", "kada", "ar", "yra", "man", "mano", "dabar", "siandien", "rytoj", "vakar", "labas", "aciu", "primink", "parodyk", "sukurk", "seni", "ka", "nera", "dirba", "darbai", "uzsakymai", "noriu", "reikia"]
    private static let enWords: Set<String> = ["what", "whats", "how", "who", "when", "where", "which", "why", "show", "today", "tomorrow", "is", "are", "the", "my", "please", "can", "do", "does", "many", "much", "date", "time", "working", "people", "orders", "order", "hello", "hi", "thanks", "thank", "you", "me", "need", "create", "add", "open", "it", "there", "any"]

    /// Senis answers in the language the question was asked in; unclear text keeps the app language.
    static func replyLanguage(_ text: String, current: AppLanguage) -> AppLanguage {
        if text.unicodeScalars.contains(where: { (0x0400...0x04FF).contains($0.value) }) { return .ru }
        if text.lowercased().contains(where: { "ąčęėįšųūž".contains($0) }) { return .lt }
        let words = text.lowercased().split(whereSeparator: { !("a"..."z").contains($0) && $0 != "'" }).map(String.init)
        let lt = words.filter { ltWords.contains($0) }.count
        let en = words.filter { enWords.contains($0) }.count
        if en > lt { return .en }
        if lt > en { return .lt }
        return current
    }

    static func answer(_ ctx: AssistantContext, _ raw: String) -> AssistantReply {
        let previous = L10n.language
        let parsed = AssistantNlu.understand(raw.trimmingCharacters(in: .whitespacesAndNewlines), data: nluData(ctx.store), now: ctx.now)
        if parsed.intent == "language" { return answerIn(ctx, raw) }
        L10n.setLanguage(replyLanguage(raw, current: previous))
        defer { L10n.setLanguage(previous) }
        return answerIn(ctx, raw)
    }

    private static func answerIn(_ ctx: AssistantContext, _ raw: String) -> AssistantReply {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return help() }
        let parsed = AssistantNlu.understand(text, data: nluData(ctx.store), now: ctx.now)
        let mode = SenisCore.modeOf(parsed)
        if mode != .serious, mode != .urgent, let parts = compoundParts(ctx, text, parsed) {
            let replies = parts.map { part in dispatch(ctx, part, AssistantNlu.understand(part, data: nluData(ctx.store), now: ctx.now), mode) }
            let merged = SenisCore.watch(ctx, ctx.now, merge(replies), mode)
            return SenisCore.voiceActions(ctx, mode, SenisCore.voice(ctx, mode, merged))
        }
        let reply = SenisCore.watch(ctx, ctx.now, dispatch(ctx, text, parsed, mode), mode)
        let beat: SenisCore.Beat? = parsed.intent.map { problemIntents.contains($0) } == true && !reply.items.isEmpty ? .problem : nil
        return SenisCore.voiceActions(ctx, mode, SenisCore.voice(ctx, mode, reply, beat))
    }

    private static let noGuess: Set<String> = ["greet", "thanks", "vague", "help", "whoAreYou", "howAreYou", "dateTime"]

    /// Intents whose words look like what was typed, with a looser match than the
    /// understanding itself (two typos, or the same first four letters). Only used
    /// to suggest — never to act.
    static func nearIntents(_ tokens: [String]) -> [String] {
        var scores: [(key: String, score: Int)] = []
        for (key, entries) in AssistantLexicon.intents where !noGuess.contains(key) {
            var score = 0
            for entry in entries {
                var body = entry
                if body.hasPrefix("!") { body.removeFirst() }
                if body.hasSuffix("$") { body.removeLast() }
                for part in body.split(separator: " ") {
                    let word = String(part)
                    guard word.count >= 4 else { continue }
                    let hit = tokens.contains { token in
                        guard token.count >= 4 else { return false }
                        if token.prefix(4) == word.prefix(4) { return true }
                        return token.count >= 5 && word.count >= 5 && AssistantNlu.osa(String(token.prefix(word.count)), word) <= 2
                    }
                    if hit { score += 1 }
                }
            }
            if score > 0 { scores.append((key: key, score: score)) }
        }
        return scores.enumerated().sorted { $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset }.map(\.element.key)
    }

    /// "Did you mean …?" — the closest things Senis can do, from the words he did recognise.
    private static func didYouMean(_ parsed: AssistantNlu.Parsed) -> [String] {
        let lang: Int
        switch L10n.language {
        case .en: lang = 1
        case .ru: lang = 2
        default: lang = 0
        }
        var byIntent: [String: String] = [:]
        for (key, phrases) in AssistantLexicon.examples where phrases.count == 3 { byIntent[key] = phrases[lang] }
        var out: [String] = []
        for key in parsed.ranking + nearIntents(parsed.tokens) {
            guard let phrase = byIntent[key], !out.contains(phrase) else { continue }
            out.append(phrase)
            if out.count == 3 { break }
        }
        return out
    }

    private static func dispatch(_ ctx: AssistantContext, _ text: String, _ parsed: AssistantNlu.Parsed, _ mode: SenisCore.Mode) -> AssistantReply {
        let store = ctx.store
        let now = ctx.now
        let intent = parsed.intent

        // 1. Explicit commands.
        if let intent, commands.contains(intent), parsed.intentScore >= 2, !(intent == "taskDone" && (parsed.plate != nil || parsed.question)) {
            switch intent {
            case "booking": return booking(ctx, parsed, now)
            case "newClient": return newClient(ctx, parsed)
            case "addLead": return addLead(ctx, parsed, now)
            case "receipt": return receipt(ctx, parsed)
            case "supplierOrder": return supplierOrder(ctx)
            case "openSection": return openSection(ctx, parsed.section)
            case "shiftStart": return shift(ctx, start: true)
            case "shiftEnd": return shift(ctx, start: false)
            case "sync": return sync(ctx)
            case "language": return language(ctx, parsed)
            case "theme": return theme(ctx, parsed)
            case "lock": return lock(ctx)
            case "report": return report(ctx, parsed.period ?? "day", now)
            case "task": return SenisCore.task(ctx, parsed, mode, now)
            case "taskDone": return SenisCore.taskDone(ctx, parsed)
            case "reminders": return SenisCore.reminders(ctx, now)
            case "remind": return SenisCore.remind(ctx, parsed, now)
            case "recall": return SenisCore.recall(ctx, parsed, now)
            case "remember": return SenisCore.remember(ctx, parsed, kind: "note")
            case "decision": return parsed.question ? SenisCore.recall(ctx, parsed, now) : SenisCore.remember(ctx, parsed, kind: "decision")
            case "forget": return SenisCore.forget(ctx, parsed)
            case "biggestProblem": return SenisCore.biggestProblem(ctx, now)
            case "recommend": return SenisCore.recommend(ctx, now)
            case "workload": return SenisCore.workload(ctx, now)
            case "efficiency": return SenisCore.efficiency(ctx, now)
            case "expenses": return SenisCore.expenses(ctx, parsed, now)
            case "approval": return SenisCore.approval(ctx, now)
            case "history": return SenisCore.history(ctx, parsed)
            default: break
            }
        }

        // 1b. Serious or urgent matters take over before anything playful.
        if mode == .serious { return SenisCore.serious(ctx, parsed) }
        if mode == .urgent, let reply = SenisCore.urgent(ctx, parsed) { return reply }

        // 2. One specific car: by plate, or the one we were just talking about.
        if let plate = parsed.plate {
            if let job = findJobByPlate(ctx, plate) { return orderActions(ctx, job, parsed) }
            return AssistantReply(
                text: T("Užsakymo su numeriu \(plate) neradau.", "No order with plate \(plate).", "Заказа с номером \(plate) не нашёл."),
                suggestions: [T("Rezervacija \(plate)", "Book \(plate)", "Запись \(plate)")]
            )
        }
        if let id = ctx.session.lastJobID, let contextJob = store.job(id: id) {
            let verbOnly = parsed.verb.map { orderOnly.contains($0) } ?? false
            let statusFollowUp = parsed.status != nil && !parsed.question && (parsed.pronoun || parsed.tokens.count <= 3)
            if verbOnly || statusFollowUp { return orderActions(ctx, contextJob, parsed) }
        }
        if !AssistantNlu.findVehicle(parsed.raw).isEmpty && (parsed.verb != nil || parsed.status != nil || parsed.wake || parsed.question || intent == nil) {
            if let reply = SenisCore.byMake(ctx, parsed) { return reply }
        }

        // 3. Questions about the studio.
        switch intent ?? "" {
        case "focus": return SenisCore.focus(ctx, now)
        case "problems": return SenisCore.problems(ctx, now)
        case "overdue": return SenisCore.problems(ctx, now, onlyLate: true)
        case "unfinished": return SenisCore.unfinished(ctx, now)
        case "waiting": return SenisCore.waiting(ctx)
        case "activeOrders": return SenisCore.activeOrders(ctx, now)
        case "tasks": return SenisCore.tasks(ctx, parsed, now)
        case "whoAreYou": return SenisCore.whoAreYou()
        case "dateTime": return SenisCore.dateTime(now)
        case "howAreYou": return SenisCore.howAreYou(ctx, now)
        case "vague": return SenisCore.vague(ctx)
        // "How are we doing this week/month?" is a report for that period, not today's summary.
        case "summary":
            if let period = parsed.period, period != "day" { return report(ctx, period, now) }
            return summary(ctx, now)
        case "schedule": return schedule(ctx, parsed.dayOffset ?? 0, now)
        case "freeSlots": return slotsReply(ctx, parsed.dayOffset ?? 0, store.services.indices.contains(parsed.service) ? store.services[parsed.service] : nil, now)
        case "revenue": return revenue(ctx, parsed.period ?? "day", now)
        case "debts": return debts(ctx)
        case "ready": return ready(ctx)
        case "inStudio": return inStudio(ctx)
        case "stock": return stock(ctx, parsed)
        case "team": return team(ctx, parsed, now)
        case "topServices": return topServices(ctx, parsed.period, now)
        case "leads": return leads(ctx, now)
        case "price": return priceReply(ctx, parsed)
        case "repeat": return repeatReply(ctx, now)
        case "client":
            guard store.can(.clientsRead) else { return deny() }
            let matches = findClients(ctx, parsed)
            if !matches.isEmpty { return clientList(ctx, matches) }
            if let id = ctx.session.lastCustomerID, let last = store.customer(id: id) { return clientProfile(ctx, last) }
            let count = store.customers.count
            return AssistantReply(text: T("Kurį klientą? Bazėje: \(count). Parašykite vardą, pavardę ar telefoną.", "Which client? \(count) in the database. Type a name or phone.", "Какого клиента? В базе: \(count). Напишите имя или телефон."))
        case "help": return help()
        case "greet": return SenisCore.greet(ctx, now)
        case "thanks": return AssistantReply(text: T("Visada prašom! Ką dar padaryti?", "Any time! What else can I do?", "Всегда пожалуйста! Что ещё сделать?"), suggestions: suggest())
        case "booking": return booking(ctx, parsed, now)
        case "newClient": return newClient(ctx, parsed)
        case "addLead": return addLead(ctx, parsed, now)
        case "receipt": return receipt(ctx, parsed)
        case "supplierOrder": return supplierOrder(ctx)
        case "report": return report(ctx, parsed.period ?? "day", now)
        case "openSection": return openSection(ctx, parsed.section)
        case "theme": return theme(ctx, parsed)
        case "language": return language(ctx, parsed)
        default: break
        }

        // 4. Something the sentence names: a client, a phone, a service, an item, a person.
        if store.can(.clientsRead) {
            let matches = findClients(ctx, parsed)
            if !matches.isEmpty { return clientList(ctx, matches) }
        }
        if let phone = parsed.phone {
            return AssistantReply(
                text: T("Kliento su telefonu \(phone) neradau.", "No client with phone \(phone).", "Клиента с телефоном \(phone) не нашёл."),
                suggestions: [T("Naujas klientas … \(phone)", "New client … \(phone)", "Новый клиент … \(phone)"), T("Nauja užklausa … \(phone)", "New lead … \(phone)", "Новая заявка … \(phone)")]
            )
        }
        if parsed.service >= 0 { return priceReply(ctx, parsed) }
        if parsed.item >= 0 { return stock(ctx, parsed) }
        if parsed.staff >= 0 { return team(ctx, parsed, now) }
        if parsed.section != nil, parsed.tokens.count <= 2 { return openSection(ctx, parsed.section) }

        // 5. Plain search across orders and clients.
        var hits = store.search(text)
        if hits.isEmpty {
            for token in parsed.tokens where token.count >= 3 {
                for hit in store.search(token) where !hits.contains(where: { $0.id == hit.id }) { hits.append(hit) }
            }
        }
        if !hits.isEmpty {
            return AssistantReply(
                text: T("Radau: \(hits.count).", "Found \(hits.count).", "Найдено: \(hits.count)."),
                items: hits.prefix(8).map { hit in
                    var jobID: UUID?
                    if case .job(let id) = hit.kind { jobID = id }
                    return AssistantItem(title: hit.title, detail: hit.subtitle, jobID: jobID)
                }
            )
        }

        // 6. Not sure — say so, never guess; offer the closest things he can do.
        let guesses = didYouMean(parsed)
        if !guesses.isEmpty {
            return AssistantReply(
                text: T("Nesu tikras, ką turi omenyje, todėl nieko nedarau. Gal norėjai:", "I'm not sure what you mean, so I haven't done anything. Did you mean:", "Не уверен, что ты имеешь в виду, поэтому ничего не делаю. Может быть:"),
                suggestions: guesses + [T("Ką moki?", "What can you do?", "Что умеешь?")],
                plain: true,
                unknown: true
            )
        }
        return AssistantReply(
            text: T("Nesu tikras, ką turite omenyje, todėl nieko nedarau. Pabandykite kitaip arba pasirinkite:", "I'm not sure what you mean, so I haven't done anything. Try rephrasing or pick one:", "Не уверен, что вы имеете в виду, поэтому ничего не делаю. Переформулируйте или выберите:"),
            suggestions: suggest() + [T("Ką moki?", "What can you do?", "Что умеешь?")],
            plain: true,
            unknown: true
        )
    }
}
