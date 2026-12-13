package com.rork.uniquedetailingopsandroid.data

import com.rork.uniquedetailingopsandroid.data.AssistantEngine.Action
import com.rork.uniquedetailingopsandroid.data.AssistantEngine.Context
import com.rork.uniquedetailingopsandroid.data.AssistantEngine.Item
import com.rork.uniquedetailingopsandroid.data.AssistantEngine.Kind
import com.rork.uniquedetailingopsandroid.data.AssistantEngine.Reply
import com.rork.uniquedetailingopsandroid.data.AssistantEngine.Tone
import java.util.Calendar
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * SENIS — the studio's digital colleague.
 *
 * Voice and character, the company guard (problem detection), memory (notes,
 * decisions, conversation), tasks and reminders, order history, analytics and
 * next-phase recommendations — all computed from the studio's own data on the
 * device. Same logic as the web (senis.ts) and iOS (SenisCore.swift). When data
 * is not there, Senis says so: it never invents facts or claims undone work.
 */
object SenisCore {

    private fun T(lt: String, en: String, ru: String) = L10n.t(lt, en, ru)
    private const val HOUR = 3_600_000L
    private const val DAY = 86_400_000L

    /* ============================================================ voice */

    enum class Mode { CASUAL, WORK, SERIOUS, URGENT }
    enum class Beat { FOUND, ACTION, DONE, PROBLEM }

    fun modeOf(parsed: AssistantNlu.Parsed): Mode = when {
        parsed.tone == "urgent" -> Mode.URGENT
        parsed.tone == "serious" -> Mode.SERIOUS
        parsed.tone == "casual" || parsed.wake -> Mode.CASUAL
        else -> Mode.WORK
    }

    private fun beats(beat: Beat): List<String> = when (beat) {
        Beat.FOUND -> listOf(
            T("Va, radau.", "Here we go.", "Вот, нашёл."),
            T("Žiūrim.", "Let's see.", "Смотрим."),
            T("Nu, štai.", "Right, here it is.", "Так, вот."),
            T("Aišku, pagaunu.", "Got it.", "Понял."),
            T("Pažiūrėjau, seni.", "Checked it.", "Глянул."),
        )
        Beat.ACTION -> listOf(
            T("Gerai, sutvarkom.", "Sure, let's do it.", "Хорошо, сделаем."),
            T("Aišku, darom.", "On it.", "Понял, делаем."),
            T("Gerai, šitą pasiimu.", "I'll take this one.", "Беру на себя."),
            T("Padarysim, senuk.", "Consider it handled.", "Сделаем."),
        )
        Beat.DONE -> listOf(
            T("Geras, padaryta.", "Done.", "Готово."),
            T("Padaryta.", "All done.", "Сделано."),
            T("Viskas savo vietose.", "Everything's in place.", "Всё на месте."),
            T("Sutvarkyta.", "Sorted.", "Готово, всё в порядке."),
        )
        Beat.PROBLEM -> listOf(
            T("Čia jau turim ką veikti.", "Heads up.", "Тут есть над чем поработать."),
            T("Palauk, čia keli dalykai nesueina.", "Hold on, a few things don't add up.", "Погоди, тут кое-что не сходится."),
            T("Šitą verta pasitikrinti.", "Worth a look.", "Стоит проверить."),
        )
    }

    /** Adds Senis's own voice to a casual reply — never to serious, urgent or plain ones. */
    fun voice(ctx: Context, mode: Mode, reply: Reply, beat: Beat? = null): Reply {
        ctx.session.turn += 1
        if (reply.plain || mode != Mode.CASUAL) return reply
        val kind = beat ?: if (reply.actions.any { it.kind == Kind.CONFIRM }) Beat.ACTION else Beat.FOUND
        if (ctx.session.turn % 4 == 0) return reply
        val bank = beats(kind)
        return reply.copy(text = "${bank[ctx.session.turn % bank.size]} ${reply.text}")
    }

    /** Wraps confirm actions so the result also speaks in Senis's voice. */
    fun voiceActions(ctx: Context, mode: Mode, reply: Reply): Reply {
        if (reply.actions.isEmpty()) return reply
        return reply.copy(actions = reply.actions.map { action ->
            if (action.kind != Kind.CONFIRM) action else Action(action.label, action.kind) { action.run()?.let { voice(ctx, mode, it, Beat.DONE) } }
        })
    }

    private fun timeOfDay(now: Long): String {
        val hour = Calendar.getInstance().apply { timeInMillis = now }.get(Calendar.HOUR_OF_DAY)
        return when {
            hour < 11 -> T("Labas rytas", "Good morning", "Доброе утро")
            hour < 18 -> T("Laba diena", "Good afternoon", "Добрый день")
            else -> T("Labas vakaras", "Good evening", "Добрый вечер")
        }
    }

    /* ============================================================ records */

    private fun myName(ctx: Context) = ctx.state.account?.fullName ?: ""
    private fun myID(ctx: Context) = ctx.state.account?.id ?: ""

    fun newRecord(ctx: Context, kind: String, text: String) = SenisRecord(kind = kind, text = text, createdBy = myName(ctx), createdByID = myID(ctx))

    private fun openOf(ctx: Context, vararg kinds: String) = ctx.state.senis.filter { it.kind in kinds && it.status == "open" }

    private fun mine(ctx: Context, record: SenisRecord) = if (record.assignee.isNotEmpty()) record.assignee == myName(ctx) else record.createdByID == myID(ctx)

    private fun whenText(at: Long?): String {
        if (at == null) return T("be termino", "no deadline", "без срока")
        val diff = ((Fmt.startOfDay(at) - Fmt.startOfDay()) / DAY.toDouble()).roundToInt()
        val day = when (diff) {
            0 -> T("šiandien", "today", "сегодня")
            1 -> T("rytoj", "tomorrow", "завтра")
            -1 -> T("vakar", "yesterday", "вчера")
            else -> Fmt.longDate(at)
        }
        return "$day ${Fmt.time(at)}"
    }

    private fun priorityTitle(priority: String) = when (priority) {
        "critical" -> T("kritinė", "critical", "критично")
        "high" -> T("svarbi", "high", "важно")
        "low" -> T("žema", "low", "низко")
        else -> T("įprasta", "normal", "обычно")
    }

    private fun linkJob(ctx: Context, parsed: AssistantNlu.Parsed): Job? =
        parsed.plate?.let { plate -> ctx.state.jobs.firstOrNull { AssistantEngine.normPlate(it.plate) == plate } }

    private fun staffNames(ctx: Context) = ctx.state.staff.map { it.fullName }

    /* ============================================================ guard */

    data class Issue(
        val key: String,
        val severity: String,
        val title: String,
        val why: String,
        val who: String,
        val fix: String,
        val jobID: String? = null,
        val chip: String? = null,
        val manager: Boolean = false,
        val late: Boolean = false,
    )

    private fun rank(severity: String) = when (severity) { "critical" -> 0; "high" -> 1; "normal" -> 2; else -> 3 }

    private fun lastEventAt(job: Job): Long = job.history.maxOfOrNull { it.date } ?: job.start

    private fun isInStudio(status: JobStatus) = status == JobStatus.CHECKED_IN || status == JobStatus.PENDING || status == JobStatus.IN_PROGRESS

