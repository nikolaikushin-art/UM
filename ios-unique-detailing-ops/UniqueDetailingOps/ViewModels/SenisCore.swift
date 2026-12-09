import Foundation

/// SENIS — the studio's digital colleague.
///
/// Voice and character, the company guard (problem detection), memory (notes,
/// decisions, conversation), tasks and reminders, order history, analytics and
/// next-phase recommendations — all computed from the studio's own data on the
/// device. Same logic as the web (senis.ts) and Android (SenisCore.kt). When
/// data is not there, Senis says so: it never invents facts or claims undone work.
enum SenisCore {

    private static func T(_ lt: String, _ en: String, _ ru: String) -> String { L10n.t(lt, en, ru) }
    private static let hour: TimeInterval = 3_600
    private static let day: TimeInterval = 86_400

    // MARK: - Voice

    enum Mode { case casual, work, serious, urgent }
    enum Beat { case found, action, done, problem }

    static func modeOf(_ parsed: AssistantNlu.Parsed) -> Mode {
        if parsed.tone == "urgent" { return .urgent }
        if parsed.tone == "serious" { return .serious }
        if parsed.tone == "casual" || parsed.wake { return .casual }
        return .work
    }

    private static func beats(_ beat: Beat) -> [String] {
        switch beat {
        case .found:
            return [T("Va, radau.", "Here we go.", "Вот, нашёл."),
                    T("Žiūrim.", "Let's see.", "Смотрим."),
                    T("Nu, štai.", "Right, here it is.", "Так, вот."),
                    T("Aišku, pagaunu.", "Got it.", "Понял."),
                    T("Pažiūrėjau, seni.", "Checked it.", "Глянул.")]
        case .action:
            return [T("Gerai, sutvarkom.", "Sure, let's do it.", "Хорошо, сделаем."),
                    T("Aišku, darom.", "On it.", "Понял, делаем."),
                    T("Gerai, šitą pasiimu.", "I'll take this one.", "Беру на себя."),
                    T("Padarysim, senuk.", "Consider it handled.", "Сделаем.")]
        case .done:
            return [T("Geras, padaryta.", "Done.", "Готово."),
                    T("Padaryta.", "All done.", "Сделано."),
                    T("Viskas savo vietose.", "Everything's in place.", "Всё на месте."),
                    T("Sutvarkyta.", "Sorted.", "Готово, всё в порядке.")]
        case .problem:
            return [T("Čia jau turim ką veikti.", "Heads up.", "Тут есть над чем поработать."),
                    T("Palauk, čia keli dalykai nesueina.", "Hold on, a few things don't add up.", "Погоди, тут кое-что не сходится."),
                    T("Šitą verta pasitikrinti.", "Worth a look.", "Стоит проверить.")]
        }
    }

    /// Adds Senis's own voice to a casual reply — never to serious, urgent or plain ones.
    static func voice(_ ctx: AssistantContext, _ mode: Mode, _ reply: AssistantReply, _ beat: Beat? = nil) -> AssistantReply {
        ctx.session.turn += 1
        if reply.plain || mode != .casual { return reply }
        let kind = beat ?? (reply.actions.contains { $0.kind == .confirm } ? .action : .found)
        if ctx.session.turn % 4 == 0 { return reply }
        let bank = beats(kind)
        var out = reply
        out.text = "\(bank[ctx.session.turn % bank.count]) \(reply.text)"
        return out
    }

    /// Wraps confirm actions so the result also speaks in Senis's voice.
    static func voiceActions(_ ctx: AssistantContext, _ mode: Mode, _ reply: AssistantReply) -> AssistantReply {
        guard !reply.actions.isEmpty else { return reply }
        var out = reply
        out.actions = reply.actions.map { action -> AssistantAction in
            guard action.kind == .confirm else { return action }
            let run = action.run
            return AssistantAction(label: action.label, kind: action.kind) {
                run().map { voice(ctx, mode, $0, .done) }
            }
        }
        return out
    }

    private static func timeOfDay(_ now: Date) -> String {
        let h = Calendar.current.component(.hour, from: now)
        if h < 11 { return T("Labas rytas", "Good morning", "Доброе утро") }
        if h < 18 { return T("Laba diena", "Good afternoon", "Добрый день") }
        return T("Labas vakaras", "Good evening", "Добрый вечер")
    }

    // MARK: - Records

    /// Ids travel in lower case on the wire (web, Android, backend).
    static func wireID(_ id: UUID) -> String { id.uuidString.lowercased() }
    static func uuid(_ id: String?) -> UUID? { id.flatMap { UUID(uuidString: $0) } }
    private static func same(_ a: String?, _ b: UUID) -> Bool { a?.lowercased() == wireID(b) }

    private static func myName(_ ctx: AssistantContext) -> String { ctx.store.account?.fullName ?? "" }
    private static func myID(_ ctx: AssistantContext) -> String { ctx.store.account.map { wireID($0.id) } ?? "" }

    static func newRecord(_ ctx: AssistantContext, _ kind: String, _ text: String) -> SenisRecord {
        SenisRecord(kind: kind, text: text, createdBy: myName(ctx), createdByID: myID(ctx))
    }

    private static func openOf(_ ctx: AssistantContext, _ kinds: String...) -> [SenisRecord] {
        ctx.store.senis.filter { kinds.contains($0.kind) && $0.status == "open" }
    }

    private static func mine(_ ctx: AssistantContext, _ record: SenisRecord) -> Bool {
        record.assignee.isEmpty ? record.createdByID.lowercased() == myID(ctx) : record.assignee == myName(ctx)
    }

    private static func job(_ ctx: AssistantContext, _ id: String?) -> Job? {
        guard let uuid = uuid(id) else { return nil }
        return ctx.store.job(id: uuid)
    }

    private static func whenText(_ at: Date?) -> String {
        guard let at else { return T("be termino", "no deadline", "без срока") }
        let cal = Calendar.current
        let diff = Int((cal.startOfDay(for: at).timeIntervalSince(cal.startOfDay(for: Date())) / day).rounded())
        let label: String
        switch diff {
        case 0: label = T("šiandien", "today", "сегодня")
        case 1: label = T("rytoj", "tomorrow", "завтра")
        case -1: label = T("vakar", "yesterday", "вчера")
        default: label = Formatters.longDate(at)
        }
        return "\(label) \(Formatters.time(at))"
    }

    private static func priorityTitle(_ priority: String) -> String {
        switch priority {
        case "critical": return T("kritinė", "critical", "критично")
        case "high": return T("svarbi", "high", "важно")
        case "low": return T("žema", "low", "низко")
        default: return T("įprasta", "normal", "обычно")
        }
    }

