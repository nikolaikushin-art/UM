package com.rork.uniquedetailingopsandroid.data

import java.util.Calendar
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * The studio assistant — an agent that runs entirely on the device.
 *
 * No external AI service, no API keys, nothing leaves the studio. Same intents,
 * replies and safety rules as the web (assistant.ts) and iOS
 * (AssistantEngine.swift): it reads the studio's data, remembers which car or
 * client the conversation is about, and operates the whole system — every
 * change is a proposal the person confirms, checked against the role.
 */
object AssistantEngine {

    enum class Tone { OK, WARN, ACCENT }
    enum class Kind { CONFIRM, OPEN, COPY }

    data class Item(val title: String, val detail: String = "", val tone: Tone? = null, val jobID: String? = null)

    class Action(val label: String, val kind: Kind, val run: () -> Reply?)

    data class Reply(
        val text: String,
        val items: List<Item> = emptyList(),
        val actions: List<Action> = emptyList(),
        val suggestions: List<String> = emptyList(),
        val supplierOrders: List<SupplierOrder> = emptyList(),
        /** No personality touch: denials, honest "not sure", serious and urgent replies. */
        val plain: Boolean = false,
        /** The device engine didn't understand: the app may ask the server AI (Senis' big brain). */
        val unknown: Boolean = false,
    )

    class Session {
        var lastJobID: String? = null
        var lastCustomerID: String? = null
        /** Last task or reminder talked about, for "atlikta" / "done". */
        var lastTaskID: String? = null
        /** Replies so far, so the voice varies instead of repeating itself. */
        var turn: Int = 0
        /** Critical issues Senis already raised on his own in this conversation. */
        val nudged: MutableList<String> = mutableListOf()
    }

    class Context(
        val store: AppStore,
        val session: Session,
        val openJob: (String) -> Unit,
        /** Opens a tab or studio section; false when the role cannot see it. */
        val navigate: (String) -> Boolean,
        val copy: (String) -> Unit,
        val now: Long = System.currentTimeMillis(),
    ) {
        val state: StudioState get() = store.state.value
        val money: Boolean get() = state.role.canSeeMoney
    }

    private fun T(lt: String, en: String, ru: String) = L10n.t(lt, en, ru)

    /* ============================================================ helpers */

    private const val DAY_MS = 86_400_000L
    private const val GRID_START = 8
    private const val GRID_END = 21

    private fun cal(millis: Long) = Calendar.getInstance().apply { timeInMillis = millis }
    internal fun startOfDay(now: Long, offset: Int = 0): Long = Fmt.addDays(Fmt.startOfDay(now), offset)
    internal fun endOfDay(now: Long, offset: Int = 0): Long = startOfDay(now, offset + 1) - 1
    private fun monthStart(now: Long, delta: Int): Long = cal(Fmt.startOfMonth(now)).apply { add(Calendar.MONTH, delta) }.timeInMillis
    private fun yearStart(now: Long, delta: Int): Long = cal(Fmt.startOfDay(now)).apply { set(Calendar.DAY_OF_YEAR, 1); add(Calendar.YEAR, delta) }.timeInMillis

    data class Range(val from: Long, val to: Long, val label: String)

    internal fun periodRange(kind: String, now: Long): Pair<Range, Range> = when (kind) {
        "yesterday" -> Range(startOfDay(now, -1), endOfDay(now, -1), T("vakar", "yesterday", "вчера")) to
            Range(startOfDay(now, -2), endOfDay(now, -2), T("užvakar", "the day before", "позавчера"))
        "week" -> {
            val from = Fmt.startOfWeek(now)
            Range(from, endOfDay(now), T("šią savaitę", "this week", "на этой неделе")) to
                Range(from - 7 * DAY_MS, from - 1, T("praeitą savaitę", "last week", "на прошлой неделе"))
        }
        "lastWeek" -> {
            val from = Fmt.startOfWeek(now) - 7 * DAY_MS
            Range(from, from + 7 * DAY_MS - 1, T("praeitą savaitę", "last week", "на прошлой неделе")) to
                Range(from - 7 * DAY_MS, from - 1, T("užpraeitą savaitę", "the week before", "на позапрошлой неделе"))
        }
        "month" -> Range(monthStart(now, 0), endOfDay(now), T("šį mėnesį", "this month", "в этом месяце")) to
            Range(monthStart(now, -1), monthStart(now, 0) - 1, T("praeitą mėnesį", "last month", "в прошлом месяце"))
        "lastMonth" -> Range(monthStart(now, -1), monthStart(now, 0) - 1, T("praeitą mėnesį", "last month", "в прошлом месяце")) to
            Range(monthStart(now, -2), monthStart(now, -1) - 1, T("užpraeitą mėnesį", "the month before", "в позапрошлом месяце"))
        "year" -> Range(yearStart(now, 0), endOfDay(now), T("šiais metais", "this year", "в этом году")) to
            Range(yearStart(now, -1), yearStart(now, 0) - 1, T("praeitais metais", "last year", "в прошлом году"))
        "lastYear" -> Range(yearStart(now, -1), yearStart(now, 0) - 1, T("praeitais metais", "last year", "в прошлом году")) to
            Range(yearStart(now, -2), yearStart(now, -1) - 1, T("užpraeitais metais", "the year before", "в позапрошлом году"))
        else -> Range(startOfDay(now), endOfDay(now), T("šiandien", "today", "сегодня")) to
            Range(startOfDay(now, -1), endOfDay(now, -1), T("vakar", "yesterday", "вчера"))
    }

    internal fun dayLabel(offset: Int, now: Long): String = when (offset) {
        0 -> T("šiandien", "today", "сегодня")
        1 -> T("rytoj", "tomorrow", "завтра")
        2 -> T("poryt", "the day after tomorrow", "послезавтра")
        -1 -> T("vakar", "yesterday", "вчера")
        else -> startOfDay(now, offset).let { "${Fmt.weekdayName(it)}, ${Fmt.longDate(it)}" }
    }

    internal fun change(current: Int, previous: Int): String {
        if (previous <= 0) return if (current > 0) T("naujai", "new", "впервые") else "—"
        val pct = ((current - previous) * 100.0 / previous).roundToInt()
        return "${if (pct > 0) "+" else ""}$pct %"
    }

    internal fun firstName(full: String) = full.split(" ").firstOrNull() ?: full
    internal fun tail(phone: String) = phone.filter { it.isDigit() }.takeLast(8)
    private fun hoursText(hours: Double) = Fmt.decimal(hours)

    internal fun deny() = Reply(plain = true, text = T("Jūsų rolė neturi teisės šiam veiksmui. Paprašykite vadovo.", "Your role is not allowed to do this. Ask the manager.", "У вашей роли нет права на это действие. Обратитесь к руководителю."))

    internal fun suggest() = listOf(
        T("Dienos santrauka", "Today's summary", "Сводка дня"),
        T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"),
        T("Pajamos šį mėnesį", "Revenue this month", "Выручка за месяц"),
        T("Ko trūksta sandėlyje?", "What is low in stock?", "Чего не хватает на складе?"),
    )

    private fun methodTitle(method: PaymentMethod) = when (method) {
        PaymentMethod.CASH -> T("grynais", "cash", "наличными")
        PaymentMethod.CARD -> T("kortele", "card", "картой")
        PaymentMethod.TRANSFER -> T("pavedimu", "transfer", "переводом")
        else -> T("internetu", "online", "онлайн")
    }

    private fun method(key: String?) = when (key) {
        "card" -> PaymentMethod.CARD
        "transfer" -> PaymentMethod.TRANSFER
        "online" -> PaymentMethod.ONLINE
        else -> PaymentMethod.CASH
    }

    private fun status(key: String?) = when (key) {
        "done" -> JobStatus.DONE
        "ready" -> JobStatus.READY
        "inProgress" -> JobStatus.IN_PROGRESS
        "checkedIn" -> JobStatus.CHECKED_IN
        "pending" -> JobStatus.PENDING
        else -> null
    }

    internal fun priceText(job: Job) = if (job.total > 0) Fmt.money(job.total) else Fmt.servicePrice(0)

    internal fun jobLine(ctx: Context, job: Job): Item {
        val due = ctx.store.dueAmount(job)
        val price = if (!ctx.money) "" else if (due > 0 && job.status == JobStatus.DONE) " · ${T("skola", "due", "долг")} ${Fmt.money(due)}" else " · ${priceText(job)}"
        return Item(
            title = "${job.plate.ifEmpty { "—" }} · ${job.vehicle}",
            detail = "${job.status.title} · ${job.service}${if (job.assignedTo.isNotEmpty()) " · ${job.assignedTo}" else ""}$price",
            tone = if (job.status == JobStatus.READY) Tone.OK else if (due > 0 && job.status == JobStatus.DONE) Tone.WARN else null,
            jobID = job.id,
        )
    }

    internal fun timeLine(ctx: Context, job: Job) = jobLine(ctx, job).copy(
        title = "${Fmt.time(job.start)}–${Fmt.time(job.end)} · ${job.plate.ifEmpty { job.vehicle }}",
        detail = "${job.vehicle} · ${job.service} · ${job.assignedTo.ifEmpty { "—" }} · ${Zones.placeLabel(ctx.state.zones, ctx.state.bays, job)}",
    )

    internal fun normPlate(plate: String) = plate.replace(Regex("[\\s-]"), "").uppercase()

    internal fun findJobByPlate(ctx: Context, plate: String): Job? =
        ctx.state.jobs.filter { normPlate(it.plate) == plate }
            .sortedWith(compareBy<Job> { if (it.status == JobStatus.DONE) 1 else 0 }.thenByDescending { it.start })
            .firstOrNull()

    internal fun jobsOn(ctx: Context, day: Long): List<Job> = ctx.state.jobs.filter { Fmt.isSameDay(it.start, day) }

    /* ------------------------------------------------------------ schedule */

    /** Bookable bays from Studio → Zones and bays, zone by zone. */
    private fun bayList(ctx: Context): List<BayOption> = Zones.calendarBays(ctx.state.zones, ctx.state.bays).filter { it.bookable }

    data class Slot(val bay: BayOption, val start: Long, val end: Long)

    /** Free windows in the bay schedule (the app's schedule grid runs 8:00–21:00). */
    internal fun freeSlots(ctx: Context, offset: Int, hours: Double, now: Long): List<Slot> {
        val day = startOfDay(now, offset)
        val jobs = jobsOn(ctx, day)
        var open = day + GRID_START * 3_600_000L
        val close = day + GRID_END * 3_600_000L
        if (offset == 0) {
            val half = 30 * 60_000L
            open = max(open, ceil(now.toDouble() / half).toLong() * half)
        }
        val need = (max(0.5, hours) * 3_600_000).toLong()
        val slots = mutableListOf<Slot>()
        for (bay in bayList(ctx)) {
            var cursor = open
            for (job in jobs.filter { Zones.jobBayID(it) == bay.id }.sortedBy { it.start }) {
                if (job.start - cursor >= need) slots.add(Slot(bay, cursor, job.start))
                cursor = max(cursor, job.end)
            }
            if (close - cursor >= need) slots.add(Slot(bay, cursor, close))
        }
        return slots.sortedBy { it.start }
    }

    private fun conflictAt(ctx: Context, bay: BayOption, start: Long, end: Long): Job? =
        Zones.bayConflicts(jobsOn(ctx, start), bay.id, start, end).firstOrNull()

    /* ============================================================ intents */