    /** Everything in the studio that needs attention, worst first. Facts only. */
    fun scanIssues(ctx: Context, now: Long): List<Issue> {
        val store = ctx.store
        val state = ctx.state
        val money = ctx.money
        val issues = mutableListOf<Issue>()
        val firstMaster = state.staff.firstOrNull { it.isActive && it.role == StaffRole.MASTER }?.fullName ?: ""
        fun tag(job: Job) = job.plate.ifEmpty { job.vehicle }
        val reception = T("registratūra", "front desk", "ресепшн")
        val manager = T("vadovas", "manager", "руководитель")

        for (job in state.jobs) {
            val inStudio = isInStudio(job.status)
            if (job.status == JobStatus.SCHEDULED && job.start < now - HOUR && job.start > now - 7 * DAY) {
                issues.add(Issue(
                    "noshow:${job.id}", "high",
                    T("${tag(job)} turėjo atvykti ${Fmt.time(job.start)}, bet nepriimtas", "${tag(job)} was due at ${Fmt.time(job.start)} but is not checked in", "${tag(job)} должен был приехать в ${Fmt.time(job.start)}, но не принят"),
                    T("Boksas ir meistras laukia veltui; klientas gal vėluoja arba neatvyko.", "The bay and the master are waiting for nothing; the client may be late or not coming.", "Бокс и мастер простаивают; клиент опаздывает или не приедет."),
                    job.assignedTo.ifEmpty { reception },
                    T("Paskambinti ${job.customerName} (${job.customerPhone}) arba perkelti laiką.", "Call ${job.customerName} (${job.customerPhone}) or move the slot.", "Позвонить ${job.customerName} (${job.customerPhone}) или перенести время."),
                    job.id, "${job.plate} ${T("priimtas", "checked in", "принят")}", late = true,
                ))
            }
            if (inStudio && job.end < now) {
                val hours = ((now - job.end) / HOUR.toDouble()).roundToInt()
                val progress = (job.progress * 100).roundToInt()
                issues.add(Issue(
                    "overrun:${job.id}", if (hours >= 3) "critical" else "high",
                    T("${tag(job)} vėluoja $hours val. (planuota iki ${Fmt.time(job.end)})", "${tag(job)} is $hours h late (planned until ${Fmt.time(job.end)})", "${tag(job)} опаздывает на $hours ч (план до ${Fmt.time(job.end)})"),
                    T("Eiga $progress %. Klientas gali laukti, kitas darbas boksuose stumiasi.", "Progress $progress%. The client may be waiting and the next job slips.", "Готовность $progress %. Клиент может ждать, следующая работа сдвигается."),
                    job.assignedTo.ifEmpty { "—" },
                    T("Patikrinti, kas stabdo, ir informuoti klientą apie naują laiką.", "Find what is blocking it and tell the client the new time.", "Выяснить, что тормозит, и сообщить клиенту новое время."),
                    job.id, job.plate, late = true,
                ))
            } else if (inStudio && lastEventAt(job) < now - 2 * DAY) {
                val days = ((now - lastEventAt(job)) / DAY.toDouble()).roundToInt()
                issues.add(Issue(
                    "stalled:${job.id}", "normal",
                    T("${tag(job)} nejuda jau $days d.", "${tag(job)} hasn't moved for $days days", "${tag(job)} не двигается $days дн."),
                    T("Atsakingas priskirtas, bet būsena nesikeičia — darbas gali pasimesti.", "Someone is assigned, but nothing changes — the job may get lost.", "Ответственный есть, но статус не меняется — работа может потеряться."),
                    job.assignedTo.ifEmpty { "—" },
                    T("Pasitikrinti su meistru ir atnaujinti būseną.", "Check with the master and update the status.", "Уточнить у мастера и обновить статус."),
                    job.id, job.plate,
                ))
            }
            val readySince = max(job.end, lastEventAt(job))
            if (job.status == JobStatus.READY && readySince < now - 2 * DAY) {
                val days = ((now - readySince) / DAY.toDouble()).roundToInt()
                issues.add(Issue(
                    "pickup:${job.id}", "normal",
                    T("${tag(job)} paruoštas, bet neatsiimtas $days d.", "${tag(job)} has been ready for $days days", "${tag(job)} готов уже $days дн."),
                    T("Užima vietą studijoje; mokėjimas dar nepaimtas.", "It takes space in the studio and the payment is still open.", "Занимает место в студии; оплата не получена."),
                    reception,
                    T("Priminti ${job.customerName} (${job.customerPhone}).", "Remind ${job.customerName} (${job.customerPhone}).", "Напомнить ${job.customerName} (${job.customerPhone})."),
                    job.id, "${job.plate} ${T("atiduota", "handed over", "выдан")}",
                ))
            }
            val due = store.dueAmount(job)
            if (money && job.status == JobStatus.DONE && due > 0) {
                val days = job.completedAt?.let { ((now - it) / DAY.toDouble()).roundToInt() } ?: 0
                val ago = if (days > 0) T(" ($days d.)", " ($days days)", " ($days дн.)") else ""
                issues.add(Issue(
                    "debt:${job.id}", if (days > 7) "high" else "normal",
                    T("${tag(job)}: neapmokėta ${Fmt.money(due)}$ago", "${tag(job)}: ${Fmt.money(due)} unpaid$ago", "${tag(job)}: не оплачено ${Fmt.money(due)}$ago"),
                    T("Automobilis atiduotas, o pinigai negauti.", "The car is handed over but the money isn't in.", "Машина выдана, деньги не получены."),
                    T("registratūra / vadovas", "front desk / manager", "ресепшн / руководитель"),
                    T("Susisiekti su ${job.customerName} (${job.customerPhone}).", "Contact ${job.customerName} (${job.customerPhone}).", "Связаться с ${job.customerName} (${job.customerPhone})."),
                    job.id, "${job.plate} ${T("apmokėjo", "paid", "оплатил")} ${Fmt.moneyInput(due)}", manager = days > 7,
                ))
            }
            if (job.status != JobStatus.DONE && job.assignedTo.isEmpty()) {
                issues.add(Issue(
                    "unassigned:${job.id}", if (job.start - now < DAY) "high" else "normal",
                    T("${tag(job)} neturi atsakingo meistro", "${tag(job)} has no master assigned", "У ${tag(job)} нет ответственного мастера"),
                    T("Niekas neatsakingas — darbas gali nepradėti laiku.", "No one owns it — the work may not start on time.", "Никто не отвечает — работа может не начаться вовремя."),
                    manager, T("Priskirti meistrą.", "Assign a master.", "Назначить мастера."),
                    job.id, if (firstMaster.isNotEmpty()) "${job.plate} ${T("priskirk", "assign to", "назначь")} ${AssistantEngine.firstName(firstMaster)}" else null, manager = true,
                ))
            }
            if (money && (job.status == JobStatus.DONE || job.status == JobStatus.READY) && job.total == 0) {
                issues.add(Issue(
                    "price:${job.id}", "normal",
                    T("${tag(job)}: kaina nenustatyta", "${tag(job)}: no price set", "${tag(job)}: цена не указана"),
                    T("Paslauga „kaina derinama“, bet darbas baigtas — nėra ką apmokėti ir ataskaitos netikslios.", "The service is “price on request” but the work is finished — nothing to charge and reports are off.", "Услуга «цена по договорённости», а работа закончена — нечего оплатить, отчёты неточны."),
                    manager, T("Užsakyme įrašyti sutartą kainą.", "Enter the agreed price on the order.", "Внести согласованную цену в заказ."),
                    job.id, job.plate, manager = true,
                ))
            }
            if (job.status != JobStatus.DONE && (job.customerPhone.isEmpty() || job.plate.isEmpty())) {
                val what = if (job.plate.isEmpty()) T("numerio", "plate", "номера") else T("telefono", "phone", "телефона")
                issues.add(Issue(
                    "data:${job.id}", "low",
                    T("${job.vehicle}: trūksta $what", "${job.vehicle}: missing $what", "${job.vehicle}: нет $what"),
                    T("Be jo sunkiau rasti ir susisiekti.", "Harder to find and to contact.", "Сложнее найти и связаться."),
                    reception, T("Papildyti užsakymą.", "Complete the order.", "Дополнить заказ."), job.id,
                ))
            }
            val allDone = job.steps.isNotEmpty() && job.steps.all { it.isDone }
            if ((job.status == JobStatus.DONE || job.status == JobStatus.READY) && job.steps.any { !it.isDone }) {
                val label = if (job.status == JobStatus.DONE) T("atiduotas", "handed over", "выдан") else T("paruoštas", "ready", "готов")
                issues.add(Issue(
                    "steps:${job.id}", "normal",
                    T("${tag(job)}: „$label“, bet ne visi darbai pažymėti", "${tag(job)} is marked $label but not all steps are ticked", "${tag(job)}: «$label», но не все этапы отмечены"),
                    T("Būsena ir atlikti darbai nesutampa — gal kažkas praleista.", "The status and the checklist disagree — something may have been skipped.", "Статус и чек-лист не совпадают — возможно, что-то пропущено."),
                    job.assignedTo.ifEmpty { "—" },
                    T("Peržiūrėti kontrolinį sąrašą su meistru.", "Review the checklist with the master.", "Проверить чек-лист с мастером."),
                    job.id, job.plate,
                ))
            } else if (job.status == JobStatus.IN_PROGRESS && allDone) {
                issues.add(Issue(
                    "readyable:${job.id}", "low",
                    T("${tag(job)}: visi darbai atlikti, galima žymėti „paruošta“", "${tag(job)}: all steps done — can be marked ready", "${tag(job)}: все этапы выполнены — можно отметить «готово»"),
                    T("Klientas dar negavo žinios, kad automobilis paruoštas.", "The client hasn't been told the car is ready.", "Клиент ещё не знает, что машина готова."),
                    job.assignedTo.ifEmpty { "—" }, T("Pažymėti „paruošta“.", "Mark it ready.", "Отметить «готово»."),
                    job.id, "${job.plate} ${T("paruošta", "ready", "готово")}",
                ))
            }
        }

        state.customers.filter { AssistantEngine.tail(it.phone).length >= 8 }.groupBy { AssistantEngine.tail(it.phone) }.forEach { (phone, list) ->
            if (list.size < 2) return@forEach
            val names = list.joinToString(" / ") { it.fullName }
            issues.add(Issue(
                "dup:$phone", "low",
                T("Dubliuotas klientas: $names", "Duplicate client: $names", "Дубль клиента: $names"),
                T("Tas pats telefonas dviejose kortelėse — istorija išsiskaido.", "One phone on two cards — the history gets split.", "Один телефон в двух карточках — история разрывается."),
                reception, T("Palikti vieną kortelę, kitą sutvarkyti.", "Keep one card and tidy up the other.", "Оставить одну карточку."),
            ))
        }

        for (lead in store.openLeads()) {
            val at = lead.callbackAt ?: continue
            if (at >= now) continue
            val hours = ((now - at) / HOUR.toDouble()).roundToInt()
            issues.add(Issue(
                "lead:${lead.id}", if (hours > 24) "high" else "normal",
                T("Neperskambinta: ${lead.fullName} (${lead.phone})", "Call-back missed: ${lead.fullName} (${lead.phone})", "Не перезвонили: ${lead.fullName} (${lead.phone})"),
                T("Vėluojam $hours val. — klientas gali nueiti pas kitus.", "$hours h late — the client may go elsewhere.", "Опаздываем на $hours ч — клиент может уйти к другим."),
                reception, T("Paskambinti ir užregistruoti rezervaciją.", "Call and book them in.", "Позвонить и записать."),
                chip = T("Kam perskambinti?", "Who to call back?", "Кому перезвонить?"), late = true,
            ))
        }

        if (state.can(Permission.INVENTORY_READ)) {
            for (item in store.lowStockItems()) {
                val q = Fmt.quantity(item.quantity, item.unit)
                issues.add(Issue(
                    "stock:${item.id}", if (item.quantity <= 0) "high" else "normal",
                    T("Baigiasi: ${item.name} ($q)", "Running low: ${item.name} ($q)", "Заканчивается: ${item.name} ($q)"),
                    T("Gali sustoti darbai, kuriems reikia šios medžiagos.", "Jobs that need it may stall.", "Работы с этим материалом могут встать."),
                    T("sandėlis / vadovas", "warehouse / manager", "склад / руководитель"),
                    if (item.supplierEmail.isNotEmpty()) T("Paruošti užsakymą tiekėjui.", "Prepare a supplier order.", "Подготовить заказ поставщику.") else T("Įrašyti tiekėjo el. paštą ir užsakyti.", "Add the supplier's e-mail and order.", "Указать почту поставщика и заказать."),
                    chip = T("Užsakyk iš tiekėjų", "Order from suppliers", "Закажи у поставщиков"),
                ))
            }
        }

        val sync = store.syncStatus.value
        if (store.syncConfig.value == null) {
            issues.add(Issue(
                "sync:off", "normal",
                T("Įrenginys nesusietas su studija", "This device is not linked to the studio", "Устройство не привязано к студии"),
                T("Kiti įrenginiai nemato čia daromų pakeitimų.", "Other devices don't see the changes made here.", "Другие устройства не видят изменений отсюда."),
                manager, T("Studija → Sinchronizavimas → susieti.", "Studio → Sync → link.", "Студия → Синхронизация → привязать."),
            ))
        } else if (sync.phase == SyncPhase.ERROR) {
            issues.add(Issue(
                "sync:error", "high",
                T("Sinchronizavimas nepavyksta", "Sync is failing", "Синхронизация не проходит"),
                sync.lastError ?: T("Pakeitimai nepasiekia kitų įrenginių.", "Changes don't reach the other devices.", "Изменения не доходят до других устройств."),
                manager, T("Patikrinti ryšį; Studija → Sinchronizavimas → Sinchronizuoti dabar.", "Check the connection; Studio → Sync → Sync now.", "Проверить связь; Студия → Синхронизация → Синхронизировать."),
                chip = T("Sinchronizuok", "Sync", "Синхронизируй"),
            ))
        } else if (sync.phase == SyncPhase.OFFLINE) {
            issues.add(Issue(
                "sync:offline", "normal",
                T("Nėra ryšio — laukia ${sync.pending} pakeitimų", "Offline — ${sync.pending} changes waiting", "Нет связи — ждут ${sync.pending} изменений"),
                T("Dirbam su paskutiniais turimais duomenimis; išsiųsiu, kai atsiras ryšys.", "Working from the last data on this device; will send when back online.", "Работаем с последними данными; отправлю, когда появится связь."),
                "—", T("Nieko daryti nereikia — susinchronizuos automatiškai.", "Nothing to do — it will sync by itself.", "Ничего делать не нужно — синхронизируется само."),
            ))
        }

        for (record in openOf(ctx, "task", "reminder")) {
            val due = record.dueAt ?: continue
            if (due >= now) continue
            if (record.kind == "reminder" && !mine(ctx, record)) continue
            val isTask = record.kind == "task"
            issues.add(Issue(
                "due:${record.id}", if (isTask) (if (record.priority == "critical") "critical" else "high") else "normal",
                if (isTask) T("Užduotis vėluoja: ${record.text}", "Task overdue: ${record.text}", "Задача просрочена: ${record.text}") else T("Priminimas: ${record.text}", "Reminder: ${record.text}", "Напоминание: ${record.text}"),
                T("Terminas buvo ${whenText(due)}.", "It was due ${whenText(due)}.", "Срок был ${whenText(due)}."),
                record.assignee.ifEmpty { record.createdBy.ifEmpty { "—" } },
                T("Atlikti arba perkelti terminą.", "Do it or move the deadline.", "Выполнить или перенести срок."), late = true,
            ))
        }
        for (record in openOf(ctx, "issue")) {
            issues.add(Issue(
                "issue:${record.id}", record.priority,
                T("Užregistruota problema: ${record.text}", "Logged issue: ${record.text}", "Зарегистрированная проблема: ${record.text}"),
                T("Užregistravo ${record.createdBy}, ${whenText(record.createdAt)}.", "Logged by ${record.createdBy}, ${whenText(record.createdAt)}.", "Зарегистрировал ${record.createdBy}, ${whenText(record.createdAt)}."),
                record.assignee.ifEmpty { manager },
                T("Išsiaiškinti ir uždaryti.", "Investigate and close.", "Разобраться и закрыть."),
                record.jobID, manager = true,
            ))
        }
        return issues.sortedBy { rank(it.severity) }
    }