    private static func linkJob(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> Job? {
        guard let plate = parsed.plate else { return nil }
        return ctx.store.jobs.first { AssistantEngine.normPlate($0.plate) == plate }
    }

    private static func staffNames(_ ctx: AssistantContext) -> [String] { ctx.store.staff.map(\.fullName) }

    private static func tag(_ job: Job) -> String { job.plate.isEmpty ? job.vehicle : job.plate }

    private static func or(_ value: String, _ fallback: String) -> String { value.isEmpty ? fallback : value }

    // MARK: - Guard

    struct Issue {
        let key: String
        let severity: String
        let title: String
        let why: String
        let who: String
        let fix: String
        var jobID: UUID? = nil
        var chip: String? = nil
        var manager: Bool = false
        var late: Bool = false
    }

    private static func rank(_ severity: String) -> Int {
        switch severity {
        case "critical": return 0
        case "high": return 1
        case "normal": return 2
        default: return 3
        }
    }

    private static func lastEventAt(_ job: Job) -> Date { job.history.map(\.date).max() ?? job.start }

    private static func isInStudio(_ status: JobStatus) -> Bool { status == .checkedIn || status == .pending || status == .inProgress }

    private static func roundHours(_ interval: TimeInterval) -> Int { Int((interval / hour).rounded()) }
    private static func roundDays(_ interval: TimeInterval) -> Int { Int((interval / day).rounded()) }

    /// Everything in the studio that needs attention, worst first. Facts only.
    static func scanIssues(_ ctx: AssistantContext, _ now: Date) -> [Issue] {
        let store = ctx.store
        let money = ctx.money
        var issues: [Issue] = []
        let firstMaster = store.staff.first { $0.isActive && $0.role == .master }?.fullName ?? ""
        let reception = T("registratūra", "front desk", "ресепшн")
        let manager = T("vadovas", "manager", "руководитель")

        for job in store.jobs {
            let inStudio = isInStudio(job.status)
            let t = tag(job)
            if job.status == .scheduled && job.start < now.addingTimeInterval(-hour) && job.start > now.addingTimeInterval(-7 * day) {
                let at = Formatters.time(job.start)
                issues.append(Issue(
                    key: "noshow:\(job.id)", severity: "high",
                    title: T("\(t) turėjo atvykti \(at), bet nepriimtas", "\(t) was due at \(at) but is not checked in", "\(t) должен был приехать в \(at), но не принят"),
                    why: T("Boksas ir meistras laukia veltui; klientas gal vėluoja arba neatvyko.", "The bay and the master are waiting for nothing; the client may be late or not coming.", "Бокс и мастер простаивают; клиент опаздывает или не приедет."),
                    who: or(job.assignedTo, reception),
                    fix: T("Paskambinti \(job.customerName) (\(job.customerPhone)) arba perkelti laiką.", "Call \(job.customerName) (\(job.customerPhone)) or move the slot.", "Позвонить \(job.customerName) (\(job.customerPhone)) или перенести время."),
                    jobID: job.id, chip: "\(job.plate) \(T("priimtas", "checked in", "принят"))", late: true
                ))
            }
            if inStudio && job.end < now {
                let hours = roundHours(now.timeIntervalSince(job.end))
                let progress = Int((job.progress * 100).rounded())
                let until = Formatters.time(job.end)
                issues.append(Issue(
                    key: "overrun:\(job.id)", severity: hours >= 3 ? "critical" : "high",
                    title: T("\(t) vėluoja \(hours) val. (planuota iki \(until))", "\(t) is \(hours) h late (planned until \(until))", "\(t) опаздывает на \(hours) ч (план до \(until))"),
                    why: T("Eiga \(progress) %. Klientas gali laukti, kitas darbas boksuose stumiasi.", "Progress \(progress)%. The client may be waiting and the next job slips.", "Готовность \(progress) %. Клиент может ждать, следующая работа сдвигается."),
                    who: or(job.assignedTo, "—"),
                    fix: T("Patikrinti, kas stabdo, ir informuoti klientą apie naują laiką.", "Find what is blocking it and tell the client the new time.", "Выяснить, что тормозит, и сообщить клиенту новое время."),
                    jobID: job.id, chip: job.plate, late: true
                ))
            } else if inStudio && lastEventAt(job) < now.addingTimeInterval(-2 * day) {
                let days = roundDays(now.timeIntervalSince(lastEventAt(job)))
                issues.append(Issue(
                    key: "stalled:\(job.id)", severity: "normal",
                    title: T("\(t) nejuda jau \(days) d.", "\(t) hasn't moved for \(days) days", "\(t) не двигается \(days) дн."),
                    why: T("Atsakingas priskirtas, bet būsena nesikeičia — darbas gali pasimesti.", "Someone is assigned, but nothing changes — the job may get lost.", "Ответственный есть, но статус не меняется — работа может потеряться."),
                    who: or(job.assignedTo, "—"),
                    fix: T("Pasitikrinti su meistru ir atnaujinti būseną.", "Check with the master and update the status.", "Уточнить у мастера и обновить статус."),
                    jobID: job.id, chip: job.plate
                ))
            }
            let readySince = max(job.end, lastEventAt(job))
            if job.status == .ready && readySince < now.addingTimeInterval(-2 * day) {
                let days = roundDays(now.timeIntervalSince(readySince))
                issues.append(Issue(
                    key: "pickup:\(job.id)", severity: "normal",
                    title: T("\(t) paruoštas, bet neatsiimtas \(days) d.", "\(t) has been ready for \(days) days", "\(t) готов уже \(days) дн."),
                    why: T("Užima vietą studijoje; mokėjimas dar nepaimtas.", "It takes space in the studio and the payment is still open.", "Занимает место в студии; оплата не получена."),
                    who: reception,
                    fix: T("Priminti \(job.customerName) (\(job.customerPhone)).", "Remind \(job.customerName) (\(job.customerPhone)).", "Напомнить \(job.customerName) (\(job.customerPhone))."),
                    jobID: job.id, chip: "\(job.plate) \(T("atiduota", "handed over", "выдан"))"
                ))
            }
            let due = store.dueAmount(job)
            if money && job.status == .done && due > 0 {
                let days = job.completedAt.map { roundDays(now.timeIntervalSince($0)) } ?? 0
                let ago = days > 0 ? T(" (\(days) d.)", " (\(days) days)", " (\(days) дн.)") : ""
                let sum = Formatters.money(due)
                issues.append(Issue(
                    key: "debt:\(job.id)", severity: days > 7 ? "high" : "normal",
                    title: T("\(t): neapmokėta \(sum)\(ago)", "\(t): \(sum) unpaid\(ago)", "\(t): не оплачено \(sum)\(ago)"),
                    why: T("Automobilis atiduotas, o pinigai negauti.", "The car is handed over but the money isn't in.", "Машина выдана, деньги не получены."),
                    who: T("registratūra / vadovas", "front desk / manager", "ресепшн / руководитель"),
                    fix: T("Susisiekti su \(job.customerName) (\(job.customerPhone)).", "Contact \(job.customerName) (\(job.customerPhone)).", "Связаться с \(job.customerName) (\(job.customerPhone))."),
                    jobID: job.id, chip: "\(job.plate) \(T("apmokėjo", "paid", "оплатил")) \(Formatters.moneyInput(due))", manager: days > 7
                ))
            }
            if job.status != .done && job.assignedTo.isEmpty {
                issues.append(Issue(
                    key: "unassigned:\(job.id)", severity: job.start.timeIntervalSince(now) < day ? "high" : "normal",
                    title: T("\(t) neturi atsakingo meistro", "\(t) has no master assigned", "У \(t) нет ответственного мастера"),
                    why: T("Niekas neatsakingas — darbas gali nepradėti laiku.", "No one owns it — the work may not start on time.", "Никто не отвечает — работа может не начаться вовремя."),
                    who: manager, fix: T("Priskirti meistrą.", "Assign a master.", "Назначить мастера."),
                    jobID: job.id,
                    chip: firstMaster.isEmpty ? nil : "\(job.plate) \(T("priskirk", "assign to", "назначь")) \(AssistantEngine.firstName(firstMaster))",
                    manager: true
                ))
            }
            if money && (job.status == .done || job.status == .ready) && job.total == 0 {
                issues.append(Issue(
                    key: "price:\(job.id)", severity: "normal",
                    title: T("\(t): kaina nenustatyta", "\(t): no price set", "\(t): цена не указана"),
                    why: T("Paslauga „kaina derinama“, bet darbas baigtas — nėra ką apmokėti ir ataskaitos netikslios.", "The service is “price on request” but the work is finished — nothing to charge and reports are off.", "Услуга «цена по договорённости», а работа закончена — нечего оплатить, отчёты неточны."),
                    who: manager, fix: T("Užsakyme įrašyti sutartą kainą.", "Enter the agreed price on the order.", "Внести согласованную цену в заказ."),
                    jobID: job.id, chip: job.plate, manager: true
                ))
            }
            if job.status != .done && (job.customerPhone.isEmpty || job.plate.isEmpty) {
                let what = job.plate.isEmpty ? T("numerio", "plate", "номера") : T("telefono", "phone", "телефона")
                issues.append(Issue(
                    key: "data:\(job.id)", severity: "low",
                    title: T("\(job.vehicle): trūksta \(what)", "\(job.vehicle): missing \(what)", "\(job.vehicle): нет \(what)"),
                    why: T("Be jo sunkiau rasti ir susisiekti.", "Harder to find and to contact.", "Сложнее найти и связаться."),
                    who: reception, fix: T("Papildyti užsakymą.", "Complete the order.", "Дополнить заказ."), jobID: job.id
                ))
            }
            let allDone = !job.steps.isEmpty && job.steps.allSatisfy(\.isDone)
            if (job.status == .done || job.status == .ready) && job.steps.contains(where: { !$0.isDone }) {
                let label = job.status == .done ? T("atiduotas", "handed over", "выдан") : T("paruoštas", "ready", "готов")
                issues.append(Issue(
                    key: "steps:\(job.id)", severity: "normal",
                    title: T("\(t): „\(label)“, bet ne visi darbai pažymėti", "\(t) is marked \(label) but not all steps are ticked", "\(t): «\(label)», но не все этапы отмечены"),
                    why: T("Būsena ir atlikti darbai nesutampa — gal kažkas praleista.", "The status and the checklist disagree — something may have been skipped.", "Статус и чек-лист не совпадают — возможно, что-то пропущено."),
                    who: or(job.assignedTo, "—"),
                    fix: T("Peržiūrėti kontrolinį sąrašą su meistru.", "Review the checklist with the master.", "Проверить чек-лист с мастером."),
                    jobID: job.id, chip: job.plate
                ))
            } else if job.status == .inProgress && allDone {
                issues.append(Issue(
                    key: "readyable:\(job.id)", severity: "low",
                    title: T("\(t): visi darbai atlikti, galima žymėti „paruošta“", "\(t): all steps done — can be marked ready", "\(t): все этапы выполнены — можно отметить «готово»"),
                    why: T("Klientas dar negavo žinios, kad automobilis paruoštas.", "The client hasn't been told the car is ready.", "Клиент ещё не знает, что машина готова."),
                    who: or(job.assignedTo, "—"), fix: T("Pažymėti „paruošta“.", "Mark it ready.", "Отметить «готово»."),
                    jobID: job.id, chip: "\(job.plate) \(T("paruošta", "ready", "готово"))"
                ))
            }
        }

        let groups = Dictionary(grouping: store.customers.filter { AssistantEngine.tail($0.phone).count >= 8 }) { AssistantEngine.tail($0.phone) }
        for (phone, list) in groups.sorted(by: { $0.key < $1.key }) where list.count >= 2 {
            let names = list.map(\.fullName).joined(separator: " / ")
            issues.append(Issue(
                key: "dup:\(phone)", severity: "low",
                title: T("Dubliuotas klientas: \(names)", "Duplicate client: \(names)", "Дубль клиента: \(names)"),
                why: T("Tas pats telefonas dviejose kortelėse — istorija išsiskaido.", "One phone on two cards — the history gets split.", "Один телефон в двух карточках — история разрывается."),
                who: reception, fix: T("Palikti vieną kortelę, kitą sutvarkyti.", "Keep one card and tidy up the other.", "Оставить одну карточку.")
            ))
        }

        for lead in store.openLeads {
            guard let at = lead.callbackAt, at < now else { continue }
            let hours = roundHours(now.timeIntervalSince(at))
            issues.append(Issue(
                key: "lead:\(lead.id)", severity: hours > 24 ? "high" : "normal",
                title: T("Neperskambinta: \(lead.fullName) (\(lead.phone))", "Call-back missed: \(lead.fullName) (\(lead.phone))", "Не перезвонили: \(lead.fullName) (\(lead.phone))"),
                why: T("Vėluojam \(hours) val. — klientas gali nueiti pas kitus.", "\(hours) h late — the client may go elsewhere.", "Опаздываем на \(hours) ч — клиент может уйти к другим."),
                who: reception, fix: T("Paskambinti ir užregistruoti rezervaciją.", "Call and book them in.", "Позвонить и записать."),
                chip: T("Kam perskambinti?", "Who to call back?", "Кому перезвонить?"), late: true
            ))
        }

        if store.can(.inventoryRead) {
            for item in store.lowStockItems {
                let q = "\(Formatters.decimal(item.quantity)) \(item.unit)"
                let hasEmail = !(item.supplierEmail ?? "").isEmpty
                issues.append(Issue(
                    key: "stock:\(item.id)", severity: item.quantity <= 0 ? "high" : "normal",
                    title: T("Baigiasi: \(item.name) (\(q))", "Running low: \(item.name) (\(q))", "Заканчивается: \(item.name) (\(q))"),
                    why: T("Gali sustoti darbai, kuriems reikia šios medžiagos.", "Jobs that need it may stall.", "Работы с этим материалом могут встать."),
                    who: T("sandėlis / vadovas", "warehouse / manager", "склад / руководитель"),
                    fix: hasEmail ? T("Paruošti užsakymą tiekėjui.", "Prepare a supplier order.", "Подготовить заказ поставщику.") : T("Įrašyti tiekėjo el. paštą ir užsakyti.", "Add the supplier's e-mail and order.", "Указать почту поставщика и заказать."),
                    chip: T("Užsakyk iš tiekėjų", "Order from suppliers", "Закажи у поставщиков")
                ))
            }
        }

        if store.sync.config == nil {
            issues.append(Issue(
                key: "sync:off", severity: "normal",
                title: T("Įrenginys nesusietas su studija", "This device is not linked to the studio", "Устройство не привязано к студии"),
                why: T("Kiti įrenginiai nemato čia daromų pakeitimų.", "Other devices don't see the changes made here.", "Другие устройства не видят изменений отсюда."),
                who: manager, fix: T("Studija → Sinchronizavimas → susieti.", "Studio → Sync → link.", "Студия → Синхронизация → привязать.")
            ))
        } else if store.sync.phase == .error {
            issues.append(Issue(
                key: "sync:error", severity: "high",
                title: T("Sinchronizavimas nepavyksta", "Sync is failing", "Синхронизация не проходит"),
                why: store.sync.lastError ?? T("Pakeitimai nepasiekia kitų įrenginių.", "Changes don't reach the other devices.", "Изменения не доходят до других устройств."),
                who: manager, fix: T("Patikrinti ryšį; Studija → Sinchronizavimas → Sinchronizuoti dabar.", "Check the connection; Studio → Sync → Sync now.", "Проверить связь; Студия → Синхронизация → Синхронизировать."),
                chip: T("Sinchronizuok", "Sync", "Синхронизируй")
            ))
        } else if store.sync.phase == .offline {
            issues.append(Issue(
                key: "sync:offline", severity: "normal",
                title: T("Nėra ryšio — pakeitimai laukia įrenginyje", "Offline — changes are waiting on this device", "Нет связи — изменения ждут на устройстве"),
                why: T("Dirbam su paskutiniais turimais duomenimis; išsiųsiu, kai atsiras ryšys.", "Working from the last data on this device; will send when back online.", "Работаем с последними данными; отправлю, когда появится связь."),
                who: "—", fix: T("Nieko daryti nereikia — susinchronizuos automatiškai.", "Nothing to do — it will sync by itself.", "Ничего делать не нужно — синхронизируется само.")
            ))
        }

        for record in openOf(ctx, "task", "reminder") {
            guard let due = record.dueAt, due < now else { continue }
            if record.kind == "reminder" && !mine(ctx, record) { continue }
            let isTask = record.kind == "task"
            issues.append(Issue(
                key: "due:\(record.id)", severity: isTask ? (record.priority == "critical" ? "critical" : "high") : "normal",
                title: isTask ? T("Užduotis vėluoja: \(record.text)", "Task overdue: \(record.text)", "Задача просрочена: \(record.text)") : T("Priminimas: \(record.text)", "Reminder: \(record.text)", "Напоминание: \(record.text)"),
                why: T("Terminas buvo \(whenText(due)).", "It was due \(whenText(due)).", "Срок был \(whenText(due))."),
                who: or(record.assignee, or(record.createdBy, "—")),
                fix: T("Atlikti arba perkelti terminą.", "Do it or move the deadline.", "Выполнить или перенести срок."), late: true
            ))
        }
        for record in openOf(ctx, "issue") {
            issues.append(Issue(
                key: "issue:\(record.id)", severity: record.priority,
                title: T("Užregistruota problema: \(record.text)", "Logged issue: \(record.text)", "Зарегистрированная проблема: \(record.text)"),
                why: T("Užregistravo \(record.createdBy), \(whenText(record.createdAt)).", "Logged by \(record.createdBy), \(whenText(record.createdAt)).", "Зарегистрировал \(record.createdBy), \(whenText(record.createdAt))."),
                who: or(record.assignee, manager),
                fix: T("Išsiaiškinti ir uždaryti.", "Investigate and close.", "Разобраться и закрыть."),
                jobID: uuid(record.jobID), manager: true
            ))
        }
        // Stable sort: worst first, original order within a severity.
        return issues.enumerated().sorted { a, b in
            let ra = rank(a.element.severity), rb = rank(b.element.severity)
            return ra != rb ? ra < rb : a.offset < b.offset
        }.map(\.element)
    }

    private static func issueItem(_ issue: Issue) -> AssistantItem {
        AssistantItem(
            title: issue.title,
            detail: "\(issue.why) \(T("Atsakingas", "Owner", "Ответственный")): \(issue.who). \(issue.fix)",
            tone: issue.severity == "critical" || issue.severity == "high" ? .warn : .accent,
            jobID: issue.jobID
        )
    }

    private static func importantCount(_ issues: [Issue]) -> Int { issues.filter { $0.severity == "critical" || $0.severity == "high" }.count }

    /// Number shown on Senis's button: things that need attention now.
    static func attentionCount(_ ctx: AssistantContext, _ now: Date) -> Int { importantCount(scanIssues(ctx, now)) }

    static func problems(_ ctx: AssistantContext, _ now: Date, onlyLate: Bool = false) -> AssistantReply {
        let all = scanIssues(ctx, now).filter { !onlyLate || $0.late }
        guard !all.isEmpty else {
            return AssistantReply(text: onlyLate ? T("Vėluojančių darbų nėra — viskas laiku.", "Nothing is late — all on time.", "Просрочек нет — всё вовремя.") : T("Viskas savo vietose — problemų nematau.", "All in order — I don't see any problems.", "Всё на своих местах — проблем не вижу."))
        }
        let important = importantCount(all)
        let text: String
        if onlyLate {
            text = T("Vėluoja: \(all.count).", "Late: \(all.count).", "Просрочено: \(all.count).")
        } else {
            let extra = important > 0 ? T(", iš jų \(important) svarbūs", ", \(important) of them important", ", из них важных \(important)") : ""
            text = T("Radau \(all.count) dalykų\(extra):", "Found \(all.count) things\(extra):", "Нашёл \(all.count)\(extra):")
        }
        var chips: [String] = []
        for chip in all.compactMap(\.chip) where !chips.contains(chip) { chips.append(chip) }
        return AssistantReply(text: text, items: all.prefix(10).map(issueItem), suggestions: Array(chips.prefix(3)))
    }

    static func biggestProblem(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        guard let top = scanIssues(ctx, now).first else {
            return AssistantReply(text: T("Didelių problemų šiuo metu nėra. Viskas juda.", "No big problems right now. Things are moving.", "Больших проблем сейчас нет. Всё движется."))
        }
        let whatsWrong = T("Kas negerai?", "What's wrong?", "Что не так?")
        let canFix = top.chip.map { chip in T("Taip — paspausk „\(chip)“.", "Yes — tap “\(chip)”.", "Да — нажми «\(chip)».") } ?? T("Reikia žmogaus sprendimo.", "Needs a person's decision.", "Нужно решение человека.")
        return AssistantReply(
            text: T("Didžiausias dalykas dabar:", "The biggest thing right now:", "Главное сейчас:"),
            items: [
                AssistantItem(title: T("Kas nutiko", "What happened", "Что случилось"), detail: top.title, tone: .warn, jobID: top.jobID),
                AssistantItem(title: T("Kodėl svarbu", "Why it matters", "Почему важно"), detail: top.why),
                AssistantItem(title: T("Kas atsakingas", "Who owns it", "Кто отвечает"), detail: top.who),
                AssistantItem(title: T("Ką daryti", "What to do", "Что делать"), detail: top.fix),
                AssistantItem(title: T("Ar galiu sutvarkyti", "Can I fix it", "Могу ли исправить"), detail: canFix),
            ],
            suggestions: [top.chip, whatsWrong].compactMap { $0 }
        )
    }

    /// "One more thing —" a single line about the most important issue.
    static func nudge(_ ctx: AssistantContext, _ now: Date) -> AssistantItem? {
        guard let top = scanIssues(ctx, now).first(where: { $0.severity == "critical" || $0.severity == "high" }) else { return nil }
        return AssistantItem(title: T("Dar vienas dalykas", "One more thing", "И ещё"), detail: top.title, tone: .warn, jobID: top.jobID)
    }

    // MARK: - Focus & watch

    /// "Ką daryti dabar?" — a short, ordered plan built from what is actually
    /// happening: urgent issues first, then my due tasks and reminders, cars arriving
    /// in the next 3 hours, cars to hand over and call-backs due today.
    static func focus(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let store = ctx.store
        var plan: [AssistantItem] = []
        let urgentIssues = scanIssues(ctx, now).filter { $0.severity == "critical" || $0.severity == "high" }
        for issue in urgentIssues.prefix(3) {
            plan.append(AssistantItem(title: issue.title, detail: "\(issue.fix) \(T("Atsakingas", "Owner", "Ответственный")): \(issue.who).", tone: .warn, jobID: issue.jobID))
        }
        let shownDue = Set(urgentIssues.prefix(3).map(\.key))
        let endToday = AssistantEngine.endOfDay(now)
        let due = openOf(ctx, "task", "reminder").filter { record in
            guard let at = record.dueAt else { return false }
            return mine(ctx, record) && at <= endToday && !shownDue.contains("due:\(record.id)")
        }.sorted(by: byDue)
        for record in due.prefix(3) {
            var line = recordLine(record, now)
            line.tone = .accent
            plan.append(line)
        }
        let soon = store.jobs.filter { $0.status == .scheduled && $0.start >= now.addingTimeInterval(-hour) && $0.start <= now.addingTimeInterval(3 * hour) }
            .sorted { $0.start < $1.start }
        for job in soon.prefix(3) {
            let t = tag(job)
            let at = Formatters.time(job.start)
            plan.append(AssistantItem(
                title: T("\(at) atvyksta \(t)", "\(at) arriving: \(t)", "\(at) приезжает \(t)"),
                detail: "\(job.vehicle) · \(job.service) · \(T("boksas", "bay", "бокс")) \(job.bay) · \(or(job.assignedTo, T("meistras nepriskirtas", "no master yet", "мастер не назначен")))",
                jobID: job.id
            ))
        }
        let ready = store.readyJobs
        if !ready.isEmpty {
            plan.append(AssistantItem(title: T("Atiduoti klientams: \(ready.count)", "Hand over to clients: \(ready.count)", "Выдать клиентам: \(ready.count)"), detail: ready.prefix(4).map(tag).joined(separator: ", "), tone: .ok))
        }
        let calls = store.openLeads.filter { lead in
            guard let at = lead.callbackAt else { return false }
            return at >= now && at <= endToday
        }
        if !calls.isEmpty {
            let list = calls.prefix(3).map { "\(Formatters.time($0.callbackAt ?? now)) \($0.fullName)" }.joined(separator: " · ")
            plan.append(AssistantItem(title: T("Perskambinti šiandien: \(calls.count)", "Call back today: \(calls.count)", "Перезвонить сегодня: \(calls.count)"), detail: list))
        }
        guard !plan.isEmpty else {
            return AssistantReply(
                text: T("Nieko degančio — viskas savo vietose. Galima imtis planinių darbų arba pažiūrėti, ką patobulinti.", "Nothing burning — everything's in place. Time for planned work, or for improvements.", "Ничего не горит — всё на месте. Можно заняться плановой работой или улучшениями."),
                suggestions: [T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"), T("Ką kurti kitam etapui?", "What should we build next?", "Что строить дальше?")]
            )
        }
        let chips = [urgentIssues.first?.chip, T("Kas negerai?", "What's wrong?", "Что не так?"), T("Mano užduotys", "My tasks", "Мои задачи")].compactMap { $0 }
        let numbered: [AssistantItem] = plan.prefix(8).enumerated().map { index, item in
            var line = item
            line.title = "\(index + 1). \(item.title)"
            return line
        }
        return AssistantReply(text: T("Štai nuo ko pradėčiau:", "Here's where I'd start:", "Вот с чего бы я начал:"), items: numbered, suggestions: Array(chips.prefix(3)))
    }

    /// The guard speaks up on its own: once per conversation for each critical
    /// issue, appended to an ordinary reply. Never on serious, urgent or plain replies.
    static func watch(_ ctx: AssistantContext, _ now: Date, _ reply: AssistantReply, _ mode: Mode) -> AssistantReply {
        if reply.plain || mode == .serious || mode == .urgent { return reply }
        guard let top = scanIssues(ctx, now).first(where: { $0.severity == "critical" && !ctx.session.nudged.contains($0.key) }) else { return reply }
        ctx.session.nudged.append(top.key)
        if reply.items.contains(where: { $0.title.contains(top.title) || $0.detail.contains(top.title) }) { return reply }
        var out = reply
        out.items.append(AssistantItem(title: T("Dar vienas dalykas", "One more thing", "И ещё"), detail: "\(top.title). \(top.fix)", tone: .warn, jobID: top.jobID))
        return out
    }

    // MARK: - Small talk

    private static func statusLine(_ ctx: AssistantContext, _ now: Date) -> String {
        let today = ctx.store.jobs(on: now).count
        let inStudio = ctx.store.jobsInStudio.count
        let attention = importantCount(scanIssues(ctx, now))
        let tail = attention > 0 ? T(", \(attention) dalykai reikalauja dėmesio", ", \(attention) need attention", ", \(attention) требуют внимания") : T(", viskas ramu", ", all calm", ", всё спокойно")
        return T("Šiandien \(today) užs., studijoje \(inStudio)\(tail).", "\(today) orders today, \(inStudio) in the studio\(tail).", "Сегодня \(today) заказ(ов), в студии \(inStudio)\(tail).")
    }

    private static func mainChips() -> [String] {
        [T("Ką daryti dabar?", "What should I do now?", "Что делать сейчас?"), T("Dienos santrauka", "Today's summary", "Сводка дня"), T("Kas negerai?", "What's wrong?", "Что не так?")]
    }

    static func greet(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let name = ctx.store.account.map { ", \(AssistantEngine.firstName($0.fullName))" } ?? ""
        return AssistantReply(
            text: "\(timeOfDay(now))\(name)! \(statusLine(ctx, now)) \(T("Ką darom?", "What are we doing?", "Что делаем?"))",
            items: [nudge(ctx, now)].compactMap { $0 },
            suggestions: mainChips(),
            plain: true
        )
    }

    static func howAreYou(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let lines = [
            T("Viskas gerai, dirbam.", "All good, working away.", "Всё нормально, работаем."),
            T("Nu, laikausi — studija juda.", "Holding up — the studio's moving.", "Держусь — студия работает."),
            T("Gerai, seni. Sėdžiu ant duomenų.", "Good. Keeping an eye on everything.", "Нормально. Слежу за всем."),
        ]
        return AssistantReply(
            text: "\(lines[ctx.session.turn % lines.count]) \(statusLine(ctx, now))",
            items: [nudge(ctx, now)].compactMap { $0 },
            suggestions: Array(mainChips().prefix(2)),
            plain: true
        )
    }

    private static let weekdayNames: [[String]] = [
        ["sekmadienis", "Sunday", "воскресенье"], ["pirmadienis", "Monday", "понедельник"], ["antradienis", "Tuesday", "вторник"],
        ["trečiadienis", "Wednesday", "среда"], ["ketvirtadienis", "Thursday", "четверг"], ["penktadienis", "Friday", "пятница"], ["šeštadienis", "Saturday", "суббота"],
    ]
    private static let monthNames: [[String]] = [
        ["sausio", "January", "января"], ["vasario", "February", "февраля"], ["kovo", "March", "марта"], ["balandžio", "April", "апреля"],
        ["gegužės", "May", "мая"], ["birželio", "June", "июня"], ["liepos", "July", "июля"], ["rugpjūčio", "August", "августа"],
        ["rugsėjo", "September", "сентября"], ["spalio", "October", "октября"], ["lapkričio", "November", "ноября"], ["gruodžio", "December", "декабря"],
    ]

    /// "What's the date / time?" — answered straight, no studio summary.
    static func dateTime(_ now: Date) -> AssistantReply {
        let c = Calendar.current.dateComponents([.weekday, .day, .month, .year, .hour, .minute], from: now)
        let wd = weekdayNames[(c.weekday ?? 1) - 1]
        let mo = monthNames[(c.month ?? 1) - 1]
        let d = c.day ?? 1, y = c.year ?? 2026
        let hm = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        return AssistantReply(
            text: T("Šiandien \(wd[0]), \(y) m. \(mo[0]) \(d) d. Dabar \(hm).", "Today is \(wd[1]), \(d) \(mo[1]) \(y). It's \(hm).", "Сегодня \(wd[2]), \(d) \(mo[2]) \(y) г. Сейчас \(hm)."),
            suggestions: [T("Dienos santrauka", "Today's summary", "Сводка дня"), T("Ką daryti dabar?", "What now?", "Что делать сейчас?")],
            plain: true
        )
    }

    static func whoAreYou() -> AssistantReply {
        AssistantReply(
            text: T(
                "Aš — Senis, Unique Motorworks skaitmeninis kolega. Žinau, kas vyksta studijoje: užsakymus, klientus, grafiką, pinigus, sandėlį ir komandą. Pastebiu problemas, primenu, ko nepamiršti, ir atlieku darbus — su tavo patvirtinimu. Veikiu šiame įrenginyje: be interneto AI, be raktų, duomenys niekur neišeina.",
                "I'm Senis, Unique Motorworks' digital colleague. I know what's happening in the studio: orders, clients, schedule, money, stock and the team. I spot problems, remind you of things and do the work — with your confirmation. I run on this device: no internet AI, no keys, nothing leaves the studio.",
                "Я — Сенис, цифровой коллега Unique Motorworks. Знаю, что происходит в студии: заказы, клиенты, расписание, деньги, склад и команда. Замечаю проблемы, напоминаю о важном и делаю работу — с твоего подтверждения. Работаю на этом устройстве: без интернет-ИИ, без ключей, данные никуда не уходят."
            ),
            suggestions: [T("Ką moki?", "What can you do?", "Что умеешь?"), T("Kas negerai?", "What's wrong?", "Что не так?")],
            plain: true
        )
    }

    static func vague(_ ctx: AssistantContext) -> AssistantReply {
        if let id = ctx.session.lastJobID, let job = ctx.store.job(id: id) {
            let t = tag(job)
            return AssistantReply(
                text: T("Kalbam apie \(t). Ką konkrečiai su juo padaryti?", "We're on \(t). What exactly should I do with it?", "Речь о \(t). Что именно с ним сделать?"),
                suggestions: ["\(job.plate) \(T("paruošta", "ready", "готово"))", "\(job.plate) \(T("pastaba:", "note:", "заметка:")) ", "\(job.plate) \(T("istorija", "history", "история"))"],
                plain: true
            )
        }
        return AssistantReply(
            text: T("Ką konkrečiai sutvarkyti? Parašyk numerį, klientą ar užduotį — nespėliosiu.", "What exactly should I sort out? Give me a plate, a client or a task — I won't guess.", "Что именно сделать? Напиши номер, клиента или задачу — гадать не буду."),
            suggestions: [T("Kas negerai?", "What's wrong?", "Что не так?"), T("Mano užduotys", "My tasks", "Мои задачи")],
            plain: true
        )
    }

    // MARK: - Serious & urgent

    private static func timeline(_ job: Job, limit: Int = 6) -> [AssistantItem] {
        job.history.sorted { $0.date > $1.date }.prefix(limit).map {
            AssistantItem(title: "\(Formatters.historyDate($0.date)) · \($0.title)", detail: "\($0.detail.isEmpty ? "" : "\($0.detail) · ")\(or($0.actor, "—"))")
        }
    }

    private static func findTarget(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> Job? {
        if let job = linkJob(ctx, parsed) { return job }
        let make = AssistantNlu.findVehicle(parsed.raw).split(separator: " ").first.map(String.init) ?? ""
        if !make.isEmpty {
            let matches = ctx.store.jobs.filter { $0.status != .done && $0.vehicle.lowercased().contains(make.lowercased()) }
            if matches.count == 1 { return matches[0] }
        }
        if parsed.customers.count == 1, ctx.store.customers.indices.contains(parsed.customers[0]) {
            let customer = ctx.store.customers[parsed.customers[0]]
            if let job = ctx.store.jobs(forCustomer: customer.id).max(by: { $0.start < $1.start }) { return job }
        }
        return ctx.session.lastJobID.flatMap { ctx.store.job(id: $0) }
    }

    /// A serious matter: facts first, no jokes, a clear way forward.
    static func serious(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let store = ctx.store
        guard let job = findTarget(ctx, parsed) else {
            return AssistantReply(
                text: T(
                    "Supratau, žiūrim rimtai. Kuris užsakymas ar klientas? Parašyk numerį (pvz. ABC123) arba kliento vardą — surinksiu visą istoriją ir atskirsiu faktus nuo spėlionių.",
                    "Understood, taking this seriously. Which order or client? Give me the plate (e.g. ABC123) or the client's name — I'll pull the full history and separate facts from guesses.",
                    "Понял, отношусь серьёзно. Какой заказ или клиент? Напиши номер (напр. ABC123) или имя клиента — соберу всю историю и отделю факты от догадок."
                ),
                plain: true
            )
        }
        ctx.session.lastJobID = job.id
        let due = store.dueAmount(job)
        let t = tag(job)
        var head = AssistantEngine.jobLine(ctx, job)
        head.title = "\(or(job.plate, "—")) · \(job.vehicle) · \(job.service)"
        let steps = job.steps.map { "\($0.isDone ? "✓" : "○") \($0.title)" }.joined(separator: " · ")
        var items = [
            head,
            AssistantItem(title: T("Klientas", "Client", "Клиент"), detail: "\(job.customerName) · \(job.customerPhone)"),
            AssistantItem(title: T("Atsakingas", "Responsible", "Ответственный"), detail: or(job.assignedTo, T("nepriskirtas", "not assigned", "не назначен"))),
            AssistantItem(title: T("Darbai", "Steps", "Этапы"), detail: or(steps, "—")),
        ]
        items += timeline(job)
        if let checkIn = job.checkIn {
            items.append(AssistantItem(title: T("Priėmimas", "Check-in", "Приёмка"), detail: "\(Formatters.historyDate(checkIn.checkedAt))\(checkIn.damageNotes.isEmpty ? "" : " · \(checkIn.damageNotes)")"))
        }
        if !job.notes.isEmpty { items.append(AssistantItem(title: T("Pastabos", "Notes", "Заметки"), detail: job.notes)) }
        if ctx.money {
            let left = due > 0 ? " · \(T("liko", "due", "осталось")) \(Formatters.money(due))" : ""
            items.append(AssistantItem(title: T("Mokėjimai", "Payments", "Оплаты"), detail: "\(Formatters.money(store.paidAmount(job))) / \(AssistantEngine.priceText(job))\(left)"))
        }
        let content = String(AssistantNlu.findContent(parsed.raw, intent: nil).prefix(160))
        let text = or(content, T("Problema", "Issue", "Проблема"))
        let jobID = job.id
        let plate = job.plate
        return AssistantReply(
            text: T(
                "Supratau. Surinkau faktus apie \(t) — tai sistemos įrašai, ne spėlionės. Ko čia nėra, to sistemoje nėra užfiksuota.",
                "Understood. Here are the facts on \(t) — system records, not guesses. Anything not here wasn't recorded.",
                "Понял. Собрал факты по \(t) — это записи системы, не догадки. Чего здесь нет, того в системе не записано."
            ),
            items: items,
            actions: [
                AssistantAction(label: T("Užregistruoti problemą", "Log the issue", "Зарегистрировать проблему"), kind: .confirm) {
                    let managerName = store.staff.first { $0.role == .manager && $0.isActive }?.fullName ?? ""
                    var record = newRecord(ctx, "issue", "\(t): \(text)")
                    record.priority = "high"
                    record.jobID = wireID(jobID)
                    record.plate = plate
                    record.assignee = managerName
                    store.addSenis(record)
                    return AssistantReply(text: T("Problema užregistruota ir matoma vadovui. Sekiu, kol bus uždaryta.", "The issue is logged and visible to the manager. I'll track it until it's closed.", "Проблема зарегистрирована и видна руководителю. Слежу, пока не закроют."), plain: true)
                },
                AssistantEngine.openJobAction(ctx, job),
            ],
            suggestions: ["\(job.plate) \(T("pastaba:", "note:", "заметка:")) "],
            plain: true
        )
    }

    private static let finishPrefixes = ["uzbaig", "baigt", "atiduo", "uzdar", "complet", "finish", "close", "hand", "заверш", "закр", "выда"]

    /// Urgent: short, diagnostic, action first.
    static func urgent(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply? {
        let store = ctx.store
        guard let job = findTarget(ctx, parsed) else {
            return AssistantReply(text: T("Skubu — duok numerį, tikrinu iškart.", "Urgent — give me the plate, checking right away.", "Срочно — дай номер, проверяю сразу."), plain: true)
        }
        let finishing = AssistantNlu.tokenize(parsed.raw).contains { token in finishPrefixes.contains { token.hasPrefix($0) } }
        guard finishing else { return nil }
        ctx.session.lastJobID = job.id
        var reasons: [AssistantItem] = []
        let canHandOver = store.can(.ordersHandover)
        if !canHandOver { reasons.append(AssistantItem(title: T("Teisės", "Permissions", "Права"), detail: T("Tavo rolė negali atiduoti automobilio — reikia registratūros ar vadovo.", "Your role can't hand over cars — front desk or manager needed.", "Твоя роль не может выдавать авто — нужен ресепшн или руководитель."), tone: .warn)) }
        let open = job.steps.filter { !$0.isDone }
        if !open.isEmpty { reasons.append(AssistantItem(title: T("Nebaigti darbai", "Open steps", "Незакрытые этапы"), detail: open.map(\.title).joined(separator: " · "), tone: .warn)) }
        if job.status == .done { reasons.append(AssistantItem(title: T("Būsena", "Status", "Статус"), detail: T("Jau atiduotas.", "Already handed over.", "Уже выдан."), tone: .ok)) }
        if job.status == .scheduled { reasons.append(AssistantItem(title: T("Būsena", "Status", "Статус"), detail: T("Automobilis dar nepriimtas į studiją.", "The car hasn't been checked in yet.", "Машина ещё не принята."), tone: .warn)) }
        let due = store.dueAmount(job)
        if due > 0 && ctx.money {
            let sum = Formatters.money(due)
            reasons.append(AssistantItem(title: T("Mokėjimas", "Payment", "Оплата"), detail: T("Liko \(sum) — atiduoti galima, bet liks skola.", "\(sum) open — handover is allowed but leaves a debt.", "Осталось \(sum) — выдать можно, но будет долг."), tone: .warn))
        }
        if job.total == 0 && ctx.money { reasons.append(AssistantItem(title: T("Kaina", "Price", "Цена"), detail: T("Kaina nenustatyta.", "No price set.", "Цена не указана."), tone: .warn)) }
        let blocking = reasons.filter { $0.tone == .warn }.count
        var actions: [AssistantAction] = []
        if canHandOver && job.status != .done {
            let jobID = job.id
            let ready = job.status == .ready
            let receivedBy = job.customerName
            actions.append(AssistantAction(label: open.isEmpty ? T("Atiduoti", "Hand over", "Выдать") : T("Pažymėti paruoštu", "Mark ready", "Отметить готовым"), kind: .confirm) {
                if !open.isEmpty || !ready { store.completeWork(jobID: jobID) } else { store.handOver(jobID: jobID, receivedBy: receivedBy) }
                return AssistantReply(text: T("Padaryta. Patikrink užsakymą.", "Done. Check the order.", "Сделано. Проверь заказ."), plain: true)
            })
        }
        actions.append(AssistantEngine.openJobAction(ctx, job))
        return AssistantReply(
            text: blocking > 0 ? T("\(job.plate): stabdo \(blocking) dalykai.", "\(job.plate): \(blocking) things are blocking.", "\(job.plate): мешают \(blocking) пункта.") : T("\(job.plate): kliūčių nematau.", "\(job.plate): nothing blocking.", "\(job.plate): препятствий не вижу."),
            items: reasons.isEmpty ? [AssistantEngine.jobLine(ctx, job)] : reasons,
            actions: actions,
            plain: true
        )
    }

    // MARK: - Memory

    static func remember(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, kind: String) -> AssistantReply {
        let text = AssistantNlu.findContent(parsed.raw, intent: kind == "note" ? "remember" : "decision", staffNames: staffNames(ctx))
        guard !text.isEmpty else {
            return AssistantReply(text: kind == "note" ? T("Ką užsirašyti? Pvz. „atsimink, kad …“", "What should I note? E.g. “remember that …”", "Что запомнить? Напр. «запомни, что …»") : T("Ką sutarėt? Pvz. „sutarėm, kad …“", "What did you agree? E.g. “we agreed that …”", "О чём договорились? Напр. «договорились, что …»"))
        }
        let job = linkJob(ctx, parsed)
        let customer: Customer? = parsed.customers.count == 1 && ctx.store.customers.indices.contains(parsed.customers[0]) ? ctx.store.customers[parsed.customers[0]] : nil
        var record = newRecord(ctx, kind, text)
        record.jobID = job.map { wireID($0.id) }
        record.plate = job?.plate ?? parsed.plate ?? ""
        record.customerID = customer.map { wireID($0.id) }
        ctx.store.addSenis(record)
        let today = Formatters.longDate(Date())
        let author = or(record.createdBy, "—")
        return AssistantReply(
            text: kind == "note"
                ? T("Užsirašiau: „\(text)“.", "Noted: “\(text)”.", "Записал: «\(text)».")
                : T("Užfiksavau sprendimą: „\(text)“ (\(today), \(author)).", "Decision recorded: “\(text)” (\(today), \(author)).", "Решение записано: «\(text)» (\(today), \(author))."),
            suggestions: [T("Ką atsimeni?", "What do you remember?", "Что помнишь?")]
        )
    }

    private static func words(_ text: String) -> [String] { AssistantNlu.tokenize(text).filter { $0.count >= 4 } }
    private static func overlaps(_ text: String, _ topic: [String]) -> Bool {
        words(text).contains { word in topic.contains { word.hasPrefix(String($0.prefix(5))) } }
    }

    private static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func recall(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ now: Date) -> AssistantReply {
        let store = ctx.store
        var records = store.senis.filter { $0.kind == "note" || $0.kind == "decision" || $0.kind == "issue" }
        var label = ""
        if parsed.dayOffset != nil || parsed.period != nil {
            let range: AssistantEngine.Span
            if let period = parsed.period {
                range = AssistantEngine.periodRange(period, now).current
            } else {
                let offset = parsed.dayOffset ?? 0
                range = AssistantEngine.Span(from: AssistantEngine.startOfDay(now, offset), to: AssistantEngine.endOfDay(now, offset), label: "")
            }
            records = records.filter { $0.createdAt >= range.from && $0.createdAt <= range.to }
            label = or(range.label, Formatters.longDate(range.from))
        }
        let job = linkJob(ctx, parsed)
        let customer: Customer? = parsed.customers.count == 1 && store.customers.indices.contains(parsed.customers[0]) ? store.customers[parsed.customers[0]] : nil
        let topic = words(AssistantNlu.findContent(parsed.raw, intent: "recall"))
        if let job {
            records = records.filter { same($0.jobID, job.id) || $0.plate == job.plate }
        } else if let customer {
            let nameTokens = AssistantNlu.tokenize(customer.fullName)
            records = records.filter { record in same(record.customerID, customer.id) || AssistantNlu.tokenize(record.text).contains { nameTokens.contains($0) } }
        } else if !topic.isEmpty && parsed.dayOffset == nil && parsed.period == nil {
            let hits = records.filter { overlaps($0.text, topic) }
            if !hits.isEmpty { records = hits }
        }
        var chatLines: [String] = []
        if let offset = parsed.dayOffset {
            let key = dayKey(AssistantEngine.startOfDay(now, offset))
            let me = myID(ctx)
            chatLines = Array(store.senis
                .filter { $0.kind == "chat" && $0.createdByID.lowercased() == me && $0.id.hasSuffix(key) }
                .flatMap { $0.text.components(separatedBy: "\n") }
                .filter { $0.contains("|me|") }
                .suffix(6))
        }
        let suffix = label.isEmpty ? "" : " (\(label))"
        if records.isEmpty && chatLines.isEmpty {
            return AssistantReply(
                text: T(
                    "Nerandu išsaugoto susitarimo\(suffix). Jei sutarėt žodžiu — pasakyk „sutarėm, kad …“, ir užsirašysiu, kad kitą kartą nereiktų spėlioti.",
                    "I can't find a saved agreement\(suffix). If you agreed verbally, say “we agreed that …” and I'll write it down.",
                    "Не нахожу сохранённой договорённости\(suffix). Если договорились устно — скажи «договорились, что …», и я запишу."
                ),
                plain: true
            )
        }
        func kindTitle(_ kind: String) -> String {
            switch kind {
            case "decision": return T("Sprendimas", "Decision", "Решение")
            case "issue": return T("Problema", "Issue", "Проблема")
            default: return T("Pastaba", "Note", "Заметка")
            }
        }
        var items = records.prefix(8).map { record in
            AssistantItem(
                title: "\(kindTitle(record.kind)) · \(Formatters.historyDate(record.createdAt)) · \(or(record.createdBy, "—"))",
                detail: "\(record.text)\(record.plate.isEmpty ? "" : " · \(record.plate)")",
                tone: record.kind == "decision" ? .accent : nil,
                jobID: uuid(record.jobID)
            )
        }
        for line in chatLines {
            let parts = line.components(separatedBy: "|")
            items.append(AssistantItem(title: T("Kalbėjom", "We talked", "Говорили"), detail: parts.count > 2 ? parts[2] : line))
        }
        return AssistantReply(text: T("Štai kas užfiksuota\(suffix):", "Here's what's on record\(suffix):", "Вот что записано\(suffix):"), items: items)
    }

    static func forget(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let topic = words(AssistantNlu.findContent(parsed.raw, intent: "forget"))
        let me = myID(ctx)
        guard let target = ctx.store.senis.first(where: { ($0.kind == "note" || $0.kind == "decision") && ($0.createdByID.lowercased() == me || ctx.store.role == .manager) && overlaps($0.text, topic) }) else {
            return AssistantReply(text: T("Nerandu tokios pastabos. Pasakyk tiksliau, ką pamiršti.", "I can't find that note. Tell me more precisely.", "Не нахожу такой заметки. Уточни, что забыть."))
        }
        let id = target.id
        return AssistantReply(
            text: T("Ištrinti: „\(target.text)“?", "Delete: “\(target.text)”?", "Удалить: «\(target.text)»?"),
            actions: [AssistantAction(label: T("Ištrinti", "Delete", "Удалить"), kind: .confirm) {
                ctx.store.removeSenis(id: id)
                return AssistantReply(text: T("Ištrinta.", "Deleted.", "Удалено."))
            }]
        )
    }

    struct ChatLine { let fromMe: Bool; let text: String }

    /// Keeps today's conversation with Senis (per person, synced, last 60 lines).
    static func logChat(_ ctx: AssistantContext, _ lines: [ChatLine], now: Date = Date()) {
        let id = myID(ctx)
        guard !id.isEmpty else { return }
        let recordID = "chat-\(id)-\(dayKey(now))"
        let existing = ctx.store.senis.first { $0.id == recordID }
        let added = lines.map { "\(Formatters.time(now))|\($0.fromMe ? "me" : "senis")|\(String($0.text.replacingOccurrences(of: "\n", with: " ").prefix(300)))" }
        let previous = existing.map { $0.text.components(separatedBy: "\n") } ?? []
        let all = Array((previous + added).suffix(60)).joined(separator: "\n")
        if var record = existing {
            record.text = all
            ctx.store.updateSenis(record)
        } else {
            var record = newRecord(ctx, "chat", all)
            record.id = recordID
            ctx.store.addSenis(record)
        }
    }

    // MARK: - Tasks & reminders

    private static func dueFrom(_ parsed: AssistantNlu.Parsed, _ now: Date, defaultHour: Int) -> Date? {
        if let minutes = parsed.inMinutes { return now.addingTimeInterval(Double(minutes) * 60) }
        if parsed.dayOffset == nil && parsed.hour == nil { return nil }
        let h = parsed.hour ?? defaultHour
        let m = parsed.minute ?? 0
        let seconds = Double(h * 60 + m) * 60
        var date = AssistantEngine.startOfDay(now, parsed.dayOffset ?? 0).addingTimeInterval(seconds)
        if parsed.dayOffset == nil && date < now { date = AssistantEngine.startOfDay(now, 1).addingTimeInterval(seconds) }
        return date
    }

    /// Schedules a real iOS notification so the reminder fires with the app
    /// closed — only when the person has turned system alerts on. Returns false
    /// when it could not (the reminder still shows inside the app).
    @discardableResult
    private static func scheduleSystemAlert(_ ctx: AssistantContext, _ record: SenisRecord, _ now: Date) -> Bool {
        guard let due = record.dueAt, ctx.store.settings.isSystemPushEnabled else { return false }
        let delay = max(1, due.timeIntervalSince(now))
        let service = ctx.store.pushService
        let title = T("Senis primena", "Senis reminds you", "Сенис напоминает")
        let body = record.text
        Task { await service.deliver(title: title, body: body, category: "senis", after: delay) }
        return true
    }

    static func remind(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ now: Date) -> AssistantReply {
        let text = AssistantNlu.findContent(parsed.raw, intent: "remind", staffNames: staffNames(ctx))
        guard !text.isEmpty else {
            return AssistantReply(text: T("Apie ką priminti? Pvz. „primink rytoj 9:00 paskambinti klientui“.", "Remind you about what? E.g. “remind me tomorrow 9:00 to call the client”.", "О чём напомнить? Напр. «напомни завтра в 9:00 позвонить клиенту»."))
        }
        guard let due = dueFrom(parsed, now, defaultHour: 9) else {
            return AssistantReply(
                text: T("Gerai, priminsiu: „\(text)“. Kada? Pvz. „rytoj 9:00“ arba „po 2 val.“", "Sure, I'll remind you: “\(text)”. When? E.g. “tomorrow 9:00” or “in 2 hours”.", "Хорошо, напомню: «\(text)». Когда? Напр. «завтра в 9:00» или «через 2 часа»."),
                suggestions: ["\(parsed.raw) \(T("rytoj 9:00", "tomorrow 9:00", "завтра в 9:00"))", "\(parsed.raw) \(T("po 1 val.", "in 1 hour", "через 1 час"))"]
            )
        }
        let assignee = ctx.store.staff.indices.contains(parsed.staff) ? ctx.store.staff[parsed.staff].fullName : myName(ctx)
        let job = linkJob(ctx, parsed)
        var record = newRecord(ctx, "reminder", text)
        record.dueAt = due
        record.assignee = assignee
        record.jobID = job.map { wireID($0.id) }
        record.plate = job?.plate ?? ""
        ctx.store.addSenis(record)
        ctx.session.lastTaskID = record.id
        let system = assignee == myName(ctx) && scheduleSystemAlert(ctx, record, now)
        let channel = assignee == myName(ctx) && !system
            ? T(" Sistemos pranešimai išjungti — priminsiu programėlėje (įjungti: Studija → Pranešimai).", " System alerts are off — I'll remind you inside the app (turn on: Studio → Notifications).", " Системные уведомления выключены — напомню в приложении (включить: Студия → Уведомления).")
            : ""
        let forWhom = !assignee.isEmpty && assignee != myName(ctx) ? " \(assignee)" : ""
        let defaulted = parsed.hour == nil && parsed.inMinutes == nil ? T(" (9:00 — jei reikia kito laiko, pasakyk)", " (9:00 — say if you want another time)", " (9:00 — скажи, если нужно другое время)") : ""
        let at = whenText(due)
        return AssistantReply(
            text: T("Priminsiu\(forWhom) \(at)\(defaulted): „\(text)“.", "I'll remind\(forWhom.isEmpty ? " you" : forWhom) \(at)\(defaulted): “\(text)”.", "Напомню\(forWhom) \(at)\(defaulted): «\(text)».") + channel,
            suggestions: [T("Mano priminimai", "My reminders", "Мои напоминания")]
        )
    }

    private static func recordLine(_ record: SenisRecord, _ now: Date) -> AssistantItem {
        let late = record.dueAt.map { $0 < now } ?? false
        var detail = whenText(record.dueAt)
        if !record.assignee.isEmpty { detail += " · \(record.assignee)" }
        if record.kind == "task" { detail += " · \(priorityTitle(record.priority))" }
        if !record.plate.isEmpty { detail += " · \(record.plate)" }
        let tone: AssistantTone? = late ? .warn : (record.priority == "critical" || record.priority == "high" ? .accent : nil)
        return AssistantItem(title: record.text, detail: detail, tone: tone, jobID: uuid(record.jobID))
    }

    private static func byDue(_ a: SenisRecord, _ b: SenisRecord) -> Bool { (a.dueAt ?? .distantFuture) < (b.dueAt ?? .distantFuture) }

    static func reminders(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let list = openOf(ctx, "reminder").filter { mine(ctx, $0) }.sorted(by: byDue)
        guard let first = list.first else { return AssistantReply(text: T("Priminimų neturi.", "You have no reminders.", "Напоминаний нет.")) }
        ctx.session.lastTaskID = first.id
        return AssistantReply(
            text: T("Tavo priminimai: \(list.count).", "Your reminders: \(list.count).", "Твои напоминания: \(list.count)."),
            items: list.prefix(10).map { recordLine($0, now) },
            suggestions: [T("Atlikta", "Done", "Готово")]
        )
    }

    /// Reminders and tasks that are due now and not yet announced on this device.
    static func dueReminders(_ ctx: AssistantContext, _ now: Date, announced: Set<String>) -> [SenisRecord] {
        openOf(ctx, "reminder", "task").filter { record in
            guard let due = record.dueAt else { return false }
            return mine(ctx, record) && due <= now && !announced.contains(record.id)
        }
    }

    static func task(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ mode: Mode, _ now: Date) -> AssistantReply {
        let store = ctx.store
        let text = AssistantNlu.findContent(parsed.raw, intent: "task", staffNames: staffNames(ctx))
        guard !text.isEmpty else {
            return AssistantReply(text: T("Kokia užduotis? Pvz. „sukurk užduotį Tomui patikrinti BMW iki penktadienio“.", "What's the task? E.g. “create a task for Tomas to check the BMW by Friday”.", "Какая задача? Напр. «создай задачу Томасу проверить BMW до пятницы»."))
        }
        let assignee = store.staff.indices.contains(parsed.staff) ? store.staff[parsed.staff].fullName : myName(ctx)
        let due = dueFrom(parsed, now, defaultHour: 18)
        let tokens = parsed.tokens
        func has(_ prefixes: [String]) -> Bool { tokens.contains { token in prefixes.contains { token.hasPrefix($0) } } }
        let priority: String
        if has(["kritin", "critical", "критич"]) { priority = "critical" }
        else if mode == .urgent || has(["skub", "svarb", "important", "важн"]) { priority = "high" }
        else { priority = "normal" }
        let job = linkJob(ctx, parsed)
        let me = myName(ctx)
        return AssistantReply(
            text: T("Sukurti užduotį?", "Create this task?", "Создать задачу?"),
            items: [AssistantItem(title: text, detail: "\(or(assignee, "—")) · \(whenText(due)) · \(priorityTitle(priority))\(job.map { " · \($0.plate)" } ?? "")")],
            actions: [AssistantAction(label: T("Sukurti užduotį", "Create task", "Создать задачу"), kind: .confirm) {
                var record = newRecord(ctx, "task", text)
                record.assignee = assignee
                record.dueAt = due
                record.priority = priority
                record.jobID = job.map { wireID($0.id) }
                record.plate = job?.plate ?? ""
                store.addSenis(record)
                ctx.session.lastTaskID = record.id
                if !assignee.isEmpty && assignee != me {
                    store.pushNotification(kind: .job, title: T("Nauja užduotis", "New task", "Новая задача"), message: "\(assignee): \(text)")
                } else if due != nil {
                    scheduleSystemAlert(ctx, record, Date())
                }
                let who = or(assignee, "—")
                return AssistantReply(text: T("Užduotis sukurta: „\(text)“ → \(who).", "Task created: “\(text)” → \(who).", "Задача создана: «\(text)» → \(who)."))
            }]
        )
    }

    private static let everyonePrefixes = ["vis", "all", "все", "komand", "team", "команд"]

    static func tasks(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ now: Date) -> AssistantReply {
        let store = ctx.store
        let everyone = parsed.tokens.contains { token in everyonePrefixes.contains { token.hasPrefix($0) } }
        let person: String? = store.staff.indices.contains(parsed.staff) ? store.staff[parsed.staff].fullName : nil
        var list = openOf(ctx, "task")
        if let person {
            list = list.filter { $0.assignee == person }
        } else if !everyone || store.role == .master {
            list = list.filter { mine(ctx, $0) }
        }
        list.sort { a, b in
            let ra = rank(a.priority), rb = rank(b.priority)
            return ra != rb ? ra < rb : byDue(a, b)
        }
        let whose = person ?? (everyone && store.role != .master ? T("komandos", "team", "команды") : T("tavo", "your", "твои"))
        guard let first = list.first else {
            return AssistantReply(text: T("Atvirų užduočių (\(whose)) nėra.", "No open \(whose) tasks.", "Открытых задач (\(whose)) нет."), suggestions: [T("Sukurk užduotį …", "Create a task …", "Создай задачу …")])
        }
        ctx.session.lastTaskID = first.id
        return AssistantReply(
            text: T("Atviros užduotys (\(whose)): \(list.count).", "Open \(whose) tasks: \(list.count).", "Открытые задачи (\(whose)): \(list.count)."),
            items: list.prefix(10).map { recordLine($0, now) },
            suggestions: [T("Užduotis atlikta", "Task done", "Задача выполнена")]
        )
    }

    static func taskDone(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let open = openOf(ctx, "task", "reminder")
        let topic = words(AssistantNlu.findContent(parsed.raw, intent: "taskDone"))
        var target: SenisRecord? = topic.isEmpty ? nil : open.first { overlaps($0.text, topic) }
        if target == nil, let id = ctx.session.lastTaskID { target = open.first { $0.id == id } }
        let mineOpen = open.filter { mine(ctx, $0) }
        if target == nil && mineOpen.count == 1 { target = mineOpen[0] }
        guard var record = target else {
            if mineOpen.isEmpty { return AssistantReply(text: T("Atvirų užduočių ir priminimų neturi.", "You have no open tasks or reminders.", "Открытых задач и напоминаний нет.")) }
            return AssistantReply(
                text: T("Kurią užduotį uždaryti?", "Which one should I close?", "Какую закрыть?"),
                items: mineOpen.prefix(6).map { recordLine($0, Date()) },
                suggestions: mineOpen.prefix(3).map { "\(T("Atlikta:", "Done:", "Готово:")) \($0.text)" }
            )
        }
        if !record.assignee.isEmpty && record.assignee != myName(ctx) && record.createdByID.lowercased() != myID(ctx) && ctx.store.role == .master {
            return AssistantEngine.deny()
        }
        record.status = "done"
        record.closedAt = Date()
        ctx.store.updateSenis(record)
        ctx.session.lastTaskID = nil
        return AssistantReply(text: T("Uždaryta: „\(record.text)“.", "Closed: “\(record.text)”.", "Закрыто: «\(record.text)»."))
    }

    // MARK: - History

    static func history(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply {
        let store = ctx.store
        guard let job = findTarget(ctx, parsed) else {
            return AssistantReply(text: T("Kurio užsakymo istoriją parodyti? Parašyk numerį.", "Which order's history? Give me the plate.", "Историю какого заказа показать? Напиши номер."), plain: true)
        }
        ctx.session.lastJobID = job.id
        let last = job.history.sorted { $0.date > $1.date }.first { !$0.actor.isEmpty }
        var items = [
            AssistantItem(title: T("Atsakingas meistras", "Assigned master", "Ответственный мастер"), detail: or(job.assignedTo, T("nepriskirtas", "not assigned", "не назначен")), tone: job.assignedTo.isEmpty ? .warn : nil),
            AssistantItem(title: T("Paskutinis tvarkė", "Last handled by", "Последним занимался"), detail: last.map { "\($0.actor) · \(Formatters.historyDate($0.date)) · \($0.title)" } ?? "—"),
        ]
        items += timeline(job, limit: 8)
        for record in store.senis.filter({ same($0.jobID, job.id) && $0.kind != "chat" }).prefix(4) {
            let kind: String
            switch record.kind {
            case "decision": kind = T("Sprendimas", "Decision", "Решение")
            case "issue": kind = T("Problema", "Issue", "Проблема")
            case "task": kind = T("Užduotis", "Task", "Задача")
            default: kind = T("Pastaba", "Note", "Заметка")
            }
            items.append(AssistantItem(title: "\(kind) · \(Formatters.historyDate(record.createdAt))", detail: "\(record.text) · \(record.createdBy)"))
        }
        if ctx.money {
            for payment in store.payments(for: job.id) {
                items.append(AssistantItem(title: "\(Formatters.historyDate(payment.date)) · \(T("mokėjimas", "payment", "оплата"))", detail: "\(Formatters.money(payment.amount)) · \(or(payment.receivedBy, "—"))"))
            }
        }
        let t = tag(job)
        return AssistantReply(text: T("\(t) istorija:", "\(t) history:", "История \(t):"), items: items, actions: [AssistantEngine.openJobAction(ctx, job)])
    }

    /// "Kas su tuo BMW?" — the cars of that make, or the one if there is only one.
    static func byMake(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed) -> AssistantReply? {
        let make = AssistantNlu.findVehicle(parsed.raw).split(separator: " ").first.map(String.init) ?? ""
        guard !make.isEmpty else { return nil }
        let all = ctx.store.jobs.filter { $0.vehicle.lowercased().contains(make.lowercased()) }.sorted { a, b in
            let ad = a.status == .done ? 1 : 0, bd = b.status == .done ? 1 : 0
            return ad != bd ? ad < bd : a.start > b.start
        }
        let open = all.filter { $0.status != .done }
        let list = open.isEmpty ? Array(all.prefix(5)) : open
        if list.isEmpty { return AssistantReply(text: T("\(make) sistemoje nerandu.", "No \(make) in the system.", "\(make) в системе не нахожу.")) }
        if list.count == 1 { return AssistantEngine.orderActions(ctx, list[0], parsed) }
        return AssistantReply(
            text: T("Turim \(list.count) \(make) — kurį?", "There are \(list.count) \(make)s — which one?", "Есть \(list.count) \(make) — какой?"),
            items: list.prefix(8).map { AssistantEngine.jobLine(ctx, $0) },
            suggestions: list.prefix(4).map(\.plate).filter { !$0.isEmpty }
        )
    }

    // MARK: - Operations

    static func activeOrders(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let active = ctx.store.jobs.filter { $0.status != .done }
        func count(_ status: JobStatus) -> Int { active.filter { $0.status == status }.count }
        let inStudio = count(.checkedIn) + count(.pending) + count(.inProgress)
        var items = [
            AssistantItem(title: T("Užregistruoti", "Booked", "Записаны"), detail: "\(count(.scheduled))"),
            AssistantItem(title: T("Studijoje", "In the studio", "В студии"), detail: "\(inStudio) · \(T("vykdoma", "in progress", "в работе")) \(count(.inProgress)) · \(T("laukia", "waiting", "ждут")) \(count(.pending))"),
            AssistantItem(title: T("Paruošta atsiimti", "Ready for pickup", "Готово к выдаче"), detail: "\(count(.ready))", tone: count(.ready) > 0 ? .ok : nil),
        ]
        if ctx.money { items.append(AssistantItem(title: T("Aktyvių užsakymų vertė", "Value of active orders", "Сумма активных заказов"), detail: Formatters.money(active.reduce(0) { $0 + $1.total }))) }
        let unassigned = T("nepriskirta", "unassigned", "не назначено")
        var perMaster: [(String, Int)] = []
        for job in active {
            let key = or(job.assignedTo, unassigned)
            if let index = perMaster.firstIndex(where: { $0.0 == key }) { perMaster[index].1 += 1 } else { perMaster.append((key, 1)) }
        }
        if !perMaster.isEmpty { items.append(AssistantItem(title: T("Pagal meistrus", "By master", "По мастерам"), detail: perMaster.map { "\($0.0) \($0.1)" }.joined(separator: " · "))) }
        if let oldest = active.filter({ $0.status != .scheduled }).min(by: { $0.start < $1.start }) {
            let days = max(0, roundDays(now.timeIntervalSince(oldest.start)))
            var line = AssistantEngine.jobLine(ctx, oldest)
            line.title = "\(T("Ilgiausiai studijoje", "Longest in the studio", "Дольше всех в студии")): \(tag(oldest)) (\(days) d.)"
            items.append(line)
        }
        return AssistantReply(text: T("Aktyvių užsakymų: \(active.count).", "Active orders: \(active.count).", "Активных заказов: \(active.count)."), items: items)
    }

    static func waiting(_ ctx: AssistantContext) -> AssistantReply {
        let list = ctx.store.jobs.filter { $0.status == .pending }
        guard !list.isEmpty else { return AssistantReply(text: T("Laukiančių automobilių nėra.", "No cars are waiting.", "Ожидающих машин нет.")) }
        return AssistantReply(
            text: T("Laukia: \(list.count). Priežastis sistemoje žymima pastabose.", "Waiting: \(list.count). The reason is kept in the notes.", "Ждут: \(list.count). Причина указана в заметках."),
            items: list.map { job in
                var line = AssistantEngine.jobLine(ctx, job)
                line.detail = or(String(job.notes.prefix(120)), T("pastabų nėra — priežastis nežinoma", "no notes — reason unknown", "заметок нет — причина неизвестна"))
                return line
            }
        )
    }

    static func unfinished(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let jobs = ctx.store.jobs(on: now).filter { $0.status != .done }
        let endToday = AssistantEngine.endOfDay(now)
        let due = openOf(ctx, "task", "reminder").filter { record in
            guard let at = record.dueAt else { return false }
            return at <= endToday && (record.kind == "task" || mine(ctx, record))
        }
        if jobs.isEmpty && due.isEmpty { return AssistantReply(text: T("Šiandien viskas užbaigta.", "Everything for today is done.", "На сегодня всё закончено.")) }
        return AssistantReply(
            text: T("Šiandien nebaigta: \(jobs.count) užs. ir \(due.count) užd./prim.", "Unfinished today: \(jobs.count) orders and \(due.count) tasks/reminders.", "Не закончено сегодня: \(jobs.count) заказ(ов) и \(due.count) задач/напоминаний."),
            items: Array((jobs.map { AssistantEngine.jobLine(ctx, $0) } + due.map { recordLine($0, now) }).prefix(12))
        )
    }

    static func workload(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let store = ctx.store
        let horizon = now.addingTimeInterval(7 * day)
        struct Row { let name: String; let studio: Int; let upcoming: Int; let hours: Int; let tasks: Int; var score: Int { studio * 2 + upcoming + tasks } }
        let openTasks = openOf(ctx, "task")
        let rows = store.staff.filter(\.isActive).map { member -> Row in
            let mineJobs = store.jobs.filter { $0.assignedTo == member.fullName && $0.status != .done }
            let studio = mineJobs.filter { $0.status != .scheduled && $0.status != .ready }.count
            let upcoming = mineJobs.filter { $0.status == .scheduled && $0.start <= horizon }
            let hours = Int(upcoming.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) / hour }.rounded())
            return Row(name: member.fullName, studio: studio, upcoming: upcoming.count, hours: hours, tasks: openTasks.filter { $0.assignee == member.fullName }.count)
        }.enumerated().sorted { $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset }.map(\.element)
        guard let top = rows.first else { return AssistantReply(text: T("Komandoje aktyvių darbuotojų nėra.", "No active staff.", "Активных сотрудников нет.")) }
        return AssistantReply(
            text: top.score > 0 ? T("Daugiausia darbo: \(top.name).", "Busiest: \(top.name).", "Больше всех загружен: \(top.name).") : T("Visi laisvi — darbų nepriskirta.", "Everyone is free — nothing assigned.", "Все свободны — ничего не назначено."),
            items: rows.enumerated().map { index, row in
                AssistantItem(
                    title: row.name,
                    detail: "\(T("studijoje", "in studio", "в студии")) \(row.studio) · \(T("7 d.", "7 days", "7 дн.")) \(row.upcoming) (\(row.hours) \(T("val.", "h", "ч"))) · \(T("užduotys", "tasks", "задачи")) \(row.tasks)",
                    tone: index == 0 && top.score > 0 ? .accent : nil
                )
            }
        )
    }

    static func efficiency(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let since = now.addingTimeInterval(-60 * day)
        let rows: [(job: Job, over: Double)] = ctx.store.jobs.compactMap { job -> (job: Job, over: Double)? in
            guard let completed = job.completedAt, completed >= since else { return nil }
            let begun = job.checkIn?.checkedAt ?? job.start
            let planned = job.end.timeIntervalSince(job.start) / hour
            let actual = completed.timeIntervalSince(begun) / hour
            return (job: job, over: actual - planned)
        }
        guard rows.count >= 3 else {
            return AssistantReply(text: T("Per mažai baigtų darbų analizei (\(rows.count)). Kai bus bent 3 — parodysiu, kur prarandam laiką.", "Too few finished jobs to analyse (\(rows.count)). With at least 3 I'll show where time goes.", "Слишком мало завершённых работ (\(rows.count)). Когда будет хотя бы 3 — покажу, где теряем время."), plain: true)
        }
        var groups: [(name: String, values: [Double])] = []
        for row in rows {
            if let index = groups.firstIndex(where: { $0.name == row.job.service }) { groups[index].values.append(row.over) } else { groups.append((row.job.service, [row.over])) }
        }
        var services: [(name: String, average: Double, count: Int)] = []
        for group in groups {
            let total: Double = group.values.reduce(0, +)
            services.append((name: group.name, average: total / Double(group.values.count), count: group.values.count))
        }
        services.sort { $0.average > $1.average }
        let worst = services[0]
        let late = rows.filter { $0.over > 0.5 }.count
        func h(_ value: Double) -> String { String(format: "%.1f", value) }
        let items = [AssistantItem(title: T("Vėlavo", "Ran over", "Превысили время"), detail: "\(late) / \(rows.count)")] + services.prefix(5).map {
            AssistantItem(title: $0.name, detail: "\($0.average >= 0 ? "+" : "")\(h($0.average)) \(T("val.", "h", "ч")) · \($0.count)×", tone: $0.average > 0.5 ? .warn : nil)
        }
        return AssistantReply(
            text: worst.average > 0.5
                ? T("Daugiausia laiko prarandam: \(worst.name) (+\(h(worst.average)) val. vidutiniškai).", "Most time is lost on: \(worst.name) (+\(h(worst.average)) h on average).", "Больше всего времени теряем: \(worst.name) (+\(h(worst.average)) ч в среднем).")
                : T("Darbai telpa į planuotą laiką — gerai.", "Jobs fit the planned time — good.", "Работы укладываются в план — хорошо."),
            items: items,
            suggestions: worst.average > 0.5 ? [T("Ką patobulinti?", "What should we improve?", "Что улучшить?")] : []
        )
    }

    static func expenses(_ ctx: AssistantContext, _ parsed: AssistantNlu.Parsed, _ now: Date) -> AssistantReply {
        guard ctx.money else { return AssistantEngine.deny() }
        let range = AssistantEngine.periodRange(parsed.period ?? "month", now).current
        var rows: [(String, Int)] = []
        for movement in ctx.store.movements where movement.kind == .received && movement.date >= range.from && movement.date <= range.to {
            let price = ctx.store.inventory.first { $0.name == movement.itemName }?.pricePerUnit ?? 0
            let value = Int((movement.quantity * Double(price)).rounded())
            if let index = rows.firstIndex(where: { $0.0 == movement.itemName }) { rows[index].1 += value } else { rows.append((movement.itemName, value)) }
        }
        let total = rows.reduce(0) { $0 + $1.1 }
        let sum = Formatters.money(total)
        return AssistantReply(
            text: T(
                "Medžiagų gauta \(range.label) už ~\(sum) (pagal sandėlio vieneto kainas). Atskiros išlaidų apskaitos sistemoje nėra.",
                "Materials received \(range.label): ~\(sum) (by stock unit prices). The system has no separate expense ledger.",
                "Материалов получено \(range.label) на ~\(sum) (по ценам склада). Отдельного учёта расходов в системе нет."
            ),
            items: rows.sorted { $0.1 > $1.1 }.prefix(8).map { AssistantItem(title: $0.0, detail: Formatters.money($0.1)) },
            plain: true
        )
    }

    static func approval(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        var items = scanIssues(ctx, now).filter(\.manager).prefix(10).map(issueItem)
        for request in ctx.store.dataRequests where request.status != .completed && request.status != .rejected {
            items.append(AssistantItem(title: T("Duomenų prašymas: \(request.subjectName)", "Data request: \(request.subjectName)", "Запрос данных: \(request.subjectName)"), detail: request.kind.title, tone: .accent))
        }
        return AssistantReply(
            text: items.isEmpty
                ? T("Vadovo sprendimo laukiančių dalykų nėra.", "Nothing is waiting for a manager's decision.", "Решения руководителя ничего не ждёт.")
                : T("Atskiro patvirtinimų proceso sistemoje nėra. Vadovo sprendimo laukia: \(items.count).", "There's no separate approval workflow. Waiting for a manager's decision: \(items.count).", "Отдельного процесса согласований нет. Решения руководителя ждут: \(items.count)."),
            items: items,
            plain: true
        )
    }

    // MARK: - Recommendations

    static func recommend(_ ctx: AssistantContext, _ now: Date) -> AssistantReply {
        let issues = scanIssues(ctx, now)
        func count(_ prefix: String) -> Int { issues.filter { $0.key.hasPrefix(prefix) }.count }
        struct Idea { let title: String; let detail: String; let weight: Int }
        var ideas: [Idea] = []
        let debts = count("debt:")
        if debts > 0 { ideas.append(Idea(title: T("Mokėjimo nuorodos ir priminimai apie skolas", "Payment links and debt reminders", "Ссылки на оплату и напоминания о долгах"), detail: T("Dabar \(debts) atiduoti neapmokėti užsakymai — automatinis SMS su nuoroda grąžintų pinigus greičiau.", "\(debts) handed-over orders are unpaid — an automatic SMS with a link would bring money in faster.", "\(debts) выданных заказов не оплачены — авто-SMS со ссылкой ускорит оплату."), weight: 10 + debts)) }
        let leads = count("lead:")
        if leads > 0 { ideas.append(Idea(title: T("Automatinis atsakymas į užklausas", "Automatic replies to enquiries", "Автоответ на заявки"), detail: T("\(leads) klientai negavo skambučio laiku — automatinė žinutė ir priminimas registratūrai.", "\(leads) clients weren't called back in time — an automatic message plus a nudge for the front desk.", "\(leads) клиентам не перезвонили вовремя — автосообщение и напоминание ресепшну."), weight: 9 + leads)) }
        let repeats = AssistantEngine.repeatDue(ctx, now).count
        if repeats > 0 { ideas.append(Idea(title: T("Pakartotinių paslaugų kampanija", "Repeat-service campaign", "Кампания повторных услуг"), detail: T("\(repeats) klientams jau laikas kartoti paslaugą — automatinis priminimas atneštų užsakymų.", "\(repeats) clients are due for a repeat service — an automatic reminder would bring bookings.", "\(repeats) клиентам пора повторить услугу — авто-напоминание принесёт заказы."), weight: 8 + repeats)) }
        let stock = count("stock:")
        if stock > 0 { ideas.append(Idea(title: T("Automatiniai užsakymai tiekėjams", "Automatic supplier orders", "Автозаказы поставщикам"), detail: T("\(stock) pozicijos žemiau minimumo — užsakymas galėtų išeiti pats, kai likutis nukrenta.", "\(stock) items are below minimum — the order could go out by itself when stock drops.", "\(stock) позиций ниже минимума — заказ может уходить сам."), weight: 7 + stock)) }
        let planning = count("overrun:") + count("noshow:")
        if planning > 0 { ideas.append(Idea(title: T("Tikslesnis planavimas", "More accurate planning", "Точнее планирование"), detail: T("Paslaugų trukmę nustatyti pagal faktinius duomenis, o neatvykusiems — SMS patvirtinimas dieną prieš.", "Set service durations from actual data and send an SMS confirmation the day before.", "Длительность услуг — по фактическим данным, плюс SMS-подтверждение накануне."), weight: 6 + planning)) }
        let unassigned = count("unassigned:")
        if unassigned > 0 { ideas.append(Idea(title: T("Automatinis meistro priskyrimas", "Automatic master assignment", "Автоназначение мастера"), detail: T("\(unassigned) užsakymai be meistro — priskirti pagal krūvį automatiškai.", "\(unassigned) orders without a master — assign by workload automatically.", "\(unassigned) заказов без мастера — назначать по загрузке автоматически."), weight: 6 + unassigned)) }
        let noPhotos = ctx.store.jobs.filter { $0.status == .done && $0.photos.isEmpty }.count
        if noPhotos > 0 { ideas.append(Idea(title: T("Privalomos nuotraukos prieš ir po", "Mandatory before/after photos", "Обязательные фото до/после"), detail: T("\(noPhotos) atiduoti užsakymai be nuotraukų — apsauga ginčuose ir medžiaga socialiniams tinklams.", "\(noPhotos) handed-over orders have no photos — protection in disputes and content for social media.", "\(noPhotos) выданных заказов без фото — защита в спорах и контент для соцсетей."), weight: 5)) }
        ideas.append(Idea(title: T("Online rezervacija svetainėje", "Online booking on the website", "Онлайн-запись на сайте"), detail: T("Užklausa iš svetainės iškart patenka į grafiką ir laisvą boksą.", "A website request lands straight in the schedule and a free bay.", "Заявка с сайта сразу попадает в расписание и свободный бокс."), weight: 4))
        ideas.append(Idea(title: T("Kliento būsenos puslapis", "Client status page", "Страница статуса для клиента"), detail: T("Klientas mato, kiek liko iki „paruošta“ — mažiau skambučių registratūrai.", "The client sees how close the car is to “ready” — fewer calls to the front desk.", "Клиент видит, сколько осталось до «готово» — меньше звонков."), weight: 3))
        ideas.append(Idea(title: T("Balso komandos Seniui", "Voice commands for Senis", "Голосовые команды Сенису"), detail: T("Meistrai boksuose galėtų atnaujinti būseną balsu, nenusiimdami pirštinių.", "Masters in the bays could update status by voice without taking gloves off.", "Мастера могли бы менять статус голосом, не снимая перчаток."), weight: 2))
        let ranked = ideas.enumerated().sorted { $0.element.weight != $1.element.weight ? $0.element.weight > $1.element.weight : $0.offset < $1.offset }.map(\.element)
        return AssistantReply(
            text: T("Pagal tai, ką matau duomenyse, kitam etapui siūlyčiau:", "Based on what I see in the data, for the next phase I'd build:", "По тому, что вижу в данных, на следующий этап предложил бы:"),
            items: ranked.prefix(6).enumerated().map { index, idea in
                AssistantItem(title: "\(index + 1). \(idea.title)", detail: idea.detail, tone: index < 2 ? .accent : nil)
            }
        )
    }
}