    private fun help() = Reply(
        T("Aš — Senis. Žinau visą studiją ir galiu ją valdyti. Rašyk paprastai, kaip kolegai:", "I'm Senis. I know the whole studio and can run it. Write plainly, like to a colleague:", "Я — Сенис. Знаю всю студию и могу ей управлять. Пиши просто, как коллеге:"),
        items = listOf(
            Item(T("Diena ir grafikas", "Day and schedule", "День и расписание"), T("„Dienos santrauka“, „Grafikas rytoj“, „Laisvas laikas penktadienį“", "“Today's summary”, “Schedule tomorrow”, “Free time on Friday”", "«Сводка дня», «Расписание на завтра», «Свободное время в пятницу»")),
            Item(T("Užsakymai", "Orders", "Заказы"), T("„ABC 123“, „ABC 123 paruošta“, „apmokėjo 180 kortele“, „priskirk Tomui“, „pastaba: …“, „išrašyk sąskaitą“", "“ABC 123”, “ABC 123 ready”, “paid 180 by card”, “assign to Tomas”, “note: …”, “issue invoice”", "«ABC 123», «ABC 123 готово», «оплатил 180 картой», «назначь Томасу», «заметка: …», «выставь счёт»")),
            Item(T("Rezervacija", "Booking", "Запись"), T("„Rezervacija Jonas Petraitis +37061234567 BMW X5 ABC123 poliravimas rytoj 10:00“ — be laiko parinksiu laisvą", "“Book Jonas Petraitis +37061234567 BMW X5 ABC123 polishing tomorrow 10:00” — without a time I pick a free slot", "«Запиши Jonas Petraitis +37061234567 BMW X5 ABC123 полировка завтра 10:00» — без времени подберу свободное")),
            Item(T("Klientai ir užklausos", "Clients and enquiries", "Клиенты и заявки"), T("„Klientas Petraitis“, „Naujas klientas …“, „Nauja užklausa …“, „Kam perskambinti?“, „Kam priminti?“", "“Client Petraitis”, “New client …”, “New lead …”, “Who to call back?”, “Who to remind?”", "«Клиент Petraitis», «Новый клиент …», «Новая заявка …», «Кому перезвонить?», «Кому напомнить?»")),
            Item(T("Pinigai ir ataskaitos", "Money and reports", "Деньги и отчёты"), T("„Pajamos šį mėnesį“, „Skolos“, „Ataskaita už savaitę“, „Populiariausios paslaugos“", "“Revenue this month”, “Debts”, “Report for the week”, “Top services”", "«Выручка за месяц», «Долги», «Отчёт за неделю», «Популярные услуги»")),
            Item(T("Sandėlis ir kainos", "Warehouse and prices", "Склад и цены"), T("„Ko trūksta?“, „Kiek liko Koch?“, „Gavome 5 l …“, „Užsakyk tiekėjams“, „Kiek kainuoja PPF?“", "“What is low?”, “How much Koch is left?”, “Received 5 l …”, “Order from suppliers”, “Price of PPF?”", "«Чего не хватает?», «Сколько осталось Koch?», «Получили 5 л …», «Закажи у поставщиков», «Сколько стоит PPF?»")),
            Item(T("Komanda", "Team", "Команда"), T("„Kas dirba?“, „Kiek atliko Tomas šią savaitę?“, „Pradėk pamainą“", "“Who is working?”, “How much did Tomas do this week?”, “Start shift”", "«Кто на смене?», «Сколько сделал Томас за неделю?», «Начни смену»")),
            Item(T("Sistema", "System", "Система"), T("„Atidaryk sandėlį“, „Sinchronizuok“, „Kalba anglų“, „Tamsi tema“, „Užrakink“", "“Open warehouse”, “Sync”, “Language Russian”, “Dark theme”, “Lock”", "«Открой склад», «Синхронизируй», «Язык английский», «Тёмная тема», «Заблокируй»")),
            Item(T("Sargas", "Guard", "Охрана"), T("„Ką daryti dabar?“, „Kas negerai?“, „Kas vėluoja?“, „Didžiausia problema“, „Kas šiandien nebaigta?“", "“What should I do now?”, “What's wrong?”, “What's late?”, “Biggest problem”, “What's unfinished today?”", "«Что делать сейчас?», «Что не так?», «Что просрочено?», «Главная проблема», «Что не закончено сегодня?»")),
            Item(T("Užduotys ir priminimai", "Tasks and reminders", "Задачи и напоминания"), T("„Sukurk užduotį Tomui …“, „Mano užduotys“, „Primink rytoj 9:00 …“, „Atlikta“", "“Create a task for Tomas …”, “My tasks”, “Remind me tomorrow 9:00 …”, “Done”", "«Создай задачу Томасу …», «Мои задачи», «Напомни завтра в 9:00 …», «Готово»")),
            Item(T("Atmintis", "Memory", "Память"), T("„Atsimink, kad …“, „Sutarėm, kad …“, „Ką vakar sutarėm?“, „Kas paskutinis tvarkė ABC123?“", "“Remember that …”, “We agreed that …”, “What did we agree yesterday?”, “Who last handled ABC123?”", "«Запомни, что …», «Договорились, что …», «О чём договорились вчера?», «Кто последним занимался ABC123?»")),
            Item(T("Vadovui", "For the manager", "Руководителю"), T("„Darbo krūvis“, „Kur prarandam laiką?“, „Išlaidos šį mėnesį“, „Ką kurti kitam etapui?“", "“Workload”, “Where are we losing time?”, “Expenses this month”, “What should we build next?”", "«Загрузка», «Где теряем время?», «Расходы за месяц», «Что строить дальше?»")),
        ),
        suggestions = suggest(),
    )

