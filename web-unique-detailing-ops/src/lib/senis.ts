/**
 * SENIS — the studio's digital colleague.
 *
 * Voice and character, the company guard (problem detection), memory (notes,
 * decisions, conversation), tasks and reminders, order history, analytics and
 * next-phase recommendations. Everything is computed from the studio's own data
 * on this device: no outside AI, no keys, no network needed. When data is not
 * there, Senis says so — it never invents facts or claims work it did not do.
 *
 * Same logic in Kotlin (SenisCore.kt) and Swift (SenisCore.swift).
 */
import { placeLabel } from "./zones";
import { L10n, canSeeMoney, jobProgress, jobTotal, type Job, type SenisKind, type SenisPriority, type SenisRecord } from "./domain";
import * as fmt from "./format";
import { findContent, findVehicle, tokenize, type Parsed } from "./assistantNlu";
import {
  SUGGEST,
  deny,
  digitsTail,
  endOfDay,
  firstName,
  jobLine,
  orderActions,
  periodRange,
  repeatDue,
  startOfDay,
  type AssistantAction,
  type AssistantContext,
  type AssistantItem,
  type AssistantReply,
} from "./assistant";

const T = L10n.t;
const HOUR = 3_600_000;
const DAY = 86_400_000;

/* ================================================================== voice */

export type Mode = "casual" | "work" | "serious" | "urgent";

export const modeOf = (parsed: Parsed): Mode =>
  parsed.tone === "urgent" ? "urgent" : parsed.tone === "serious" ? "serious" : parsed.tone === "casual" || parsed.wake ? "casual" : "work";

type Beat = "found" | "action" | "done" | "problem";

const BEATS: Record<Beat, () => string[]> = {
  found: () => [
    T("Va, radau.", "Here we go.", "Вот, нашёл."),
    T("Žiūrim.", "Let's see.", "Смотрим."),
    T("Nu, štai.", "Right, here it is.", "Так, вот."),
    T("Aišku, pagaunu.", "Got it.", "Понял."),
    T("Pažiūrėjau, seni.", "Checked it.", "Глянул."),
  ],
  action: () => [
    T("Gerai, sutvarkom.", "Sure, let's do it.", "Хорошо, сделаем."),
    T("Aišku, darom.", "On it.", "Понял, делаем."),
    T("Gerai, šitą pasiimu.", "I'll take this one.", "Беру на себя."),
    T("Padarysim, senuk.", "Consider it handled.", "Сделаем."),
  ],
  done: () => [
    T("Geras, padaryta.", "Done.", "Готово."),
    T("Padaryta.", "All done.", "Сделано."),
    T("Viskas savo vietose.", "Everything's in place.", "Всё на месте."),
    T("Sutvarkyta.", "Sorted.", "Готово, всё в порядке."),
  ],
  problem: () => [
    T("Čia jau turim ką veikti.", "Heads up.", "Тут есть над чем поработать."),
    T("Palauk, čia keli dalykai nesueina.", "Hold on, a few things don't add up.", "Погоди, тут кое-что не сходится."),
    T("Šitą verta pasitikrinti.", "Worth a look.", "Стоит проверить."),
  ],
};

/** Adds Senis's own voice to a casual reply — never to serious, urgent or plain ones. */
export const voice = (ctx: AssistantContext, mode: Mode, reply: AssistantReply, beat?: Beat): AssistantReply => {
  ctx.session.turn += 1;
  if (reply.plain || mode !== "casual") return reply;
  const kind: Beat = beat ?? (reply.actions?.some((action) => action.kind === "confirm") ? "action" : "found");
  // Not every line needs a catchphrase: one in four replies goes straight to the point.
  if (ctx.session.turn % 4 === 0) return reply;
  const bank = BEATS[kind]();
  const opener = bank[ctx.session.turn % bank.length];
  return { ...reply, text: `${opener} ${reply.text}` };
};

/** Wraps confirm actions so the result also speaks in Senis's voice. */
export const voiceActions = (ctx: AssistantContext, mode: Mode, reply: AssistantReply): AssistantReply => {
  if (!reply.actions?.length) return reply;
  return {
    ...reply,
    actions: reply.actions.map((action) =>
      action.kind !== "confirm"
        ? action
        : { ...action, run: () => { const result = action.run(); return result ? voice(ctx, mode, result, "done") : result; } },
    ),
  };
};

const timeOfDay = (now: Date): string => {
  const hour = now.getHours();
  if (hour < 11) return T("Labas rytas", "Good morning", "Доброе утро");
  if (hour < 18) return T("Laba diena", "Good afternoon", "Добрый день");
  return T("Labas vakaras", "Good evening", "Добрый вечер");
};

/* ================================================================== records */

const me = (ctx: AssistantContext) => ({ name: ctx.store.account?.fullName ?? "", id: ctx.store.account?.id ?? "" });

export const newRecord = (ctx: AssistantContext, kind: SenisKind, text: string, extra: Partial<SenisRecord> = {}): SenisRecord => ({
  id: crypto.randomUUID(),
  kind,
  text,
  createdAt: new Date().toISOString(),
  createdBy: me(ctx).name,
  createdByID: me(ctx).id,
  assignee: "",
  dueAt: null,
  closedAt: null,
  priority: "normal",
  status: "open",
  jobID: null,
  plate: "",
  customerID: null,
  ...extra,
});

const openOf = (ctx: AssistantContext, kinds: SenisKind[]) => ctx.store.senis.filter((record) => kinds.includes(record.kind) && record.status === "open");

const mine = (ctx: AssistantContext, record: SenisRecord) => {
  const name = me(ctx).name;
  return record.assignee ? record.assignee === name : record.createdByID === me(ctx).id;
};

const when = (iso: string | null): string => {
  if (!iso) return T("be termino", "no deadline", "без срока");
  const date = new Date(iso);
  const today = startOfDay(new Date());
  const diff = Math.round((startOfDay(date).getTime() - today.getTime()) / DAY);
  const day = diff === 0 ? T("šiandien", "today", "сегодня") : diff === 1 ? T("rytoj", "tomorrow", "завтра") : diff === -1 ? T("vakar", "yesterday", "вчера") : fmt.longDate(date);
  return `${day} ${fmt.time(date)}`;
};

const priorityTitle = (priority: SenisPriority): string =>
  ({ critical: T("kritinė", "critical", "критично"), high: T("svarbi", "high", "важно"), normal: T("įprasta", "normal", "обычно"), low: T("žema", "low", "низко") })[priority];

const linkJob = (ctx: AssistantContext, parsed: Parsed): Job | undefined => {
  if (parsed.plate) return ctx.store.jobs.find((job) => job.plate.replace(/[\s-]/g, "").toUpperCase() === parsed.plate);
  return undefined;
};

/* ================================================================== guard */

export interface Issue {
  key: string;
  severity: SenisPriority;
  title: string;
  why: string;
  who: string;
  fix: string;
  jobID?: string;
  chip?: string;
  /** Needs a manager's decision rather than a quick fix by anyone. */
  manager?: boolean;
  /** Belongs to "late" (overdue) questions. */
  late?: boolean;
}

const RANK: Record<SenisPriority, number> = { critical: 0, high: 1, normal: 2, low: 3 };

const lastEventAt = (job: Job): number => {
  const times = job.history.map((event) => Date.parse(event.date)).filter((value) => !Number.isNaN(value));
  return times.length ? Math.max(...times) : Date.parse(job.start);
};