    private fun issueItem(issue: Issue) = Item(
        issue.title,
        "${issue.why} ${T("Atsakingas", "Owner", "Ответственный")}: ${issue.who}. ${issue.fix}",
        if (issue.severity == "critical" || issue.severity == "high") Tone.WARN else Tone.ACCENT,
        issue.jobID,
    )

    private fun importantCount(issues: List<Issue>) = issues.count { it.severity == "critical" || it.severity == "high" }

    /** Number shown on Senis's button: things that need attention now. */
    fun attentionCount(ctx: Context, now: Long): Int = importantCount(scanIssues(ctx, now))

    fun problems(ctx: Context, now: Long, onlyLate: Boolean = false): Reply {
        val all = scanIssues(ctx, now).filter { !onlyLate || it.late }
        if (all.isEmpty()) {
            return Reply(if (onlyLate) T("Vėluojančių darbų nėra — viskas laiku.", "Nothing is late — all on time.", "Просрочек нет — всё вовремя.") else T("Viskas savo vietose — problemų nematau.", "All in order — I don't see any problems.", "Всё на своих местах — проблем не вижу."))
        }
        val important = importantCount(all)
        val text = if (onlyLate) T("Vėluoja: ${all.size}.", "Late: ${all.size}.", "Просрочено: ${all.size}.")
        else {
            val extra = if (important > 0) T(", iš jų $important svarbūs", ", $important of them important", ", из них важных $important") else ""
            T("Radau ${all.size} dalykų$extra:", "Found ${all.size} things$extra:", "Нашёл ${all.size}$extra:")
        }
        return Reply(text, all.take(10).map { issueItem(it) }, suggestions = all.mapNotNull { it.chip }.distinct().take(3))
    }

    fun biggestProblem(ctx: Context, now: Long): Reply {
        val top = scanIssues(ctx, now).firstOrNull()
            ?: return Reply(T("Didelių problemų šiuo metu nėra. Viskas juda.", "No big problems right now. Things are moving.", "Больших проблем сейчас нет. Всё движется."))
        val whatsWrong = T("Kas negerai?", "What's wrong?", "Что не так?")
        return Reply(
            T("Didžiausias dalykas dabar:", "The biggest thing right now:", "Главное сейчас:"),
            listOf(
                Item(T("Kas nutiko", "What happened", "Что случилось"), top.title, Tone.WARN, top.jobID),
                Item(T("Kodėl svarbu", "Why it matters", "Почему важно"), top.why),
                Item(T("Kas atsakingas", "Who owns it", "Кто отвечает"), top.who),
                Item(T("Ką daryti", "What to do", "Что делать"), top.fix),
                Item(T("Ar galiu sutvarkyti", "Can I fix it", "Могу ли исправить"), top.chip?.let { T("Taip — paspausk „$it“.", "Yes — tap “$it”.", "Да — нажми «$it».") } ?: T("Reikia žmogaus sprendimo.", "Needs a person's decision.", "Нужно решение человека.")),
            ),
            suggestions = listOfNotNull(top.chip, whatsWrong),
        )
    }

    /** "One more thing —" a single line about the most important issue. */
    fun nudge(ctx: Context, now: Long): Item? {
        val top = scanIssues(ctx, now).firstOrNull { it.severity == "critical" || it.severity == "high" } ?: return null
        return Item(T("Dar vienas dalykas", "One more thing", "И ещё"), top.title, Tone.WARN, top.jobID)
    }