    private fun summary(ctx: Context, now: Long): Reply {
        val store = ctx.store
        val today = jobsOn(ctx, now)
        val items = mutableListOf(
            Item(T("Šiandien užsakymų", "Orders today", "Заказов сегодня"), "${today.size} · ${T("laukia", "upcoming", "ожидают")} ${today.count { it.status == JobStatus.SCHEDULED }} · ${T("vykdoma", "in progress", "в работе")} ${today.count { it.status == JobStatus.IN_PROGRESS }}"),
            Item(T("Studijoje dabar", "In the studio now", "В студии сейчас"), "${store.jobsInStudio().size} · ${T("paruošta atsiimti", "ready for pickup", "готово к выдаче")} ${store.readyJobs().size}", if (store.readyJobs().isNotEmpty()) Tone.OK else null),
        )
        if (ctx.money) {
            items.add(Item(T("Pajamos šiandien", "Revenue today", "Выручка сегодня"), "${Fmt.money(store.todayRevenue())} · ${T("mėnesį", "month", "за месяц")} ${Fmt.money(store.revenueThisMonth())}"))
            if (store.totalDebt() > 0) items.add(Item(T("Neapmokėta", "Unpaid", "Не оплачено"), "${Fmt.money(store.totalDebt())} · ${store.debtJobs().size}", Tone.WARN))
        }
        val account = ctx.state.account
        if (account != null && ctx.state.role == StaffRole.MASTER) {
            items.add(Item(T("Mano darbai šiandien", "My jobs today", "Мои работы сегодня"), today.count { it.assignedTo == account.fullName }.toString(), Tone.ACCENT))
        }
        if (ctx.state.can(Permission.INVENTORY_READ) && store.lowStockItems().isNotEmpty()) items.add(Item(T("Baigiasi sandėlyje", "Running low", "Заканчивается"), store.lowStockItems().take(3).joinToString(", ") { it.name }, Tone.WARN))
        val waiting = store.leadsAwaitingCallback()
        val overdue = waiting.count { (it.callbackAt ?: Long.MAX_VALUE) < now }
        if (waiting.isNotEmpty()) items.add(Item(T("Laukia skambučio", "Awaiting a call", "Ждут звонка"), "${waiting.size}${if (overdue > 0) " · ${T("vėluoja", "overdue", "просрочено")} $overdue" else ""}", if (overdue > 0) Tone.WARN else Tone.ACCENT))
        today.filter { it.status == JobStatus.SCHEDULED && it.start >= now - 3_600_000 }.minByOrNull { it.start }?.let { next ->
            items.add(timeLine(ctx, next).copy(title = "${T("Kitas", "Next", "Следующий")}: ${Fmt.time(next.start)} · ${next.plate.ifEmpty { next.vehicle }}"))
        }
        items.add(Item(T("Mano pamaina", "My shift", "Моя смена"), if (store.isOnShift()) Fmt.duration(store.shiftSeconds()) else T("nepradėta", "not started", "не начата")))
        val myTasks = ctx.state.senis.count { it.kind == "task" && it.status == "open" && it.assignee == ctx.state.account?.fullName }
        if (myTasks > 0) items.add(Item(T("Mano užduotys", "My tasks", "Мои задачи"), myTasks.toString(), Tone.ACCENT))
        SenisCore.nudge(ctx, now)?.let { items.add(it) }
        val quiet = today.isEmpty() && store.jobsInStudio().isEmpty()
        return Reply(
            if (quiet) T("Šiandien užsakymų dar nėra.", "No orders today yet.", "Сегодня заказов пока нет.") else T("Štai kaip atrodo diena:", "Here is the day at a glance:", "Вот день в цифрах:"),
            items,
            suggestions = listOf(T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"), T("Kas paruošta atsiimti?", "What is ready for pickup?", "Что готово к выдаче?"), T("Kam perskambinti?", "Who to call back?", "Кому перезвонить?")),
        )
    }

    private fun schedule(ctx: Context, offset: Int, now: Long): Reply {
        val jobs = jobsOn(ctx, startOfDay(now, offset)).sortedBy { it.start }
        val label = dayLabel(offset, now)
        val chip = T("Laisvas laikas $label", "Free time $label", "Свободное время $label")
        if (jobs.isEmpty()) return Reply(T("$label: užsakymų nesuplanuota.", "$label: nothing scheduled.", "$label: ничего не запланировано."), suggestions = listOf(chip))
        val hours = jobs.sumOf { (it.end - it.start) / 3_600_000.0 }.roundToInt()
        return Reply(
            T("$label: ${jobs.size} užs., ~$hours val. darbo.", "$label: ${jobs.size} orders, ~$hours h of work.", "$label: ${jobs.size} заказ(ов), ~$hours ч работы."),
            jobs.map { timeLine(ctx, it) },
            suggestions = listOf(chip),
        )
    }

    private fun slotsReply(ctx: Context, offset: Int, service: ServiceItem?, now: Long): Reply {
        val hours = service?.hours ?: 1.0
        val slots = freeSlots(ctx, offset, hours, now)
        val label = dayLabel(offset, now)
        val h = hoursText(hours)
        if (slots.isEmpty()) return Reply(T("$label laisvo laiko $h val. nėra.", "No free $h h window $label.", "$label нет свободного окна на $h ч."), suggestions = listOf(T("Laisvas laikas rytoj", "Free time tomorrow", "Свободное время завтра")))
        val extra = service?.let { T(" (${it.name}, $h val.)", " (${it.name}, $h h)", " (${it.name}, $h ч)") } ?: ""
        return Reply(
            T("Laisvas laikas $label$extra:", "Free time $label$extra:", "Свободно $label$extra:"),
            slots.take(8).map { Item("${Fmt.time(it.start)}–${Fmt.time(it.end)}", it.bay.label, Tone.OK) },
        )
    }

    private fun revenue(ctx: Context, period: String, now: Long): Reply {
        if (!ctx.money) return deny()
        val store = ctx.store
        val (current, previous) = periodRange(period, now)
        val total = store.revenue(current.from, current.to)
        val before = store.revenue(previous.from, previous.to)
        val done = store.jobsCompleted(current.from, current.to)
        val average = if (done.isEmpty()) 0 else (done.sumOf { it.total }.toDouble() / done.size).roundToInt()
        val byMethod = linkedMapOf<PaymentMethod, Int>()
        for (payment in ctx.state.payments) {
            if (payment.status != PaymentStatus.PAID || payment.date !in current.from..current.to) continue
            byMethod[payment.method] = (byMethod[payment.method] ?: 0) + payment.amount
        }
        val items = mutableListOf(
            Item(T("Palyginti su: ${previous.label}", "Compared with ${previous.label}", "По сравнению: ${previous.label}"), "${Fmt.money(before)} · ${change(total, before)}", if (total >= before) Tone.OK else Tone.WARN),
            // Payments (money in) and handed-over order value are different numbers: say which is which.
            Item(T("Atiduota užsakymų", "Orders handed over", "Выдано заказов"), if (done.isEmpty()) "0" else "${done.size} · ${T("už", "worth", "на")} ${Fmt.money(done.sumOf { it.total })}"),
        )
        if (average > 0) items.add(Item(T("Vidutinis čekis", "Average order", "Средний чек"), Fmt.money(average)))
        for ((m, amount) in byMethod) if (amount != 0) items.add(Item(methodTitle(m), Fmt.money(amount)))
        if (store.totalDebt() > 0) items.add(Item(T("Dar neapmokėta (visa)", "Still unpaid (all)", "Ещё не оплачено (всего)"), Fmt.money(store.totalDebt()), Tone.WARN))
        return Reply(
            T("Gauta mokėjimų ${current.label}: ${Fmt.money(total)}.", "Payments received ${current.label}: ${Fmt.money(total)}.", "Получено оплат ${current.label}: ${Fmt.money(total)}."),
            items,
            suggestions = listOf(T("Ataskaita už mėnesį", "Report for the month", "Отчёт за месяц"), T("Skolos", "Debts", "Долги")),
        )
    }

    private fun debts(ctx: Context): Reply {
        if (!ctx.money) return deny()
        val store = ctx.store
        val jobs = store.debtJobs().sortedByDescending { store.dueAmount(it) }
        if (jobs.isEmpty()) return Reply(T("Skolų nėra — visi atiduoti užsakymai apmokėti.", "No debts — every handed-over order is paid.", "Долгов нет — все выданные заказы оплачены."))
        return Reply(
            T("Neapmokėta ${Fmt.money(store.totalDebt())} (${jobs.size}).", "${Fmt.money(store.totalDebt())} unpaid (${jobs.size}).", "Не оплачено ${Fmt.money(store.totalDebt())} (${jobs.size})."),
            jobs.take(10).map { jobLine(ctx, it).copy(detail = "${it.customerName} · ${it.customerPhone} · ${T("skola", "due", "долг")} ${Fmt.money(store.dueAmount(it))}") },
        )
    }

    private fun ready(ctx: Context): Reply {
        val store = ctx.store
        val jobs = store.readyJobs()
        if (jobs.isEmpty()) return Reply(T("Šiuo metu paruoštų atsiimti nėra.", "Nothing is ready for pickup right now.", "Сейчас готовых к выдаче нет."))
        return Reply(
            T("Paruošta atsiimti: ${jobs.size}.", "Ready for pickup: ${jobs.size}.", "Готово к выдаче: ${jobs.size}."),
            jobs.map { job ->
                val due = store.dueAmount(job)
                jobLine(ctx, job).copy(detail = "${job.customerName} · ${job.customerPhone}${if (ctx.money && due > 0) " · ${T("mokėti", "to pay", "к оплате")} ${Fmt.money(due)}" else ""}")
            },
        )
    }

    private fun inStudio(ctx: Context): Reply {
        val jobs = ctx.store.jobsInStudio()
        if (jobs.isEmpty()) return Reply(T("Studijoje automobilių nėra.", "There are no cars in the studio.", "В студии нет автомобилей."))
        return Reply(
            T("Studijoje: ${jobs.size}.", "In the studio: ${jobs.size}.", "В студии: ${jobs.size}."),
            jobs.map { jobLine(ctx, it).copy(detail = "${it.status.title} · ${(it.progress * 100).roundToInt()} % · ${it.assignedTo.ifEmpty { "—" }} · ${T("iki", "until", "до")} ${Fmt.time(it.end)}") },
        )
    }

    internal fun supplierOrder(ctx: Context): Reply {
        if (!ctx.state.can(Permission.INVENTORY_MANAGE)) return deny()
        val orders = ctx.store.reorderLowStock()
        if (orders.isEmpty()) return Reply(T("Šiuo metu nieko nereikia užsakyti.", "Nothing needs ordering right now.", "Сейчас ничего заказывать не нужно."))
        return Reply(T("Laiškai tiekėjams paruošti — peržiūrėkite ir išsiųskite.", "Supplier e-mails are ready — review and send.", "Письма поставщикам готовы — проверьте и отправьте."), supplierOrders = orders)
    }

    private fun stock(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        if (!ctx.state.can(Permission.INVENTORY_READ)) return deny()
        val item = ctx.state.inventory.getOrNull(parsed.item)
        if (item != null) {
            val items = mutableListOf(Item(T("Talpa / minimumas", "Capacity / minimum", "Ёмкость / минимум"), "${Fmt.quantity(item.capacity, item.unit)} / ${Fmt.quantity(item.lowThreshold, item.unit)}", if (item.isLow) Tone.WARN else Tone.OK))
            if (item.supplier.isNotEmpty()) items.add(Item(T("Tiekėjas", "Supplier", "Поставщик"), "${item.supplier}${if (item.supplierEmail.isNotEmpty()) " · ${item.supplierEmail}" else ""}"))
            return Reply(
                T("${item.name}: liko ${Fmt.quantity(item.quantity, item.unit)}.", "${item.name}: ${Fmt.quantity(item.quantity, item.unit)} left.", "${item.name}: осталось ${Fmt.quantity(item.quantity, item.unit)}."),
                items,
                suggestions = listOf(T("Gavome 1 ${item.unit} ${item.name}", "Received 1 ${item.unit} ${item.name}", "Получили 1 ${item.unit} ${item.name}")),
            )
        }
        val low = ctx.store.lowStockItems()
        val count = ctx.state.inventory.size
        if (low.isEmpty()) return Reply(T("Sandėlyje viskas gerai ($count poz.).", "Stock is fine ($count items).", "На складе всё в порядке ($count поз.)."))
        return Reply(
            T("Baigiasi: ${low.size}.", "Running low: ${low.size}.", "Заканчивается: ${low.size}."),
            low.map { Item(it.name, "${Fmt.quantity(it.quantity, it.unit)} / ${Fmt.quantity(it.capacity, it.unit)}${if (it.supplier.isNotEmpty()) " · ${it.supplier}" else ""}", Tone.WARN) },
            actions = if (ctx.state.can(Permission.INVENTORY_MANAGE)) listOf(Action(T("Paruošti užsakymus tiekėjams", "Prepare supplier orders", "Подготовить заказы поставщикам"), Kind.OPEN) { supplierOrder(ctx) }) else emptyList(),
        )
    }

    private fun receipt(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        if (!ctx.state.can(Permission.INVENTORY_MANAGE)) return deny()
        val item = ctx.state.inventory.getOrNull(parsed.item)
            ?: return Reply(T("Kurią prekę gavote? Pvz. „Gavome 5 l Koch Gsf“.", "Which item arrived? E.g. “Received 5 l Koch Gsf”.", "Что пришло? Напр. «Получили 5 л Koch Gsf»."))
        val quantity = parsed.amount
        if (quantity == null || quantity <= 0) return Reply(T("Kiek gavote: ${item.name}?", "How much ${item.name} arrived?", "Сколько пришло: ${item.name}?"))
        val q = Fmt.quantity(quantity, item.unit)
        return Reply(
            T("Užregistruoti gavimą: ${item.name} +$q?", "Record receipt: ${item.name} +$q?", "Записать поступление: ${item.name} +$q?"),
            listOf(Item(T("Bus likutis", "New stock", "Станет остаток"), Fmt.quantity(item.quantity + quantity, item.unit))),
            actions = listOf(Action(T("Patvirtinti gavimą", "Confirm receipt", "Подтвердить поступление"), Kind.CONFIRM) {
                ctx.store.restock(item.id, quantity, T("Gavimas (asistentas)", "Receipt (assistant)", "Поступление (ассистент)"))
                Reply(T("${item.name}: likutis atnaujintas.", "${item.name}: stock updated.", "${item.name}: остаток обновлён."))
            }),
        )
    }

    private fun team(ctx: Context, parsed: AssistantNlu.Parsed, now: Long): Reply {
        val store = ctx.store
        val active = ctx.state.staff.filter { it.isActive }
        val period = parsed.period ?: "day"
        val (current, _) = periodRange(period, now)
        val shiftPeriod = when (period) { "week", "lastWeek" -> "week"; "month", "lastMonth" -> "month"; else -> "day" }
        val completed = store.jobsCompleted(current.from, current.to)
        fun doneBy(name: String) = completed.filter { it.assignedTo == name }
        val member = ctx.state.staff.getOrNull(parsed.staff)
        if (member != null) {
            val done = doneBy(member.fullName)
            val items = mutableListOf(
                Item(T("Atlikta", "Completed", "Выполнено"), "${done.size}${if (ctx.money) " · ${Fmt.money(done.sumOf { it.total })}" else ""}"),
                Item(T("Pamainose", "On shift", "На сменах"), Fmt.duration(store.shiftSecondsFor(member.id, shiftPeriod))),
            )
            ctx.state.jobs.filter { it.assignedTo == member.fullName && it.status == JobStatus.IN_PROGRESS }.forEach { job ->
                items.add(jobLine(ctx, job).copy(title = "${T("Dabar", "Now", "Сейчас")}: ${job.plate.ifEmpty { job.vehicle }}"))
            }
            return Reply("${member.fullName} · ${current.label}", items)
        }
        val onShift = ctx.state.shifts.filter { it.end == null && it.staffID != null }.mapNotNull { it.staffID }.toSet()
        val working = active.count { it.id in onShift }
        return Reply(
            T("Komandoje ${active.size}, pamainoje dabar $working.", "${active.size} in the team, $working on shift now.", "В команде ${active.size}, на смене сейчас $working."),
            active.map { Item(it.fullName, "${T("atlikta", "done", "сделано")} ${current.label}: ${doneBy(it.fullName).size} · ${Fmt.duration(store.shiftSecondsFor(it.id, shiftPeriod))}", if (it.id in onShift) Tone.OK else null) },
        )
    }

    private fun topServices(ctx: Context, period: String?, now: Long): Reply {
        val rows: List<Triple<String, Int, Int>>
        var label = T("per visą laiką", "all time", "за всё время")
        if (period != null) {
            val (current, _) = periodRange(period, now)
            label = current.label
            rows = ctx.store.jobsCompleted(current.from, current.to).groupBy { it.service }
                .map { (name, jobs) -> Triple(name, jobs.size, jobs.sumOf { it.total }) }
                .sortedWith(compareByDescending<Triple<String, Int, Int>> { it.second }.thenByDescending { it.third })
                .take(5)
        } else rows = ctx.store.topServices(5)
        if (rows.isEmpty()) return Reply(T("Atliktų užsakymų ($label) dar nėra.", "No completed orders ($label) yet.", "Выполненных заказов ($label) пока нет."))
        return Reply(
            T("Populiariausios paslaugos ($label):", "Top services ($label):", "Популярные услуги ($label):"),
            rows.map { Item(it.first, "${it.second}×${if (ctx.money) " · ${Fmt.money(it.third)}" else ""}") },
        )
    }

    private fun leads(ctx: Context, now: Long): Reply {
        val list = ctx.store.openLeads().sortedBy { it.callbackAt ?: Long.MAX_VALUE }
        if (list.isEmpty()) return Reply(T("Atvirų užklausų nėra.", "No open enquiries.", "Открытых заявок нет."))
        return Reply(
            T("Atviros užklausos: ${list.size}.", "Open enquiries: ${list.size}.", "Открытые заявки: ${list.size}."),
            list.take(10).map { lead ->
                val at = lead.callbackAt
                val overdue = at != null && at < now
                val whenText = if (at != null) " · ${if (overdue) T("vėluoja nuo", "overdue since", "просрочено с") else T("skambinti", "call", "звонок")} ${Fmt.historyDate(at)}" else ""
                Item("${lead.fullName} · ${lead.phone}", "${listOf(lead.vehicleModel, lead.serviceName).filter { it.isNotEmpty() }.joinToString(" · ").ifEmpty { "—" }}$whenText", if (overdue) Tone.WARN else Tone.ACCENT)
            },
        )
    }

    private fun priceReply(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        if (!ctx.state.can(Permission.PRICES_READ)) return deny()
        val services = ctx.state.services
        val service = services.getOrNull(parsed.service)
        val unit = T("val.", "h", "ч")
        if (service != null) {
            val items = mutableListOf(Item(T("Trukmė", "Duration", "Длительность"), "${hoursText(service.hours)} $unit"))
            if (service.steps.isNotEmpty()) items.add(Item(T("Darbai", "Steps", "Этапы"), service.steps.joinToString(" · ")))
            service.repeatMonths?.let { items.add(Item(T("Kartoti po", "Repeat after", "Повтор через"), "$it ${T("mėn.", "months", "мес.")}")) }
            return Reply("${service.name}: ${Fmt.servicePrice(service.price)}.", items, suggestions = listOf(T("Laisvas laikas rytoj ${service.name}", "Free time tomorrow ${service.name}", "Свободное время завтра ${service.name}")))
        }
        return Reply(
            T("Kainoraštis (${services.size}):", "Price list (${services.size}):", "Прайс (${services.size}):"),
            services.map { Item(it.name, "${Fmt.servicePrice(it.price)} · ${hoursText(it.hours)} $unit") },
        )
    }

    internal fun clientProfile(ctx: Context, customer: Customer): Reply {
        val store = ctx.store
        ctx.session.lastCustomerID = customer.id
        val jobs = (store.jobsForCustomer(customer.id) + ctx.state.jobs.filter { it.clientID == null && it.customerPhone.isNotEmpty() && tail(it.customerPhone) == tail(customer.phone) })
            .sortedByDescending { it.start }
        val paid = jobs.sumOf { store.paidAmount(it) }
        val balance = store.clientBalance(customer.id)
        val cars = (store.vehiclesFor(customer.id).map { "${it.model} ${it.plate}".trim() } + jobs.map { "${it.vehicle} ${it.plate}".trim() }).distinct()
        val open = jobs.filter { it.status != JobStatus.DONE }
        val items = mutableListOf(
            Item(T("Kontaktai", "Contacts", "Контакты"), listOf(customer.phone, customer.email).filter { it.isNotEmpty() }.joinToString(" · ").ifEmpty { "—" }),
            Item(T("Apsilankymai", "Visits", "Визиты"), "${jobs.size}${jobs.firstOrNull()?.let { " · ${T("paskutinis", "last", "последний")} ${Fmt.longDate(it.start)}" } ?: ""}"),
        )
        if (ctx.money) items.add(Item(T("Sumokėjo iš viso", "Paid in total", "Оплатил всего"), Fmt.money(paid)))
        if (ctx.money && balance > 0) items.add(Item(T("Skola", "Owes", "Долг"), Fmt.money(balance), Tone.WARN))
        if (cars.isNotEmpty()) items.add(Item(T("Automobiliai", "Cars", "Автомобили"), cars.joinToString(", ")))
        if (customer.note.isNotEmpty()) items.add(Item(T("Pastaba", "Note", "Заметка"), customer.note))
        open.take(3).forEach { items.add(jobLine(ctx, it)) }
        open.firstOrNull()?.let { ctx.session.lastJobID = it.id }
        return Reply(customer.fullName, items)
    }

    private fun findClients(ctx: Context, parsed: AssistantNlu.Parsed): List<Customer> {
        val customers = ctx.state.customers
        parsed.phone?.let { phone ->
            val byPhone = customers.filter { tail(it.phone) == tail(phone) }
            if (byPhone.isNotEmpty()) return byPhone
        }
        return parsed.customers.mapNotNull { customers.getOrNull(it) }
    }

    private fun clientList(ctx: Context, matches: List<Customer>): Reply {
        if (matches.size == 1) return clientProfile(ctx, matches[0])
        return Reply(
            T("Radau ${matches.size} klientus — kurį?", "Found ${matches.size} clients — which one?", "Нашёл ${matches.size} клиентов — какого?"),
            matches.take(8).map { Item(it.fullName, it.phone) },
            suggestions = matches.take(4).map { "${T("Klientas", "Client", "Клиент")} ${it.fullName}" },
        )
    }

    internal data class RepeatRow(val name: String, val phone: String, val service: String, val due: Long, val vehicle: String)

    internal fun repeatDue(ctx: Context, now: Long): List<RepeatRow> {
        val state = ctx.state
        val rows = mutableListOf<RepeatRow>()
        val seen = mutableSetOf<String>()
        for (job in state.jobs.filter { it.completedAt != null }.sortedByDescending { it.completedAt }) {
            val months = state.services.firstOrNull { it.name == job.service }?.repeatMonths ?: continue
            val completed = job.completedAt ?: continue
            val key = "${tail(job.customerPhone)}|${job.service}"
            if (!seen.add(key)) continue
            val due = cal(Fmt.startOfDay(completed)).apply { add(Calendar.MONTH, months) }.timeInMillis
            val days = (due - now).toDouble() / DAY_MS
            if (days > 30 || days < -90) continue
            val already = state.jobs.any { tail(it.customerPhone) == tail(job.customerPhone) && it.service == job.service && it.start > job.start }
            val asked = state.leads.any { tail(it.phone) == tail(job.customerPhone) && it.serviceName == job.service && !it.isConverted }
            if (!already && !asked) rows.add(RepeatRow(job.customerName, job.customerPhone, job.service, due, job.vehicle))
        }
        return rows.sortedBy { it.due }
    }

    private fun repeat(ctx: Context, now: Long): Reply {
        val rows = repeatDue(ctx, now)
        if (rows.isEmpty()) return Reply(T("Šiuo metu priminti nereikia niekam.", "Nobody needs a reminder right now.", "Сейчас напоминать никому не нужно."))
        return Reply(
            T("Laikas pakartoti paslaugą: ${rows.size}.", "Due for a repeat service: ${rows.size}.", "Пора повторить услугу: ${rows.size}."),
            rows.take(10).map { Item("${it.name} · ${it.phone}", "${it.service} · ${it.vehicle} · ${Fmt.longDate(it.due)}", if (it.due < now) Tone.WARN else Tone.ACCENT) },
            actions = if (ctx.state.can(Permission.CLIENTS_CREATE)) listOf(Action(T("Sukurti priminimus (${rows.size})", "Create reminders (${rows.size})", "Создать напоминания (${rows.size})"), Kind.CONFIRM) {
                val callback = startOfDay(now, 1) + 10 * 3_600_000L
                for (row in rows) {
                    ctx.store.addLead(Lead(fullName = row.name, phone = row.phone, vehicleModel = row.vehicle, serviceName = row.service, source = LeadSource.REPEAT_VISIT, callbackAt = callback, note = T("Pakartotinė paslauga (asistentas)", "Repeat service (assistant)", "Повторная услуга (ассистент)")))
                }
                Reply(T("Sukurta užklausų: ${rows.size}. Skambinti rytoj 10:00.", "${rows.size} enquiries created. Call tomorrow at 10:00.", "Создано заявок: ${rows.size}. Звонок завтра в 10:00."))
            }) else emptyList(),
        )
    }

    private fun report(ctx: Context, period: String, now: Long): Reply {
        if (!ctx.state.can(Permission.REPORTS_READ)) return deny()
        val store = ctx.store
        val state = ctx.state
        val (current, previous) = periodRange(period, now)
        fun inRange(at: Long) = at in current.from..current.to
        val total = store.revenue(current.from, current.to)
        val before = store.revenue(previous.from, previous.to)
        val done = store.jobsCompleted(current.from, current.to)
        val average = if (done.isEmpty()) 0 else (done.sumOf { it.total }.toDouble() / done.size).roundToInt()
        val created = state.jobs.count { job -> job.history.firstOrNull()?.let { inRange(it.date) } == true }
        val newClients = state.customers.count { inRange(it.createdAt) }
        val newLeads = state.leads.count { inRange(it.createdAt) }
        val top = done.groupBy { it.service }.map { it.key to it.value.size }.sortedByDescending { it.second }.take(3)
        val masters = done.filter { it.assignedTo.isNotEmpty() }.groupBy { it.assignedTo }.map { it.key to it.value.size }
        val rows = mutableListOf(
            T("Pajamos", "Revenue", "Выручка") to "${Fmt.money(total)} (${previous.label}: ${Fmt.money(before)}, ${change(total, before)})",
            T("Atlikta užsakymų", "Orders completed", "Выполнено заказов") to "${done.size}${if (average > 0) " · ${T("vidutinis čekis", "average", "средний чек")} ${Fmt.money(average)}" else ""}",
            T("Nauji", "New", "Новые") to "${T("užsakymai", "orders", "заказы")} $created · ${T("klientai", "clients", "клиенты")} $newClients · ${T("užklausos", "enquiries", "заявки")} $newLeads",
            T("Neapmokėta", "Unpaid", "Не оплачено") to "${Fmt.money(store.totalDebt())} (${store.debtJobs().size})",
        )
        if (top.isNotEmpty()) rows.add(T("Populiariausios paslaugos", "Top services", "Популярные услуги") to top.joinToString("; ") { "${it.first} ${it.second}×" })
        if (masters.isNotEmpty()) rows.add(T("Meistrai", "Masters", "Мастера") to masters.joinToString("; ") { "${it.first} ${it.second}" })
        if (store.lowStockItems().isNotEmpty()) rows.add(T("Baigiasi sandėlyje", "Running low", "Заканчивается") to store.lowStockItems().joinToString(", ") { it.name })
        val title = "${state.studioProfile.name.ifEmpty { "Unique Motorworks" }} — ${T("ataskaita", "report", "отчёт")} (${Fmt.longDate(current.from)} – ${Fmt.longDate(current.to)})"
        val text = (listOf(title) + rows.map { "${it.first}: ${it.second}" }).joinToString("\n")
        return Reply(
            T("Ataskaita ${current.label} paruošta.", "Report ${current.label} is ready.", "Отчёт ${current.label} готов."),
            rows.map { Item(it.first, it.second) },
            actions = listOf(Action(T("Kopijuoti ataskaitą", "Copy report", "Копировать отчёт"), Kind.COPY) { ctx.copy(text); Reply(T("Ataskaita nukopijuota.", "Report copied.", "Отчёт скопирован.")) }),
            suggestions = listOf(T("Ataskaita už mėnesį", "Report for the month", "Отчёт за месяц"), T("Ataskaita už praeitą mėnesį", "Report for last month", "Отчёт за прошлый месяц")),
        )
    }

    /* ------------------------------------------------------------ creating */

    fun nluData(state: StudioState) = AssistantNlu.Data(
        services = state.services.map { it.name },
        staff = state.staff.map { it.fullName },
        customers = state.customers.map { it.fullName },
        items = state.inventory.map { it.name },
    )

    private fun booking(ctx: Context, parsed: AssistantNlu.Parsed, now: Long): Reply {
        val state = ctx.state
        if (!state.can(Permission.ORDERS_CREATE)) return deny()
        var name = AssistantNlu.findPersonName(parsed.raw, nluData(state))
        var phone = parsed.phone ?: ""
        val known = if (parsed.customers.size == 1) state.customers.getOrNull(parsed.customers[0]) else null
        val byPhone = if (phone.isNotEmpty()) state.customers.firstOrNull { tail(it.phone) == tail(phone) } else null
        if (phone.isEmpty() && known != null) phone = known.phone
        if (name.isEmpty()) name = byPhone?.fullName ?: known?.fullName ?: ""
        var vehicle = AssistantNlu.findVehicle(parsed.raw)
        val plate = parsed.plate ?: ""
        if (vehicle.isEmpty() && plate.isNotEmpty()) vehicle = state.jobs.firstOrNull { normPlate(it.plate) == plate }?.vehicle ?: ""
        val service = state.services.getOrNull(parsed.service)
        val missing = listOfNotNull(
            if (name.isEmpty()) T("kliento vardas", "client name", "имя клиента") else null,
            if (phone.isEmpty()) T("telefonas", "phone", "телефон") else null,
            if (vehicle.isEmpty()) T("automobilis", "car", "автомобиль") else null,
            if (service == null) T("paslauga", "service", "услуга") else null,
        )
        if (missing.isNotEmpty() || service == null) {
            val list = missing.joinToString(", ")
            return Reply(
                T("Rezervacijai trūksta: $list.", "For the booking I still need: $list.", "Для записи не хватает: $list."),
                listOf(Item(T("Pavyzdys", "Example", "Пример"), T("Rezervacija Jonas Petraitis +37061234567 BMW X5 ABC123 poliravimas rytoj 10:00", "Book Jonas Petraitis +37061234567 BMW X5 ABC123 polishing tomorrow 10:00", "Запиши Jonas Petraitis +37061234567 BMW X5 ABC123 полировка завтра 10:00"))),
            )
        }
        val hours = max(0.5, service.hours)
        val h = hoursText(hours)
        var offset = parsed.dayOffset ?: 0
        var start: Long
        val options = bayList(ctx)
        if (options.isEmpty()) {
            return Reply(T("Nėra aktyvių boksų. Juos pridėkite: Studija → Zonos ir boksai.", "There are no active bays. Add them in Studio → Zones and bays.", "Нет активных боксов. Добавьте их: Студия → Зоны и боксы."))
        }
        var bay = options.first()
        var note = ""
        val hour = parsed.hour
        if (hour != null) {
            val wanted = startOfDay(now, offset) + (hour * 60 + (parsed.minute ?: 0)) * 60_000L
            start = wanted
            val end = wanted + (hours * 3_600_000).toLong()
            val free = options.firstOrNull { conflictAt(ctx, it, wanted, end) == null }
            if (free != null) bay = free else {
                val all = freeSlots(ctx, offset, hours, now)
                val next = all.firstOrNull { it.start >= wanted } ?: all.firstOrNull()
                    ?: return Reply(
                        T("${Fmt.time(wanted)} visi boksai užimti, o tą dieną laisvo laiko $h val. nėra.", "All bays are busy at ${Fmt.time(wanted)} and there is no free $h h window that day.", "В ${Fmt.time(wanted)} все боксы заняты, и свободного окна на $h ч в этот день нет."),
                        suggestions = listOf(T("Laisvas laikas rytoj", "Free time tomorrow", "Свободное время завтра")),
                    )
                note = T("${Fmt.time(wanted)} užimta — siūlau artimiausią laisvą laiką.", "${Fmt.time(wanted)} is taken — offering the nearest free time.", "${Fmt.time(wanted)} занято — предлагаю ближайшее свободное время.")
                start = next.start
                bay = next.bay
            }
        } else {
            var slot = freeSlots(ctx, offset, hours, now).firstOrNull()
            if (slot == null && parsed.dayOffset == null) {
                offset = 1
                slot = freeSlots(ctx, offset, hours, now).firstOrNull()
            }
            if (slot == null) {
                val label = dayLabel(offset, now)
                return Reply(T("$label laisvo laiko $h val. nėra.", "No free $h h window $label.", "$label нет свободного окна на $h ч."))
            }
            start = slot.start
            bay = slot.bay
            note = T("Laiko nenurodėte — parinkau artimiausią laisvą.", "No time given — I picked the nearest free slot.", "Время не указано — подобрал ближайшее свободное.")
        }
        val end = start + (hours * 3_600_000).toLong()
        val master = state.staff.getOrNull(parsed.staff)?.fullName
            ?: state.staff.firstOrNull { it.role == StaffRole.MASTER && it.isActive }?.fullName
            ?: state.account?.fullName ?: ""
        val existing = byPhone ?: known
        return Reply(
            "${if (note.isNotEmpty()) "$note " else ""}${T("Sukurti rezervaciją?", "Create this booking?", "Создать запись?")}",
            listOf(
                Item(name, "$phone · ${if (existing != null) T("esamas klientas", "existing client", "существующий клиент") else T("naujas klientas", "new client", "новый клиент")}"),
                Item("$vehicle${if (plate.isNotEmpty()) " · $plate" else ""}", "${service.name}${if (ctx.money) " · ${Fmt.servicePrice(service.price)}" else ""}"),
                Item("${Fmt.weekdayName(start)}, ${Fmt.longDate(start)} · ${Fmt.time(start)}–${Fmt.time(end)}", "${bay.label} · ${master.ifEmpty { "—" }}"),
            ),
            actions = listOf(Action(T("Sukurti rezervaciją", "Create booking", "Создать запись"), Kind.CONFIRM) {
                val customer = ctx.store.findOrCreateCustomer(name, phone)
                val job = Job(
                    vehicle = vehicle, plate = plate,
                    customerName = customer.fullName, customerPhone = customer.phone,
                    service = service.name, bay = bay.number, bayId = bay.id, start = start, end = end,
                    price = service.price, status = JobStatus.SCHEDULED, assetName = vehicleAsset(vehicle), assignedTo = master,
                    steps = service.steps.map { ChecklistStep(title = it) },
                    clientID = customer.id,
                    history = listOf(JobEvent(title = T("Užsakymas sukurtas", "Order created", "Заказ создан"), detail = "${service.name}, ${bay.label} · ${T("asistentas", "assistant", "ассистент")}", actor = state.account?.fullName ?: "")),
                )
                ctx.store.addJob(job)
                ctx.session.lastJobID = job.id
                ctx.session.lastCustomerID = customer.id
                val tag = plate.ifEmpty { vehicle }
                Reply(
                    T("Rezervacija sukurta: $tag, ${Fmt.longDate(start)} ${Fmt.time(start)}.", "Booked: $tag, ${Fmt.longDate(start)} ${Fmt.time(start)}.", "Запись создана: $tag, ${Fmt.longDate(start)} ${Fmt.time(start)}."),
                    actions = listOf(Action(T("Atidaryti užsakymą", "Open order", "Открыть заказ"), Kind.OPEN) { ctx.openJob(job.id); null }),
                )
            }),
        )
    }

    private fun newClient(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        val state = ctx.state
        if (!state.can(Permission.CLIENTS_CREATE)) return deny()
        val name = AssistantNlu.findPersonName(parsed.raw, nluData(state))
        val phone = parsed.phone ?: ""
        // "Naujas klientas Jonas Jonaitis +370… BMW X5 ABC123" also registers the car.
        val model = AssistantNlu.findVehicle(parsed.raw)
        val plate = parsed.plate ?: ""
        val carModel = model.ifEmpty { plate }
        val carText = if (carModel.isEmpty()) "" else " · $carModel" + (if (plate.isEmpty() || plate == carModel) "" else " $plate")
        fun attach(customerID: String) {
            if (carModel.isEmpty()) return
            val owned = ctx.store.vehiclesFor(customerID).any {
                if (plate.isEmpty()) it.model == carModel else it.plate.replace(" ", "").uppercase() == plate
            }
            if (!owned) ctx.store.addVehicle(Vehicle(customerID = customerID, model = carModel, plate = plate))
        }
        if (name.isEmpty() || phone.isEmpty()) return Reply(T("Nurodykite vardą ir telefoną, pvz. „Naujas klientas Marius Kairys +37064444444 BMW X5 ABC123“.", "Give a name and phone, e.g. “New client Marius Kairys +37064444444 BMW X5 ABC123”.", "Укажите имя и телефон, напр. «Новый клиент Marius Kairys +37064444444 BMW X5 ABC123»."))
        val existing = state.customers.firstOrNull { tail(it.phone) == tail(phone) }
        if (existing != null) {
            val profile = clientProfile(ctx, existing)
            if (carModel.isEmpty() || !state.can(Permission.CLIENTS_UPDATE)) {
                return profile.copy(text = T("Toks klientas jau yra: ${existing.fullName}.", "This client already exists: ${existing.fullName}.", "Такой клиент уже есть: ${existing.fullName}."))
            }
            val add = Action(T("Pridėti automobilį", "Add car", "Добавить авто"), Kind.CONFIRM) {
                attach(existing.id)
                ctx.session.lastCustomerID = existing.id
                Reply(T("Automobilis pridėtas: ${existing.fullName}$carText.", "Car added: ${existing.fullName}$carText.", "Авто добавлено: ${existing.fullName}$carText."))
            }
            return profile.copy(
                text = T("Klientas jau yra: ${existing.fullName}. Pridėti automobilį$carText?", "Client already exists: ${existing.fullName}. Add the car$carText?", "Клиент уже есть: ${existing.fullName}. Добавить авто$carText?"),
                actions = listOf(add) + profile.actions,
            )
        }
        return Reply(
            T("Sukurti klientą?", "Create this client?", "Создать клиента?"),
            listOf(Item(name, phone + carText)),
            actions = listOf(Action(T("Sukurti klientą", "Create client", "Создать клиента"), Kind.CONFIRM) {
                val customer = ctx.store.findOrCreateCustomer(name, phone)
                attach(customer.id)
                ctx.session.lastCustomerID = customer.id
                Reply(T("Klientas sukurtas: ${customer.fullName}$carText.", "Client created: ${customer.fullName}$carText.", "Клиент создан: ${customer.fullName}$carText."))
            }),
        )
    }

    private fun addLead(ctx: Context, parsed: AssistantNlu.Parsed, now: Long): Reply {
        val state = ctx.state
        if (!state.can(Permission.CLIENTS_CREATE)) return deny()
        val name = AssistantNlu.findPersonName(parsed.raw, nluData(state))
        val phone = parsed.phone ?: ""
        if (name.isEmpty() || phone.isEmpty()) return Reply(T("Užklausai reikia vardo ir telefono, pvz. „Nauja užklausa Petras +37063333333 nori keramikos“.", "An enquiry needs a name and phone, e.g. “New lead Petras +37063333333 wants ceramic”.", "Для заявки нужны имя и телефон, напр. «Новая заявка Petras +37063333333 хочет керамику»."))
        val service = state.services.getOrNull(parsed.service)
        val vehicle = AssistantNlu.findVehicle(parsed.raw)
        val callback = if (parsed.dayOffset != null || parsed.hour != null) startOfDay(now, parsed.dayOffset ?: 0) + ((parsed.hour ?: 10) * 60 + (parsed.minute ?: 0)) * 60_000L else null
        val items = mutableListOf(
            Item(name, phone),
            Item(service?.name ?: T("Paslauga nenurodyta", "Service not given", "Услуга не указана"), vehicle.ifEmpty { "—" }),
        )
        if (callback != null) items.add(Item(T("Perskambinti", "Call back", "Перезвонить"), "${Fmt.longDate(callback)} ${Fmt.time(callback)}"))
        return Reply(
            T("Užregistruoti užklausą?", "Register this enquiry?", "Зарегистрировать заявку?"),
            items,
            actions = listOf(Action(T("Užregistruoti", "Register", "Зарегистрировать"), Kind.CONFIRM) {
                ctx.store.addLead(Lead(fullName = name, phone = phone, vehicleModel = vehicle, serviceName = service?.name ?: "", source = LeadSource.PHONE, callbackAt = callback, note = parsed.raw))
                Reply(T("Užklausa užregistruota: $name.", "Enquiry registered: $name.", "Заявка зарегистрирована: $name."))
            }),
        )
    }

    /* ------------------------------------------------------------ one order */

    internal fun openJobAction(ctx: Context, job: Job) = Action(T("Atidaryti užsakymą", "Open order", "Открыть заказ"), Kind.OPEN) { ctx.openJob(job.id); null }

    internal fun orderActions(ctx: Context, job: Job, parsed: AssistantNlu.Parsed): Reply {
        val store = ctx.store
        val state = ctx.state
        ctx.session.lastJobID = job.id
        val due = store.dueAmount(job)
        val tag = job.plate.ifEmpty { job.vehicle }

        when (parsed.verb) {
            "payment" -> {
                if (!state.can(Permission.PAYMENTS_CREATE)) return deny()
                val amount = parsed.amount?.let { (it * 100).roundToInt() } ?: due
                if (amount <= 0) return Reply(T("$tag: skolos nėra. Nurodykite sumą, jei tai avansas.", "$tag: nothing is due. Give an amount for a deposit.", "$tag: долга нет. Укажите сумму, если это аванс."))
                val m = method(parsed.method)
                val items = mutableListOf(jobLine(ctx, job))
                if (due > 0 && amount > due) items.add(Item(T("Dėmesio", "Note", "Внимание"), T("Daugiau nei skola (${Fmt.money(due)})", "More than due (${Fmt.money(due)})", "Больше долга (${Fmt.money(due)})"), Tone.WARN))
                return Reply(
                    T("Užregistruoti ${Fmt.money(amount)} (${methodTitle(m)}) už $tag?", "Record ${Fmt.money(amount)} (${methodTitle(m)}) for $tag?", "Записать ${Fmt.money(amount)} (${methodTitle(m)}) за $tag?"),
                    items,
                    actions = listOf(Action(T("Patvirtinti mokėjimą", "Confirm payment", "Подтвердить оплату"), Kind.CONFIRM) {
                        store.addPayment(job.id, amount, m, T("Per asistentą", "Via assistant", "Через ассистента"))
                        Reply(T("Mokėjimas ${Fmt.money(amount)} užregistruotas.", "Payment of ${Fmt.money(amount)} recorded.", "Оплата ${Fmt.money(amount)} записана."))
                    }),
                )
            }
            "note" -> {
                val text = AssistantNlu.findNoteText(parsed.raw)
                if (text.isEmpty()) return Reply(T("Kokią pastabą įrašyti? Pvz. „pastaba: nepoliruoti stogo“.", "What note? E.g. “note: don't polish the roof”.", "Какую заметку записать? Напр. «заметка: не полировать крышу»."))
                return Reply(
                    T("Įrašyti pastabą prie $tag?", "Add a note to $tag?", "Добавить заметку к $tag?"),
                    listOf(Item(T("Pastaba", "Note", "Заметка"), text)),
                    actions = listOf(Action(T("Įrašyti", "Save", "Сохранить"), Kind.CONFIRM) {
                        val fresh = store.job(job.id) ?: job
                        store.updateNotes(job.id, if (fresh.notes.isNotEmpty()) "${fresh.notes}\n$text" else text)
                        Reply(T("Pastaba įrašyta.", "Note saved.", "Заметка сохранена."))
                    }),
                )
            }
            "assign" -> {
                if (!state.can(Permission.ORDERS_CREATE)) return deny()
                val member = state.staff.getOrNull(parsed.staff)
                    ?: return Reply(T("Kuriam meistrui priskirti?", "Assign to which master?", "Какому мастеру назначить?"), suggestions = state.staff.filter { it.isActive }.take(4).map { "${job.plate} ${T("priskirk", "assign to", "назначь")} ${firstName(it.fullName)}" })
                return Reply(
                    T("Priskirti $tag meistrui ${member.fullName}?", "Assign $tag to ${member.fullName}?", "Назначить $tag мастеру ${member.fullName}?"),
                    listOf(jobLine(ctx, job)),
                    actions = listOf(Action(T("Priskirti", "Assign", "Назначить"), Kind.CONFIRM) {
                        val fresh = store.job(job.id) ?: job
                        store.updateJob(fresh.copy(assignedTo = member.fullName))
                        Reply(T("$tag priskirtas: ${member.fullName}.", "$tag assigned to ${member.fullName}.", "$tag назначен: ${member.fullName}."))
                    }),
                )
            }
            "invoice" -> {
                if (!state.can(Permission.INVOICES_ISSUE)) return deny()
                job.invoice?.let { return Reply(T("Sąskaita jau išrašyta: Nr. ${it.number}.", "Invoice already issued: No. ${it.number}.", "Счёт уже выставлен: № ${it.number}."), actions = listOf(openJobAction(ctx, job))) }
                val email = job.clientID?.let { store.customer(it)?.email } ?: ""
                return Reply(
                    T("Išrašyti sąskaitą už $tag?", "Issue an invoice for $tag?", "Выставить счёт за $tag?"),
                    listOf(jobLine(ctx, job)),
                    actions = listOf(Action(T("Išrašyti sąskaitą", "Issue invoice", "Выставить счёт"), Kind.CONFIRM) {
                        store.issueInvoice(job.id, email)
                        Reply(T("Sąskaita išrašyta — ją rasite užsakyme.", "Invoice issued — find it in the order.", "Счёт выставлен — он в заказе."), actions = listOf(openJobAction(ctx, job)))
                    }),
                )
            }
            "reopen" -> {
                if (!state.can(Permission.ORDERS_REOPEN)) return deny()
                if (job.status != JobStatus.DONE) return Reply(T("$tag dar neatiduotas — atnaujinti nereikia.", "$tag is not handed over — nothing to reopen.", "$tag ещё не выдан — открывать заново не нужно."))
                return Reply(T("Grąžinti $tag į darbą?", "Reopen $tag?", "Вернуть $tag в работу?"), actions = listOf(Action(T("Grąžinti", "Reopen", "Вернуть"), Kind.CONFIRM) {
                    store.reopenJob(job.id)
                    Reply(T("$tag grąžintas į darbą.", "$tag reopened.", "$tag возвращён в работу."))
                }))
            }
        }

        val target = status(parsed.status)
        if (target != null) {
            val needed = when (target) { JobStatus.DONE -> Permission.ORDERS_HANDOVER; JobStatus.CHECKED_IN -> Permission.ORDERS_CHECKIN; else -> Permission.ORDERS_READ }
            if (!state.can(needed)) return deny()
            if (job.status == target) return Reply(T("$tag jau: „${target.title}“.", "$tag is already “${target.title}”.", "$tag уже: «${target.title}»."), listOf(jobLine(ctx, job)))
            val items = mutableListOf(jobLine(ctx, job))
            if (target == JobStatus.DONE && due > 0 && ctx.money) items.add(Item(T("Dėmesio", "Note", "Внимание"), T("Liko sumokėti ${Fmt.money(due)}", "${Fmt.money(due)} still to pay", "Осталось оплатить ${Fmt.money(due)}"), Tone.WARN))
            return Reply(
                T("Pakeisti $tag būseną į „${target.title}“?", "Change $tag to “${target.title}”?", "Перевести $tag в «${target.title}»?"),
                items,
                actions = listOf(Action(T("Patvirtinti", "Confirm", "Подтвердить"), Kind.CONFIRM) {
                    when (target) {
                        JobStatus.DONE -> store.handOver(job.id, finishFirst = true)
                        JobStatus.READY -> store.completeWork(job.id)
                        else -> {
                            val fresh = store.job(job.id) ?: job
                            // Only statuses without their own flow are set directly.
                            if (target in Rules.directStatuses && fresh.status != JobStatus.DONE) store.updateJob(fresh.copy(status = target))
                        }
                    }
                    Reply(
                        T("$tag: „${target.title}“.", "$tag: “${target.title}”.", "$tag: «${target.title}»."),
                        suggestions = if (target == JobStatus.DONE && due > 0) listOf("${job.plate} ${T("apmokėjo", "paid", "оплатил")} ${Fmt.moneyInput(due)}") else emptyList(),
                    )
                }),
            )
        }

        // Details of the order.
        val doneSteps = job.steps.count { it.isDone }
        val nextStep = job.steps.firstOrNull { !it.isDone }
        val items = mutableListOf(
            jobLine(ctx, job),
            Item(T("Klientas", "Client", "Клиент"), "${job.customerName} · ${job.customerPhone}"),
            Item(T("Laikas", "Time", "Время"), "${Fmt.longDate(job.start)} ${Fmt.time(job.start)}–${Fmt.time(job.end)} · ${Zones.placeLabel(ctx.state.zones, ctx.state.bays, job)}"),
            Item(T("Eiga", "Progress", "Ход работ"), "${(job.progress * 100).roundToInt()} % · $doneSteps/${job.steps.size}${nextStep?.let { " · ${T("toliau", "next", "далее")}: ${it.title}" } ?: ""}"),
        )
        if (ctx.money) items.add(Item(T("Apmokėta", "Paid", "Оплачено"), "${Fmt.money(store.paidAmount(job))} / ${priceText(job)}${if (due > 0) " · ${T("liko", "due", "осталось")} ${Fmt.money(due)}" else ""}", if (due > 0) Tone.WARN else Tone.OK))
        if (job.notes.isNotEmpty()) items.add(Item(T("Pastabos", "Notes", "Заметки"), job.notes))
        val next = when (job.status) {
            JobStatus.SCHEDULED -> T("priimtas", "checked in", "принят")
            JobStatus.CHECKED_IN, JobStatus.PENDING -> T("į darbą", "in progress", "в работу")
            JobStatus.IN_PROGRESS -> T("paruošta", "ready", "готово")
            JobStatus.READY -> T("atiduota", "handed over", "выдан")
            JobStatus.DONE -> T("išrašyk sąskaitą", "issue invoice", "выставь счёт")
        }
        val chips = mutableListOf("${job.plate} $next")
        if (due > 0) chips.add("${job.plate} ${T("apmokėjo", "paid", "оплатил")} ${Fmt.moneyInput(due)}")
        return Reply("$tag:", items, actions = listOf(openJobAction(ctx, job)), suggestions = chips)
    }

    /* ------------------------------------------------------------ system */

    private fun sectionTitle(id: String) = when (id) {
        "today" -> T("Šiandien", "Today", "Сегодня"); "orders" -> T("Užsakymai", "Orders", "Заказы"); "clients" -> T("Klientai", "Clients", "Клиенты")
        "team" -> T("Komanda", "Team", "Команда"); "studio" -> T("Studija", "Studio", "Студия"); "inventory" -> T("Sandėlis", "Stock", "Склад")
        "prices" -> T("Paslaugų kainoraštis", "Service prices", "Прайс услуг"); "requisites" -> T("Studijos rekvizitai", "Studio details", "Реквизиты студии")
        "sync" -> T("Sinchronizavimas", "Sync", "Синхронизация"); "appearance" -> T("Išvaizda", "Appearance", "Оформление")
        "staff" -> T("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"); "permissions" -> T("Rolių teisės", "Role permissions", "Права ролей")
        "account" -> T("Paskyra", "Account", "Аккаунт"); "reports" -> T("Ataskaitos", "Reports", "Отчёты"); "payments" -> T("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты")
        "compliance" -> T("Atitiktis", "Compliance", "Соответствие"); "requests" -> T("Duomenų prašymai", "Data requests", "Обращения по данным")
        "security" -> T("Saugumo centras", "Security centre", "Центр безопасности"); "sessions" -> T("Aktyvios sesijos", "Active sessions", "Активные сессии")
        "notifications" -> T("Pranešimai", "Notifications", "Уведомления"); "audit" -> T("Veiksmų žurnalas", "Audit journal", "Журнал действий")
        "integrations" -> T("Integracijos", "Integrations", "Интеграции"); "system" -> T("Sistemos būklė", "System health", "Состояние системы")
        "support" -> T("Pagalba", "Support", "Поддержка"); else -> id
    }

    private fun openSection(ctx: Context, section: String?): Reply {
        if (section == null) return Reply(T("Kurią skiltį atidaryti?", "Which section should I open?", "Какой раздел открыть?"), suggestions = listOf(T("Atidaryk sandėlį", "Open warehouse", "Открой склад"), T("Atidaryk ataskaitas", "Open reports", "Открой отчёты"), T("Atidaryk užsakymus", "Open orders", "Открой заказы")))
        if (!ctx.navigate(section)) return deny()
        val title = sectionTitle(section)
        return Reply(T("Atidarau: $title.", "Opening: $title.", "Открываю: $title."))
    }

    private fun shift(ctx: Context, start: Boolean): Reply {
        val store = ctx.store
        val time = Fmt.duration(store.shiftSeconds())
        if (start && store.isOnShift()) return Reply(T("Pamaina jau vyksta: $time.", "Your shift is already running: $time.", "Смена уже идёт: $time."))
        if (!start && !store.isOnShift()) return Reply(T("Pamaina nepradėta.", "No shift is running.", "Смена не начата."))
        return Reply(
            if (start) T("Pradėti pamainą?", "Start your shift?", "Начать смену?") else T("Baigti pamainą ($time)?", "End your shift ($time)?", "Закончить смену ($time)?"),
            actions = listOf(Action(if (start) T("Pradėti", "Start", "Начать") else T("Baigti", "End", "Закончить"), Kind.CONFIRM) {
                if (start) store.startShift() else store.endShift()
                Reply(if (start) T("Pamaina pradėta.", "Shift started.", "Смена начата.") else T("Pamaina baigta.", "Shift ended.", "Смена закончена."))
            }),
        )
    }

    private fun sync(ctx: Context): Reply {
        if (ctx.store.syncConfig.value == null) return Reply(T("Įrenginys nesusietas su studija — sinchronizuoti nėra su kuo.", "This device is not linked to the studio — nothing to sync with.", "Устройство не привязано к студии — синхронизировать не с чем."))
        ctx.store.syncNow()
        return Reply(T("Sinchronizuoju su kitais įrenginiais…", "Syncing with the other devices…", "Синхронизирую с другими устройствами…"))
    }

    private fun language(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        val target = when (parsed.language) { "lt" -> AppLanguage.LT; "en" -> AppLanguage.EN; "ru" -> AppLanguage.RU; else -> null }
            ?: return Reply(T("Kokia kalba? Lietuvių, anglų ar rusų.", "Which language? Lithuanian, English or Russian.", "Какой язык? Литовский, английский или русский."), suggestions = listOf("Kalba lietuvių", "Language English", "Язык русский"))
        ctx.store.setLanguage(target)
        return Reply(when (target) { AppLanguage.LT -> "Kalba pakeista į lietuvių."; AppLanguage.EN -> "Language switched to English."; AppLanguage.RU -> "Язык переключён на русский." })
    }

    private fun theme(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        val (target, title) = when (parsed.theme) {
            "light" -> AppAppearance.LIGHT to T("šviesi", "light", "светлая")
            "dark" -> AppAppearance.DARK to T("tamsi", "dark", "тёмная")
            "system" -> AppAppearance.SYSTEM to T("pagal sistemą", "system", "системная")
            "hybrid" -> return Reply(T("Pusiau tamsi tema yra kompiuterio versijoje. Telefone galima šviesi, tamsi arba pagal sistemą.", "The half-dark theme is on the computer version. On the phone choose light, dark or system.", "Полутёмная тема есть в версии для компьютера. На телефоне — светлая, тёмная или системная."))
            else -> return Reply(T("Kokia tema? Šviesi, tamsi ar pagal sistemą.", "Which theme? Light, dark or system.", "Какая тема? Светлая, тёмная или системная."))
        }
        ctx.store.setAppearance(target)
        return Reply(T("Tema: $title.", "Theme: $title.", "Тема: $title."))
    }

    private fun lock(ctx: Context) = Reply(
        T("Užrakinti programėlę? Atrakinti reikės slaptažodžiu.", "Lock the app? You will need your password to unlock.", "Заблокировать приложение? Для разблокировки понадобится пароль."),
        actions = listOf(Action(T("Užrakinti", "Lock", "Заблокировать"), Kind.CONFIRM) { ctx.store.setLocked(true); Reply(T("Užrakinta.", "Locked.", "Заблокировано.")) }),
    )

    /* ============================================================ dispatcher */

    fun welcome(ctx: Context): Reply = SenisCore.greet(ctx, ctx.now)

    fun welcome(state: StudioState): Reply {
        val name = state.account?.let { ", ${firstName(it.fullName)}" } ?: ""
        return Reply(
            T(
                "Labas$name! Esu studijos agentas: atsakysiu apie dieną, užsakymus, klientus, pinigus ir sandėlį — ir atliksiu darbus už jus. Parašykite, ką reikia.",
                "Hi$name! I'm the studio agent: I can answer about the day, orders, clients, money and stock — and do the work for you. Tell me what you need.",
                "Привет$name! Я агент студии: отвечу про день, заказы, клиентов, деньги и склад — и выполню работу за вас. Напишите, что нужно.",
            ),
            suggestions = suggest(),
        )
    }

    /** Commands that are never about one specific car, even when a plate appears. */
    private val COMMANDS = setOf(
        "booking", "newClient", "addLead", "receipt", "supplierOrder", "openSection", "shiftStart", "shiftEnd", "sync", "language", "theme", "lock", "report",
        "task", "taskDone", "reminders", "remind", "recall", "remember", "decision", "forget", "biggestProblem", "recommend", "workload", "efficiency", "expenses", "approval", "history",
    )
    private val PROBLEM_INTENTS = setOf("problems", "overdue", "biggestProblem", "approval")

    /** Order verbs that only ever mean "do this to the car we're talking about". */
    private val ORDER_ONLY = setOf("payment", "note", "assign", "invoice", "reopen")

    /** Commands whose free text may contain "ir" / "and" — never split. */
    private val FREE_TEXT = setOf("booking", "newClient", "addLead", "task", "remind", "remember", "decision", "forget", "receipt")
    private val SPLIT = Regex("""\s*(?:[;?!]+|\.(?=\s)|\s(?:ir|bei|taip pat|and|also|и|а также|plius)\s)\s*""", RegexOption.IGNORE_CASE)

    /** "ABC123 paruošta ir apmokėjo 100 kortele", "Kas negerai? Kas vėluoja?" — several requests in one message. */
    private fun compoundParts(ctx: Context, text: String, parsed: AssistantNlu.Parsed): List<String>? {
        if (parsed.intent != null && parsed.intent in FREE_TEXT && parsed.intentScore >= 2) return null
        val parts = text.split(SPLIT).map { it.trim() }.filter { it.length > 1 }
        if (parts.size < 2 || parts.size > 4) return null
        val data = nluData(ctx.state)
        val meaningful = parts.all { part ->
            val p = AssistantNlu.understand(part, data, ctx.now)
            (p.intent != null && p.intentScore >= 1 && p.intent !in setOf("greet", "thanks")) || p.plate != null || p.status != null || p.verb != null
        }
        return if (meaningful) parts else null
    }

    private fun merge(replies: List<Reply>): Reply {
        val first = replies.first()
        val items = first.items.toMutableList()
        for (reply in replies.drop(1)) {
            items.add(Item(reply.text, tone = Tone.ACCENT))
            items.addAll(reply.items)
        }
        return Reply(
            first.text,
            items,
            replies.flatMap { it.actions },
            replies.last().suggestions,
            replies.flatMap { it.supplierOrders },
            plain = replies.any { it.plain },
        )
    }

    private val LT_WORDS = setOf("kas", "kiek", "kaip", "kokia", "koks", "kokie", "kur", "kada", "ar", "yra", "man", "mano", "dabar", "siandien", "rytoj", "vakar", "labas", "aciu", "primink", "parodyk", "sukurk", "seni", "ka", "nera", "dirba", "darbai", "uzsakymai", "noriu", "reikia")
    private val EN_WORDS = setOf("what", "whats", "how", "who", "when", "where", "which", "why", "show", "today", "tomorrow", "is", "are", "the", "my", "please", "can", "do", "does", "many", "much", "date", "time", "working", "people", "orders", "order", "hello", "hi", "thanks", "thank", "you", "me", "need", "create", "add", "open", "it", "there", "any")

    /** Senis answers in the language the question was asked in; unclear text keeps the app language. */
    fun replyLanguage(text: String, current: AppLanguage): AppLanguage {
        if (text.any { it in '\u0400'..'\u04FF' }) return AppLanguage.RU
        if (text.lowercase().any { it in "ąčęėįšųūž" }) return AppLanguage.LT
        val words = text.lowercase().split(Regex("[^a-z']+")).filter { it.isNotEmpty() }
        val lt = words.count { it in LT_WORDS }
        val en = words.count { it in EN_WORDS }
        return when { en > lt -> AppLanguage.EN; lt > en -> AppLanguage.LT; else -> current }
    }

    fun answer(ctx: Context, raw: String): Reply {
        val previous = L10n.language
        val parsed = AssistantNlu.understand(raw.trim(), nluData(ctx.state), ctx.now)
        if (parsed.intent == "language") return answerIn(ctx, raw)
        L10n.language = replyLanguage(raw, previous)
        try {
            return answerIn(ctx, raw)
        } finally {
            L10n.language = previous
        }
    }

    private fun answerIn(ctx: Context, raw: String): Reply {
        val text = raw.trim()
        if (text.isEmpty()) return help()
        val parsed = AssistantNlu.understand(text, nluData(ctx.state), ctx.now)
        val mode = SenisCore.modeOf(parsed)
        val parts = if (mode == SenisCore.Mode.SERIOUS || mode == SenisCore.Mode.URGENT) null else compoundParts(ctx, text, parsed)
        if (parts != null) {
            val replies = parts.map { part -> dispatch(ctx, part, AssistantNlu.understand(part, nluData(ctx.state), ctx.now), mode) }
            val merged = SenisCore.watch(ctx, ctx.now, merge(replies), mode)
            return SenisCore.voiceActions(ctx, mode, SenisCore.voice(ctx, mode, merged))
        }
        val reply = SenisCore.watch(ctx, ctx.now, dispatch(ctx, text, parsed, mode), mode)
        val beat = if (parsed.intent in PROBLEM_INTENTS && reply.items.isNotEmpty()) SenisCore.Beat.PROBLEM else null
        return SenisCore.voiceActions(ctx, mode, SenisCore.voice(ctx, mode, reply, beat))
    }

    private val NO_GUESS = setOf("greet", "thanks", "vague", "help", "whoAreYou", "howAreYou", "dateTime")

    /**
     * Intents whose words look like what was typed, with a looser match than the
     * understanding itself (two typos, or the same first four letters). Only used to
     * suggest — never to act.
     */
    fun nearIntents(tokens: List<String>): List<String> {
        val scores = mutableListOf<Pair<String, Int>>()
        for ((key, entries) in AssistantLexicon.intents) {
            if (key in NO_GUESS) continue
            var score = 0
            for (entry in entries) {
                for (word in entry.removePrefix("!").removeSuffix("$").split(" ")) {
                    if (word.length < 4) continue
                    if (tokens.any { token -> token.length >= 4 && (token.take(4) == word.take(4) || (token.length >= 5 && word.length >= 5 && AssistantNlu.osa(token.take(word.length), word) <= 2)) }) score++
                }
            }
            if (score > 0) scores.add(key to score)
        }
        return scores.sortedByDescending { it.second }.map { it.first }
    }

    /** "Did you mean …?" — the closest things Senis can do, from the words he did recognise. */
    private fun didYouMean(parsed: AssistantNlu.Parsed): List<String> {
        val lang = when (L10n.language) { AppLanguage.EN -> 1; AppLanguage.RU -> 2; else -> 0 }
        val byIntent = AssistantLexicon.examples.associate { it.first to it.second[lang] }
        val out = mutableListOf<String>()
        for (key in parsed.ranking + nearIntents(parsed.tokens)) {
            val phrase = byIntent[key] ?: continue
            if (phrase !in out) out.add(phrase)
            if (out.size == 3) break
        }
        return out
    }

    private fun dispatch(ctx: Context, text: String, parsed: AssistantNlu.Parsed, mode: SenisCore.Mode): Reply {
        val store = ctx.store
        val state = ctx.state
        val now = ctx.now
        val intent = parsed.intent

        // 1. Explicit commands.
        if (intent != null && intent in COMMANDS && parsed.intentScore >= 2 && !(intent == "taskDone" && (parsed.plate != null || parsed.question))) {
            when (intent) {
                "booking" -> return booking(ctx, parsed, now)
                "newClient" -> return newClient(ctx, parsed)
                "addLead" -> return addLead(ctx, parsed, now)
                "receipt" -> return receipt(ctx, parsed)
                "supplierOrder" -> return supplierOrder(ctx)
                "openSection" -> return openSection(ctx, parsed.section)
                "shiftStart" -> return shift(ctx, true)
                "shiftEnd" -> return shift(ctx, false)
                "sync" -> return sync(ctx)
                "language" -> return language(ctx, parsed)
                "theme" -> return theme(ctx, parsed)
                "lock" -> return lock(ctx)
                "report" -> return report(ctx, parsed.period ?: "day", now)
                "task" -> return SenisCore.task(ctx, parsed, mode, now)
                "taskDone" -> return SenisCore.taskDone(ctx, parsed)
                "reminders" -> return SenisCore.reminders(ctx, now)
                "remind" -> return SenisCore.remind(ctx, parsed, now)
                "recall" -> return SenisCore.recall(ctx, parsed, now)
                "remember" -> return SenisCore.remember(ctx, parsed, "note")
                "decision" -> return if (parsed.question) SenisCore.recall(ctx, parsed, now) else SenisCore.remember(ctx, parsed, "decision")
                "forget" -> return SenisCore.forget(ctx, parsed)
                "biggestProblem" -> return SenisCore.biggestProblem(ctx, now)
                "recommend" -> return SenisCore.recommend(ctx, now)
                "workload" -> return SenisCore.workload(ctx, now)
                "efficiency" -> return SenisCore.efficiency(ctx, now)
                "expenses" -> return SenisCore.expenses(ctx, parsed, now)
                "approval" -> return SenisCore.approval(ctx, now)
                "history" -> return SenisCore.history(ctx, parsed)
            }
        }

        // 1b. Serious or urgent matters take over before anything playful.
        if (mode == SenisCore.Mode.SERIOUS) return SenisCore.serious(ctx, parsed)
        if (mode == SenisCore.Mode.URGENT) SenisCore.urgent(ctx, parsed)?.let { return it }

        // 2. One specific car: by plate, or the one we were just talking about.
        parsed.plate?.let { plate ->
            val job = findJobByPlate(ctx, plate)
            if (job != null) return orderActions(ctx, job, parsed)
            return Reply(
                T("Užsakymo su numeriu $plate neradau.", "No order with plate $plate.", "Заказа с номером $plate не нашёл."),
                suggestions = listOf(T("Rezervacija $plate", "Book $plate", "Запись $plate")),
            )
        }
        val contextJob = ctx.session.lastJobID?.let { store.job(it) }
        if (contextJob != null && ((parsed.verb != null && parsed.verb in ORDER_ONLY) || (parsed.status != null && !parsed.question && (parsed.pronoun || parsed.tokens.size <= 3)))) {
            return orderActions(ctx, contextJob, parsed)
        }
        if (AssistantNlu.findVehicle(parsed.raw).isNotEmpty() && (parsed.verb != null || parsed.status != null || parsed.wake || parsed.question || intent == null)) {
            SenisCore.byMake(ctx, parsed)?.let { return it }
        }

        // 3. Questions about the studio.
        when (intent) {
            "focus" -> return SenisCore.focus(ctx, now)
            "problems" -> return SenisCore.problems(ctx, now)
            "overdue" -> return SenisCore.problems(ctx, now, true)
            "unfinished" -> return SenisCore.unfinished(ctx, now)
            "waiting" -> return SenisCore.waiting(ctx)
            "activeOrders" -> return SenisCore.activeOrders(ctx, now)
            "tasks" -> return SenisCore.tasks(ctx, parsed, now)
            "whoAreYou" -> return SenisCore.whoAreYou()
            "dateTime" -> return SenisCore.dateTime(now)
            "howAreYou" -> return SenisCore.howAreYou(ctx, now)
            "vague" -> return SenisCore.vague(ctx)
            // "How are we doing this week/month?" is a report for that period, not today's summary.
            "summary" -> return parsed.period?.takeIf { it != "day" }?.let { report(ctx, it, now) } ?: summary(ctx, now)
            "schedule" -> return schedule(ctx, parsed.dayOffset ?: 0, now)
            "freeSlots" -> return slotsReply(ctx, parsed.dayOffset ?: 0, state.services.getOrNull(parsed.service), now)
            "revenue" -> return revenue(ctx, parsed.period ?: "day", now)
            "debts" -> return debts(ctx)
            "ready" -> return ready(ctx)
            "inStudio" -> return inStudio(ctx)
            "stock" -> return stock(ctx, parsed)
            "team" -> return team(ctx, parsed, now)
            "topServices" -> return topServices(ctx, parsed.period, now)
            "leads" -> return leads(ctx, now)
            "price" -> return priceReply(ctx, parsed)
            "repeat" -> return repeat(ctx, now)
            "client" -> {
                if (!state.can(Permission.CLIENTS_READ)) return deny()
                val matches = findClients(ctx, parsed)
                if (matches.isNotEmpty()) return clientList(ctx, matches)
                ctx.session.lastCustomerID?.let { id -> store.customer(id)?.let { return clientProfile(ctx, it) } }
                val count = state.customers.size
                return Reply(T("Kurį klientą? Bazėje: $count. Parašykite vardą, pavardę ar telefoną.", "Which client? $count in the database. Type a name or phone.", "Какого клиента? В базе: $count. Напишите имя или телефон."))
            }
            "help" -> return help()
            "greet" -> return SenisCore.greet(ctx, now)
            "thanks" -> return Reply(T("Visada prašom! Ką dar padaryti?", "Any time! What else can I do?", "Всегда пожалуйста! Что ещё сделать?"), suggestions = suggest())
            "booking" -> return booking(ctx, parsed, now)
            "newClient" -> return newClient(ctx, parsed)
            "addLead" -> return addLead(ctx, parsed, now)
            "receipt" -> return receipt(ctx, parsed)
            "supplierOrder" -> return supplierOrder(ctx)
            "report" -> return report(ctx, parsed.period ?: "day", now)
            "openSection" -> return openSection(ctx, parsed.section)
            "theme" -> return theme(ctx, parsed)
            "language" -> return language(ctx, parsed)
        }

        // 4. Something the sentence names: a client, a phone, a service, an item, a person.
        if (state.can(Permission.CLIENTS_READ)) {
            val matches = findClients(ctx, parsed)
            if (matches.isNotEmpty()) return clientList(ctx, matches)
        }
        parsed.phone?.let { phone ->
            return Reply(
                T("Kliento su telefonu $phone neradau.", "No client with phone $phone.", "Клиента с телефоном $phone не нашёл."),
                suggestions = listOf(T("Naujas klientas … $phone", "New client … $phone", "Новый клиент … $phone"), T("Nauja užklausa … $phone", "New lead … $phone", "Новая заявка … $phone")),
            )
        }
        if (parsed.service >= 0) return priceReply(ctx, parsed)
        if (parsed.item >= 0) return stock(ctx, parsed)
        if (parsed.staff >= 0) return team(ctx, parsed, now)
        if (parsed.section != null && parsed.tokens.size <= 2) return openSection(ctx, parsed.section)

        // 5. Plain search across orders and clients.
        val direct = store.search(text)
        val hits = (if (direct.isNotEmpty()) direct else parsed.tokens.filter { it.length >= 3 }.flatMap { store.search(it) }).distinctBy { it.id }
        if (hits.isNotEmpty()) {
            return Reply(
                T("Radau: ${hits.size}.", "Found ${hits.size}.", "Найдено: ${hits.size}."),
                hits.take(8).map { Item(it.title, it.subtitle, jobID = if (it.isJob) it.id else null) },
            )
        }

        // 6. Not sure — say so, never guess; offer the closest things he can do.
        val guesses = didYouMean(parsed)
        if (guesses.isNotEmpty()) {
            return Reply(
                T("Nesu tikras, ką turi omenyje, todėl nieko nedarau. Gal norėjai:", "I'm not sure what you mean, so I haven't done anything. Did you mean:", "Не уверен, что ты имеешь в виду, поэтому ничего не делаю. Может быть:"),
                suggestions = guesses + T("Ką moki?", "What can you do?", "Что умеешь?"),
                plain = true,
                unknown = true,
            )
        }
        return Reply(
            plain = true,
            unknown = true,
            text =
            T("Nesu tikras, ką turite omenyje, todėl nieko nedarau. Pabandykite kitaip arba pasirinkite:", "I'm not sure what you mean, so I haven't done anything. Try rephrasing or pick one:", "Не уверен, что вы имеете в виду, поэтому ничего не делаю. Переформулируйте или выберите:"),
            suggestions = suggest() + T("Ką moki?", "What can you do?", "Что умеешь?"),
        )
    }
}