/** Everything in the studio that needs attention, worst first. Facts only. */
export const scanIssues = (ctx: AssistantContext, now: Date): Issue[] => {
  const { store } = ctx;
  const t = now.getTime();
  const money = canSeeMoney(store.role);
  const issues: Issue[] = [];
  const firstMaster = store.staff.find((member) => member.isActive && member.role === "master")?.fullName ?? "";
  const tag = (job: Job) => job.plate || job.vehicle;

  for (const job of store.jobs) {
    const start = Date.parse(job.start);
    const end = Date.parse(job.end);
    const inStudio = job.status === "checkedIn" || job.status === "pending" || job.status === "inProgress";
    if (job.status === "scheduled" && start < t - HOUR && start > t - 7 * DAY) {
      issues.push({
        key: `noshow:${job.id}`, severity: "high", late: true, jobID: job.id,
        title: T(`${tag(job)} turėjo atvykti ${fmt.time(job.start)}, bet nepriimtas`, `${tag(job)} was due at ${fmt.time(job.start)} but is not checked in`, `${tag(job)} должен был приехать в ${fmt.time(job.start)}, но не принят`),
        why: T("Boksas ir meistras laukia veltui; klientas gal vėluoja arba neatvyko.", "The bay and the master are waiting for nothing; the client may be late or not coming.", "Бокс и мастер простаивают; клиент опаздывает или не приедет."),
        who: job.assignedTo || T("registratūra", "front desk", "ресепшн"),
        fix: T(`Paskambinti ${job.customerName} (${job.customerPhone}) arba perkelti laiką.`, `Call ${job.customerName} (${job.customerPhone}) or move the slot.`, `Позвонить ${job.customerName} (${job.customerPhone}) или перенести время.`),
        chip: `${job.plate} ${T("priimtas", "checked in", "принят")}`,
      });
    }
    if (inStudio && end < t) {
      const hours = Math.round((t - end) / HOUR);
      issues.push({
        key: `overrun:${job.id}`, severity: hours >= 3 ? "critical" : "high", late: true, jobID: job.id,
        title: T(`${tag(job)} vėluoja ${hours} val. (planuota iki ${fmt.time(job.end)})`, `${tag(job)} is ${hours} h late (planned until ${fmt.time(job.end)})`, `${tag(job)} опаздывает на ${hours} ч (план до ${fmt.time(job.end)})`),
        why: T(`Eiga ${Math.round(jobProgress(job) * 100)} %. Klientas gali laukti, kitas darbas boksuose stumiasi.`, `Progress ${Math.round(jobProgress(job) * 100)}%. The client may be waiting and the next job slips.`, `Готовность ${Math.round(jobProgress(job) * 100)} %. Клиент может ждать, следующая работа сдвигается.`),
        who: job.assignedTo || "—",
        fix: T("Patikrinti, kas stabdo, ir informuoti klientą apie naują laiką.", "Find what is blocking it and tell the client the new time.", "Выяснить, что тормозит, и сообщить клиенту новое время."),
        chip: job.plate,
      });
    } else if (inStudio && lastEventAt(job) < t - 2 * DAY) {
      issues.push({
        key: `stalled:${job.id}`, severity: "normal", jobID: job.id,
        title: T(`${tag(job)} nejuda jau ${Math.round((t - lastEventAt(job)) / DAY)} d.`, `${tag(job)} hasn't moved for ${Math.round((t - lastEventAt(job)) / DAY)} days`, `${tag(job)} не двигается ${Math.round((t - lastEventAt(job)) / DAY)} дн.`),
        why: T("Atsakingas priskirtas, bet būsena nesikeičia — darbas gali pasimesti.", "Someone is assigned, but nothing changes — the job may get lost.", "Ответственный есть, но статус не меняется — работа может потеряться."),
        who: job.assignedTo || "—",
        fix: T("Pasitikrinti su meistru ir atnaujinti būseną.", "Check with the master and update the status.", "Уточнить у мастера и обновить статус."),
        chip: job.plate,
      });
    }
    if (job.status === "ready" && Math.max(end, lastEventAt(job)) < t - 2 * DAY) {
      issues.push({
        key: `pickup:${job.id}`, severity: "normal", jobID: job.id,
        title: T(`${tag(job)} paruoštas, bet neatsiimtas ${Math.round((t - Math.max(end, lastEventAt(job))) / DAY)} d.`, `${tag(job)} has been ready for ${Math.round((t - Math.max(end, lastEventAt(job))) / DAY)} days`, `${tag(job)} готов уже ${Math.round((t - Math.max(end, lastEventAt(job))) / DAY)} дн.`),
        why: T("Užima vietą studijoje; mokėjimas dar nepaimtas.", "It takes space in the studio and the payment is still open.", "Занимает место в студии; оплата не получена."),
        who: T("registratūra", "front desk", "ресепшн"),
        fix: T(`Priminti ${job.customerName} (${job.customerPhone}).`, `Remind ${job.customerName} (${job.customerPhone}).`, `Напомнить ${job.customerName} (${job.customerPhone}).`),
        chip: `${job.plate} ${T("atiduota", "handed over", "выдан")}`,
      });
    }
    if (money && job.status === "done" && store.dueAmount(job) > 0) {
      const days = job.completedAt ? Math.round((t - Date.parse(job.completedAt)) / DAY) : 0;
      issues.push({
        key: `debt:${job.id}`, severity: days > 7 ? "high" : "normal", jobID: job.id, manager: days > 7,
        title: T(`${tag(job)}: neapmokėta ${fmt.money(store.dueAmount(job))}${days ? ` (${days} d.)` : ""}`, `${tag(job)}: ${fmt.money(store.dueAmount(job))} unpaid${days ? ` (${days} days)` : ""}`, `${tag(job)}: не оплачено ${fmt.money(store.dueAmount(job))}${days ? ` (${days} дн.)` : ""}`),
        why: T("Automobilis atiduotas, o pinigai negauti.", "The car is handed over but the money isn't in.", "Машина выдана, деньги не получены."),
        who: T("registratūra / vadovas", "front desk / manager", "ресепшн / руководитель"),
        fix: T(`Susisiekti su ${job.customerName} (${job.customerPhone}).`, `Contact ${job.customerName} (${job.customerPhone}).`, `Связаться с ${job.customerName} (${job.customerPhone}).`),
        chip: `${job.plate} ${T("apmokėjo", "paid", "оплатил")} ${fmt.moneyInput(store.dueAmount(job))}`,
      });
    }
    if (job.status !== "done" && !job.assignedTo) {
      issues.push({
        key: `unassigned:${job.id}`, severity: start - t < DAY ? "high" : "normal", jobID: job.id,
        title: T(`${tag(job)} neturi atsakingo meistro`, `${tag(job)} has no master assigned`, `У ${tag(job)} нет ответственного мастера`),
        why: T("Niekas neatsakingas — darbas gali nepradėti laiku.", "No one owns it — the work may not start on time.", "Никто не отвечает — работа может не начаться вовремя."),
        who: T("vadovas", "manager", "руководитель"),
        fix: T("Priskirti meistrą.", "Assign a master.", "Назначить мастера."),
        chip: firstMaster ? `${job.plate} ${T("priskirk", "assign to", "назначь")} ${firstName(firstMaster)}` : undefined,
        manager: true,
      });
    }
    if (money && (job.status === "done" || job.status === "ready") && jobTotal(job) === 0) {
      issues.push({
        key: `price:${job.id}`, severity: "normal", jobID: job.id, manager: true,
        title: T(`${tag(job)}: kaina nenustatyta`, `${tag(job)}: no price set`, `${tag(job)}: цена не указана`),
        why: T("Paslauga „kaina derinama“, bet darbas baigtas — nėra ką apmokėti ir ataskaitos netikslios.", "The service is “price on request” but the work is finished — nothing to charge and reports are off.", "Услуга «цена по договорённости», а работа закончена — нечего оплатить, отчёты неточны."),
        who: T("vadovas", "manager", "руководитель"),
        fix: T("Užsakyme įrašyti sutartą kainą.", "Enter the agreed price on the order.", "Внести согласованную цену в заказ."),
        chip: job.plate,
      });
    }
    if (job.status !== "done" && (!job.customerPhone || !job.plate)) {
      issues.push({
        key: `data:${job.id}`, severity: "low", jobID: job.id,
        title: T(`${job.vehicle}: trūksta ${!job.plate ? "numerio" : "telefono"}`, `${job.vehicle}: missing ${!job.plate ? "plate" : "phone"}`, `${job.vehicle}: нет ${!job.plate ? "номера" : "телефона"}`),
        why: T("Be jo sunkiau rasti ir susisiekti.", "Harder to find and to contact.", "Сложнее найти и связаться."),
        who: T("registratūra", "front desk", "ресепшн"),
        fix: T("Papildyti užsakymą.", "Complete the order.", "Дополнить заказ."),
      });
    }
    const allDone = job.steps.length > 0 && job.steps.every((step) => step.isDone);
    if ((job.status === "done" || job.status === "ready") && job.steps.some((step) => !step.isDone)) {
      issues.push({
        key: `steps:${job.id}`, severity: "normal", jobID: job.id,
        title: T(`${tag(job)}: „${job.status === "done" ? "atiduotas" : "paruoštas"}“, bet ne visi darbai pažymėti`, `${tag(job)} is marked ${job.status === "done" ? "handed over" : "ready"} but not all steps are ticked`, `${tag(job)}: «${job.status === "done" ? "выдан" : "готов"}», но не все этапы отмечены`),
        why: T("Būsena ir atlikti darbai nesutampa — gal kažkas praleista.", "The status and the checklist disagree — something may have been skipped.", "Статус и чек-лист не совпадают — возможно, что-то пропущено."),
        who: job.assignedTo || "—",
        fix: T("Peržiūrėti kontrolinį sąrašą su meistru.", "Review the checklist with the master.", "Проверить чек-лист с мастером."),
        chip: job.plate,
      });
    } else if (job.status === "inProgress" && allDone) {
      issues.push({
        key: `readyable:${job.id}`, severity: "low", jobID: job.id,
        title: T(`${tag(job)}: visi darbai atlikti, galima žymėti „paruošta“`, `${tag(job)}: all steps done — can be marked ready`, `${tag(job)}: все этапы выполнены — можно отметить «готово»`),
        why: T("Klientas dar negavo žinios, kad automobilis paruoštas.", "The client hasn't been told the car is ready.", "Клиент ещё не знает, что машина готова."),
        who: job.assignedTo || "—",
        fix: T("Pažymėti „paruošta“.", "Mark it ready.", "Отметить «готово»."),
        chip: `${job.plate} ${T("paruošta", "ready", "готово")}`,
      });
    }
  }

  // Duplicate clients (same phone).
  const byPhone = new Map<string, string[]>();
  for (const customer of store.customers) {
    const key = digitsTail(customer.phone);
    if (key.length < 8) continue;
    byPhone.set(key, [...(byPhone.get(key) ?? []), customer.fullName]);
  }
  for (const [phone, names] of byPhone) {
    if (names.length < 2) continue;
    issues.push({
      key: `dup:${phone}`, severity: "low",
      title: T(`Dubliuotas klientas: ${names.join(" / ")}`, `Duplicate client: ${names.join(" / ")}`, `Дубль клиента: ${names.join(" / ")}`),
      why: T("Tas pats telefonas dviejose kortelėse — istorija išsiskaido.", "One phone on two cards — the history gets split.", "Один телефон в двух карточках — история разрывается."),
      who: T("registratūra", "front desk", "ресепшн"),
      fix: T("Palikti vieną kortelę, kitą sutvarkyti.", "Keep one card and tidy up the other.", "Оставить одну карточку."),
    });
  }

  for (const lead of store.openLeads) {
    if (!lead.callbackAt || Date.parse(lead.callbackAt) >= t) continue;
    const hours = Math.round((t - Date.parse(lead.callbackAt)) / HOUR);
    issues.push({
      key: `lead:${lead.id}`, severity: hours > 24 ? "high" : "normal", late: true,
      title: T(`Neperskambinta: ${lead.fullName} (${lead.phone})`, `Call-back missed: ${lead.fullName} (${lead.phone})`, `Не перезвонили: ${lead.fullName} (${lead.phone})`),
      why: T(`Vėluojam ${hours} val. — klientas gali nueiti pas kitus.`, `${hours} h late — the client may go elsewhere.`, `Опаздываем на ${hours} ч — клиент может уйти к другим.`),
      who: T("registratūra", "front desk", "ресепшн"),
      fix: T("Paskambinti ir užregistruoti rezervaciją.", "Call and book them in.", "Позвонить и записать."),
      chip: T("Kam perskambinti?", "Who to call back?", "Кому перезвонить?"),
    });
  }

  if (store.can("inventory.read")) {
    for (const item of store.lowStockItems) {
      issues.push({
        key: `stock:${item.id}`, severity: item.quantity <= 0 ? "high" : "normal",
        title: T(`Baigiasi: ${item.name} (${fmt.quantity(item.quantity, item.unit)})`, `Running low: ${item.name} (${fmt.quantity(item.quantity, item.unit)})`, `Заканчивается: ${item.name} (${fmt.quantity(item.quantity, item.unit)})`),
        why: T("Gali sustoti darbai, kuriems reikia šios medžiagos.", "Jobs that need it may stall.", "Работы с этим материалом могут встать."),
        who: T("sandėlis / vadovas", "warehouse / manager", "склад / руководитель"),
        fix: item.supplierEmail ? T("Paruošti užsakymą tiekėjui.", "Prepare a supplier order.", "Подготовить заказ поставщику.") : T("Įrašyti tiekėjo el. paštą ir užsakyti.", "Add the supplier's e-mail and order.", "Указать почту поставщика и заказать."),
        chip: T("Užsakyk iš tiekėjų", "Order from suppliers", "Закажи у поставщиков"),
      });
    }
  }

  if (!store.syncConfig) {
    issues.push({
      key: "sync:off", severity: "normal",
      title: T("Įrenginys nesusietas su studija", "This device is not linked to the studio", "Устройство не привязано к студии"),
      why: T("Kiti įrenginiai nemato čia daromų pakeitimų.", "Other devices don't see the changes made here.", "Другие устройства не видят изменений отсюда."),
      who: T("vadovas", "manager", "руководитель"),
      fix: T("Studija → Sinchronizavimas → susieti.", "Studio → Sync → link.", "Студия → Синхронизация → привязать."),
    });
  } else if (store.syncStatus.phase === "error") {
    issues.push({
      key: "sync:error", severity: "high",
      title: T("Sinchronizavimas nepavyksta", "Sync is failing", "Синхронизация не проходит"),
      why: store.syncStatus.lastError ?? T("Pakeitimai nepasiekia kitų įrenginių.", "Changes don't reach the other devices.", "Изменения не доходят до других устройств."),
      who: T("vadovas", "manager", "руководитель"),
      fix: T("Patikrinti ryšį; Studija → Sinchronizavimas → Sinchronizuoti dabar.", "Check the connection; Studio → Sync → Sync now.", "Проверить связь; Студия → Синхронизация → Синхронизировать."),
      chip: T("Sinchronizuok", "Sync", "Синхронизируй"),
    });
  } else if (store.syncStatus.phase === "offline") {
    issues.push({
      key: "sync:offline", severity: "normal",
      title: T(`Nėra ryšio — laukia ${store.syncStatus.pending} pakeitimų`, `Offline — ${store.syncStatus.pending} changes waiting`, `Нет связи — ждут ${store.syncStatus.pending} изменений`),
      why: T("Dirbam su paskutiniais turimais duomenimis; išsiųsiu, kai atsiras ryšys.", "Working from the last data on this device; will send when back online.", "Работаем с последними данными; отправлю, когда появится связь."),
      who: "—",
      fix: T("Nieko daryti nereikia — susinchronizuos automatiškai.", "Nothing to do — it will sync by itself.", "Ничего делать не нужно — синхронизируется само."),
    });
  }

  for (const record of openOf(ctx, ["task", "reminder"])) {
    if (!record.dueAt || Date.parse(record.dueAt) >= t) continue;
    if (record.kind === "reminder" && !mine(ctx, record)) continue;
    issues.push({
      key: `due:${record.id}`, severity: record.kind === "task" ? (record.priority === "critical" ? "critical" : "high") : "normal", late: true,
      title: T(`${record.kind === "task" ? "Užduotis vėluoja" : "Priminimas"}: ${record.text}`, `${record.kind === "task" ? "Task overdue" : "Reminder"}: ${record.text}`, `${record.kind === "task" ? "Задача просрочена" : "Напоминание"}: ${record.text}`),
      why: T(`Terminas buvo ${when(record.dueAt)}.`, `It was due ${when(record.dueAt)}.`, `Срок был ${when(record.dueAt)}.`),
      who: record.assignee || record.createdBy || "—",
      fix: T("Atlikti arba perkelti terminą.", "Do it or move the deadline.", "Выполнить или перенести срок."),
    });
  }
  for (const record of openOf(ctx, ["issue"])) {
    issues.push({
      key: `issue:${record.id}`, severity: record.priority, manager: true,
      title: T(`Užregistruota problema: ${record.text}`, `Logged issue: ${record.text}`, `Зарегистрированная проблема: ${record.text}`),
      why: T(`Užregistravo ${record.createdBy}, ${when(record.createdAt)}.`, `Logged by ${record.createdBy}, ${when(record.createdAt)}.`, `Зарегистрировал ${record.createdBy}, ${when(record.createdAt)}.`),
      who: record.assignee || T("vadovas", "manager", "руководитель"),
      fix: T("Išsiaiškinti ir uždaryti.", "Investigate and close.", "Разобраться и закрыть."),
      jobID: record.jobID ?? undefined,
    });
  }

  return issues.sort((a, b) => RANK[a.severity] - RANK[b.severity]);
};