    /**
     * "Ką daryti dabar?" — a short, ordered plan built from what is actually
     * happening: urgent issues first, then my due tasks and reminders, cars arriving
     * in the next 3 hours, cars to hand over and call-backs due today.
     */
    fun focus(ctx: Context, now: Long): Reply {
        val store = ctx.store
        val state = ctx.state
        val plan = mutableListOf<Item>()
        val urgentIssues = scanIssues(ctx, now).filter { it.severity == "critical" || it.severity == "high" }
        urgentIssues.take(3).forEach { plan.add(Item(it.title, "${it.fix} ${T("Atsakingas", "Owner", "Ответственный")}: ${it.who}.", Tone.WARN, it.jobID)) }
        val shownDue = urgentIssues.take(3).map { it.key }.toSet()
        val endToday = AssistantEngine.endOfDay(now)
        val due = openOf(ctx, "task", "reminder")
            .filter { mine(ctx, it) && it.dueAt != null && it.dueAt <= endToday && "due:${it.id}" !in shownDue }
            .sortedBy { it.dueAt ?: Long.MAX_VALUE }
        due.take(3).forEach { plan.add(recordLine(it, now).copy(tone = Tone.ACCENT)) }
        val soon = state.jobs.filter { it.status == JobStatus.SCHEDULED && it.start >= now - HOUR && it.start <= now + 3 * HOUR }.sortedBy { it.start }
        soon.take(3).forEach { job ->
            val tag = job.plate.ifEmpty { job.vehicle }
            val at = Fmt.time(job.start)
            plan.add(Item(
                T("$at atvyksta $tag", "$at arriving: $tag", "$at приезжает $tag"),
                "${job.vehicle} · ${job.service} · ${Zones.placeLabel(ctx.state.zones, ctx.state.bays, job)} · ${job.assignedTo.ifEmpty { T("meistras nepriskirtas", "no master yet", "мастер не назначен") }}",
                jobID = job.id,
            ))
        }
        val ready = store.readyJobs()
        if (ready.isNotEmpty()) {
            plan.add(Item(T("Atiduoti klientams: ${ready.size}", "Hand over to clients: ${ready.size}", "Выдать клиентам: ${ready.size}"), ready.take(4).joinToString(", ") { it.plate.ifEmpty { it.vehicle } }, Tone.OK))
        }
        val calls = store.openLeads().filter { val at = it.callbackAt; at != null && at >= now && at <= endToday }
        if (calls.isNotEmpty()) {
            plan.add(Item(T("Perskambinti šiandien: ${calls.size}", "Call back today: ${calls.size}", "Перезвонить сегодня: ${calls.size}"), calls.take(3).joinToString(" · ") { "${Fmt.time(it.callbackAt ?: now)} ${it.fullName}" }))
        }
        if (plan.isEmpty()) {
            return Reply(
                T("Nieko degančio — viskas savo vietose. Galima imtis planinių darbų arba pažiūrėti, ką patobulinti.", "Nothing burning — everything's in place. Time for planned work, or for improvements.", "Ничего не горит — всё на месте. Можно заняться плановой работой или улучшениями."),
                suggestions = listOf(T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"), T("Ką kurti kitam etapui?", "What should we build next?", "Что строить дальше?")),
            )
        }
        val chips = listOfNotNull(urgentIssues.firstOrNull()?.chip, T("Kas negerai?", "What's wrong?", "Что не так?"), T("Mano užduotys", "My tasks", "Мои задачи"))
        return Reply(
            T("Štai nuo ko pradėčiau:", "Here's where I'd start:", "Вот с чего бы я начал:"),
            plan.take(8).mapIndexed { index, item -> item.copy(title = "${index + 1}. ${item.title}") },
            suggestions = chips.take(3),
        )
    }

    /**
     * The guard speaks up on its own: once per conversation for each critical issue,
     * appended to an ordinary reply. Never on serious, urgent or plain replies.
     */
    fun watch(ctx: Context, now: Long, reply: Reply, mode: Mode): Reply {
        if (reply.plain || mode == Mode.SERIOUS || mode == Mode.URGENT) return reply
        val seen = ctx.session.nudged
        val top = scanIssues(ctx, now).firstOrNull { it.severity == "critical" && it.key !in seen } ?: return reply
        seen.add(top.key)
        if (reply.items.any { it.title.contains(top.title) || it.detail.contains(top.title) }) return reply
        return reply.copy(items = reply.items + Item(T("Dar vienas dalykas", "One more thing", "И ещё"), "${top.title}. ${top.fix}", Tone.WARN, top.jobID))
    }

    /* ============================================================ small talk */

    private fun statusLine(ctx: Context, now: Long): String {
        val today = AssistantEngine.jobsOn(ctx, now).size
        val inStudio = ctx.store.jobsInStudio().size
        val attention = importantCount(scanIssues(ctx, now))
        val tail = if (attention > 0) T(", $attention dalykai reikalauja dėmesio", ", $attention need attention", ", $attention требуют внимания") else T(", viskas ramu", ", all calm", ", всё спокойно")
        return T("Šiandien $today užs., studijoje $inStudio$tail.", "$today orders today, $inStudio in the studio$tail.", "Сегодня $today заказ(ов), в студии $inStudio$tail.")
    }

    private fun mainChips() = listOf(T("Ką daryti dabar?", "What should I do now?", "Что делать сейчас?"), T("Dienos santrauka", "Today's summary", "Сводка дня"), T("Kas negerai?", "What's wrong?", "Что не так?"))

    fun greet(ctx: Context, now: Long): Reply {
        val name = ctx.state.account?.let { ", ${AssistantEngine.firstName(it.fullName)}" } ?: ""
        return Reply(
            "${timeOfDay(now)}$name! ${statusLine(ctx, now)} ${T("Ką darom?", "What are we doing?", "Что делаем?")}",
            listOfNotNull(nudge(ctx, now)),
            suggestions = mainChips(),
            plain = true,
        )
    }

    fun howAreYou(ctx: Context, now: Long): Reply {
        val lines = listOf(
            T("Viskas gerai, dirbam.", "All good, working away.", "Всё нормально, работаем."),
            T("Nu, laikausi — studija juda.", "Holding up — the studio's moving.", "Держусь — студия работает."),
            T("Gerai, seni. Sėdžiu ant duomenų.", "Good. Keeping an eye on everything.", "Нормально. Слежу за всем."),
        )
        return Reply("${lines[ctx.session.turn % lines.size]} ${statusLine(ctx, now)}", listOfNotNull(nudge(ctx, now)), suggestions = mainChips().take(2), plain = true)
    }

    private val WD = listOf(
        listOf("sekmadienis", "Sunday", "воскресенье"), listOf("pirmadienis", "Monday", "понедельник"), listOf("antradienis", "Tuesday", "вторник"),
        listOf("trečiadienis", "Wednesday", "среда"), listOf("ketvirtadienis", "Thursday", "четверг"), listOf("penktadienis", "Friday", "пятница"), listOf("šeštadienis", "Saturday", "суббота"),
    )
    private val MON = listOf(
        listOf("sausio", "January", "января"), listOf("vasario", "February", "февраля"), listOf("kovo", "March", "марта"), listOf("balandžio", "April", "апреля"),
        listOf("gegužės", "May", "мая"), listOf("birželio", "June", "июня"), listOf("liepos", "July", "июля"), listOf("rugpjūčio", "August", "августа"),
        listOf("rugsėjo", "September", "сентября"), listOf("spalio", "October", "октября"), listOf("lapkričio", "November", "ноября"), listOf("gruodžio", "December", "декабря"),
    )

    /** "What's the date / time?" — answered straight, no studio summary. */
    fun dateTime(now: Long): Reply {
        val c = Calendar.getInstance().apply { timeInMillis = now }
        val wd = WD[c.get(Calendar.DAY_OF_WEEK) - 1]
        val mo = MON[c.get(Calendar.MONTH)]
        val d = c.get(Calendar.DAY_OF_MONTH)
        val y = c.get(Calendar.YEAR)
        val hm = "%02d:%02d".format(c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE))
        return Reply(
            T("Šiandien ${wd[0]}, $y m. ${mo[0]} $d d. Dabar $hm.", "Today is ${wd[1]}, $d ${mo[1]} $y. It's $hm.", "Сегодня ${wd[2]}, $d ${mo[2]} $y г. Сейчас $hm."),
            suggestions = listOf(T("Dienos santrauka", "Today's summary", "Сводка дня"), T("Ką daryti dabar?", "What now?", "Что делать сейчас?")),
            plain = true,
        )
    }

    fun whoAreYou() = Reply(
        T(
            "Aš — Senis, Unique Motorworks skaitmeninis kolega. Žinau, kas vyksta studijoje: užsakymus, klientus, grafiką, pinigus, sandėlį ir komandą. Pastebiu problemas, primenu, ko nepamiršti, ir atlieku darbus — su tavo patvirtinimu. Veikiu šiame įrenginyje: be interneto AI, be raktų, duomenys niekur neišeina.",
            "I'm Senis, Unique Motorworks' digital colleague. I know what's happening in the studio: orders, clients, schedule, money, stock and the team. I spot problems, remind you of things and do the work — with your confirmation. I run on this device: no internet AI, no keys, nothing leaves the studio.",
            "Я — Сенис, цифровой коллега Unique Motorworks. Знаю, что происходит в студии: заказы, клиенты, расписание, деньги, склад и команда. Замечаю проблемы, напоминаю о важном и делаю работу — с твоего подтверждения. Работаю на этом устройстве: без интернет-ИИ, без ключей, данные никуда не уходят.",
        ),
        suggestions = listOf(T("Ką moki?", "What can you do?", "Что умеешь?"), T("Kas negerai?", "What's wrong?", "Что не так?")),
        plain = true,
    )

    fun vague(ctx: Context): Reply {
        val job = ctx.session.lastJobID?.let { ctx.store.job(it) }
        if (job != null) {
            val tag = job.plate.ifEmpty { job.vehicle }
            return Reply(
                T("Kalbam apie $tag. Ką konkrečiai su juo padaryti?", "We're on $tag. What exactly should I do with it?", "Речь о $tag. Что именно с ним сделать?"),
                suggestions = listOf("${job.plate} ${T("paruošta", "ready", "готово")}", "${job.plate} ${T("pastaba:", "note:", "заметка:")} ", "${job.plate} ${T("istorija", "history", "история")}"),
                plain = true,
            )
        }
        return Reply(
            T("Ką konkrečiai sutvarkyti? Parašyk numerį, klientą ar užduotį — nespėliosiu.", "What exactly should I sort out? Give me a plate, a client or a task — I won't guess.", "Что именно сделать? Напиши номер, клиента или задачу — гадать не буду."),
            suggestions = listOf(T("Kas negerai?", "What's wrong?", "Что не так?"), T("Mano užduotys", "My tasks", "Мои задачи")),
            plain = true,
        )
    }

    /* ============================================================ serious & urgent */

    private fun timeline(job: Job, limit: Int = 6): List<Item> =
        job.history.sortedByDescending { it.date }.take(limit).map {
            Item("${Fmt.historyDate(it.date)} · ${it.title}", "${if (it.detail.isNotEmpty()) "${it.detail} · " else ""}${it.actor.ifEmpty { "—" }}")
        }

    private fun findTarget(ctx: Context, parsed: AssistantNlu.Parsed): Job? {
        linkJob(ctx, parsed)?.let { return it }
        val make = AssistantNlu.findVehicle(parsed.raw).split(" ").firstOrNull().orEmpty()
        if (make.isNotEmpty()) {
            val matches = ctx.state.jobs.filter { it.status != JobStatus.DONE && it.vehicle.lowercase().contains(make.lowercase()) }
            if (matches.size == 1) return matches[0]
        }
        if (parsed.customers.size == 1) {
            ctx.state.customers.getOrNull(parsed.customers[0])?.let { customer ->
                ctx.store.jobsForCustomer(customer.id).maxByOrNull { it.start }?.let { return it }
            }
        }
        return ctx.session.lastJobID?.let { ctx.store.job(it) }
    }

    /** A serious matter: facts first, no jokes, a clear way forward. */
    fun serious(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        val store = ctx.store
        val job = findTarget(ctx, parsed) ?: return Reply(
            T(
                "Supratau, žiūrim rimtai. Kuris užsakymas ar klientas? Parašyk numerį (pvz. ABC123) arba kliento vardą — surinksiu visą istoriją ir atskirsiu faktus nuo spėlionių.",
                "Understood, taking this seriously. Which order or client? Give me the plate (e.g. ABC123) or the client's name — I'll pull the full history and separate facts from guesses.",
                "Понял, отношусь серьёзно. Какой заказ или клиент? Напиши номер (напр. ABC123) или имя клиента — соберу всю историю и отделю факты от догадок.",
            ),
            plain = true,
        )
        ctx.session.lastJobID = job.id
        val due = store.dueAmount(job)
        val tag = job.plate.ifEmpty { job.vehicle }
        val items = mutableListOf(
            AssistantEngine.jobLine(ctx, job).copy(title = "${job.plate.ifEmpty { "—" }} · ${job.vehicle} · ${job.service}"),
            Item(T("Klientas", "Client", "Клиент"), "${job.customerName} · ${job.customerPhone}"),
            Item(T("Atsakingas", "Responsible", "Ответственный"), job.assignedTo.ifEmpty { T("nepriskirtas", "not assigned", "не назначен") }),
            Item(T("Darbai", "Steps", "Этапы"), job.steps.joinToString(" · ") { "${if (it.isDone) "✓" else "○"} ${it.title}" }.ifEmpty { "—" }),
        )
        items.addAll(timeline(job))
        job.checkIn?.let { items.add(Item(T("Priėmimas", "Check-in", "Приёмка"), "${Fmt.historyDate(it.checkedAt)}${if (it.damageNotes.isNotEmpty()) " · ${it.damageNotes}" else ""}")) }
        if (job.notes.isNotEmpty()) items.add(Item(T("Pastabos", "Notes", "Заметки"), job.notes))
        if (ctx.money) items.add(Item(T("Mokėjimai", "Payments", "Оплаты"), "${Fmt.money(store.paidAmount(job))} / ${AssistantEngine.priceText(job)}${if (due > 0) " · ${T("liko", "due", "осталось")} ${Fmt.money(due)}" else ""}"))
        val text = AssistantNlu.findContent(parsed.raw, null).take(160).ifEmpty { T("Problema", "Issue", "Проблема") }
        return Reply(
            T(
                "Supratau. Surinkau faktus apie $tag — tai sistemos įrašai, ne spėlionės. Ko čia nėra, to sistemoje nėra užfiksuota.",
                "Understood. Here are the facts on $tag — system records, not guesses. Anything not here wasn't recorded.",
                "Понял. Собрал факты по $tag — это записи системы, не догадки. Чего здесь нет, того в системе не записано.",
            ),
            items,
            actions = listOf(
                Action(T("Užregistruoti problemą", "Log the issue", "Зарегистрировать проблему"), Kind.CONFIRM) {
                    val managerName = ctx.state.staff.firstOrNull { it.role == StaffRole.MANAGER && it.isActive }?.fullName ?: ""
                    store.addSenis(newRecord(ctx, "issue", "$tag: $text").copy(priority = "high", jobID = job.id, plate = job.plate, assignee = managerName))
                    Reply(T("Problema užregistruota ir matoma vadovui. Sekiu, kol bus uždaryta.", "The issue is logged and visible to the manager. I'll track it until it's closed.", "Проблема зарегистрирована и видна руководителю. Слежу, пока не закроют."), plain = true)
                },
                AssistantEngine.openJobAction(ctx, job),
            ),
            suggestions = listOf("${job.plate} ${T("pastaba:", "note:", "заметка:")} "),
            plain = true,
        )
    }

    private val FINISH = Regex("^(uzbaig|baigt|atiduo|uzdar|complet|finish|close|hand|заверш|закр|выда)")

    /** Urgent: short, diagnostic, action first. */
    fun urgent(ctx: Context, parsed: AssistantNlu.Parsed): Reply? {
        val store = ctx.store
        val state = ctx.state
        val job = findTarget(ctx, parsed) ?: return Reply(T("Skubu — duok numerį, tikrinu iškart.", "Urgent — give me the plate, checking right away.", "Срочно — дай номер, проверяю сразу."), plain = true)
        if (AssistantNlu.tokenize(parsed.raw).none { FINISH.containsMatchIn(it) }) return null
        ctx.session.lastJobID = job.id
        val reasons = mutableListOf<Item>()
        if (!state.can(Permission.ORDERS_HANDOVER)) reasons.add(Item(T("Teisės", "Permissions", "Права"), T("Tavo rolė negali atiduoti automobilio — reikia registratūros ar vadovo.", "Your role can't hand over cars — front desk or manager needed.", "Твоя роль не может выдавать авто — нужен ресепшн или руководитель."), Tone.WARN))
        val open = job.steps.filter { !it.isDone }
        if (open.isNotEmpty()) reasons.add(Item(T("Nebaigti darbai", "Open steps", "Незакрытые этапы"), open.joinToString(" · ") { it.title }, Tone.WARN))
        if (job.status == JobStatus.DONE) reasons.add(Item(T("Būsena", "Status", "Статус"), T("Jau atiduotas.", "Already handed over.", "Уже выдан."), Tone.OK))
        if (job.status == JobStatus.SCHEDULED) reasons.add(Item(T("Būsena", "Status", "Статус"), T("Automobilis dar nepriimtas į studiją.", "The car hasn't been checked in yet.", "Машина ещё не принята."), Tone.WARN))
        val due = store.dueAmount(job)
        if (due > 0 && ctx.money) reasons.add(Item(T("Mokėjimas", "Payment", "Оплата"), T("Liko ${Fmt.money(due)} — atiduoti galima, bet liks skola.", "${Fmt.money(due)} open — handover is allowed but leaves a debt.", "Осталось ${Fmt.money(due)} — выдать можно, но будет долг."), Tone.WARN))
        if (job.total == 0 && ctx.money) reasons.add(Item(T("Kaina", "Price", "Цена"), T("Kaina nenustatyta.", "No price set.", "Цена не указана."), Tone.WARN))
        val blocking = reasons.count { it.tone == Tone.WARN }
        val actions = mutableListOf<Action>()
        if (state.can(Permission.ORDERS_HANDOVER) && job.status != JobStatus.DONE) {
            actions.add(Action(if (open.isNotEmpty()) T("Pažymėti paruoštu", "Mark ready", "Отметить готовым") else T("Atiduoti", "Hand over", "Выдать"), Kind.CONFIRM) {
                if (open.isNotEmpty() || job.status != JobStatus.READY) store.completeWork(job.id) else store.handOver(job.id)
                Reply(T("Padaryta. Patikrink užsakymą.", "Done. Check the order.", "Сделано. Проверь заказ."), plain = true)
            })
        }
        actions.add(AssistantEngine.openJobAction(ctx, job))
        return Reply(
            if (blocking > 0) T("${job.plate}: stabdo $blocking dalykai.", "${job.plate}: $blocking things are blocking.", "${job.plate}: мешают $blocking пункта.") else T("${job.plate}: kliūčių nematau.", "${job.plate}: nothing blocking.", "${job.plate}: препятствий не вижу."),
            reasons.ifEmpty { listOf(AssistantEngine.jobLine(ctx, job)) },
            actions = actions,
            plain = true,
        )
    }

    /* ============================================================ memory */

    fun remember(ctx: Context, parsed: AssistantNlu.Parsed, kind: String): Reply {
        val text = AssistantNlu.findContent(parsed.raw, if (kind == "note") "remember" else "decision", staffNames(ctx))
        if (text.isEmpty()) {
            return Reply(if (kind == "note") T("Ką užsirašyti? Pvz. „atsimink, kad …“", "What should I note? E.g. “remember that …”", "Что запомнить? Напр. «запомни, что …»") else T("Ką sutarėt? Pvz. „sutarėm, kad …“", "What did you agree? E.g. “we agreed that …”", "О чём договорились? Напр. «договорились, что …»"))
        }
        val job = linkJob(ctx, parsed)
        val customer = if (parsed.customers.size == 1) ctx.state.customers.getOrNull(parsed.customers[0]) else null
        val record = newRecord(ctx, kind, text).copy(jobID = job?.id, plate = job?.plate ?: parsed.plate ?: "", customerID = customer?.id)
        ctx.store.addSenis(record)
        val today = Fmt.longDate(System.currentTimeMillis())
        val author = record.createdBy.ifEmpty { "—" }
        return Reply(
            if (kind == "note") T("Užsirašiau: „$text“.", "Noted: “$text”.", "Записал: «$text».")
            else T("Užfiksavau sprendimą: „$text“ ($today, $author).", "Decision recorded: “$text” ($today, $author).", "Решение записано: «$text» ($today, $author)."),
            suggestions = listOf(T("Ką atsimeni?", "What do you remember?", "Что помнишь?")),
        )
    }

    private fun words(text: String) = AssistantNlu.tokenize(text).filter { it.length >= 4 }
    private fun overlaps(text: String, topic: List<String>) = words(text).any { word -> topic.any { word.startsWith(it.take(5)) } }