const issueItem = (issue: Issue): AssistantItem => ({
  title: issue.title,
  detail: `${issue.why} ${T("Atsakingas", "Owner", "Ответственный")}: ${issue.who}. ${issue.fix}`,
  tone: issue.severity === "critical" || issue.severity === "high" ? "warn" : "accent",
  jobID: issue.jobID,
});

const severityCount = (issues: Issue[]) => ({
  critical: issues.filter((issue) => issue.severity === "critical").length,
  high: issues.filter((issue) => issue.severity === "high").length,
});

/** Number shown on Senis's button: things that need attention now. */
export const attentionCount = (ctx: AssistantContext, now: Date): number => {
  const counts = severityCount(scanIssues(ctx, now));
  return counts.critical + counts.high;
};

export const problems = (ctx: AssistantContext, now: Date, onlyLate = false): AssistantReply => {
  const all = scanIssues(ctx, now).filter((issue) => !onlyLate || issue.late);
  if (!all.length) {
    return {
      text: onlyLate
        ? T("Vėluojančių darbų nėra — viskas laiku.", "Nothing is late — all on time.", "Просрочек нет — всё вовремя.")
        : T("Viskas savo vietose — problemų nematau.", "All in order — I don't see any problems.", "Всё на своих местах — проблем не вижу."),
    };
  }
  const { critical, high } = severityCount(all);
  return {
    text: onlyLate
      ? T(`Vėluoja: ${all.length}.`, `Late: ${all.length}.`, `Просрочено: ${all.length}.`)
      : T(`Radau ${all.length} dalykų${critical + high ? `, iš jų ${critical + high} svarbūs` : ""}:`, `Found ${all.length} things${critical + high ? `, ${critical + high} of them important` : ""}:`, `Нашёл ${all.length}${critical + high ? `, из них важных ${critical + high}` : ""}:`),
    items: all.slice(0, 10).map(issueItem),
    suggestions: all.map((issue) => issue.chip).filter((chip): chip is string => !!chip).filter((chip, index, list) => list.indexOf(chip) === index).slice(0, 3),
  };
};

export const biggestProblem = (ctx: AssistantContext, now: Date): AssistantReply => {
  const top = scanIssues(ctx, now)[0];
  if (!top) return { text: T("Didelių problemų šiuo metu nėra. Viskas juda.", "No big problems right now. Things are moving.", "Больших проблем сейчас нет. Всё движется.") };
  return {
    text: T("Didžiausias dalykas dabar:", "The biggest thing right now:", "Главное сейчас:"),
    items: [
      { title: T("Kas nutiko", "What happened", "Что случилось"), detail: top.title, tone: "warn", jobID: top.jobID },
      { title: T("Kodėl svarbu", "Why it matters", "Почему важно"), detail: top.why },
      { title: T("Kas atsakingas", "Who owns it", "Кто отвечает"), detail: top.who },
      { title: T("Ką daryti", "What to do", "Что делать"), detail: top.fix },
      { title: T("Ar galiu sutvarkyti", "Can I fix it", "Могу ли исправить"), detail: top.chip ? T(`Taip — paspausk „${top.chip}“.`, `Yes — tap “${top.chip}”.`, `Да — нажми «${top.chip}».`) : T("Reikia žmogaus sprendimo.", "Needs a person's decision.", "Нужно решение человека.") },
    ],
    suggestions: top.chip ? [top.chip, T("Kas negerai?", "What's wrong?", "Что не так?")] : [T("Kas negerai?", "What's wrong?", "Что не так?")],
  };
};

/** "One more thing —" a single line about the most important issue. */
export const nudge = (ctx: AssistantContext, now: Date): AssistantItem | null => {
  const top = scanIssues(ctx, now).find((issue) => issue.severity === "critical" || issue.severity === "high");
  if (!top) return null;
  return { title: T("Dar vienas dalykas", "One more thing", "И ещё"), detail: top.title, tone: "warn", jobID: top.jobID };
};

/**
 * "Ką daryti dabar?" — a short, ordered plan built from what is actually
 * happening: urgent issues first, then my due tasks and reminders, cars arriving
 * in the next 3 hours, cars to hand over and call-backs due today.
 */
export const focus = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const plan: AssistantItem[] = [];
  const urgentIssues = scanIssues(ctx, now).filter((issue) => issue.severity === "critical" || issue.severity === "high");
  for (const issue of urgentIssues.slice(0, 3)) plan.push({ title: issue.title, detail: `${issue.fix} ${T("Atsakingas", "Owner", "Ответственный")}: ${issue.who}.`, tone: "warn", jobID: issue.jobID });
  const shownDue = new Set(urgentIssues.slice(0, 3).map((issue) => issue.key));
  const endToday = endOfDay(now).getTime();
  const due = openOf(ctx, ["task", "reminder"])
    .filter((record) => mine(ctx, record) && record.dueAt && Date.parse(record.dueAt) <= endToday && !shownDue.has(`due:${record.id}`))
    .sort((a, b) => Date.parse(a.dueAt ?? "") - Date.parse(b.dueAt ?? ""));
  for (const record of due.slice(0, 3)) plan.push({ ...recordLine(record, now), tone: "accent" });
  const soon = store.jobs
    .filter((job) => job.status === "scheduled" && new Date(job.start).getTime() >= now.getTime() - HOUR && new Date(job.start).getTime() <= now.getTime() + 3 * HOUR)
    .sort((a, b) => new Date(a.start).getTime() - new Date(b.start).getTime());
  for (const job of soon.slice(0, 3)) {
    plan.push({
      title: T(`${fmt.time(new Date(job.start))} atvyksta ${job.plate || job.vehicle}`, `${fmt.time(new Date(job.start))} arriving: ${job.plate || job.vehicle}`, `${fmt.time(new Date(job.start))} приезжает ${job.plate || job.vehicle}`),
      detail: `${job.vehicle} · ${job.service} · ${placeLabel(ctx.store.zones, ctx.store.bays, job)} · ${job.assignedTo || T("meistras nepriskirtas", "no master yet", "мастер не назначен")}`,
      jobID: job.id,
    });
  }
  if (store.readyJobs.length) {
    const tags = store.readyJobs.slice(0, 4).map((job) => job.plate || job.vehicle).join(", ");
    plan.push({ title: T(`Atiduoti klientams: ${store.readyJobs.length}`, `Hand over to clients: ${store.readyJobs.length}`, `Выдать клиентам: ${store.readyJobs.length}`), detail: tags, tone: "ok" });
  }
  const calls = store.openLeads.filter((lead) => lead.callbackAt && Date.parse(lead.callbackAt) >= now.getTime() && Date.parse(lead.callbackAt) <= endToday);
  if (calls.length) plan.push({ title: T(`Perskambinti šiandien: ${calls.length}`, `Call back today: ${calls.length}`, `Перезвонить сегодня: ${calls.length}`), detail: calls.slice(0, 3).map((lead) => `${fmt.time(new Date(lead.callbackAt as string))} ${lead.fullName}`).join(" · ") });
  if (!plan.length) {
    return {
      text: T("Nieko degančio — viskas savo vietose. Galima imtis planinių darbų arba pažiūrėti, ką patobulinti.", "Nothing burning — everything's in place. Time for planned work, or for improvements.", "Ничего не горит — всё на месте. Можно заняться плановой работой или улучшениями."),
      suggestions: [T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"), T("Ką kurti kitam etapui?", "What should we build next?", "Что строить дальше?")],
    };
  }
  const chips = [urgentIssues[0]?.chip, T("Kas negerai?", "What's wrong?", "Что не так?"), T("Mano užduotys", "My tasks", "Мои задачи")].filter((chip): chip is string => Boolean(chip));
  return {
    text: T("Štai nuo ko pradėčiau:", "Here's where I'd start:", "Вот с чего бы я начал:"),
    items: plan.slice(0, 8).map((item, index) => ({ ...item, title: `${index + 1}. ${item.title}` })),
    suggestions: chips.slice(0, 3),
  };
};

/**
 * The guard speaks up on its own: once per conversation for each critical issue,
 * appended to an ordinary reply ("Dar vienas dalykas — …"). Never on serious,
 * urgent or plain replies, and never twice for the same issue.
 */
export const watch = (ctx: AssistantContext, now: Date, reply: AssistantReply, mode: Mode): AssistantReply => {
  if (reply.plain || mode === "serious" || mode === "urgent") return reply;
  const seen = ctx.session.nudged;
  const top = scanIssues(ctx, now).find((issue) => issue.severity === "critical" && !seen.includes(issue.key));
  if (!top) return reply;
  if ((reply.items ?? []).some((item) => item.title.includes(top.title) || item.detail?.includes(top.title))) { seen.push(top.key); return reply; }
  seen.push(top.key);
  return { ...reply, items: [...(reply.items ?? []), { title: T("Dar vienas dalykas", "One more thing", "И ещё"), detail: `${top.title}. ${top.fix}`, tone: "warn", jobID: top.jobID }] };
};

/* ================================================================== small talk */

const statusLine = (ctx: AssistantContext, now: Date): string => {
  const { store } = ctx;
  const today = store.jobsOn(now).length;
  const inStudio = store.jobsInStudio.length;
  const { critical, high } = severityCount(scanIssues(ctx, now));
  const attention = critical + high;
  return T(
    `Šiandien ${today} užs., studijoje ${inStudio}${attention ? `, ${attention} dalykai reikalauja dėmesio` : ", viskas ramu"}.`,
    `${today} orders today, ${inStudio} in the studio${attention ? `, ${attention} need attention` : ", all calm"}.`,
    `Сегодня ${today} заказ(ов), в студии ${inStudio}${attention ? `, ${attention} требуют внимания` : ", всё спокойно"}.`,
  );
};

export const greet = (ctx: AssistantContext, now: Date): AssistantReply => {
  const name = ctx.store.account ? `, ${firstName(ctx.store.account.fullName)}` : "";
  const extra = nudge(ctx, now);
  return {
    text: `${timeOfDay(now)}${name}! ${statusLine(ctx, now)} ${T("Ką darom?", "What are we doing?", "Что делаем?")}`,
    items: extra ? [extra] : undefined,
    suggestions: [T("Ką daryti dabar?", "What should I do now?", "Что делать сейчас?"), T("Dienos santrauka", "Today's summary", "Сводка дня"), T("Kas negerai?", "What's wrong?", "Что не так?")],
    plain: true,
  };
};

export const howAreYou = (ctx: AssistantContext, now: Date): AssistantReply => {
  const extra = nudge(ctx, now);
  const lines = [
    T("Viskas gerai, dirbam.", "All good, working away.", "Всё нормально, работаем."),
    T("Nu, laikausi — studija juda.", "Holding up — the studio's moving.", "Держусь — студия работает."),
    T("Gerai, seni. Sėdžiu ant duomenų.", "Good. Keeping an eye on everything.", "Нормально. Слежу за всем."),
  ];
  return {
    text: `${lines[ctx.session.turn % lines.length]} ${statusLine(ctx, now)}`,
    items: extra ? [extra] : undefined,
    suggestions: [T("Ką daryti dabar?", "What should I do now?", "Что делать сейчас?"), T("Dienos santrauka", "Today's summary", "Сводка дня")],
    plain: true,
  };
};

const WD = [
  ["sekmadienis", "Sunday", "воскресенье"], ["pirmadienis", "Monday", "понедельник"], ["antradienis", "Tuesday", "вторник"],
  ["trečiadienis", "Wednesday", "среда"], ["ketvirtadienis", "Thursday", "четверг"], ["penktadienis", "Friday", "пятница"], ["šeštadienis", "Saturday", "суббота"],
];
const MON = [
  ["sausio", "January", "января"], ["vasario", "February", "февраля"], ["kovo", "March", "марта"], ["balandžio", "April", "апреля"],
  ["gegužės", "May", "мая"], ["birželio", "June", "июня"], ["liepos", "July", "июля"], ["rugpjūčio", "August", "августа"],
  ["rugsėjo", "September", "сентября"], ["spalio", "October", "октября"], ["lapkričio", "November", "ноября"], ["gruodžio", "December", "декабря"],
];

/** "What's the date / time?" — answered straight, no studio summary. */
export const dateTime = (now: Date): AssistantReply => {
  const wd = WD[now.getDay()];
  const mo = MON[now.getMonth()];
  const d = now.getDate();
  const y = now.getFullYear();
  const hm = `${String(now.getHours()).padStart(2, "0")}:${String(now.getMinutes()).padStart(2, "0")}`;
  return {
    text: T(
      `Šiandien ${wd[0]}, ${y} m. ${mo[0]} ${d} d. Dabar ${hm}.`,
      `Today is ${wd[1]}, ${d} ${mo[1]} ${y}. It's ${hm}.`,
      `Сегодня ${wd[2]}, ${d} ${mo[2]} ${y} г. Сейчас ${hm}.`,
    ),
    suggestions: [T("Dienos santrauka", "Today's summary", "Сводка дня"), T("Ką daryti dabar?", "What now?", "Что делать сейчас?")],
    plain: true,
  };
};

export const whoAreYou = (): AssistantReply => ({
  text: T(
    "Aš — Senis, Unique Motorworks skaitmeninis kolega. Žinau, kas vyksta studijoje: užsakymus, klientus, grafiką, pinigus, sandėlį ir komandą. Pastebiu problemas, primenu, ko nepamiršti, ir atlieku darbus — su tavo patvirtinimu. Veikiu šiame įrenginyje: be interneto AI, be raktų, duomenys niekur neišeina.",
    "I'm Senis, Unique Motorworks' digital colleague. I know what's happening in the studio: orders, clients, schedule, money, stock and the team. I spot problems, remind you of things and do the work — with your confirmation. I run on this device: no internet AI, no keys, nothing leaves the studio.",
    "Я — Сенис, цифровой коллега Unique Motorworks. Знаю, что происходит в студии: заказы, клиенты, расписание, деньги, склад и команда. Замечаю проблемы, напоминаю о важном и делаю работу — с твоего подтверждения. Работаю на этом устройстве: без интернет-ИИ, без ключей, данные никуда не уходят.",
  ),
  suggestions: [T("Ką moki?", "What can you do?", "Что умеешь?"), T("Kas negerai?", "What's wrong?", "Что не так?")],
  plain: true,
});

export const vague = (ctx: AssistantContext): AssistantReply => {
  const job = ctx.session.lastJobID ? ctx.store.job(ctx.session.lastJobID) : undefined;
  return {
    text: job
      ? T(`Kalbam apie ${job.plate || job.vehicle}. Ką konkrečiai su juo padaryti?`, `We're on ${job.plate || job.vehicle}. What exactly should I do with it?`, `Речь о ${job.plate || job.vehicle}. Что именно с ним сделать?`)
      : T("Ką konkrečiai sutvarkyti? Parašyk numerį, klientą ar užduotį — nespėliosiu.", "What exactly should I sort out? Give me a plate, a client or a task — I won't guess.", "Что именно сделать? Напиши номер, клиента или задачу — гадать не буду."),
    suggestions: job ? [`${job.plate} ${T("paruošta", "ready", "готово")}`, `${job.plate} ${T("pastaba:", "note:", "заметка:")} `, `${job.plate} ${T("istorija", "history", "история")}`] : [T("Kas negerai?", "What's wrong?", "Что не так?"), T("Mano užduotys", "My tasks", "Мои задачи")],
    plain: true,
  };
};

/* ================================================================== serious & urgent */

const timeline = (ctx: AssistantContext, job: Job, limit = 6): AssistantItem[] =>
  [...job.history]
    .sort((a, b) => b.date.localeCompare(a.date))
    .slice(0, limit)
    .map((event) => ({ title: `${fmt.historyDate(event.date)} · ${event.title}`, detail: `${event.detail ? `${event.detail} · ` : ""}${event.actor || "—"}` }));

const findTarget = (ctx: AssistantContext, parsed: Parsed): Job | undefined => {
  const byPlate = linkJob(ctx, parsed);
  if (byPlate) return byPlate;
  const make = findVehicle(parsed.raw).split(" ")[0];
  if (make) {
    const matches = ctx.store.jobs.filter((job) => job.status !== "done" && job.vehicle.toLowerCase().includes(make.toLowerCase()));
    if (matches.length === 1) return matches[0];
  }
  if (parsed.customers.length === 1) {
    const customer = ctx.store.customers[parsed.customers[0]];
    const jobs = customer ? ctx.store.jobsForCustomer(customer.id).sort((a, b) => b.start.localeCompare(a.start)) : [];
    if (jobs[0]) return jobs[0];
  }
  return ctx.session.lastJobID ? ctx.store.job(ctx.session.lastJobID) : undefined;
};