    private fun dayKey(millis: Long): String {
        val c = Calendar.getInstance().apply { timeInMillis = millis }
        return "%04d-%02d-%02d".format(c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
    }

    fun recall(ctx: Context, parsed: AssistantNlu.Parsed, now: Long): Reply {
        val state = ctx.state
        var records = state.senis.filter { it.kind == "note" || it.kind == "decision" || it.kind == "issue" }
        var label = ""
        if (parsed.dayOffset != null || parsed.period != null) {
            val range = parsed.period?.let { AssistantEngine.periodRange(it, now).first }
                ?: AssistantEngine.Range(AssistantEngine.startOfDay(now, parsed.dayOffset ?: 0), AssistantEngine.endOfDay(now, parsed.dayOffset ?: 0), "")
            records = records.filter { it.createdAt in range.from..range.to }
            label = range.label.ifEmpty { Fmt.longDate(range.from) }
        }
        val job = linkJob(ctx, parsed)
        val customer = if (parsed.customers.size == 1) state.customers.getOrNull(parsed.customers[0]) else null
        val topic = words(AssistantNlu.findContent(parsed.raw, "recall"))
        if (job != null) records = records.filter { it.jobID == job.id || it.plate == job.plate }
        else if (customer != null) records = records.filter { record -> record.customerID == customer.id || AssistantNlu.tokenize(record.text).any { it in AssistantNlu.tokenize(customer.fullName) } }
        else if (topic.isNotEmpty() && parsed.dayOffset == null && parsed.period == null) {
            val hits = records.filter { overlaps(it.text, topic) }
            if (hits.isNotEmpty()) records = hits
        }
        val chatLines = if (parsed.dayOffset != null) {
            val key = dayKey(AssistantEngine.startOfDay(now, parsed.dayOffset ?: 0))
            state.senis.filter { it.kind == "chat" && it.createdByID == myID(ctx) && it.id.endsWith(key) }
                .flatMap { it.text.split("\n") }.filter { it.contains("|me|") }.takeLast(6)
        } else emptyList()
        val suffix = if (label.isNotEmpty()) " ($label)" else ""
        if (records.isEmpty() && chatLines.isEmpty()) {
            return Reply(
                T(
                    "Nerandu išsaugoto susitarimo$suffix. Jei sutarėt žodžiu — pasakyk „sutarėm, kad …“, ir užsirašysiu, kad kitą kartą nereiktų spėlioti.",
                    "I can't find a saved agreement$suffix. If you agreed verbally, say “we agreed that …” and I'll write it down.",
                    "Не нахожу сохранённой договорённости$suffix. Если договорились устно — скажи «договорились, что …», и я запишу.",
                ),
                plain = true,
            )
        }
        fun kindTitle(kind: String) = when (kind) {
            "decision" -> T("Sprendimas", "Decision", "Решение")
            "issue" -> T("Problema", "Issue", "Проблема")
            else -> T("Pastaba", "Note", "Заметка")
        }
        val items = records.take(8).map {
            Item("${kindTitle(it.kind)} · ${Fmt.historyDate(it.createdAt)} · ${it.createdBy.ifEmpty { "—" }}", "${it.text}${if (it.plate.isNotEmpty()) " · ${it.plate}" else ""}", if (it.kind == "decision") Tone.ACCENT else null, it.jobID)
        }.toMutableList()
        chatLines.forEach { line -> items.add(Item(T("Kalbėjom", "We talked", "Говорили"), line.split("|").getOrNull(2) ?: line)) }
        return Reply(T("Štai kas užfiksuota$suffix:", "Here's what's on record$suffix:", "Вот что записано$suffix:"), items)
    }

    fun forget(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        val topic = words(AssistantNlu.findContent(parsed.raw, "forget"))
        val target = ctx.state.senis.firstOrNull { (it.kind == "note" || it.kind == "decision") && (it.createdByID == myID(ctx) || ctx.state.role == StaffRole.MANAGER) && overlaps(it.text, topic) }
            ?: return Reply(T("Nerandu tokios pastabos. Pasakyk tiksliau, ką pamiršti.", "I can't find that note. Tell me more precisely.", "Не нахожу такой заметки. Уточни, что забыть."))
        return Reply(
            T("Ištrinti: „${target.text}“?", "Delete: “${target.text}”?", "Удалить: «${target.text}»?"),
            actions = listOf(Action(T("Ištrinti", "Delete", "Удалить"), Kind.CONFIRM) { ctx.store.removeSenis(target.id); Reply(T("Ištrinta.", "Deleted.", "Удалено.")) }),
        )
    }

    data class ChatLine(val fromMe: Boolean, val text: String)

    /** Keeps today's conversation with Senis (per person, synced, last 60 lines). */
    fun logChat(ctx: Context, lines: List<ChatLine>, now: Long = System.currentTimeMillis()) {
        val id = myID(ctx).ifEmpty { return }
        val recordID = "chat-$id-${dayKey(now)}"
        val existing = ctx.state.senis.firstOrNull { it.id == recordID }
        val added = lines.map { "${Fmt.time(now)}|${if (it.fromMe) "me" else "senis"}|${it.text.replace("\n", " ").take(300)}" }
        val all = ((existing?.text?.split("\n") ?: emptyList()) + added).takeLast(60).joinToString("\n")
        if (existing != null) ctx.store.updateSenis(existing.copy(text = all))
        else ctx.store.addSenis(newRecord(ctx, "chat", all).copy(id = recordID))
    }

    /* ============================================================ tasks & reminders */

    private fun dueFrom(parsed: AssistantNlu.Parsed, now: Long, defaultHour: Int): Long? {
        parsed.inMinutes?.let { return now + it * 60_000L }
        if (parsed.dayOffset == null && parsed.hour == null) return null
        val hour = parsed.hour ?: defaultHour
        val minute = parsed.minute ?: 0
        var date = AssistantEngine.startOfDay(now, parsed.dayOffset ?: 0) + (hour * 60 + minute) * 60_000L
        if (parsed.dayOffset == null && date < now) date = AssistantEngine.startOfDay(now, 1) + (hour * 60 + minute) * 60_000L
        return date
    }

    fun remind(ctx: Context, parsed: AssistantNlu.Parsed, now: Long): Reply {
        val text = AssistantNlu.findContent(parsed.raw, "remind", staffNames(ctx))
        if (text.isEmpty()) return Reply(T("Apie ką priminti? Pvz. „primink rytoj 9:00 paskambinti klientui“.", "Remind you about what? E.g. “remind me tomorrow 9:00 to call the client”.", "О чём напомнить? Напр. «напомни завтра в 9:00 позвонить клиенту»."))
        val due = dueFrom(parsed, now, 9) ?: return Reply(
            T("Gerai, priminsiu: „$text“. Kada? Pvz. „rytoj 9:00“ arba „po 2 val.“", "Sure, I'll remind you: “$text”. When? E.g. “tomorrow 9:00” or “in 2 hours”.", "Хорошо, напомню: «$text». Когда? Напр. «завтра в 9:00» или «через 2 часа»."),
            suggestions = listOf("${parsed.raw} ${T("rytoj 9:00", "tomorrow 9:00", "завтра в 9:00")}", "${parsed.raw} ${T("po 1 val.", "in 1 hour", "через 1 час")}"),
        )
        val assignee = ctx.state.staff.getOrNull(parsed.staff)?.fullName ?: myName(ctx)
        val job = linkJob(ctx, parsed)
        val record = newRecord(ctx, "reminder", text).copy(dueAt = due, assignee = assignee, jobID = job?.id, plate = job?.plate ?: "")
        ctx.store.addSenis(record)
        ctx.session.lastTaskID = record.id
        val forWhom = if (assignee.isNotEmpty() && assignee != myName(ctx)) " $assignee" else ""
        val defaulted = if (parsed.hour == null && parsed.inMinutes == null) T(" (9:00 — jei reikia kito laiko, pasakyk)", " (9:00 — say if you want another time)", " (9:00 — скажи, если нужно другое время)") else ""
        val at = whenText(due)
        return Reply(
            T("Priminsiu$forWhom $at$defaulted: „$text“.", "I'll remind${forWhom.ifEmpty { " you" }} $at$defaulted: “$text”.", "Напомню$forWhom $at$defaulted: «$text»."),
            suggestions = listOf(T("Mano priminimai", "My reminders", "Мои напоминания")),
        )
    }

    private fun recordLine(record: SenisRecord, now: Long): Item {
        val late = record.dueAt != null && record.dueAt < now
        val detail = buildString {
            append(whenText(record.dueAt))
            if (record.assignee.isNotEmpty()) append(" · ${record.assignee}")
            if (record.kind == "task") append(" · ${priorityTitle(record.priority)}")
            if (record.plate.isNotEmpty()) append(" · ${record.plate}")
        }
        return Item(record.text, detail, if (late) Tone.WARN else if (record.priority == "critical" || record.priority == "high") Tone.ACCENT else null, record.jobID)
    }

    fun reminders(ctx: Context, now: Long): Reply {
        val list = openOf(ctx, "reminder").filter { mine(ctx, it) }.sortedBy { it.dueAt ?: Long.MAX_VALUE }
        if (list.isEmpty()) return Reply(T("Priminimų neturi.", "You have no reminders.", "Напоминаний нет."))
        ctx.session.lastTaskID = list[0].id
        return Reply(T("Tavo priminimai: ${list.size}.", "Your reminders: ${list.size}.", "Твои напоминания: ${list.size}."), list.take(10).map { recordLine(it, now) }, suggestions = listOf(T("Atlikta", "Done", "Готово")))
    }

    /** Reminders and tasks that are due now and not yet announced on this device. */
    fun dueReminders(ctx: Context, now: Long, announced: Set<String>): List<SenisRecord> =
        openOf(ctx, "reminder", "task").filter { mine(ctx, it) && it.dueAt != null && it.dueAt <= now && it.id !in announced }

    fun task(ctx: Context, parsed: AssistantNlu.Parsed, mode: Mode, now: Long): Reply {
        val store = ctx.store
        val text = AssistantNlu.findContent(parsed.raw, "task", staffNames(ctx))
        if (text.isEmpty()) return Reply(T("Kokia užduotis? Pvz. „sukurk užduotį Tomui patikrinti BMW iki penktadienio“.", "What's the task? E.g. “create a task for Tomas to check the BMW by Friday”.", "Какая задача? Напр. «создай задачу Томасу проверить BMW до пятницы»."))
        val assignee = ctx.state.staff.getOrNull(parsed.staff)?.fullName ?: myName(ctx)
        val due = dueFrom(parsed, now, 18)
        val tokens = parsed.tokens
        val priority = when {
            tokens.any { it.startsWith("kritin") || it.startsWith("critical") || it.startsWith("критич") } -> "critical"
            mode == Mode.URGENT || tokens.any { it.startsWith("skub") || it.startsWith("svarb") || it.startsWith("important") || it.startsWith("важн") } -> "high"
            else -> "normal"
        }
        val job = linkJob(ctx, parsed)
        return Reply(
            T("Sukurti užduotį?", "Create this task?", "Создать задачу?"),
            listOf(Item(text, "${assignee.ifEmpty { "—" }} · ${whenText(due)} · ${priorityTitle(priority)}${job?.let { " · ${it.plate}" } ?: ""}")),
            actions = listOf(Action(T("Sukurti užduotį", "Create task", "Создать задачу"), Kind.CONFIRM) {
                val record = newRecord(ctx, "task", text).copy(assignee = assignee, dueAt = due, priority = priority, jobID = job?.id, plate = job?.plate ?: "")
                store.addSenis(record)
                ctx.session.lastTaskID = record.id
                if (assignee.isNotEmpty() && assignee != myName(ctx)) store.notify(NotificationKind.ORDERS, T("Nauja užduotis", "New task", "Новая задача"), "$assignee: $text")
                val who = assignee.ifEmpty { "—" }
                Reply(T("Užduotis sukurta: „$text“ → $who.", "Task created: “$text” → $who.", "Задача создана: «$text» → $who."))
            }),
        )
    }

    private val EVERYONE = Regex("^(vis|all|все|komand|team|команд)")

    fun tasks(ctx: Context, parsed: AssistantNlu.Parsed, now: Long): Reply {
        val state = ctx.state
        val everyone = parsed.tokens.any { EVERYONE.containsMatchIn(it) }
        val person = state.staff.getOrNull(parsed.staff)?.fullName
        var list = openOf(ctx, "task")
        list = when {
            person != null -> list.filter { it.assignee == person }
            !everyone || state.role == StaffRole.MASTER -> list.filter { mine(ctx, it) }
            else -> list
        }
        list = list.sortedWith(compareBy<SenisRecord> { rank(it.priority) }.thenBy { it.dueAt ?: Long.MAX_VALUE })
        val whose = person ?: if (everyone && state.role != StaffRole.MASTER) T("komandos", "team", "команды") else T("tavo", "your", "твои")
        if (list.isEmpty()) return Reply(T("Atvirų užduočių ($whose) nėra.", "No open $whose tasks.", "Открытых задач ($whose) нет."), suggestions = listOf(T("Sukurk užduotį …", "Create a task …", "Создай задачу …")))
        ctx.session.lastTaskID = list[0].id
        return Reply(
            T("Atviros užduotys ($whose): ${list.size}.", "Open $whose tasks: ${list.size}.", "Открытые задачи ($whose): ${list.size}."),
            list.take(10).map { recordLine(it, now) },
            suggestions = listOf(T("Užduotis atlikta", "Task done", "Задача выполнена")),
        )
    }

    fun taskDone(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        val open = openOf(ctx, "task", "reminder")
        val topic = words(AssistantNlu.findContent(parsed.raw, "taskDone"))
        var target = if (topic.isNotEmpty()) open.firstOrNull { overlaps(it.text, topic) } else null
        if (target == null) target = ctx.session.lastTaskID?.let { id -> open.firstOrNull { it.id == id } }
        val mineOpen = open.filter { mine(ctx, it) }
        if (target == null && mineOpen.size == 1) target = mineOpen[0]
        if (target == null) {
            if (mineOpen.isEmpty()) return Reply(T("Atvirų užduočių ir priminimų neturi.", "You have no open tasks or reminders.", "Открытых задач и напоминаний нет."))
            return Reply(
                T("Kurią užduotį uždaryti?", "Which one should I close?", "Какую закрыть?"),
                mineOpen.take(6).map { recordLine(it, System.currentTimeMillis()) },
                suggestions = mineOpen.take(3).map { "${T("Atlikta:", "Done:", "Готово:")} ${it.text}" },
            )
        }
        if (target.assignee.isNotEmpty() && target.assignee != myName(ctx) && target.createdByID != myID(ctx) && ctx.state.role == StaffRole.MASTER) return AssistantEngine.deny()
        ctx.store.updateSenis(target.copy(status = "done", closedAt = System.currentTimeMillis()))
        ctx.session.lastTaskID = null
        return Reply(T("Uždaryta: „${target.text}“.", "Closed: “${target.text}”.", "Закрыто: «${target.text}»."))
    }

    /* ============================================================ history */

    fun history(ctx: Context, parsed: AssistantNlu.Parsed): Reply {
        val store = ctx.store
        val job = findTarget(ctx, parsed) ?: return Reply(T("Kurio užsakymo istoriją parodyti? Parašyk numerį.", "Which order's history? Give me the plate.", "Историю какого заказа показать? Напиши номер."), plain = true)
        ctx.session.lastJobID = job.id
        val last = job.history.sortedByDescending { it.date }.firstOrNull { it.actor.isNotEmpty() }
        val items = mutableListOf(
            Item(T("Atsakingas meistras", "Assigned master", "Ответственный мастер"), job.assignedTo.ifEmpty { T("nepriskirtas", "not assigned", "не назначен") }, if (job.assignedTo.isEmpty()) Tone.WARN else null),
            Item(T("Paskutinis tvarkė", "Last handled by", "Последним занимался"), last?.let { "${it.actor} · ${Fmt.historyDate(it.date)} · ${it.title}" } ?: "—"),
        )
        items.addAll(timeline(job, 8))
        ctx.state.senis.filter { it.jobID == job.id && it.kind != "chat" }.take(4).forEach {
            val kind = when (it.kind) { "decision" -> T("Sprendimas", "Decision", "Решение"); "issue" -> T("Problema", "Issue", "Проблема"); "task" -> T("Užduotis", "Task", "Задача"); else -> T("Pastaba", "Note", "Заметка") }
            items.add(Item("$kind · ${Fmt.historyDate(it.createdAt)}", "${it.text} · ${it.createdBy}"))
        }
        if (ctx.money) store.paymentsFor(job.id).forEach { items.add(Item("${Fmt.historyDate(it.date)} · ${T("mokėjimas", "payment", "оплата")}", "${Fmt.money(it.amount)} · ${it.receivedBy.ifEmpty { "—" }}")) }
        val tag = job.plate.ifEmpty { job.vehicle }
        return Reply(T("$tag istorija:", "$tag history:", "История $tag:"), items, actions = listOf(AssistantEngine.openJobAction(ctx, job)))
    }

    /** "Kas su tuo BMW?" — the cars of that make, or the one if there is only one. */
    fun byMake(ctx: Context, parsed: AssistantNlu.Parsed): Reply? {
        val make = AssistantNlu.findVehicle(parsed.raw).split(" ").firstOrNull().orEmpty()
        if (make.isEmpty()) return null
        val all = ctx.state.jobs.filter { it.vehicle.lowercase().contains(make.lowercase()) }
            .sortedWith(compareBy<Job> { if (it.status == JobStatus.DONE) 1 else 0 }.thenByDescending { it.start })
        val open = all.filter { it.status != JobStatus.DONE }
        val list = open.ifEmpty { all.take(5) }
        if (list.isEmpty()) return Reply(T("$make sistemoje nerandu.", "No $make in the system.", "$make в системе не нахожу."))
        if (list.size == 1) return AssistantEngine.orderActions(ctx, list[0], parsed)
        return Reply(
            T("Turim ${list.size} $make — kurį?", "There are ${list.size} ${make}s — which one?", "Есть ${list.size} $make — какой?"),
            list.take(8).map { AssistantEngine.jobLine(ctx, it) },
            suggestions = list.take(4).map { it.plate }.filter { it.isNotEmpty() },
        )
    }

    /* ============================================================ operations */

    fun activeOrders(ctx: Context, now: Long): Reply {
        val active = ctx.state.jobs.filter { it.status != JobStatus.DONE }
        fun count(status: JobStatus) = active.count { it.status == status }
        val inStudio = count(JobStatus.CHECKED_IN) + count(JobStatus.PENDING) + count(JobStatus.IN_PROGRESS)
        val items = mutableListOf(
            Item(T("Užregistruoti", "Booked", "Записаны"), count(JobStatus.SCHEDULED).toString()),
            Item(T("Studijoje", "In the studio", "В студии"), "$inStudio · ${T("vykdoma", "in progress", "в работе")} ${count(JobStatus.IN_PROGRESS)} · ${T("laukia", "waiting", "ждут")} ${count(JobStatus.PENDING)}"),
            Item(T("Paruošta atsiimti", "Ready for pickup", "Готово к выдаче"), count(JobStatus.READY).toString(), if (count(JobStatus.READY) > 0) Tone.OK else null),
        )
        if (ctx.money) items.add(Item(T("Aktyvių užsakymų vertė", "Value of active orders", "Сумма активных заказов"), Fmt.money(active.sumOf { it.total })))
        val unassigned = T("nepriskirta", "unassigned", "не назначено")
        val perMaster = active.groupBy { it.assignedTo.ifEmpty { unassigned } }.map { "${it.key} ${it.value.size}" }
        if (perMaster.isNotEmpty()) items.add(Item(T("Pagal meistrus", "By master", "По мастерам"), perMaster.joinToString(" · ")))
        active.filter { it.status != JobStatus.SCHEDULED }.minByOrNull { it.start }?.let { oldest ->
            val days = max(0, ((now - oldest.start) / DAY.toDouble()).roundToInt())
            items.add(AssistantEngine.jobLine(ctx, oldest).copy(title = "${T("Ilgiausiai studijoje", "Longest in the studio", "Дольше всех в студии")}: ${oldest.plate.ifEmpty { oldest.vehicle }} ($days d.)"))
        }
        return Reply(T("Aktyvių užsakymų: ${active.size}.", "Active orders: ${active.size}.", "Активных заказов: ${active.size}."), items)
    }

    fun waiting(ctx: Context): Reply {
        val list = ctx.state.jobs.filter { it.status == JobStatus.PENDING }
        if (list.isEmpty()) return Reply(T("Laukiančių automobilių nėra.", "No cars are waiting.", "Ожидающих машин нет."))
        return Reply(
            T("Laukia: ${list.size}. Priežastis sistemoje žymima pastabose.", "Waiting: ${list.size}. The reason is kept in the notes.", "Ждут: ${list.size}. Причина указана в заметках."),
            list.map { AssistantEngine.jobLine(ctx, it).copy(detail = it.notes.take(120).ifEmpty { T("pastabų nėra — priežastis nežinoma", "no notes — reason unknown", "заметок нет — причина неизвестна") }) },
        )
    }

    fun unfinished(ctx: Context, now: Long): Reply {
        val jobs = AssistantEngine.jobsOn(ctx, now).filter { it.status != JobStatus.DONE }
        val endToday = AssistantEngine.endOfDay(now)
        val due = openOf(ctx, "task", "reminder").filter { it.dueAt != null && it.dueAt <= endToday && (it.kind == "task" || mine(ctx, it)) }
        if (jobs.isEmpty() && due.isEmpty()) return Reply(T("Šiandien viskas užbaigta.", "Everything for today is done.", "На сегодня всё закончено."))
        return Reply(
            T("Šiandien nebaigta: ${jobs.size} užs. ir ${due.size} užd./prim.", "Unfinished today: ${jobs.size} orders and ${due.size} tasks/reminders.", "Не закончено сегодня: ${jobs.size} заказ(ов) и ${due.size} задач/напоминаний."),
            (jobs.map { AssistantEngine.jobLine(ctx, it) } + due.map { recordLine(it, now) }).take(12),
        )
    }

    fun workload(ctx: Context, now: Long): Reply {
        val state = ctx.state
        val horizon = now + 7 * DAY
        data class Row(val name: String, val studio: Int, val upcoming: Int, val hours: Int, val tasks: Int) { val score = studio * 2 + upcoming + tasks }
        val rows = state.staff.filter { it.isActive }.map { member ->
            val mineJobs = state.jobs.filter { it.assignedTo == member.fullName && it.status != JobStatus.DONE }
            val studio = mineJobs.count { it.status != JobStatus.SCHEDULED && it.status != JobStatus.READY }
            val upcoming = mineJobs.filter { it.status == JobStatus.SCHEDULED && it.start <= horizon }
            val hours = upcoming.sumOf { (it.end - it.start) / HOUR.toDouble() }.roundToInt()
            Row(member.fullName, studio, upcoming.size, hours, openOf(ctx, "task").count { it.assignee == member.fullName })
        }.sortedByDescending { it.score }
        if (rows.isEmpty()) return Reply(T("Komandoje aktyvių darbuotojų nėra.", "No active staff.", "Активных сотрудников нет."))
        val top = rows[0]
        return Reply(
            if (top.score > 0) T("Daugiausia darbo: ${top.name}.", "Busiest: ${top.name}.", "Больше всех загружен: ${top.name}.") else T("Visi laisvi — darbų nepriskirta.", "Everyone is free — nothing assigned.", "Все свободны — ничего не назначено."),
            rows.map { Item(it.name, "${T("studijoje", "in studio", "в студии")} ${it.studio} · ${T("7 d.", "7 days", "7 дн.")} ${it.upcoming} (${it.hours} ${T("val.", "h", "ч")}) · ${T("užduotys", "tasks", "задачи")} ${it.tasks}", if (it === top && top.score > 0) Tone.ACCENT else null) },
        )
    }

    fun efficiency(ctx: Context, now: Long): Reply {
        val rows = ctx.state.jobs.filter { it.completedAt != null && it.completedAt >= now - 60 * DAY }.map { job ->
            val begun = job.checkIn?.checkedAt ?: job.start
            val planned = (job.end - job.start) / HOUR.toDouble()
            val actual = ((job.completedAt ?: begun) - begun) / HOUR.toDouble()
            job to actual - planned
        }
        if (rows.size < 3) return Reply(T("Per mažai baigtų darbų analizei (${rows.size}). Kai bus bent 3 — parodysiu, kur prarandam laiką.", "Too few finished jobs to analyse (${rows.size}). With at least 3 I'll show where time goes.", "Слишком мало завершённых работ (${rows.size}). Когда будет хотя бы 3 — покажу, где теряем время."), plain = true)
        val services = rows.groupBy { it.first.service }.map { (name, list) -> Triple(name, list.map { it.second }.average(), list.size) }.sortedByDescending { it.second }
        val worst = services[0]
        val late = rows.count { it.second > 0.5 }
        fun h(value: Double) = String.format(java.util.Locale.ROOT, "%.1f", value)
        return Reply(
            if (worst.second > 0.5) T("Daugiausia laiko prarandam: ${worst.first} (+${h(worst.second)} val. vidutiniškai).", "Most time is lost on: ${worst.first} (+${h(worst.second)} h on average).", "Больше всего времени теряем: ${worst.first} (+${h(worst.second)} ч в среднем).")
            else T("Darbai telpa į planuotą laiką — gerai.", "Jobs fit the planned time — good.", "Работы укладываются в план — хорошо."),
            listOf(Item(T("Vėlavo", "Ran over", "Превысили время"), "$late / ${rows.size}")) + services.take(5).map {
                Item(it.first, "${if (it.second >= 0) "+" else ""}${h(it.second)} ${T("val.", "h", "ч")} · ${it.third}×", if (it.second > 0.5) Tone.WARN else null)
            },
            suggestions = if (worst.second > 0.5) listOf(T("Ką patobulinti?", "What should we improve?", "Что улучшить?")) else emptyList(),
        )
    }

    fun expenses(ctx: Context, parsed: AssistantNlu.Parsed, now: Long): Reply {
        if (!ctx.money) return AssistantEngine.deny()
        val range = AssistantEngine.periodRange(parsed.period ?: "month", now).first
        val rows = linkedMapOf<String, Int>()
        for (movement in ctx.state.movements) {
            if (movement.kind != StockMovement.Kind.RECEIVED || movement.date !in range.from..range.to) continue
            val price = ctx.state.inventory.firstOrNull { it.name == movement.itemName }?.pricePerUnit ?: 0
            rows[movement.itemName] = (rows[movement.itemName] ?: 0) + (movement.quantity * price).roundToInt()
        }
        val total = rows.values.sum()
        return Reply(
            T(
                "Medžiagų gauta ${range.label} už ~${Fmt.money(total)} (pagal sandėlio vieneto kainas). Atskiros išlaidų apskaitos sistemoje nėra.",
                "Materials received ${range.label}: ~${Fmt.money(total)} (by stock unit prices). The system has no separate expense ledger.",
                "Материалов получено ${range.label} на ~${Fmt.money(total)} (по ценам склада). Отдельного учёта расходов в системе нет.",
            ),
            rows.entries.sortedByDescending { it.value }.take(8).map { Item(it.key, Fmt.money(it.value)) },
            plain = true,
        )
    }

    fun approval(ctx: Context, now: Long): Reply {
        val items = scanIssues(ctx, now).filter { it.manager }.take(10).map { issueItem(it) }.toMutableList()
        ctx.state.dataRequests.filter { it.status != DataRequestStatus.COMPLETED && it.status != DataRequestStatus.REJECTED }.forEach {
            items.add(Item(T("Duomenų prašymas: ${it.subjectName}", "Data request: ${it.subjectName}", "Запрос данных: ${it.subjectName}"), it.kind.title, Tone.ACCENT))
        }
        return Reply(
            if (items.isNotEmpty()) T("Atskiro patvirtinimų proceso sistemoje nėra. Vadovo sprendimo laukia: ${items.size}.", "There's no separate approval workflow. Waiting for a manager's decision: ${items.size}.", "Отдельного процесса согласований нет. Решения руководителя ждут: ${items.size}.")
            else T("Vadovo sprendimo laukiančių dalykų nėra.", "Nothing is waiting for a manager's decision.", "Решения руководителя ничего не ждёт."),
            items,
            plain = true,
        )
    }

    /* ============================================================ recommendations */

    fun recommend(ctx: Context, now: Long): Reply {
        val issues = scanIssues(ctx, now)
        fun count(prefix: String) = issues.count { it.key.startsWith(prefix) }
        data class Idea(val title: String, val detail: String, val weight: Int)
        val ideas = mutableListOf<Idea>()
        val debts = count("debt:")
        if (debts > 0) ideas.add(Idea(T("Mokėjimo nuorodos ir priminimai apie skolas", "Payment links and debt reminders", "Ссылки на оплату и напоминания о долгах"), T("Dabar $debts atiduoti neapmokėti užsakymai — automatinis SMS su nuoroda grąžintų pinigus greičiau.", "$debts handed-over orders are unpaid — an automatic SMS with a link would bring money in faster.", "$debts выданных заказов не оплачены — авто-SMS со ссылкой ускорит оплату."), 10 + debts))
        val leads = count("lead:")
        if (leads > 0) ideas.add(Idea(T("Automatinis atsakymas į užklausas", "Automatic replies to enquiries", "Автоответ на заявки"), T("$leads klientai negavo skambučio laiku — automatinė žinutė ir priminimas registratūrai.", "$leads clients weren't called back in time — an automatic message plus a nudge for the front desk.", "$leads клиентам не перезвонили вовремя — автосообщение и напоминание ресепшну."), 9 + leads))
        val repeats = AssistantEngine.repeatDue(ctx, now).size
        if (repeats > 0) ideas.add(Idea(T("Pakartotinių paslaugų kampanija", "Repeat-service campaign", "Кампания повторных услуг"), T("$repeats klientams jau laikas kartoti paslaugą — automatinis priminimas atneštų užsakymų.", "$repeats clients are due for a repeat service — an automatic reminder would bring bookings.", "$repeats клиентам пора повторить услугу — авто-напоминание принесёт заказы."), 8 + repeats))
        val stock = count("stock:")
        if (stock > 0) ideas.add(Idea(T("Automatiniai užsakymai tiekėjams", "Automatic supplier orders", "Автозаказы поставщикам"), T("$stock pozicijos žemiau minimumo — užsakymas galėtų išeiti pats, kai likutis nukrenta.", "$stock items are below minimum — the order could go out by itself when stock drops.", "$stock позиций ниже минимума — заказ может уходить сам."), 7 + stock))
        val planning = count("overrun:") + count("noshow:")
        if (planning > 0) ideas.add(Idea(T("Tikslesnis planavimas", "More accurate planning", "Точнее планирование"), T("Paslaugų trukmę nustatyti pagal faktinius duomenis, o neatvykusiems — SMS patvirtinimas dieną prieš.", "Set service durations from actual data and send an SMS confirmation the day before.", "Длительность услуг — по фактическим данным, плюс SMS-подтверждение накануне."), 6 + planning))
        val unassigned = count("unassigned:")
        if (unassigned > 0) ideas.add(Idea(T("Automatinis meistro priskyrimas", "Automatic master assignment", "Автоназначение мастера"), T("$unassigned užsakymai be meistro — priskirti pagal krūvį automatiškai.", "$unassigned orders without a master — assign by workload automatically.", "$unassigned заказов без мастера — назначать по загрузке автоматически."), 6 + unassigned))
        val noPhotos = ctx.state.jobs.count { it.status == JobStatus.DONE && it.photos.isEmpty() }
        if (noPhotos > 0) ideas.add(Idea(T("Privalomos nuotraukos prieš ir po", "Mandatory before/after photos", "Обязательные фото до/после"), T("$noPhotos atiduoti užsakymai be nuotraukų — apsauga ginčuose ir medžiaga socialiniams tinklams.", "$noPhotos handed-over orders have no photos — protection in disputes and content for social media.", "$noPhotos выданных заказов без фото — защита в спорах и контент для соцсетей."), 5))
        ideas.add(Idea(T("Online rezervacija svetainėje", "Online booking on the website", "Онлайн-запись на сайте"), T("Užklausa iš svetainės iškart patenka į grafiką ir laisvą boksą.", "A website request lands straight in the schedule and a free bay.", "Заявка с сайта сразу попадает в расписание и свободный бокс."), 4))
        ideas.add(Idea(T("Kliento būsenos puslapis", "Client status page", "Страница статуса для клиента"), T("Klientas mato, kiek liko iki „paruošta“ — mažiau skambučių registratūrai.", "The client sees how close the car is to “ready” — fewer calls to the front desk.", "Клиент видит, сколько осталось до «готово» — меньше звонков."), 3))
        ideas.add(Idea(T("Balso komandos Seniui", "Voice commands for Senis", "Голосовые команды Сенису"), T("Meistrai boksuose galėtų atnaujinti būseną balsu, nenusiimdami pirštinių.", "Masters in the bays could update status by voice without taking gloves off.", "Мастера могли бы менять статус голосом, не снимая перчаток."), 2))
        return Reply(
            T("Pagal tai, ką matau duomenyse, kitam etapui siūlyčiau:", "Based on what I see in the data, for the next phase I'd build:", "По тому, что вижу в данных, на следующий этап предложил бы:"),
            ideas.sortedByDescending { it.weight }.take(6).mapIndexed { index, idea -> Item("${index + 1}. ${idea.title}", idea.detail, if (index < 2) Tone.ACCENT else null) },
        )
    }
}