/** A serious matter: facts first, no jokes, a clear way forward. */
export const serious = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  const job = findTarget(ctx, parsed);
  if (!job) {
    return {
      text: T(
        "Supratau, žiūrim rimtai. Kuris užsakymas ar klientas? Parašyk numerį (pvz. ABC123) arba kliento vardą — surinksiu visą istoriją ir atskirsiu faktus nuo spėlionių.",
        "Understood, taking this seriously. Which order or client? Give me the plate (e.g. ABC123) or the client's name — I'll pull the full history and separate facts from guesses.",
        "Понял, отношусь серьёзно. Какой заказ или клиент? Напиши номер (напр. ABC123) или имя клиента — соберу всю историю и отделю факты от догадок.",
      ),
      plain: true,
    };
  }
  ctx.session.lastJobID = job.id;
  const due = store.dueAmount(job);
  const items: AssistantItem[] = [
    { ...jobLine(store, job), title: `${job.plate || "—"} · ${job.vehicle} · ${job.service}` },
    { title: T("Klientas", "Client", "Клиент"), detail: `${job.customerName} · ${job.customerPhone}` },
    { title: T("Atsakingas", "Responsible", "Ответственный"), detail: job.assignedTo || T("nepriskirtas", "not assigned", "не назначен") },
    { title: T("Darbai", "Steps", "Этапы"), detail: job.steps.map((step) => `${step.isDone ? "✓" : "○"} ${step.title}`).join(" · ") || "—" },
    ...timeline(ctx, job),
  ];
  if (job.checkIn) items.push({ title: T("Priėmimas", "Check-in", "Приёмка"), detail: `${fmt.historyDate(job.checkIn.checkedAt)}${job.checkIn.damageNotes ? ` · ${job.checkIn.damageNotes}` : ""}` });
  if (job.notes) items.push({ title: T("Pastabos", "Notes", "Заметки"), detail: job.notes });
  if (canSeeMoney(store.role)) items.push({ title: T("Mokėjimai", "Payments", "Оплаты"), detail: `${fmt.money(store.paidAmount(job))} / ${jobTotal(job) ? fmt.money(jobTotal(job)) : fmt.servicePrice(0)}${due > 0 ? ` · ${T("liko", "due", "осталось")} ${fmt.money(due)}` : ""}` });
  const text = findContent(parsed.raw, null).slice(0, 160) || T("Problema", "Issue", "Проблема");
  return {
    text: T(
      `Supratau. Surinkau faktus apie ${job.plate || job.vehicle} — tai sistemos įrašai, ne spėlionės. Ko čia nėra, to sistemoje nėra užfiksuota.`,
      `Understood. Here are the facts on ${job.plate || job.vehicle} — system records, not guesses. Anything not here wasn't recorded.`,
      `Понял. Собрал факты по ${job.plate || job.vehicle} — это записи системы, не догадки. Чего здесь нет, того в системе не записано.`,
    ),
    items,
    actions: [
      {
        label: T("Užregistruoti problemą", "Log the issue", "Зарегистрировать проблему"),
        kind: "confirm",
        run: () => {
          const record = newRecord(ctx, "issue", `${job.plate || job.vehicle}: ${text}`, { priority: "high", jobID: job.id, plate: job.plate, assignee: store.staff.find((m) => m.role === "manager" && m.isActive)?.fullName ?? "" });
          store.addSenis(record);
          return { text: T("Problema užregistruota ir matoma vadovui. Sekiu, kol bus uždaryta.", "The issue is logged and visible to the manager. I'll track it until it's closed.", "Проблема зарегистрирована и видна руководителю. Слежу, пока не закроют."), plain: true };
        },
      },
      { label: T("Atidaryti užsakymą", "Open order", "Открыть заказ"), kind: "open", run: () => ctx.openJob(job.id) },
    ],
    suggestions: [`${job.plate} ${T("pastaba:", "note:", "заметка:")} `],
    plain: true,
  };
};

/** Urgent: short, diagnostic, action first. */
export const urgent = (ctx: AssistantContext, parsed: Parsed): AssistantReply | null => {
  const { store } = ctx;
  const job = findTarget(ctx, parsed);
  if (!job) return { text: T("Skubu — duok numerį, tikrinu iškart.", "Urgent — give me the plate, checking right away.", "Срочно — дай номер, проверяю сразу."), plain: true };
  const wantsFinish = tokenize(parsed.raw).some((token) => /^(uzbaig|baigt|atiduo|uzdar|complet|finish|close|hand|заверш|закр|выда)/.test(token));
  if (!wantsFinish) return null;
  ctx.session.lastJobID = job.id;
  const reasons: AssistantItem[] = [];
  if (!store.can("orders.handover")) reasons.push({ title: T("Teisės", "Permissions", "Права"), detail: T("Tavo rolė negali atiduoti automobilio — reikia registratūros ar vadovo.", "Your role can't hand over cars — front desk or manager needed.", "Твоя роль не может выдавать авто — нужен ресепшн или руководитель."), tone: "warn" });
  const open = job.steps.filter((step) => !step.isDone);
  if (open.length) reasons.push({ title: T("Nebaigti darbai", "Open steps", "Незакрытые этапы"), detail: open.map((step) => step.title).join(" · "), tone: "warn" });
  if (job.status === "done") reasons.push({ title: T("Būsena", "Status", "Статус"), detail: T("Jau atiduotas.", "Already handed over.", "Уже выдан."), tone: "ok" });
  if (job.status === "scheduled") reasons.push({ title: T("Būsena", "Status", "Статус"), detail: T("Automobilis dar nepriimtas į studiją.", "The car hasn't been checked in yet.", "Машина ещё не принята."), tone: "warn" });
  const due = store.dueAmount(job);
  if (due > 0 && canSeeMoney(store.role)) reasons.push({ title: T("Mokėjimas", "Payment", "Оплата"), detail: T(`Liko ${fmt.money(due)} — atiduoti galima, bet liks skola.`, `${fmt.money(due)} open — handover is allowed but leaves a debt.`, `Осталось ${fmt.money(due)} — выдать можно, но будет долг.`), tone: "warn" });
  if (jobTotal(job) === 0 && canSeeMoney(store.role)) reasons.push({ title: T("Kaina", "Price", "Цена"), detail: T("Kaina nenustatyta.", "No price set.", "Цена не указана."), tone: "warn" });
  const blocking = reasons.filter((reason) => reason.tone === "warn");
  const actions: AssistantAction[] = [];
  if (store.can("orders.handover") && job.status !== "done") {
    actions.push({ label: open.length ? T("Pažymėti paruoštu", "Mark ready", "Отметить готовым") : T("Atiduoti", "Hand over", "Выдать"), kind: "confirm", run: () => {
      if (open.length || job.status !== "ready") store.completeWork(job.id); else store.handOver(job.id);
      return { text: T("Padaryta. Patikrink užsakymą.", "Done. Check the order.", "Сделано. Проверь заказ."), plain: true };
    } });
  }
  actions.push({ label: T("Atidaryti užsakymą", "Open order", "Открыть заказ"), kind: "open", run: () => ctx.openJob(job.id) });
  return {
    text: blocking.length
      ? T(`${job.plate}: stabdo ${blocking.length} dalykai.`, `${job.plate}: ${blocking.length} things are blocking.`, `${job.plate}: мешают ${blocking.length} пункта.`)
      : T(`${job.plate}: kliūčių nematau.`, `${job.plate}: nothing blocking.`, `${job.plate}: препятствий не вижу.`),
    items: reasons.length ? reasons : [jobLine(store, job)],
    actions,
    plain: true,
  };
};

/* ================================================================== memory */

export const remember = (ctx: AssistantContext, parsed: Parsed, kind: "note" | "decision"): AssistantReply => {
  const text = findContent(parsed.raw, kind === "note" ? "remember" : "decision", ctx.store.staff.map((m) => m.fullName));
  if (!text) return { text: kind === "note" ? T("Ką užsirašyti? Pvz. „atsimink, kad …“", "What should I note? E.g. “remember that …”", "Что запомнить? Напр. «запомни, что …»") : T("Ką sutarėt? Pvz. „sutarėm, kad …“", "What did you agree? E.g. “we agreed that …”", "О чём договорились? Напр. «договорились, что …»") };
  const job = linkJob(ctx, parsed);
  const customer = parsed.customers.length === 1 ? ctx.store.customers[parsed.customers[0]] : undefined;
  const record = newRecord(ctx, kind, text, { jobID: job?.id ?? null, plate: job?.plate ?? parsed.plate ?? "", customerID: customer?.id ?? null });
  ctx.store.addSenis(record);
  return {
    text: kind === "note"
      ? T(`Užsirašiau: „${text}“.`, `Noted: “${text}”.`, `Записал: «${text}».`)
      : T(`Užfiksavau sprendimą: „${text}“ (${fmt.longDate(new Date())}, ${record.createdBy || "—"}).`, `Decision recorded: “${text}” (${fmt.longDate(new Date())}, ${record.createdBy || "—"}).`, `Решение записано: «${text}» (${fmt.longDate(new Date())}, ${record.createdBy || "—"}).`),
    suggestions: [T("Ką atsimeni?", "What do you remember?", "Что помнишь?")],
  };
};

const words = (text: string) => tokenize(text).filter((word) => word.length >= 4);

export const recall = (ctx: AssistantContext, parsed: Parsed, now: Date): AssistantReply => {
  const { store } = ctx;
  let records = store.senis.filter((record) => record.kind === "note" || record.kind === "decision" || record.kind === "issue");
  let label = "";
  if (parsed.dayOffset !== null || parsed.period) {
    const range = parsed.period ? periodRange(parsed.period, now).current : { from: startOfDay(now, parsed.dayOffset ?? 0), to: endOfDay(now, parsed.dayOffset ?? 0), label: "" };
    records = records.filter((record) => Date.parse(record.createdAt) >= range.from.getTime() && Date.parse(record.createdAt) <= range.to.getTime());
    label = range.label || fmt.longDate(range.from);
  }
  const job = linkJob(ctx, parsed);
  const customer = parsed.customers.length === 1 ? store.customers[parsed.customers[0]] : undefined;
  const topic = words(findContent(parsed.raw, "recall"));
  if (job) records = records.filter((record) => record.jobID === job.id || record.plate === job.plate);
  else if (customer) records = records.filter((record) => record.customerID === customer.id || tokenize(record.text).some((word) => tokenize(customer.fullName).includes(word)));
  else if (topic.length && parsed.dayOffset === null && !parsed.period) {
    const hits = records.filter((record) => words(record.text).some((word) => topic.some((wanted) => word.startsWith(wanted.slice(0, 5)))));
    if (hits.length) records = hits;
  }
  // Conversation with Senis on that day, if asked about a day.
  const chats = parsed.dayOffset !== null
    ? store.senis.filter((record) => record.kind === "chat" && record.createdByID === (store.account?.id ?? "") && record.id.endsWith(dayKey(startOfDay(now, parsed.dayOffset ?? 0))))
    : [];
  const chatLines = chats.flatMap((record) => record.text.split("\n")).filter((line) => line.startsWith("me|") || line.includes("|me|")).slice(-6);
  if (!records.length && !chatLines.length) {
    return {
      text: T(
        `Nerandu išsaugoto susitarimo${label ? ` (${label})` : ""}. Jei sutarėt žodžiu — pasakyk „sutarėm, kad …“, ir užsirašysiu, kad kitą kartą nereiktų spėlioti.`,
        `I can't find a saved agreement${label ? ` (${label})` : ""}. If you agreed verbally, say “we agreed that …” and I'll write it down.`,
        `Не нахожу сохранённой договорённости${label ? ` (${label})` : ""}. Если договорились устно — скажи «договорились, что …», и я запишу.`,
      ),
      plain: true,
    };
  }
  const kindTitle = (kind: SenisKind) => (kind === "decision" ? T("Sprendimas", "Decision", "Решение") : kind === "issue" ? T("Problema", "Issue", "Проблема") : T("Pastaba", "Note", "Заметка"));
  const items: AssistantItem[] = records.slice(0, 8).map((record) => ({
    title: `${kindTitle(record.kind)} · ${fmt.historyDate(record.createdAt)} · ${record.createdBy || "—"}`,
    detail: `${record.text}${record.plate ? ` · ${record.plate}` : ""}`,
    tone: record.kind === "decision" ? "accent" : undefined,
    jobID: record.jobID ?? undefined,
  }));
  for (const line of chatLines) {
    const [, , text] = line.split("|");
    items.push({ title: T("Kalbėjom", "We talked", "Говорили"), detail: text ?? line });
  }
  return {
    text: T(`Štai kas užfiksuota${label ? ` (${label})` : ""}:`, `Here's what's on record${label ? ` (${label})` : ""}:`, `Вот что записано${label ? ` (${label})` : ""}:`),
    items,
  };
};

export const forget = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  const topic = words(findContent(parsed.raw, "forget"));
  const candidates = store.senis.filter((record) => (record.kind === "note" || record.kind === "decision") && (record.createdByID === store.account?.id || store.role === "manager"));
  const target = candidates.find((record) => words(record.text).some((word) => topic.some((wanted) => word.startsWith(wanted.slice(0, 5)))));
  if (!target) return { text: T("Nerandu tokios pastabos. Pasakyk tiksliau, ką pamiršti.", "I can't find that note. Tell me more precisely.", "Не нахожу такой заметки. Уточни, что забыть.") };
  return {
    text: T(`Ištrinti: „${target.text}“?`, `Delete: “${target.text}”?`, `Удалить: «${target.text}»?`),
    actions: [{ label: T("Ištrinti", "Delete", "Удалить"), kind: "confirm", run: () => { store.removeSenis(target.id); return { text: T("Ištrinta.", "Deleted.", "Удалено.") }; } }],
  };
};

const dayKey = (date: Date): string => `${date.getFullYear()}-${String(date.getMonth() + 1).padStart(2, "0")}-${String(date.getDate()).padStart(2, "0")}`;

/** Keeps today's conversation with Senis (per person, synced, last 60 lines). */
export const logChat = (ctx: AssistantContext, lines: Array<{ from: "me" | "senis"; text: string }>, now: Date = new Date()) => {
  const { store } = ctx;
  const id = store.account?.id;
  if (!id) return;
  const recordID = `chat-${id}-${dayKey(now)}`;
  const existing = store.senis.find((record) => record.id === recordID);
  const added = lines.map(({ from, text }) => `${fmt.time(now)}|${from}|${text.replace(/\n/g, " ").slice(0, 300)}`);
  const all = [...(existing?.text ? existing.text.split("\n") : []), ...added].slice(-60);
  const record: SenisRecord = existing ? { ...existing, text: all.join("\n") } : { ...newRecord(ctx, "chat", all.join("\n")), id: recordID };
  if (existing) store.updateSenis(record);
  else store.addSenis(record);
};

/* ================================================================== tasks & reminders */

const dueFrom = (parsed: Parsed, now: Date, defaultHour: number): Date | null => {
  if (parsed.inMinutes !== null) return new Date(now.getTime() + parsed.inMinutes * 60_000);
  if (parsed.dayOffset === null && parsed.hour === null) return null;
  let offset = parsed.dayOffset ?? 0;
  const hour = parsed.hour ?? defaultHour;
  const minute = parsed.minute ?? 0;
  let date = new Date(startOfDay(now, offset).getTime() + (hour * 60 + minute) * 60_000);
  if (parsed.dayOffset === null && date.getTime() < now.getTime()) {
    offset = 1;
    date = new Date(startOfDay(now, offset).getTime() + (hour * 60 + minute) * 60_000);
  }
  return date;
};

export const remind = (ctx: AssistantContext, parsed: Parsed, now: Date): AssistantReply => {
  const { store } = ctx;
  const text = findContent(parsed.raw, "remind", store.staff.map((m) => m.fullName));
  if (!text) return { text: T("Apie ką priminti? Pvz. „primink rytoj 9:00 paskambinti klientui“.", "Remind you about what? E.g. “remind me tomorrow 9:00 to call the client”.", "О чём напомнить? Напр. «напомни завтра в 9:00 позвонить клиенту».") };
  const due = dueFrom(parsed, now, 9);
  if (!due) {
    return {
      text: T(`Gerai, priminsiu: „${text}“. Kada? Pvz. „rytoj 9:00“ arba „po 2 val.“`, `Sure, I'll remind you: “${text}”. When? E.g. “tomorrow 9:00” or “in 2 hours”.`, `Хорошо, напомню: «${text}». Когда? Напр. «завтра в 9:00» или «через 2 часа».`),
      suggestions: [`${parsed.raw} ${T("rytoj 9:00", "tomorrow 9:00", "завтра в 9:00")}`, `${parsed.raw} ${T("po 1 val.", "in 1 hour", "через 1 час")}`],
    };
  }
  const assignee = parsed.staff >= 0 ? store.staff[parsed.staff]?.fullName ?? "" : store.account?.fullName ?? "";
  const job = linkJob(ctx, parsed);
  const record = newRecord(ctx, "reminder", text, { dueAt: due.toISOString(), assignee, jobID: job?.id ?? null, plate: job?.plate ?? "" });
  store.addSenis(record);
  ctx.session.lastTaskID = record.id;
  const forWhom = assignee && assignee !== store.account?.fullName ? T(` ${assignee}`, ` ${assignee}`, ` ${assignee}`) : "";
  const defaulted = parsed.hour === null && parsed.inMinutes === null ? T(" (9:00 — jei reikia kito laiko, pasakyk)", " (9:00 — say if you want another time)", " (9:00 — скажи, если нужно другое время)") : "";
  return {
    text: T(`Priminsiu${forWhom} ${when(record.dueAt)}${defaulted}: „${text}“.`, `I'll remind${forWhom || " you"} ${when(record.dueAt)}${defaulted}: “${text}”.`, `Напомню${forWhom} ${when(record.dueAt)}${defaulted}: «${text}».`),
    suggestions: [T("Mano priminimai", "My reminders", "Мои напоминания")],
  };
};

const recordLine = (record: SenisRecord, now: Date): AssistantItem => {
  const late = record.dueAt && Date.parse(record.dueAt) < now.getTime();
  return {
    title: record.text,
    detail: `${when(record.dueAt)}${record.assignee ? ` · ${record.assignee}` : ""}${record.kind === "task" ? ` · ${priorityTitle(record.priority)}` : ""}${record.plate ? ` · ${record.plate}` : ""}`,
    tone: late ? "warn" : record.priority === "critical" || record.priority === "high" ? "accent" : undefined,
    jobID: record.jobID ?? undefined,
  };
};

export const reminders = (ctx: AssistantContext, now: Date): AssistantReply => {
  const list = openOf(ctx, ["reminder"]).filter((record) => mine(ctx, record)).sort((a, b) => (a.dueAt ?? "9").localeCompare(b.dueAt ?? "9"));
  if (!list.length) return { text: T("Priminimų neturi.", "You have no reminders.", "Напоминаний нет.") };
  ctx.session.lastTaskID = list[0].id;
  return { text: T(`Tavo priminimai: ${list.length}.`, `Your reminders: ${list.length}.`, `Твои напоминания: ${list.length}.`), items: list.slice(0, 10).map((record) => recordLine(record, now)), suggestions: [T("Atlikta", "Done", "Готово")] };
};

/** Reminders that are due now and not yet announced on this device. */
export const dueReminders = (ctx: AssistantContext, now: Date, announced: Set<string>): SenisRecord[] =>
  openOf(ctx, ["reminder", "task"]).filter((record) => mine(ctx, record) && record.dueAt && Date.parse(record.dueAt) <= now.getTime() && !announced.has(record.id));

export const task = (ctx: AssistantContext, parsed: Parsed, mode: Mode, now: Date): AssistantReply => {
  const { store } = ctx;
  const text = findContent(parsed.raw, "task", store.staff.map((m) => m.fullName));
  if (!text) return { text: T("Kokia užduotis? Pvz. „sukurk užduotį Tomui patikrinti BMW iki penktadienio“.", "What's the task? E.g. “create a task for Tomas to check the BMW by Friday”.", "Какая задача? Напр. «создай задачу Томасу проверить BMW до пятницы».") };
  const assignee = parsed.staff >= 0 ? store.staff[parsed.staff]?.fullName ?? "" : store.account?.fullName ?? "";
  const due = dueFrom(parsed, now, 18);
  const tokens = parsed.tokens;
  const priority: SenisPriority = tokens.some((token) => token.startsWith("kritin") || token.startsWith("critical") || token.startsWith("критич"))
    ? "critical"
    : mode === "urgent" || tokens.some((token) => token.startsWith("skub") || token.startsWith("svarb") || token.startsWith("important") || token.startsWith("важн"))
      ? "high"
      : "normal";
  const job = linkJob(ctx, parsed);
  return {
    text: T("Sukurti užduotį?", "Create this task?", "Создать задачу?"),
    items: [
      { title: text, detail: `${assignee || "—"} · ${when(due?.toISOString() ?? null)} · ${priorityTitle(priority)}${job ? ` · ${job.plate}` : ""}` },
    ],
    actions: [{
      label: T("Sukurti užduotį", "Create task", "Создать задачу"),
      kind: "confirm",
      run: () => {
        const record = newRecord(ctx, "task", text, { assignee, dueAt: due?.toISOString() ?? null, priority, jobID: job?.id ?? null, plate: job?.plate ?? "" });
        store.addSenis(record);
        ctx.session.lastTaskID = record.id;
        if (assignee && assignee !== store.account?.fullName) store.notify("orders", T("Nauja užduotis", "New task", "Новая задача"), `${assignee}: ${text}`);
        return { text: T(`Užduotis sukurta: „${text}“ → ${assignee || "—"}.`, `Task created: “${text}” → ${assignee || "—"}.`, `Задача создана: «${text}» → ${assignee || "—"}.`) };
      },
    }],
  };
};

export const tasks = (ctx: AssistantContext, parsed: Parsed, now: Date): AssistantReply => {
  const { store } = ctx;
  const everyone = parsed.tokens.some((token) => /^(vis|all|все|komand|team|команд)/.test(token));
  const person = parsed.staff >= 0 ? store.staff[parsed.staff]?.fullName : undefined;
  let list = openOf(ctx, ["task"]);
  if (person) list = list.filter((record) => record.assignee === person);
  else if (!everyone || store.role === "master") list = list.filter((record) => mine(ctx, record));
  list.sort((a, b) => RANK[a.priority] - RANK[b.priority] || (a.dueAt ?? "9").localeCompare(b.dueAt ?? "9"));
  const whose = person ?? (everyone && store.role !== "master" ? T("komandos", "team", "команды") : T("tavo", "your", "твои"));
  if (!list.length) return { text: T(`Atvirų užduočių (${whose}) nėra.`, `No open ${whose} tasks.`, `Открытых задач (${whose}) нет.`), suggestions: [T("Sukurk užduotį …", "Create a task …", "Создай задачу …")] };
  ctx.session.lastTaskID = list[0].id;
  return {
    text: T(`Atviros užduotys (${whose}): ${list.length}.`, `Open ${whose} tasks: ${list.length}.`, `Открытые задачи (${whose}): ${list.length}.`),
    items: list.slice(0, 10).map((record) => recordLine(record, now)),
    suggestions: [T("Užduotis atlikta", "Task done", "Задача выполнена")],
  };
};

export const taskDone = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  const open = openOf(ctx, ["task", "reminder"]);
  const topic = words(findContent(parsed.raw, "taskDone"));
  let target = topic.length ? open.find((record) => words(record.text).some((word) => topic.some((wanted) => word.startsWith(wanted.slice(0, 5))))) : undefined;
  if (!target && ctx.session.lastTaskID) target = open.find((record) => record.id === ctx.session.lastTaskID);
  const minesOpen = open.filter((record) => mine(ctx, record));
  if (!target && minesOpen.length === 1) target = minesOpen[0];
  if (!target) {
    if (!minesOpen.length) return { text: T("Atvirų užduočių ir priminimų neturi.", "You have no open tasks or reminders.", "Открытых задач и напоминаний нет.") };
    return { text: T("Kurią užduotį uždaryti?", "Which one should I close?", "Какую закрыть?"), items: minesOpen.slice(0, 6).map((record) => recordLine(record, new Date())), suggestions: minesOpen.slice(0, 3).map((record) => `${T("Atlikta:", "Done:", "Готово:")} ${record.text}`) };
  }
  if (target.assignee && target.assignee !== store.account?.fullName && target.createdByID !== store.account?.id && store.role === "master") return deny();
  store.updateSenis({ ...target, status: "done", closedAt: new Date().toISOString() });
  ctx.session.lastTaskID = null;
  return { text: T(`Uždaryta: „${target.text}“.`, `Closed: “${target.text}”.`, `Закрыто: «${target.text}».`) };
};

/* ================================================================== history */

export const history = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  const job = findTarget(ctx, parsed);
  if (!job) {
    if (parsed.customers.length > 1) return { text: T("Kurio kliento istoriją? Patikslink.", "Which client's history? Please specify.", "Чью историю? Уточни.") };
    return { text: T("Kurio užsakymo istoriją parodyti? Parašyk numerį.", "Which order's history? Give me the plate.", "Историю какого заказа показать? Напиши номер."), plain: true };
  }
  ctx.session.lastJobID = job.id;
  const events = [...job.history].sort((a, b) => b.date.localeCompare(a.date));
  const last = events.find((event) => event.actor);
  const notes = store.senis.filter((record) => record.jobID === job.id && record.kind !== "chat");
  const items: AssistantItem[] = [
    { title: T("Atsakingas meistras", "Assigned master", "Ответственный мастер"), detail: job.assignedTo || T("nepriskirtas", "not assigned", "не назначен"), tone: job.assignedTo ? undefined : "warn" },
    { title: T("Paskutinis tvarkė", "Last handled by", "Последним занимался"), detail: last ? `${last.actor} · ${fmt.historyDate(last.date)} · ${last.title}` : "—" },
    ...timeline(ctx, job, 8),
    ...notes.slice(0, 4).map((record) => ({ title: `${record.kind === "decision" ? T("Sprendimas", "Decision", "Решение") : record.kind === "issue" ? T("Problema", "Issue", "Проблема") : record.kind === "task" ? T("Užduotis", "Task", "Задача") : T("Pastaba", "Note", "Заметка")} · ${fmt.historyDate(record.createdAt)}`, detail: `${record.text} · ${record.createdBy}` })),
  ];
  if (canSeeMoney(store.role)) {
    for (const payment of store.paymentsFor(job.id)) items.push({ title: `${fmt.historyDate(payment.date)} · ${T("mokėjimas", "payment", "оплата")}`, detail: `${fmt.money(payment.amount)} · ${payment.receivedBy || "—"}` });
  }
  return { text: T(`${job.plate || job.vehicle} istorija:`, `${job.plate || job.vehicle} history:`, `История ${job.plate || job.vehicle}:`), items, actions: [{ label: T("Atidaryti užsakymą", "Open order", "Открыть заказ"), kind: "open", run: () => ctx.openJob(job.id) }] };
};

/** "Kas su tuo BMW?" — the cars of that make, or the one if there is only one. */
export const byMake = (ctx: AssistantContext, parsed: Parsed): AssistantReply | null => {
  const make = findVehicle(parsed.raw).split(" ")[0];
  if (!make) return null;
  const active = ctx.store.jobs.filter((job) => job.vehicle.toLowerCase().includes(make.toLowerCase())).sort((a, b) => (a.status === "done" ? 1 : 0) - (b.status === "done" ? 1 : 0) || b.start.localeCompare(a.start));
  const open = active.filter((job) => job.status !== "done");
  const list = open.length ? open : active.slice(0, 5);
  if (!list.length) return { text: T(`${make} sistemoje nerandu.`, `No ${make} in the system.`, `${make} в системе не нахожу.`) };
  if (list.length === 1) return orderActions(ctx, list[0], parsed);
  return {
    text: T(`Turim ${list.length} ${make} — kurį?`, `There are ${list.length} ${make}s — which one?`, `Есть ${list.length} ${make} — какой?`),
    items: list.slice(0, 8).map((job) => jobLine(ctx.store, job)),
    suggestions: list.slice(0, 4).map((job) => job.plate).filter(Boolean),
  };
};

/* ================================================================== operations */

export const activeOrders = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const active = store.jobs.filter((job) => job.status !== "done");
  const counts = (status: Job["status"]) => active.filter((job) => job.status === status).length;
  const items: AssistantItem[] = [
    { title: T("Užregistruoti", "Booked", "Записаны"), detail: String(counts("scheduled")) },
    { title: T("Studijoje", "In the studio", "В студии"), detail: `${counts("checkedIn") + counts("pending") + counts("inProgress")} · ${T("vykdoma", "in progress", "в работе")} ${counts("inProgress")} · ${T("laukia", "waiting", "ждут")} ${counts("pending")}` },
    { title: T("Paruošta atsiimti", "Ready for pickup", "Готово к выдаче"), detail: String(counts("ready")), tone: counts("ready") ? "ok" : undefined },
  ];
  if (canSeeMoney(store.role)) items.push({ title: T("Aktyvių užsakymų vertė", "Value of active orders", "Сумма активных заказов"), detail: fmt.money(active.reduce((sum, job) => sum + jobTotal(job), 0)) });
  const perMaster = new Map<string, number>();
  for (const job of active) perMaster.set(job.assignedTo || T("nepriskirta", "unassigned", "не назначено"), (perMaster.get(job.assignedTo || T("nepriskirta", "unassigned", "не назначено")) ?? 0) + 1);
  if (perMaster.size) items.push({ title: T("Pagal meistrus", "By master", "По мастерам"), detail: Array.from(perMaster, ([name, count]) => `${name} ${count}`).join(" · ") });
  const oldest = active.filter((job) => job.status !== "scheduled").sort((a, b) => a.start.localeCompare(b.start))[0];
  if (oldest) items.push({ ...jobLine(store, oldest), title: `${T("Ilgiausiai studijoje", "Longest in the studio", "Дольше всех в студии")}: ${oldest.plate || oldest.vehicle} (${Math.max(0, Math.round((now.getTime() - Date.parse(oldest.start)) / DAY))} d.)` });
  return { text: T(`Aktyvių užsakymų: ${active.length}.`, `Active orders: ${active.length}.`, `Активных заказов: ${active.length}.`), items };
};

export const waiting = (ctx: AssistantContext): AssistantReply => {
  const list = ctx.store.jobs.filter((job) => job.status === "pending");
  if (!list.length) return { text: T("Laukiančių automobilių nėra.", "No cars are waiting.", "Ожидающих машин нет.") };
  return {
    text: T(`Laukia: ${list.length}. Priežastis sistemoje žymima pastabose.`, `Waiting: ${list.length}. The reason is kept in the notes.`, `Ждут: ${list.length}. Причина указана в заметках.`),
    items: list.map((job) => ({ ...jobLine(ctx.store, job), detail: job.notes ? job.notes.slice(0, 120) : T("pastabų nėra — priežastis nežinoma", "no notes — reason unknown", "заметок нет — причина неизвестна") })),
  };
};

export const unfinished = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const jobs = store.jobsOn(now).filter((job) => job.status !== "done");
  const due = openOf(ctx, ["task", "reminder"]).filter((record) => record.dueAt && Date.parse(record.dueAt) <= endOfDay(now).getTime() && (record.kind === "task" || mine(ctx, record)));
  if (!jobs.length && !due.length) return { text: T("Šiandien viskas užbaigta.", "Everything for today is done.", "На сегодня всё закончено.") };
  return {
    text: T(`Šiandien nebaigta: ${jobs.length} užs. ir ${due.length} užd./prim.`, `Unfinished today: ${jobs.length} orders and ${due.length} tasks/reminders.`, `Не закончено сегодня: ${jobs.length} заказ(ов) и ${due.length} задач/напоминаний.`),
    items: [...jobs.map((job) => jobLine(store, job)), ...due.map((record) => recordLine(record, now))].slice(0, 12),
  };
};

export const workload = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const horizon = now.getTime() + 7 * DAY;
  const rows = store.staff.filter((member) => member.isActive).map((member) => {
    const mineJobs = store.jobs.filter((job) => job.assignedTo === member.fullName && job.status !== "done");
    const studio = mineJobs.filter((job) => job.status !== "scheduled" && job.status !== "ready").length;
    const upcoming = mineJobs.filter((job) => job.status === "scheduled" && Date.parse(job.start) <= horizon);
    const hours = upcoming.reduce((sum, job) => sum + (Date.parse(job.end) - Date.parse(job.start)) / HOUR, 0);
    const openTasks = openOf(ctx, ["task"]).filter((record) => record.assignee === member.fullName).length;
    return { name: member.fullName, studio, upcoming: upcoming.length, hours: Math.round(hours), openTasks, score: studio * 2 + upcoming.length + openTasks };
  }).sort((a, b) => b.score - a.score);
  if (!rows.length) return { text: T("Komandoje aktyvių darbuotojų nėra.", "No active staff.", "Активных сотрудников нет.") };
  const top = rows[0];
  return {
    text: top.score ? T(`Daugiausia darbo: ${top.name}.`, `Busiest: ${top.name}.`, `Больше всех загружен: ${top.name}.`) : T("Visi laisvi — darbų nepriskirta.", "Everyone is free — nothing assigned.", "Все свободны — ничего не назначено."),
    items: rows.map((row) => ({ title: row.name, detail: `${T("studijoje", "in studio", "в студии")} ${row.studio} · ${T("7 d.", "7 days", "7 дн.")} ${row.upcoming} (${row.hours} ${T("val.", "h", "ч")}) · ${T("užduotys", "tasks", "задачи")} ${row.openTasks}`, tone: row === top && top.score ? "accent" : undefined })),
  };
};

export const efficiency = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const done = store.jobs.filter((job) => job.completedAt && Date.parse(job.completedAt) >= now.getTime() - 60 * DAY);
  const rows = done.map((job) => {
    const begun = job.checkIn ? Date.parse(job.checkIn.checkedAt) : Date.parse(job.start);
    const planned = (Date.parse(job.end) - Date.parse(job.start)) / HOUR;
    const actual = (Date.parse(job.completedAt as string) - begun) / HOUR;
    return { job, over: actual - planned };
  }).filter((row) => Number.isFinite(row.over));
  if (rows.length < 3) return { text: T(`Per mažai baigtų darbų analizei (${rows.length}). Kai bus bent 3 — parodysiu, kur prarandam laiką.`, `Too few finished jobs to analyse (${rows.length}). With at least 3 I'll show where time goes.`, `Слишком мало завершённых работ (${rows.length}). Когда будет хотя бы 3 — покажу, где теряем время.`), plain: true };
  const byService = new Map<string, number[]>();
  for (const row of rows) byService.set(row.job.service, [...(byService.get(row.job.service) ?? []), row.over]);
  const avg = (list: number[]) => list.reduce((a, b) => a + b, 0) / list.length;
  const services = Array.from(byService, ([name, list]) => ({ name, over: avg(list), count: list.length })).sort((a, b) => b.over - a.over);
  const worst = services[0];
  const late = rows.filter((row) => row.over > 0.5).length;
  return {
    text: worst.over > 0.5
      ? T(`Daugiausia laiko prarandam: ${worst.name} (+${worst.over.toFixed(1)} val. vidutiniškai).`, `Most time is lost on: ${worst.name} (+${worst.over.toFixed(1)} h on average).`, `Больше всего времени теряем: ${worst.name} (+${worst.over.toFixed(1)} ч в среднем).`)
      : T("Darbai telpa į planuotą laiką — gerai.", "Jobs fit the planned time — good.", "Работы укладываются в план — хорошо."),
    items: [
      { title: T("Vėlavo", "Ran over", "Превысили время"), detail: `${late} / ${rows.length}` },
      ...services.slice(0, 5).map((row) => ({ title: row.name, detail: `${row.over >= 0 ? "+" : ""}${row.over.toFixed(1)} ${T("val.", "h", "ч")} · ${row.count}×`, tone: row.over > 0.5 ? ("warn" as const) : undefined })),
    ],
    suggestions: worst.over > 0.5 ? [T("Ką patobulinti?", "What should we improve?", "Что улучшить?")] : undefined,
  };
};

export const expenses = (ctx: AssistantContext, parsed: Parsed, now: Date): AssistantReply => {
  const { store } = ctx;
  if (!canSeeMoney(store.role)) return deny();
  const range = periodRange(parsed.period ?? "month", now).current;
  const received = store.movements.filter((movement) => movement.kind === "received" && Date.parse(movement.date) >= range.from.getTime() && Date.parse(movement.date) <= range.to.getTime());
  const rows = new Map<string, number>();
  for (const movement of received) {
    const item = store.inventory.find((entry) => entry.name === movement.itemName);
    rows.set(movement.itemName, (rows.get(movement.itemName) ?? 0) + Math.round(movement.quantity * (item?.pricePerUnit ?? 0)));
  }
  const total = Array.from(rows.values()).reduce((a, b) => a + b, 0);
  return {
    text: T(
      `Medžiagų gauta ${range.label} už ~${fmt.money(total)} (pagal sandėlio vieneto kainas). Atskiros išlaidų apskaitos sistemoje nėra.`,
      `Materials received ${range.label}: ~${fmt.money(total)} (by stock unit prices). The system has no separate expense ledger.`,
      `Материалов получено ${range.label} на ~${fmt.money(total)} (по ценам склада). Отдельного учёта расходов в системе нет.`,
    ),
    items: Array.from(rows, ([name, sum]) => ({ title: name, detail: fmt.money(sum) })).sort((a, b) => b.detail.localeCompare(a.detail)).slice(0, 8),
    plain: true,
  };
};

export const approval = (ctx: AssistantContext, now: Date): AssistantReply => {
  const items = scanIssues(ctx, now).filter((issue) => issue.manager).slice(0, 10).map(issueItem);
  const requests = ctx.store.dataRequests.filter((request) => request.status !== "completed" && request.status !== "rejected");
  for (const request of requests) items.push({ title: T(`Duomenų prašymas: ${request.subjectName}`, `Data request: ${request.subjectName}`, `Запрос данных: ${request.subjectName}`), detail: request.kind, tone: "accent" });
  return {
    text: items.length
      ? T(`Atskiro patvirtinimų proceso sistemoje nėra. Vadovo sprendimo laukia: ${items.length}.`, `There's no separate approval workflow. Waiting for a manager's decision: ${items.length}.`, `Отдельного процесса согласований нет. Решения руководителя ждут: ${items.length}.`)
      : T("Vadovo sprendimo laukiančių dalykų nėra.", "Nothing is waiting for a manager's decision.", "Решения руководителя ничего не ждёт."),
    items,
    plain: true,
  };
};

/* ================================================================== recommendations */

export const recommend = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const issues = scanIssues(ctx, now);
  const count = (prefix: string) => issues.filter((issue) => issue.key.startsWith(prefix)).length;
  const ideas: { title: string; detail: string; weight: number }[] = [];
  if (count("debt:")) ideas.push({ title: T("Mokėjimo nuorodos ir priminimai apie skolas", "Payment links and debt reminders", "Ссылки на оплату и напоминания о долгах"), detail: T(`Dabar ${count("debt:")} atiduoti neapmokėti užsakymai — automatinis SMS su nuoroda grąžintų pinigus greičiau.`, `${count("debt:")} handed-over orders are unpaid — an automatic SMS with a link would bring money in faster.`, `${count("debt:")} выданных заказов не оплачены — авто-SMS со ссылкой ускорит оплату.`), weight: 10 + count("debt:") });
  if (count("lead:")) ideas.push({ title: T("Automatinis atsakymas į užklausas", "Automatic replies to enquiries", "Автоответ на заявки"), detail: T(`${count("lead:")} klientai negavo skambučio laiku — automatinė žinutė ir priminimas registratūrai.`, `${count("lead:")} clients weren't called back in time — an automatic message plus a nudge for the front desk.`, `${count("lead:")} клиентам не перезвонили вовремя — автосообщение и напоминание ресепшну.`), weight: 9 + count("lead:") });
  const repeats = repeatDue(ctx, now).length;
  if (repeats) ideas.push({ title: T("Pakartotinių paslaugų kampanija", "Repeat-service campaign", "Кампания повторных услуг"), detail: T(`${repeats} klientams jau laikas kartoti paslaugą — automatinis priminimas atneštų užsakymų.`, `${repeats} clients are due for a repeat service — an automatic reminder would bring bookings.`, `${repeats} клиентам пора повторить услугу — авто-напоминание принесёт заказы.`), weight: 8 + repeats });
  if (count("stock:")) ideas.push({ title: T("Automatiniai užsakymai tiekėjams", "Automatic supplier orders", "Автозаказы поставщикам"), detail: T(`${count("stock:")} pozicijos žemiau minimumo — užsakymas galėtų išeiti pats, kai likutis nukrenta.`, `${count("stock:")} items are below minimum — the order could go out by itself when stock drops.`, `${count("stock:")} позиций ниже минимума — заказ может уходить сам.`), weight: 7 + count("stock:") });
  if (count("overrun:") || count("noshow:")) ideas.push({ title: T("Tikslesnis planavimas", "More accurate planning", "Точнее планирование"), detail: T("Paslaugų trukmę nustatyti pagal faktinius duomenis, o neatvykusiems — SMS patvirtinimas dieną prieš.", "Set service durations from actual data and send an SMS confirmation the day before.", "Длительность услуг — по фактическим данным, плюс SMS-подтверждение накануне."), weight: 6 + count("overrun:") + count("noshow:") });
  if (count("unassigned:")) ideas.push({ title: T("Automatinis meistro priskyrimas", "Automatic master assignment", "Автоназначение мастера"), detail: T(`${count("unassigned:")} užsakymai be meistro — priskirti pagal krūvį automatiškai.`, `${count("unassigned:")} orders without a master — assign by workload automatically.`, `${count("unassigned:")} заказов без мастера — назначать по загрузке автоматически.`), weight: 6 + count("unassigned:") });
  const noPhotos = store.jobs.filter((job) => job.status === "done" && job.photos.length === 0).length;
  if (noPhotos) ideas.push({ title: T("Privalomos nuotraukos prieš ir po", "Mandatory before/after photos", "Обязательные фото до/после"), detail: T(`${noPhotos} atiduoti užsakymai be nuotraukų — apsauga ginčuose ir medžiaga socialiniams tinklams.`, `${noPhotos} handed-over orders have no photos — protection in disputes and content for social media.`, `${noPhotos} выданных заказов без фото — защита в спорах и контент для соцсетей.`), weight: 5 });
  ideas.push({ title: T("Online rezervacija svetainėje", "Online booking on the website", "Онлайн-запись на сайте"), detail: T("Užklausa iš svetainės iškart patenka į grafiką ir laisvą boksą.", "A website request lands straight in the schedule and a free bay.", "Заявка с сайта сразу попадает в расписание и свободный бокс."), weight: 4 });
  ideas.push({ title: T("Kliento būsenos puslapis", "Client status page", "Страница статуса для клиента"), detail: T("Klientas mato, kiek liko iki „paruošta“ — mažiau skambučių registratūrai.", "The client sees how close the car is to “ready” — fewer calls to the front desk.", "Клиент видит, сколько осталось до «готово» — меньше звонков."), weight: 3 });
  ideas.push({ title: T("Balso komandos Seniui", "Voice commands for Senis", "Голосовые команды Сенису"), detail: T("Meistrai boksuose galėtų atnaujinti būseną balsu, nenusiimdami pirštinių.", "Masters in the bays could update status by voice without taking gloves off.", "Мастера могли бы менять статус голосом, не снимая перчаток."), weight: 2 });
  ideas.sort((a, b) => b.weight - a.weight);
  return {
    text: T("Pagal tai, ką matau duomenyse, kitam etapui siūlyčiau:", "Based on what I see in the data, for the next phase I'd build:", "По тому, что вижу в данных, на следующий этап предложил бы:"),
    items: ideas.slice(0, 6).map((idea, index) => ({ title: `${index + 1}. ${idea.title}`, detail: idea.detail, tone: index < 2 ? ("accent" as const) : undefined })),
  };
};

export { SUGGEST };
