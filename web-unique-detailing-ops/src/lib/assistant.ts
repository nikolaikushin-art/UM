/**
 * The studio assistant — an agent that runs entirely on the device.
 *
 * No external AI service, no API keys, nothing leaves the studio. It reads the
 * same data the screens show, understands Lithuanian, English and Russian
 * (typos and any word order — see assistantNlu.ts), remembers which car or
 * client the conversation is about, and can operate the whole system: every
 * change comes back as a proposal the person confirms, and every proposal is
 * checked against the signed-in role's permissions.
 *
 * The same engine exists in Kotlin (AssistantEngine.kt) and Swift
 * (AssistantEngine.swift) with the same intents and replies.
 */
import { calendarBays, type BayOption } from "./calendar";
import { jobBayID, placeLabel } from "./zones";
import {
  L10n,
  type AppLanguage,
  canSeeMoney,
  jobProgress,
  jobStatusTitle,
  jobTotal,
  uuid,
  vehicleAsset,
  type Customer,
  type Job,
  type JobStatus,
  type Permission,
  type PaymentMethod,
  type ServiceItem,
  type SupplierOrder,
} from "./domain";
import * as fmt from "./format";
import { findNoteText, findPersonName, findVehicle, osa, understand, type Parsed, type PeriodKind } from "./assistantNlu";
import type { useStore } from "./store";
import * as Senis from "./senis";
import * as LEX from "./assistantLexicon";

type Store = ReturnType<typeof useStore>;
const T = L10n.t;

export interface AssistantItem {
  title: string;
  detail?: string;
  tone?: "ok" | "warn" | "accent";
  jobID?: string;
}

export interface AssistantAction {
  label: string;
  /** confirm: changes data after the person agrees · open: navigates · copy: copies text. */
  kind: "confirm" | "open" | "copy";
  run: () => AssistantReply | void;
}

export interface AssistantReply {
  text: string;
  /** No personality touch: denials, honest "not sure", serious and urgent replies. */
  plain?: boolean;
  items?: AssistantItem[];
  actions?: AssistantAction[];
  suggestions?: string[];
  supplierOrders?: SupplierOrder[];
  /** The device engine didn't understand: the app may ask the server AI (Senis' big brain). */
  unknown?: boolean;
}

export interface AssistantSession {
  lastJobID: string | null;
  lastCustomerID: string | null;
  /** Last task or reminder talked about, for "atlikta" / "done". */
  lastTaskID: string | null;
  /** Replies so far, so the voice varies instead of repeating itself. */
  turn: number;
  /** Critical issues Senis already raised on his own in this conversation. */
  nudged: string[];
}

export interface AssistantContext {
  store: Store;
  session: AssistantSession;
  openJob: (id: string) => void;
  /** Opens a tab or studio section; false when the role cannot see it. */
  navigate: (target: string) => boolean;
  now?: Date;
}

export const newSession = (): AssistantSession => ({ lastJobID: null, lastCustomerID: null, lastTaskID: null, turn: 0, nudged: [] });

/* ================================================================ helpers */

const DAY_MS = 86_400_000;
const GRID_START = 8;
const GRID_END = 21;

export const startOfDay = (date: Date, offset = 0): Date => new Date(date.getFullYear(), date.getMonth(), date.getDate() + offset);
export const endOfDay = (date: Date, offset = 0): Date => new Date(startOfDay(date, offset + 1).getTime() - 1);
const startOfWeek = (date: Date): Date => startOfDay(date, -((date.getDay() + 6) % 7));

export interface Range { from: Date; to: Date; label: string }

export const periodRange = (kind: PeriodKind, now: Date): { current: Range; previous: Range } => {
  const y = now.getFullYear();
  const m = now.getMonth();
  switch (kind) {
    case "yesterday":
      return {
        current: { from: startOfDay(now, -1), to: endOfDay(now, -1), label: T("vakar", "yesterday", "вчера") },
        previous: { from: startOfDay(now, -2), to: endOfDay(now, -2), label: T("užvakar", "the day before", "позавчера") },
      };
    case "week": {
      const from = startOfWeek(now);
      return {
        current: { from, to: endOfDay(now), label: T("šią savaitę", "this week", "на этой неделе") },
        previous: { from: new Date(from.getTime() - 7 * DAY_MS), to: new Date(from.getTime() - 1), label: T("praeitą savaitę", "last week", "на прошлой неделе") },
      };
    }
    case "lastWeek": {
      const thisWeek = startOfWeek(now);
      const from = new Date(thisWeek.getTime() - 7 * DAY_MS);
      return {
        current: { from, to: new Date(thisWeek.getTime() - 1), label: T("praeitą savaitę", "last week", "на прошлой неделе") },
        previous: { from: new Date(from.getTime() - 7 * DAY_MS), to: new Date(from.getTime() - 1), label: T("užpraeitą savaitę", "the week before", "на позапрошлой неделе") },
      };
    }
    case "month":
      return {
        current: { from: new Date(y, m, 1), to: endOfDay(now), label: T("šį mėnesį", "this month", "в этом месяце") },
        previous: { from: new Date(y, m - 1, 1), to: new Date(new Date(y, m, 1).getTime() - 1), label: T("praeitą mėnesį", "last month", "в прошлом месяце") },
      };
    case "lastMonth":
      return {
        current: { from: new Date(y, m - 1, 1), to: new Date(new Date(y, m, 1).getTime() - 1), label: T("praeitą mėnesį", "last month", "в прошлом месяце") },
        previous: { from: new Date(y, m - 2, 1), to: new Date(new Date(y, m - 1, 1).getTime() - 1), label: T("užpraeitą mėnesį", "the month before", "в позапрошлом месяце") },
      };
    case "year":
      return {
        current: { from: new Date(y, 0, 1), to: endOfDay(now), label: T("šiais metais", "this year", "в этом году") },
        previous: { from: new Date(y - 1, 0, 1), to: new Date(new Date(y, 0, 1).getTime() - 1), label: T("praeitais metais", "last year", "в прошлом году") },
      };
    case "lastYear":
      return {
        current: { from: new Date(y - 1, 0, 1), to: new Date(new Date(y, 0, 1).getTime() - 1), label: T("praeitais metais", "last year", "в прошлом году") },
        previous: { from: new Date(y - 2, 0, 1), to: new Date(new Date(y - 1, 0, 1).getTime() - 1), label: T("užpraeitais metais", "the year before", "в позапрошлом году") },
      };
    default:
      return {
        current: { from: startOfDay(now), to: endOfDay(now), label: T("šiandien", "today", "сегодня") },
        previous: { from: startOfDay(now, -1), to: endOfDay(now, -1), label: T("vakar", "yesterday", "вчера") },
      };
  }
};

export const dayLabel = (offset: number, now: Date): string => {
  if (offset === 0) return T("šiandien", "today", "сегодня");
  if (offset === 1) return T("rytoj", "tomorrow", "завтра");
  if (offset === 2) return T("poryt", "the day after tomorrow", "послезавтра");
  if (offset === -1) return T("vakar", "yesterday", "вчера");
  const date = startOfDay(now, offset);
  return `${fmt.weekdayName(date)}, ${fmt.longDate(date)}`;
};

export const change = (current: number, previous: number): string => {
  if (previous <= 0) return current > 0 ? T("naujai", "new", "впервые") : "—";
  const pct = Math.round(((current - previous) / previous) * 100);
  return `${pct > 0 ? "+" : ""}${pct} %`;
};

export const firstName = (full: string): string => full.split(" ")[0] ?? full;
export const digitsTail = (phone: string): string => phone.replace(/\D/g, "").slice(-8);

export const deny = (): AssistantReply => ({
  plain: true,
  text: T("Jūsų rolė neturi teisės šiam veiksmui. Paprašykite vadovo.", "Your role is not allowed to do this. Ask the manager.", "У вашей роли нет права на это действие. Обратитесь к руководителю."),
});

export const SUGGEST = (): string[] => [
  T("Dienos santrauka", "Today's summary", "Сводка дня"),
  T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"),
  T("Pajamos šį mėnesį", "Revenue this month", "Выручка за месяц"),
  T("Ko trūksta sandėlyje?", "What is low in stock?", "Чего не хватает на складе?"),
];

const methodTitle = (method: PaymentMethod): string =>
  ({ cash: T("grynais", "cash", "наличными"), card: T("kortele", "card", "картой"), transfer: T("pavedimu", "transfer", "переводом"), online: T("internetu", "online", "онлайн") })[method];

export const jobLine = (store: Store, job: Job): AssistantItem => {
  const due = store.dueAmount(job);
  let price = "";
  if (canSeeMoney(store.role)) {
    if (due > 0 && job.status === "done") price = ` · ${T("skola", "due", "долг")} ${fmt.money(due)}`;
    else price = ` · ${jobTotal(job) > 0 ? fmt.money(jobTotal(job)) : fmt.servicePrice(0)}`;
  }
  return {
    title: `${job.plate || "—"} · ${job.vehicle}`,
    detail: `${jobStatusTitle[job.status]} · ${job.service}${job.assignedTo ? ` · ${job.assignedTo}` : ""}${price}`,
    tone: job.status === "ready" ? "ok" : due > 0 && job.status === "done" ? "warn" : undefined,
    jobID: job.id,
  };
};

export const timeLine = (store: Store, job: Job): AssistantItem => ({
  ...jobLine(store, job),
  title: `${fmt.time(job.start)}–${fmt.time(job.end)} · ${job.plate || job.vehicle}`,
  detail: `${job.vehicle} · ${job.service} · ${job.assignedTo || "—"} · ${placeLabel(store.zones, store.bays, job)}`,
});

export const normPlate = (plate: string): string => plate.replace(/[\s-]/g, "").toUpperCase();

export const findJobByPlate = (store: Store, plate: string): Job | null =>
  [...store.jobs]
    .filter((job) => normPlate(job.plate) === plate)
    .sort((a, b) => (a.status === "done" ? 1 : 0) - (b.status === "done" ? 1 : 0) || b.start.localeCompare(a.start))[0] ?? null;

/* ---------------------------------------------------------------- schedule */

/** Bookable bays from Studio → Zones and bays, zone by zone. */
const bayList = (store: Store): BayOption[] => calendarBays(store.zones, store.bays).filter((bay) => bay.bookable);

interface Slot { bay: BayOption; start: Date; end: Date }

/** Free windows in the bay schedule (the app's schedule grid runs 8:00–21:00). */
export const freeSlots = (store: Store, offset: number, hours: number, now: Date): Slot[] => {
  const day = startOfDay(now, offset);
  const jobs = store.jobsOn(day);
  let open = new Date(day.getFullYear(), day.getMonth(), day.getDate(), GRID_START).getTime();
  const close = new Date(day.getFullYear(), day.getMonth(), day.getDate(), GRID_END).getTime();
  if (offset === 0) {
    const half = 30 * 60_000;
    open = Math.max(open, Math.ceil(now.getTime() / half) * half);
  }
  const need = Math.max(0.5, hours) * 3_600_000;
  const slots: Slot[] = [];
  for (const bay of bayList(store)) {
    const busy = jobs
      .filter((job) => jobBayID(job) === bay.id)
      .map((job) => [Date.parse(job.start), Date.parse(job.end)] as const)
      .sort((a, b) => a[0] - b[0]);
    let cursor = open;
    for (const [start, end] of busy) {
      if (start - cursor >= need) slots.push({ bay, start: new Date(cursor), end: new Date(start) });
      cursor = Math.max(cursor, end);
    }
    if (close - cursor >= need) slots.push({ bay, start: new Date(cursor), end: new Date(close) });
  }
  return slots.sort((a, b) => a.start.getTime() - b.start.getTime());
};

const conflictAt = (store: Store, bay: BayOption, start: Date, end: Date): Job | null =>
  store.jobsOn(start).find((job) => jobBayID(job) === bay.id && job.status !== "done" && Date.parse(job.start) < end.getTime() && Date.parse(job.end) > start.getTime()) ?? null;

/* ================================================================ intents */

const help = (): AssistantReply => ({
  text: T(
    "Aš — Senis. Žinau visą studiją ir galiu ją valdyti. Rašyk paprastai, kaip kolegai:",
    "I'm Senis. I know the whole studio and can run it. Write plainly, like to a colleague:",
    "Я — Сенис. Знаю всю студию и могу ей управлять. Пиши просто, как коллеге:",
  ),
  items: [
    { title: T("Diena ir grafikas", "Day and schedule", "День и расписание"), detail: T("„Dienos santrauka“, „Grafikas rytoj“, „Laisvas laikas penktadienį“", "“Today's summary”, “Schedule tomorrow”, “Free time on Friday”", "«Сводка дня», «Расписание на завтра», «Свободное время в пятницу»") },
    { title: T("Užsakymai", "Orders", "Заказы"), detail: T("„ABC 123“, „ABC 123 paruošta“, „apmokėjo 180 kortele“, „priskirk Tomui“, „pastaba: …“, „išrašyk sąskaitą“", "“ABC 123”, “ABC 123 ready”, “paid 180 by card”, “assign to Tomas”, “note: …”, “issue invoice”", "«ABC 123», «ABC 123 готово», «оплатил 180 картой», «назначь Томасу», «заметка: …», «выставь счёт»") },
    { title: T("Rezervacija", "Booking", "Запись"), detail: T("„Rezervacija Jonas Petraitis +37061234567 BMW X5 ABC123 poliravimas rytoj 10:00“ — be laiko parinksiu laisvą", "“Book Jonas Petraitis +37061234567 BMW X5 ABC123 polishing tomorrow 10:00” — without a time I pick a free slot", "«Запиши Jonas Petraitis +37061234567 BMW X5 ABC123 полировка завтра 10:00» — без времени подберу свободное") },
    { title: T("Klientai ir užklausos", "Clients and enquiries", "Клиенты и заявки"), detail: T("„Klientas Petraitis“, „Naujas klientas …“, „Nauja užklausa …“, „Kam perskambinti?“, „Kam priminti?“", "“Client Petraitis”, “New client …”, “New lead …”, “Who to call back?”, “Who to remind?”", "«Клиент Petraitis», «Новый клиент …», «Новая заявка …», «Кому перезвонить?», «Кому напомнить?»") },
    { title: T("Pinigai ir ataskaitos", "Money and reports", "Деньги и отчёты"), detail: T("„Pajamos šį mėnesį“, „Skolos“, „Ataskaita už savaitę“, „Populiariausios paslaugos“", "“Revenue this month”, “Debts”, “Report for the week”, “Top services”", "«Выручка за месяц», «Долги», «Отчёт за неделю», «Популярные услуги»") },
    { title: T("Sandėlis ir kainos", "Warehouse and prices", "Склад и цены"), detail: T("„Ko trūksta?“, „Kiek liko Koch?“, „Gavome 5 l …“, „Užsakyk tiekėjams“, „Kiek kainuoja PPF?“", "“What is low?”, “How much Koch is left?”, “Received 5 l …”, “Order from suppliers”, “Price of PPF?”", "«Чего не хватает?», «Сколько осталось Koch?», «Получили 5 л …», «Закажи у поставщиков», «Сколько стоит PPF?»") },
    { title: T("Komanda", "Team", "Команда"), detail: T("„Kas dirba?“, „Kiek atliko Tomas šią savaitę?“, „Pradėk pamainą“", "“Who is working?”, “How much did Tomas do this week?”, “Start shift”", "«Кто на смене?», «Сколько сделал Томас за неделю?», «Начни смену»") },
    { title: T("Sistema", "System", "Система"), detail: T("„Atidaryk sandėlį“, „Sinchronizuok“, „Kalba anglų“, „Tamsi tema“, „Užrakink“", "“Open warehouse”, “Sync”, “Language Russian”, “Dark theme”, “Lock”", "«Открой склад», «Синхронизируй», «Язык английский», «Тёмная тема», «Заблокируй»") },
    { title: T("Sargas", "Guard", "Охрана"), detail: T("„Ką daryti dabar?“, „Kas negerai?“, „Kas vėluoja?“, „Didžiausia problema“, „Kas šiandien nebaigta?“", "“What should I do now?”, “What's wrong?”, “What's late?”, “Biggest problem”, “What's unfinished today?”", "«Что делать сейчас?», «Что не так?», «Что просрочено?», «Главная проблема», «Что не закончено сегодня?»") },
    { title: T("Užduotys ir priminimai", "Tasks and reminders", "Задачи и напоминания"), detail: T("„Sukurk užduotį Tomui …“, „Mano užduotys“, „Primink rytoj 9:00 …“, „Atlikta“", "“Create a task for Tomas …”, “My tasks”, “Remind me tomorrow 9:00 …”, “Done”", "«Создай задачу Томасу …», «Мои задачи», «Напомни завтра в 9:00 …», «Готово»") },
    { title: T("Atmintis", "Memory", "Память"), detail: T("„Atsimink, kad …“, „Sutarėm, kad …“, „Ką vakar sutarėm?“, „Kas paskutinis tvarkė ABC123?“", "“Remember that …”, “We agreed that …”, “What did we agree yesterday?”, “Who last handled ABC123?”", "«Запомни, что …», «Договорились, что …», «О чём договорились вчера?», «Кто последним занимался ABC123?»") },
    { title: T("Vadovui", "For the manager", "Руководителю"), detail: T("„Darbo krūvis“, „Kur prarandam laiką?“, „Išlaidos šį mėnesį“, „Ką kurti kitam etapui?“", "“Workload”, “Where are we losing time?”, “Expenses this month”, “What should we build next?”", "«Загрузка», «Где теряем время?», «Расходы за месяц», «Что строить дальше?»") },
  ],
  suggestions: SUGGEST(),
});

const summary = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const today = store.jobsOn(now);
  const items: AssistantItem[] = [
    { title: T("Šiandien užsakymų", "Orders today", "Заказов сегодня"), detail: `${today.length} · ${T("laukia", "upcoming", "ожидают")} ${today.filter((job) => job.status === "scheduled").length} · ${T("vykdoma", "in progress", "в работе")} ${today.filter((job) => job.status === "inProgress").length}` },
    { title: T("Studijoje dabar", "In the studio now", "В студии сейчас"), detail: `${store.jobsInStudio.length} · ${T("paruošta atsiimti", "ready for pickup", "готово к выдаче")} ${store.readyJobs.length}`, tone: store.readyJobs.length ? "ok" : undefined },
  ];
  if (canSeeMoney(store.role)) {
    items.push({ title: T("Pajamos šiandien", "Revenue today", "Выручка сегодня"), detail: `${fmt.money(store.todayRevenue)} · ${T("mėnesį", "month", "за месяц")} ${fmt.money(store.revenueThisMonth)}` });
    if (store.totalDebt > 0) items.push({ title: T("Neapmokėta", "Unpaid", "Не оплачено"), detail: `${fmt.money(store.totalDebt)} · ${store.debtJobs.length}`, tone: "warn" });
  }
  if (store.account && store.role === "master") {
    const mine = today.filter((job) => job.assignedTo === store.account?.fullName);
    items.push({ title: T("Mano darbai šiandien", "My jobs today", "Мои работы сегодня"), detail: String(mine.length), tone: "accent" });
  }
  if (store.can("inventory.read") && store.lowStockItems.length) items.push({ title: T("Baigiasi sandėlyje", "Running low", "Заканчивается"), detail: store.lowStockItems.map((item) => item.name).slice(0, 3).join(", "), tone: "warn" });
  const overdue = store.leadsAwaitingCallback.filter((lead) => lead.callbackAt && Date.parse(lead.callbackAt) < now.getTime());
  if (store.leadsAwaitingCallback.length) items.push({ title: T("Laukia skambučio", "Awaiting a call", "Ждут звонка"), detail: `${store.leadsAwaitingCallback.length}${overdue.length ? ` · ${T("vėluoja", "overdue", "просрочено")} ${overdue.length}` : ""}`, tone: overdue.length ? "warn" : "accent" });
  const next = today.filter((job) => job.status === "scheduled" && Date.parse(job.start) >= now.getTime() - 3_600_000).sort((a, b) => a.start.localeCompare(b.start))[0];
  if (next) items.push({ ...timeLine(store, next), title: `${T("Kitas", "Next", "Следующий")}: ${fmt.time(next.start)} · ${next.plate || next.vehicle}` });
  items.push({ title: T("Mano pamaina", "My shift", "Моя смена"), detail: store.isOnShift ? fmt.duration(store.shiftSeconds) : T("nepradėta", "not started", "не начата") });
  const myTasks = store.senis.filter((record) => record.kind === "task" && record.status === "open" && record.assignee === store.account?.fullName).length;
  if (myTasks) items.push({ title: T("Mano užduotys", "My tasks", "Мои задачи"), detail: String(myTasks), tone: "accent" });
  const extra = Senis.nudge(ctx, now);
  if (extra) items.push(extra);
  const quiet = today.length === 0 && store.jobsInStudio.length === 0;
  return {
    text: quiet ? T("Šiandien užsakymų dar nėra.", "No orders today yet.", "Сегодня заказов пока нет.") : T("Štai kaip atrodo diena:", "Here is the day at a glance:", "Вот день в цифрах:"),
    items,
    suggestions: [T("Grafikas rytoj", "Schedule tomorrow", "Расписание на завтра"), T("Kas paruošta atsiimti?", "What is ready for pickup?", "Что готово к выдаче?"), T("Kam perskambinti?", "Who to call back?", "Кому перезвонить?")],
  };
};

const schedule = (ctx: AssistantContext, offset: number, now: Date): AssistantReply => {
  const { store } = ctx;
  const jobs = store.jobsOn(startOfDay(now, offset)).sort((a, b) => a.start.localeCompare(b.start));
  const label = dayLabel(offset, now);
  const freeChip = T(`Laisvas laikas ${label}`, `Free time ${label}`, `Свободное время ${label}`);
  if (!jobs.length) return { text: T(`${label}: užsakymų nesuplanuota.`, `${label}: nothing scheduled.`, `${label}: ничего не запланировано.`), suggestions: [freeChip] };
  const hours = jobs.reduce((sum, job) => sum + (Date.parse(job.end) - Date.parse(job.start)) / 3_600_000, 0);
  return {
    text: T(`${label}: ${jobs.length} užs., ~${Math.round(hours)} val. darbo.`, `${label}: ${jobs.length} orders, ~${Math.round(hours)} h of work.`, `${label}: ${jobs.length} заказ(ов), ~${Math.round(hours)} ч работы.`),
    items: jobs.map((job) => timeLine(store, job)),
    suggestions: [freeChip],
  };
};

const slotsReply = (ctx: AssistantContext, offset: number, service: ServiceItem | null, now: Date): AssistantReply => {
  const hours = service?.hours ?? 1;
  const slots = freeSlots(ctx.store, offset, hours, now);
  const label = dayLabel(offset, now);
  if (!slots.length) return { text: T(`${label} laisvo laiko ${hours} val. nėra.`, `No free ${hours} h window ${label}.`, `${label} нет свободного окна на ${hours} ч.`), suggestions: [T("Laisvas laikas rytoj", "Free time tomorrow", "Свободное время завтра")] };
  return {
    text: T(
      `Laisvas laikas ${label}${service ? ` (${service.name}, ${hours} val.)` : ""}:`,
      `Free time ${label}${service ? ` (${service.name}, ${hours} h)` : ""}:`,
      `Свободно ${label}${service ? ` (${service.name}, ${hours} ч)` : ""}:`,
    ),
    items: slots.slice(0, 8).map((slot) => ({ title: `${fmt.time(slot.start)}–${fmt.time(slot.end)}`, detail: slot.bay.label, tone: "ok" as const })),
  };
};

const revenue = (ctx: AssistantContext, period: PeriodKind, now: Date): AssistantReply => {
  const { store } = ctx;
  if (!canSeeMoney(store.role)) return deny();
  const { current, previous } = periodRange(period, now);
  const total = store.revenue(current.from, current.to);
  const before = store.revenue(previous.from, previous.to);
  const done = store.jobsCompleted(current.from, current.to);
  const average = done.length ? Math.round(done.reduce((sum, job) => sum + jobTotal(job), 0) / done.length) : 0;
  const byMethod = new Map<PaymentMethod, number>();
  for (const payment of store.payments) {
    const at = Date.parse(payment.date);
    if (at < current.from.getTime() || at > current.to.getTime()) continue;
    byMethod.set(payment.method, (byMethod.get(payment.method) ?? 0) + payment.amount);
  }
  const items: AssistantItem[] = [
    { title: T(`Palyginti su: ${previous.label}`, `Compared with ${previous.label}`, `По сравнению: ${previous.label}`), detail: `${fmt.money(before)} · ${change(total, before)}`, tone: total >= before ? "ok" : "warn" },
    // Payments (money in) and handed-over order value are different numbers: say which is which.
    { title: T("Atiduota užsakymų", "Orders handed over", "Выдано заказов"), detail: done.length ? `${done.length} · ${T("už", "worth", "на")} ${fmt.money(done.reduce((sum, job) => sum + jobTotal(job), 0))}` : "0" },
  ];
  if (average > 0) items.push({ title: T("Vidutinis čekis", "Average order", "Средний чек"), detail: fmt.money(average) });
  for (const [method, amount] of byMethod) if (amount !== 0) items.push({ title: methodTitle(method), detail: fmt.money(amount) });
  if (store.totalDebt > 0) items.push({ title: T("Dar neapmokėta (visa)", "Still unpaid (all)", "Ещё не оплачено (всего)"), detail: fmt.money(store.totalDebt), tone: "warn" });
  return {
    text: T(`Gauta mokėjimų ${current.label}: ${fmt.money(total)}.`, `Payments received ${current.label}: ${fmt.money(total)}.`, `Получено оплат ${current.label}: ${fmt.money(total)}.`),
    items,
    suggestions: [T("Ataskaita už mėnesį", "Report for the month", "Отчёт за месяц"), T("Skolos", "Debts", "Долги")],
  };
};

const debts = (ctx: AssistantContext): AssistantReply => {
  const { store } = ctx;
  if (!canSeeMoney(store.role)) return deny();
  const jobs = [...store.debtJobs].sort((a, b) => store.dueAmount(b) - store.dueAmount(a));
  if (!jobs.length) return { text: T("Skolų nėra — visi atiduoti užsakymai apmokėti.", "No debts — every handed-over order is paid.", "Долгов нет — все выданные заказы оплачены.") };
  return {
    text: T(`Neapmokėta ${fmt.money(store.totalDebt)} (${jobs.length}).`, `${fmt.money(store.totalDebt)} unpaid (${jobs.length}).`, `Не оплачено ${fmt.money(store.totalDebt)} (${jobs.length}).`),
    items: jobs.slice(0, 10).map((job) => ({ ...jobLine(store, job), detail: `${job.customerName} · ${job.customerPhone} · ${T("skola", "due", "долг")} ${fmt.money(store.dueAmount(job))}` })),
  };
};

const ready = (ctx: AssistantContext): AssistantReply => {
  const { store } = ctx;
  const jobs = store.readyJobs;
  if (!jobs.length) return { text: T("Šiuo metu paruoštų atsiimti nėra.", "Nothing is ready for pickup right now.", "Сейчас готовых к выдаче нет.") };
  return {
    text: T(`Paruošta atsiimti: ${jobs.length}.`, `Ready for pickup: ${jobs.length}.`, `Готово к выдаче: ${jobs.length}.`),
    items: jobs.map((job) => ({ ...jobLine(store, job), detail: `${job.customerName} · ${job.customerPhone}${canSeeMoney(store.role) && store.dueAmount(job) > 0 ? ` · ${T("mokėti", "to pay", "к оплате")} ${fmt.money(store.dueAmount(job))}` : ""}` })),
  };
};

const inStudio = (ctx: AssistantContext): AssistantReply => {
  const jobs = ctx.store.jobsInStudio;
  if (!jobs.length) return { text: T("Studijoje automobilių nėra.", "There are no cars in the studio.", "В студии нет автомобилей.") };
  return {
    text: T(`Studijoje: ${jobs.length}.`, `In the studio: ${jobs.length}.`, `В студии: ${jobs.length}.`),
    items: jobs.map((job) => ({ ...jobLine(ctx.store, job), detail: `${jobStatusTitle[job.status]} · ${Math.round(jobProgress(job) * 100)} % · ${job.assignedTo || "—"} · ${T("iki", "until", "до")} ${fmt.time(job.end)}` })),
  };
};

export const supplierOrder = (ctx: AssistantContext): AssistantReply => {
  if (!ctx.store.can("inventory.manage")) return deny();
  const orders = ctx.store.reorderLowStock();
  if (!orders.length) return { text: T("Šiuo metu nieko nereikia užsakyti.", "Nothing needs ordering right now.", "Сейчас ничего заказывать не нужно.") };
  return { text: T("Laiškai tiekėjams paruošti — peržiūrėkite ir išsiųskite.", "Supplier e-mails are ready — review and send.", "Письма поставщикам готовы — проверьте и отправьте."), supplierOrders: orders };
};

const stock = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  if (!store.can("inventory.read")) return deny();
  if (parsed.item >= 0 && store.inventory[parsed.item]) {
    const item = store.inventory[parsed.item];
    const items: AssistantItem[] = [
      { title: T("Talpa / minimumas", "Capacity / minimum", "Ёмкость / минимум"), detail: `${fmt.quantity(item.capacity, item.unit)} / ${fmt.quantity(item.lowThreshold, item.unit)}`, tone: item.quantity <= item.lowThreshold ? "warn" : "ok" },
    ];
    if (item.supplier) items.push({ title: T("Tiekėjas", "Supplier", "Поставщик"), detail: `${item.supplier}${item.supplierEmail ? ` · ${item.supplierEmail}` : ""}` });
    return {
      text: T(`${item.name}: liko ${fmt.quantity(item.quantity, item.unit)}.`, `${item.name}: ${fmt.quantity(item.quantity, item.unit)} left.`, `${item.name}: осталось ${fmt.quantity(item.quantity, item.unit)}.`),
      items,
      suggestions: [T(`Gavome 1 ${item.unit} ${item.name}`, `Received 1 ${item.unit} ${item.name}`, `Получили 1 ${item.unit} ${item.name}`)],
    };
  }
  const low = store.lowStockItems;
  if (!low.length) return { text: T(`Sandėlyje viskas gerai (${store.inventory.length} poz.).`, `Stock is fine (${store.inventory.length} items).`, `На складе всё в порядке (${store.inventory.length} поз.).`) };
  return {
    text: T(`Baigiasi: ${low.length}.`, `Running low: ${low.length}.`, `Заканчивается: ${low.length}.`),
    items: low.map((item) => ({ title: item.name, detail: `${fmt.quantity(item.quantity, item.unit)} / ${fmt.quantity(item.capacity, item.unit)}${item.supplier ? ` · ${item.supplier}` : ""}`, tone: "warn" as const })),
    actions: store.can("inventory.manage") ? [{ label: T("Paruošti užsakymus tiekėjams", "Prepare supplier orders", "Подготовить заказы поставщикам"), kind: "open", run: () => supplierOrder(ctx) }] : undefined,
  };
};

const receipt = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  if (!store.can("inventory.manage")) return deny();
  if (parsed.item < 0 || !store.inventory[parsed.item]) return { text: T("Kurią prekę gavote? Pvz. „Gavome 5 l Koch Gsf“.", "Which item arrived? E.g. “Received 5 l Koch Gsf”.", "Что пришло? Напр. «Получили 5 л Koch Gsf».") };
  const item = store.inventory[parsed.item];
  if (parsed.amount === null || parsed.amount <= 0) return { text: T(`Kiek gavote: ${item.name}?`, `How much ${item.name} arrived?`, `Сколько пришло: ${item.name}?`) };
  const quantity = parsed.amount;
  return {
    text: T(`Užregistruoti gavimą: ${item.name} +${fmt.quantity(quantity, item.unit)}?`, `Record receipt: ${item.name} +${fmt.quantity(quantity, item.unit)}?`, `Записать поступление: ${item.name} +${fmt.quantity(quantity, item.unit)}?`),
    items: [{ title: T("Bus likutis", "New stock", "Станет остаток"), detail: fmt.quantity(item.quantity + quantity, item.unit) }],
    actions: [{
      label: T("Patvirtinti gavimą", "Confirm receipt", "Подтвердить поступление"),
      kind: "confirm",
      run: () => {
        store.restock(item.id, quantity, T("Gavimas (asistentas)", "Receipt (assistant)", "Поступление (ассистент)"));
        return { text: T(`${item.name}: likutis atnaujintas.`, `${item.name}: stock updated.`, `${item.name}: остаток обновлён.`) };
      },
    }],
  };
};

const team = (ctx: AssistantContext, parsed: Parsed, now: Date): AssistantReply => {
  const { store } = ctx;
  const active = store.staff.filter((member) => member.isActive);
  const period = parsed.period ?? "day";
  const { current } = periodRange(period, now);
  const shiftPeriod: "day" | "week" | "month" = period === "week" || period === "lastWeek" ? "week" : period === "month" || period === "lastMonth" ? "month" : "day";
  const completed = store.jobsCompleted(current.from, current.to);
  const doneBy = (name: string) => completed.filter((job) => job.assignedTo === name);
  if (parsed.staff >= 0 && store.staff[parsed.staff]) {
    const member = store.staff[parsed.staff];
    const done = doneBy(member.fullName);
    const working = store.jobs.filter((job) => job.assignedTo === member.fullName && job.status === "inProgress");
    const items: AssistantItem[] = [
      { title: T("Atlikta", "Completed", "Выполнено"), detail: `${done.length}${canSeeMoney(store.role) ? ` · ${fmt.money(done.reduce((sum, job) => sum + jobTotal(job), 0))}` : ""}` },
      { title: T("Pamainose", "On shift", "На сменах"), detail: fmt.duration(store.shiftSecondsFor(member.id, shiftPeriod)) },
    ];
    for (const job of working) items.push({ ...jobLine(store, job), title: `${T("Dabar", "Now", "Сейчас")}: ${job.plate || job.vehicle}` });
    return { text: `${member.fullName} · ${current.label}`, items };
  }
  const onShift = new Set(store.shifts.filter((shift) => !shift.end && shift.staffID).map((shift) => shift.staffID as string));
  return {
    text: T(`Komandoje ${active.length}, pamainoje dabar ${active.filter((m) => onShift.has(m.id)).length}.`, `${active.length} in the team, ${active.filter((m) => onShift.has(m.id)).length} on shift now.`, `В команде ${active.length}, на смене сейчас ${active.filter((m) => onShift.has(m.id)).length}.`),
    items: active.map((member) => ({
      title: member.fullName,
      detail: `${T("atlikta", "done", "сделано")} ${current.label}: ${doneBy(member.fullName).length} · ${fmt.duration(store.shiftSecondsFor(member.id, shiftPeriod))}`,
      tone: onShift.has(member.id) ? ("ok" as const) : undefined,
    })),
  };
};

const topServices = (ctx: AssistantContext, period: PeriodKind | null, now: Date): AssistantReply => {
  const { store } = ctx;
  let rows: { name: string; count: number; revenue: number }[];
  let label = T("per visą laiką", "all time", "за всё время");
  if (period) {
    const { current } = periodRange(period, now);
    label = current.label;
    const map = new Map<string, { count: number; revenue: number }>();
    for (const job of store.jobsCompleted(current.from, current.to)) {
      const row = map.get(job.service) ?? { count: 0, revenue: 0 };
      map.set(job.service, { count: row.count + 1, revenue: row.revenue + jobTotal(job) });
    }
    rows = Array.from(map, ([name, row]) => ({ name, ...row })).sort((a, b) => b.count - a.count || b.revenue - a.revenue).slice(0, 5);
  } else rows = store.topServices(5);
  if (!rows.length) return { text: T(`Atliktų užsakymų (${label}) dar nėra.`, `No completed orders (${label}) yet.`, `Выполненных заказов (${label}) пока нет.`) };
  return {
    text: T(`Populiariausios paslaugos (${label}):`, `Top services (${label}):`, `Популярные услуги (${label}):`),
    items: rows.map((row) => ({ title: row.name, detail: `${row.count}×${canSeeMoney(store.role) ? ` · ${fmt.money(row.revenue)}` : ""}` })),
  };
};

const leads = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const list = [...store.openLeads].sort((a, b) => (a.callbackAt ?? "9").localeCompare(b.callbackAt ?? "9"));
  if (!list.length) return { text: T("Atvirų užklausų nėra.", "No open enquiries.", "Открытых заявок нет.") };
  return {
    text: T(`Atviros užklausos: ${list.length}.`, `Open enquiries: ${list.length}.`, `Открытые заявки: ${list.length}.`),
    items: list.slice(0, 10).map((lead) => {
      const overdue = !!lead.callbackAt && Date.parse(lead.callbackAt) < now.getTime();
      const when = lead.callbackAt ? ` · ${overdue ? T("vėluoja nuo", "overdue since", "просрочено с") : T("skambinti", "call", "звонок")} ${fmt.historyDate(lead.callbackAt)}` : "";
      return { title: `${lead.fullName} · ${lead.phone}`, detail: `${[lead.vehicleModel, lead.serviceName].filter(Boolean).join(" · ") || "—"}${when}`, tone: overdue ? ("warn" as const) : ("accent" as const) };
    }),
  };
};

const priceReply = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  if (!store.can("prices.read")) return deny();
  if (parsed.service >= 0 && store.services[parsed.service]) {
    const service = store.services[parsed.service];
    const items: AssistantItem[] = [{ title: T("Trukmė", "Duration", "Длительность"), detail: `${service.hours} ${T("val.", "h", "ч")}` }];
    if (service.steps.length) items.push({ title: T("Darbai", "Steps", "Этапы"), detail: service.steps.join(" · ") });
    if (service.repeatMonths) items.push({ title: T("Kartoti po", "Repeat after", "Повтор через"), detail: `${service.repeatMonths} ${T("mėn.", "months", "мес.")}` });
    return { text: `${service.name}: ${fmt.servicePrice(service.price)}.`, items, suggestions: [T(`Laisvas laikas rytoj ${service.name}`, `Free time tomorrow ${service.name}`, `Свободное время завтра ${service.name}`)] };
  }
  return {
    text: T(`Kainoraštis (${store.services.length}):`, `Price list (${store.services.length}):`, `Прайс (${store.services.length}):`),
    items: store.services.map((service) => ({ title: service.name, detail: `${fmt.servicePrice(service.price)} · ${service.hours} ${T("val.", "h", "ч")}` })),
  };
};

export const clientProfile = (ctx: AssistantContext, customer: Customer): AssistantReply => {
  const { store } = ctx;
  ctx.session.lastCustomerID = customer.id;
  const own = store.jobsForCustomer(customer.id);
  const loose = store.jobs.filter((job) => !job.clientID && job.customerPhone && digitsTail(job.customerPhone) === digitsTail(customer.phone));
  const jobs = [...own, ...loose].sort((a, b) => b.start.localeCompare(a.start));
  const paid = jobs.reduce((sum, job) => sum + store.paidAmount(job), 0);
  const balance = store.clientBalance(customer.id);
  const cars = new Set<string>([...store.vehiclesFor(customer.id).map((v) => `${v.model} ${v.plate}`.trim()), ...jobs.map((job) => `${job.vehicle} ${job.plate}`.trim())]);
  const open = jobs.filter((job) => job.status !== "done");
  const items: AssistantItem[] = [
    { title: T("Kontaktai", "Contacts", "Контакты"), detail: [customer.phone, customer.email].filter(Boolean).join(" · ") || "—" },
    { title: T("Apsilankymai", "Visits", "Визиты"), detail: `${jobs.length}${jobs[0] ? ` · ${T("paskutinis", "last", "последний")} ${fmt.longDate(jobs[0].start)}` : ""}` },
  ];
  if (canSeeMoney(store.role)) items.push({ title: T("Sumokėjo iš viso", "Paid in total", "Оплатил всего"), detail: fmt.money(paid) });
  if (canSeeMoney(store.role) && balance > 0) items.push({ title: T("Skola", "Owes", "Долг"), detail: fmt.money(balance), tone: "warn" });
  if (cars.size) items.push({ title: T("Automobiliai", "Cars", "Автомобили"), detail: Array.from(cars).join(", ") });
  if (customer.note) items.push({ title: T("Pastaba", "Note", "Заметка"), detail: customer.note });
  for (const job of open.slice(0, 3)) items.push(jobLine(store, job));
  if (open[0]) ctx.session.lastJobID = open[0].id;
  return { text: customer.fullName, items };
};

export const findClients = (ctx: AssistantContext, parsed: Parsed): Customer[] => {
  const { store } = ctx;
  if (parsed.phone) {
    const byPhone = store.customers.filter((customer) => digitsTail(customer.phone) === digitsTail(parsed.phone as string));
    if (byPhone.length) return byPhone;
  }
  return parsed.customers.map((index) => store.customers[index]).filter(Boolean);
};

const clientList = (ctx: AssistantContext, matches: Customer[]): AssistantReply => {
  if (matches.length === 1) return clientProfile(ctx, matches[0]);
  return {
    text: T(`Radau ${matches.length} klientus — kurį?`, `Found ${matches.length} clients — which one?`, `Нашёл ${matches.length} клиентов — какого?`),
    items: matches.slice(0, 8).map((customer) => ({ title: customer.fullName, detail: customer.phone })),
    suggestions: matches.slice(0, 4).map((customer) => `${T("Klientas", "Client", "Клиент")} ${customer.fullName}`),
  };
};

interface RepeatRow { name: string; phone: string; service: string; due: Date; vehicle: string }

export const repeatDue = (ctx: AssistantContext, now: Date): RepeatRow[] => {
  const { store } = ctx;
  const rows: RepeatRow[] = [];
  const seen = new Set<string>();
  const done = store.jobs.filter((job) => job.completedAt).sort((a, b) => (b.completedAt ?? "").localeCompare(a.completedAt ?? ""));
  for (const job of done) {
    const service = store.services.find((entry) => entry.name === job.service);
    if (!service?.repeatMonths || !job.completedAt) continue;
    const key = `${digitsTail(job.customerPhone)}|${job.service}`;
    if (seen.has(key)) continue;
    seen.add(key);
    const completed = new Date(job.completedAt);
    const due = new Date(completed.getFullYear(), completed.getMonth() + service.repeatMonths, completed.getDate());
    const days = (due.getTime() - now.getTime()) / DAY_MS;
    if (days > 30 || days < -90) continue;
    const already = store.jobs.some((other) => digitsTail(other.customerPhone) === digitsTail(job.customerPhone) && other.service === job.service && other.start > job.start);
    const asked = store.leads.some((lead) => digitsTail(lead.phone) === digitsTail(job.customerPhone) && lead.serviceName === job.service && !lead.isConverted);
    if (!already && !asked) rows.push({ name: job.customerName, phone: job.customerPhone, service: job.service, due, vehicle: job.vehicle });
  }
  return rows.sort((a, b) => a.due.getTime() - b.due.getTime());
};

const repeat = (ctx: AssistantContext, now: Date): AssistantReply => {
  const { store } = ctx;
  const rows = repeatDue(ctx, now);
  if (!rows.length) return { text: T("Šiuo metu priminti nereikia niekam.", "Nobody needs a reminder right now.", "Сейчас напоминать никому не нужно.") };
  return {
    text: T(`Laikas pakartoti paslaugą: ${rows.length}.`, `Due for a repeat service: ${rows.length}.`, `Пора повторить услугу: ${rows.length}.`),
    items: rows.slice(0, 10).map((row) => ({ title: `${row.name} · ${row.phone}`, detail: `${row.service} · ${row.vehicle} · ${fmt.longDate(row.due)}`, tone: row.due.getTime() < now.getTime() ? ("warn" as const) : ("accent" as const) })),
    actions: store.can("clients.create")
      ? [{
          label: T(`Sukurti priminimus (${rows.length})`, `Create reminders (${rows.length})`, `Создать напоминания (${rows.length})`),
          kind: "confirm",
          run: () => {
            const callback = new Date(startOfDay(now, 1).getTime() + 10 * 3_600_000).toISOString();
            for (const row of rows) {
              store.addLead({ id: crypto.randomUUID(), fullName: row.name, phone: row.phone, vehicleModel: row.vehicle, serviceName: row.service, source: "repeatVisit", callbackAt: callback, note: T("Pakartotinė paslauga (asistentas)", "Repeat service (assistant)", "Повторная услуга (ассистент)"), createdAt: new Date().toISOString(), isConverted: false, convertedJobID: null });
            }
            return { text: T(`Sukurta užklausų: ${rows.length}. Skambinti rytoj 10:00.`, `${rows.length} enquiries created. Call tomorrow at 10:00.`, `Создано заявок: ${rows.length}. Звонок завтра в 10:00.`) };
          },
        }]
      : undefined,
  };
};

const inRange = (iso: string, range: Range): boolean => {
  const at = Date.parse(iso);
  return at >= range.from.getTime() && at <= range.to.getTime();
};

const report = (ctx: AssistantContext, period: PeriodKind, now: Date): AssistantReply => {
  const { store } = ctx;
  if (!store.can("reports.read")) return deny();
  const { current, previous } = periodRange(period, now);
  const total = store.revenue(current.from, current.to);
  const before = store.revenue(previous.from, previous.to);
  const done = store.jobsCompleted(current.from, current.to);
  const average = done.length ? Math.round(done.reduce((sum, job) => sum + jobTotal(job), 0) / done.length) : 0;
  const created = store.jobs.filter((job) => job.history[0] && inRange(job.history[0].date, current)).length;
  const newClients = store.customers.filter((customer) => inRange(customer.createdAt, current)).length;
  const newLeads = store.leads.filter((lead) => inRange(lead.createdAt, current)).length;
  const services = new Map<string, number>();
  const masters = new Map<string, number>();
  for (const job of done) {
    services.set(job.service, (services.get(job.service) ?? 0) + 1);
    if (job.assignedTo) masters.set(job.assignedTo, (masters.get(job.assignedTo) ?? 0) + 1);
  }
  const top = Array.from(services).sort((a, b) => b[1] - a[1]).slice(0, 3);
  const rows: [string, string][] = [
    [T("Pajamos", "Revenue", "Выручка"), `${fmt.money(total)} (${previous.label}: ${fmt.money(before)}, ${change(total, before)})`],
    [T("Atlikta užsakymų", "Orders completed", "Выполнено заказов"), `${done.length}${average ? ` · ${T("vidutinis čekis", "average", "средний чек")} ${fmt.money(average)}` : ""}`],
    [T("Nauji", "New", "Новые"), `${T("užsakymai", "orders", "заказы")} ${created} · ${T("klientai", "clients", "клиенты")} ${newClients} · ${T("užklausos", "enquiries", "заявки")} ${newLeads}`],
    [T("Neapmokėta", "Unpaid", "Не оплачено"), `${fmt.money(store.totalDebt)} (${store.debtJobs.length})`],
  ];
  if (top.length) rows.push([T("Populiariausios paslaugos", "Top services", "Популярные услуги"), top.map(([name, count]) => `${name} ${count}×`).join("; ")]);
  if (masters.size) rows.push([T("Meistrai", "Masters", "Мастера"), Array.from(masters, ([name, count]) => `${name} ${count}`).join("; ")]);
  if (store.lowStockItems.length) rows.push([T("Baigiasi sandėlyje", "Running low", "Заканчивается"), store.lowStockItems.map((item) => item.name).join(", ")]);
  const title = `${store.studioProfile.name || "Unique Motorworks"} — ${T("ataskaita", "report", "отчёт")} (${fmt.longDate(current.from)} – ${fmt.longDate(current.to)})`;
  const text = [title, ...rows.map(([head, value]) => `${head}: ${value}`)].join("\n");
  return {
    text: T(`Ataskaita ${current.label} paruošta.`, `Report ${current.label} is ready.`, `Отчёт ${current.label} готов.`),
    items: rows.map(([head, value]) => ({ title: head, detail: value })),
    actions: [{ label: T("Kopijuoti ataskaitą", "Copy report", "Копировать отчёт"), kind: "copy", run: () => { void navigator.clipboard?.writeText(text).catch(() => undefined); return { text: T("Ataskaita nukopijuota.", "Report copied.", "Отчёт скопирован.") }; } }],
    suggestions: [T("Ataskaita už mėnesį", "Report for the month", "Отчёт за месяц"), T("Ataskaita už praeitą mėnesį", "Report for last month", "Отчёт за прошлый месяц")],
  };
};

/* ---------------------------------------------------------------- creating */

export const nluData = (store: Store) => ({
  services: store.services.map((service) => service.name),
  staff: store.staff.map((member) => member.fullName),
  customers: store.customers.map((customer) => customer.fullName),
  items: store.inventory.map((item) => item.name),
});

const booking = (ctx: AssistantContext, parsed: Parsed, now: Date): AssistantReply => {
  const { store } = ctx;
  if (!store.can("orders.create")) return deny();
  let name = findPersonName(parsed.raw, nluData(store));
  let phone = parsed.phone ?? "";
  const known = parsed.customers.length === 1 ? store.customers[parsed.customers[0]] : undefined;
  const byPhone = phone ? store.customers.find((customer) => digitsTail(customer.phone) === digitsTail(phone)) : undefined;
  if (!phone && known) phone = known.phone;
  if (byPhone) name = name || byPhone.fullName;
  if (!name && known) name = known.fullName;
  let vehicle = findVehicle(parsed.raw);
  const plate = parsed.plate ?? "";
  if (!vehicle && plate) vehicle = store.jobs.find((job) => normPlate(job.plate) === plate)?.vehicle ?? "";
  const service = parsed.service >= 0 ? store.services[parsed.service] : undefined;

  const missing = [
    !name && T("kliento vardas", "client name", "имя клиента"),
    !phone && T("telefonas", "phone", "телефон"),
    !vehicle && T("automobilis", "car", "автомобиль"),
    !service && T("paslauga", "service", "услуга"),
  ].filter(Boolean) as string[];
  if (missing.length || !service) {
    return {
      text: T(`Rezervacijai trūksta: ${missing.join(", ")}.`, `For the booking I still need: ${missing.join(", ")}.`, `Для записи не хватает: ${missing.join(", ")}.`),
      items: [{ title: T("Pavyzdys", "Example", "Пример"), detail: T("Rezervacija Jonas Petraitis +37061234567 BMW X5 ABC123 poliravimas rytoj 10:00", "Book Jonas Petraitis +37061234567 BMW X5 ABC123 polishing tomorrow 10:00", "Запиши Jonas Petraitis +37061234567 BMW X5 ABC123 полировка завтра 10:00") }],
    };
  }
  const hours = Math.max(0.5, service.hours);
  let offset = parsed.dayOffset ?? 0;
  let start: Date;
  const options = bayList(store);
  if (!options.length) {
    return { text: T("Nėra aktyvių boksų. Juos pridėkite: Studija → Zonos ir boksai.", "There are no active bays. Add them in Studio → Zones and bays.", "Нет активных боксов. Добавьте их: Студия → Зоны и боксы.") };
  }
  let bay: BayOption = options[0];
  let note = "";
  if (parsed.hour !== null) {
    start = new Date(startOfDay(now, offset).getTime() + (parsed.hour * 60 + (parsed.minute ?? 0)) * 60_000);
    const wanted = start;
    const end = new Date(start.getTime() + hours * 3_600_000);
    const free = options.find((candidate) => !conflictAt(store, candidate, wanted, end));
    if (free !== undefined) bay = free;
    else {
      const all = freeSlots(store, offset, hours, now);
      const next = all.find((slot) => slot.start.getTime() >= wanted.getTime()) ?? all[0];
      if (!next) return { text: T(`${fmt.time(wanted)} visi boksai užimti, o tą dieną laisvo laiko ${hours} val. nėra.`, `All bays are busy at ${fmt.time(wanted)} and there is no free ${hours} h window that day.`, `В ${fmt.time(wanted)} все боксы заняты, и свободного окна на ${hours} ч в этот день нет.`), suggestions: [T("Laisvas laikas rytoj", "Free time tomorrow", "Свободное время завтра")] };
      note = T(`${fmt.time(wanted)} užimta — siūlau artimiausią laisvą laiką.`, `${fmt.time(wanted)} is taken — offering the nearest free time.`, `${fmt.time(wanted)} занято — предлагаю ближайшее свободное время.`);
      start = next.start;
      bay = next.bay;
    }
  } else {
    let slot = freeSlots(store, offset, hours, now)[0];
    if (!slot && parsed.dayOffset === null) {
      offset = 1;
      slot = freeSlots(store, offset, hours, now)[0];
    }
    if (!slot) return { text: T(`${dayLabel(offset, now)} laisvo laiko ${hours} val. nėra.`, `No free ${hours} h window ${dayLabel(offset, now)}.`, `${dayLabel(offset, now)} нет свободного окна на ${hours} ч.`) };
    start = slot.start;
    bay = slot.bay;
    note = T("Laiko nenurodėte — parinkau artimiausią laisvą.", "No time given — I picked the nearest free slot.", "Время не указано — подобрал ближайшее свободное.");
  }
  const end = new Date(start.getTime() + hours * 3_600_000);
  const master = (parsed.staff >= 0 ? store.staff[parsed.staff]?.fullName : undefined) ?? store.staff.find((member) => member.role === "master" && member.isActive)?.fullName ?? store.account?.fullName ?? "";
  const chosen = service;
  const existing = byPhone ?? known;

  return {
    text: `${note ? `${note} ` : ""}${T("Sukurti rezervaciją?", "Create this booking?", "Создать запись?")}`,
    items: [
      { title: name, detail: `${phone} · ${existing ? T("esamas klientas", "existing client", "существующий клиент") : T("naujas klientas", "new client", "новый клиент")}` },
      { title: `${vehicle}${plate ? ` · ${plate}` : ""}`, detail: `${chosen.name}${canSeeMoney(store.role) ? ` · ${fmt.servicePrice(chosen.price)}` : ""}` },
      { title: `${fmt.weekdayName(start)}, ${fmt.longDate(start)} · ${fmt.time(start)}–${fmt.time(end)}`, detail: `${bay.label} · ${master || "—"}` },
    ],
    actions: [{
      label: T("Sukurti rezervaciją", "Create booking", "Создать запись"),
      kind: "confirm",
      run: () => {
        const customer = store.findOrCreateCustomer(name, phone);
        const id = crypto.randomUUID();
        store.addJob({
          id, vehicle, plate,
          customerName: customer.fullName, customerPhone: customer.phone,
          service: chosen.name, bay: bay.number, bayId: bay.id,
          start: start.toISOString(), end: end.toISOString(),
          price: chosen.price, status: "scheduled", assetName: vehicleAsset(vehicle), assignedTo: master,
          steps: chosen.steps.map((title) => ({ id: crypto.randomUUID(), title, isDone: false, elapsedSeconds: 0, startedAt: null })),
          materials: [], photos: [], notes: "", completedAt: null, clientID: customer.id, vehicleID: null, discount: 0,
          checkIn: null, handover: null, invoice: null,
          history: [{ id: crypto.randomUUID(), date: new Date().toISOString(), title: T("Užsakymas sukurtas", "Order created", "Заказ создан"), detail: T(`${chosen.name}, ${bay.label} · asistentas`, `${chosen.name}, ${bay.label} · assistant`, `${chosen.name}, ${bay.label} · ассистент`), actor: store.account?.fullName ?? "" }],
        });
        ctx.session.lastJobID = id;
        ctx.session.lastCustomerID = customer.id;
        return {
          text: T(`Rezervacija sukurta: ${plate || vehicle}, ${fmt.longDate(start)} ${fmt.time(start)}.`, `Booked: ${plate || vehicle}, ${fmt.longDate(start)} ${fmt.time(start)}.`, `Запись создана: ${plate || vehicle}, ${fmt.longDate(start)} ${fmt.time(start)}.`),
          actions: [{ label: T("Atidaryti užsakymą", "Open order", "Открыть заказ"), kind: "open", run: () => ctx.openJob(id) }],
        };
      },
    }],
  };
};

const newClient = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  if (!store.can("clients.create")) return deny();
  const name = findPersonName(parsed.raw, nluData(store));
  const phone = parsed.phone ?? "";
  // "Naujas klientas Jonas Jonaitis +370… BMW X5 ABC123" also registers the car.
  const model = findVehicle(parsed.raw);
  const plate = parsed.plate ?? "";
  const car = model || plate ? { model: model || plate, plate } : null;
  const attach = (customerID: string) => {
    if (!car) return;
    const owned = store.vehicles.some((v) => v.customerID === customerID && (plate ? v.plate.replace(/\s/g, "").toUpperCase() === plate : v.model === car.model));
    if (!owned) store.addVehicle({ id: uuid(), customerID, model: car.model, plate: car.plate, year: "", color: "", assetName: vehicleAsset(car.model) });
  };
  const carText = car ? ` · ${car.model}${car.plate && car.plate !== car.model ? ` ${car.plate}` : ""}` : "";
  if (!name || !phone) return { text: T("Nurodykite vardą ir telefoną, pvz. „Naujas klientas Marius Kairys +37064444444 BMW X5 ABC123“.", "Give a name and phone, e.g. “New client Marius Kairys +37064444444 BMW X5 ABC123”.", "Укажите имя и телефон, напр. «Новый клиент Marius Kairys +37064444444 BMW X5 ABC123».") };
  const existing = store.customers.find((customer) => digitsTail(customer.phone) === digitsTail(phone));
  if (existing) {
    const profile = clientProfile(ctx, existing);
    if (!car || !store.can("clients.update")) return { ...profile, text: T(`Toks klientas jau yra: ${existing.fullName}.`, `This client already exists: ${existing.fullName}.`, `Такой клиент уже есть: ${existing.fullName}.`) };
    return {
      ...profile,
      text: T(`Klientas jau yra: ${existing.fullName}. Pridėti automobilį${carText}?`, `Client already exists: ${existing.fullName}. Add the car${carText}?`, `Клиент уже есть: ${existing.fullName}. Добавить авто${carText}?`),
      actions: [{
        label: T("Pridėti automobilį", "Add car", "Добавить авто"),
        kind: "confirm",
        run: () => { attach(existing.id); ctx.session.lastCustomerID = existing.id; return { text: T(`Automobilis pridėtas: ${existing.fullName}${carText}.`, `Car added: ${existing.fullName}${carText}.`, `Авто добавлено: ${existing.fullName}${carText}.`) }; },
      }, ...(profile.actions ?? [])],
    };
  }
  return {
    text: T("Sukurti klientą?", "Create this client?", "Создать клиента?"),
    items: [{ title: name, detail: `${phone}${carText}` }],
    actions: [{
      label: T("Sukurti klientą", "Create client", "Создать клиента"),
      kind: "confirm",
      run: () => {
        const customer = store.findOrCreateCustomer(name, phone);
        attach(customer.id);
        ctx.session.lastCustomerID = customer.id;
        return { text: T(`Klientas sukurtas: ${customer.fullName}${carText}.`, `Client created: ${customer.fullName}${carText}.`, `Клиент создан: ${customer.fullName}${carText}.`) };
      },
    }],
  };
};

const addLead = (ctx: AssistantContext, parsed: Parsed, now: Date): AssistantReply => {
  const { store } = ctx;
  if (!store.can("clients.create")) return deny();
  const name = findPersonName(parsed.raw, nluData(store));
  const phone = parsed.phone ?? "";
  if (!name || !phone) return { text: T("Užklausai reikia vardo ir telefono, pvz. „Nauja užklausa Petras +37063333333 nori keramikos“.", "An enquiry needs a name and phone, e.g. “New lead Petras +37063333333 wants ceramic”.", "Для заявки нужны имя и телефон, напр. «Новая заявка Petras +37063333333 хочет керамику».") };
  const service = parsed.service >= 0 ? store.services[parsed.service] : undefined;
  const vehicle = findVehicle(parsed.raw);
  const callback = parsed.dayOffset !== null || parsed.hour !== null
    ? new Date(startOfDay(now, parsed.dayOffset ?? 0).getTime() + ((parsed.hour ?? 10) * 60 + (parsed.minute ?? 0)) * 60_000)
    : null;
  const items: AssistantItem[] = [
    { title: name, detail: phone },
    { title: service?.name ?? T("Paslauga nenurodyta", "Service not given", "Услуга не указана"), detail: vehicle || "—" },
  ];
  if (callback) items.push({ title: T("Perskambinti", "Call back", "Перезвонить"), detail: `${fmt.longDate(callback)} ${fmt.time(callback)}` });
  return {
    text: T("Užregistruoti užklausą?", "Register this enquiry?", "Зарегистрировать заявку?"),
    items,
    actions: [{
      label: T("Užregistruoti", "Register", "Зарегистрировать"),
      kind: "confirm",
      run: () => {
        store.addLead({ id: crypto.randomUUID(), fullName: name, phone, vehicleModel: vehicle, serviceName: service?.name ?? "", source: "phone", callbackAt: callback?.toISOString() ?? null, note: parsed.raw, createdAt: new Date().toISOString(), isConverted: false, convertedJobID: null });
        return { text: T(`Užklausa užregistruota: ${name}.`, `Enquiry registered: ${name}.`, `Заявка зарегистрирована: ${name}.`) };
      },
    }],
  };
};

/* ---------------------------------------------------------------- one order */

export const openJobAction = (ctx: AssistantContext, job: Job): AssistantAction => ({ label: T("Atidaryti užsakymą", "Open order", "Открыть заказ"), kind: "open", run: () => ctx.openJob(job.id) });

export const orderActions = (ctx: AssistantContext, job: Job, parsed: Parsed): AssistantReply => {
  const { store } = ctx;
  ctx.session.lastJobID = job.id;
  const verb = parsed.verb;
  const due = store.dueAmount(job);
  const tag = job.plate || job.vehicle;

  if (verb === "payment") {
    if (!store.can("payments.create")) return deny();
    const amount = parsed.amount !== null ? Math.round(parsed.amount * 100) : due;
    if (!amount || amount <= 0) return { text: T(`${tag}: skolos nėra. Nurodykite sumą, jei tai avansas.`, `${tag}: nothing is due. Give an amount for a deposit.`, `${tag}: долга нет. Укажите сумму, если это аванс.`) };
    const method = (parsed.method ?? "cash") as PaymentMethod;
    const items: AssistantItem[] = [jobLine(store, job)];
    if (due > 0 && amount > due) items.push({ title: T("Dėmesio", "Note", "Внимание"), detail: T(`Daugiau nei skola (${fmt.money(due)})`, `More than due (${fmt.money(due)})`, `Больше долга (${fmt.money(due)})`), tone: "warn" });
    return {
      text: T(`Užregistruoti ${fmt.money(amount)} (${methodTitle(method)}) už ${tag}?`, `Record ${fmt.money(amount)} (${methodTitle(method)}) for ${tag}?`, `Записать ${fmt.money(amount)} (${methodTitle(method)}) за ${tag}?`),
      items,
      actions: [{
        label: T("Patvirtinti mokėjimą", "Confirm payment", "Подтвердить оплату"),
        kind: "confirm",
        run: () => {
          store.addPayment(job.id, amount, method, T("Per asistentą", "Via assistant", "Через ассистента"));
          return { text: T(`Mokėjimas ${fmt.money(amount)} užregistruotas.`, `Payment of ${fmt.money(amount)} recorded.`, `Оплата ${fmt.money(amount)} записана.`) };
        },
      }],
    };
  }

  if (verb === "note") {
    const text = findNoteText(parsed.raw);
    if (!text) return { text: T("Kokią pastabą įrašyti? Pvz. „pastaba: nepoliruoti stogo“.", "What note? E.g. “note: don't polish the roof”.", "Какую заметку записать? Напр. «заметка: не полировать крышу».") };
    return {
      text: T(`Įrašyti pastabą prie ${tag}?`, `Add a note to ${tag}?`, `Добавить заметку к ${tag}?`),
      items: [{ title: T("Pastaba", "Note", "Заметка"), detail: text }],
      actions: [{ label: T("Įrašyti", "Save", "Сохранить"), kind: "confirm", run: () => { store.updateNotes(job.id, job.notes ? `${job.notes}\n${text}` : text); return { text: T("Pastaba įrašyta.", "Note saved.", "Заметка сохранена.") }; } }],
    };
  }

  if (verb === "assign") {
    if (!store.can("orders.create")) return deny();
    const member = parsed.staff >= 0 ? store.staff[parsed.staff] : undefined;
    if (!member) return { text: T("Kuriam meistrui priskirti?", "Assign to which master?", "Какому мастеру назначить?"), suggestions: store.staff.filter((m) => m.isActive).slice(0, 4).map((m) => `${job.plate} ${T("priskirk", "assign to", "назначь")} ${firstName(m.fullName)}`) };
    return {
      text: T(`Priskirti ${tag} meistrui ${member.fullName}?`, `Assign ${tag} to ${member.fullName}?`, `Назначить ${tag} мастеру ${member.fullName}?`),
      items: [jobLine(store, job)],
      actions: [{ label: T("Priskirti", "Assign", "Назначить"), kind: "confirm", run: () => { const fresh = store.job(job.id) ?? job; store.updateJob({ ...fresh, assignedTo: member.fullName }); return { text: T(`${tag} priskirtas: ${member.fullName}.`, `${tag} assigned to ${member.fullName}.`, `${tag} назначен: ${member.fullName}.`) }; } }],
    };
  }

  if (verb === "invoice") {
    if (!store.can("invoices.issue")) return deny();
    if (job.invoice) return { text: T(`Sąskaita jau išrašyta: Nr. ${job.invoice.number}.`, `Invoice already issued: No. ${job.invoice.number}.`, `Счёт уже выставлен: № ${job.invoice.number}.`), actions: [openJobAction(ctx, job)] };
    const email = job.clientID ? store.customer(job.clientID)?.email ?? "" : "";
    return {
      text: T(`Išrašyti sąskaitą už ${tag}?`, `Issue an invoice for ${tag}?`, `Выставить счёт за ${tag}?`),
      items: [jobLine(store, job)],
      actions: [{ label: T("Išrašyti sąskaitą", "Issue invoice", "Выставить счёт"), kind: "confirm", run: () => { store.issueInvoice(job.id, email); return { text: T("Sąskaita išrašyta — ją rasite užsakyme.", "Invoice issued — find it in the order.", "Счёт выставлен — он в заказе."), actions: [openJobAction(ctx, job)] }; } }],
    };
  }

  if (verb === "reopen") {
    if (!store.can("orders.reopen")) return deny();
    if (job.status !== "done") return { text: T(`${tag} dar neatiduotas — atnaujinti nereikia.`, `${tag} is not handed over — nothing to reopen.`, `${tag} ещё не выдан — открывать заново не нужно.`) };
    return { text: T(`Grąžinti ${tag} į darbą?`, `Reopen ${tag}?`, `Вернуть ${tag} в работу?`), actions: [{ label: T("Grąžinti", "Reopen", "Вернуть"), kind: "confirm", run: () => { store.reopenJob(job.id); return { text: T(`${tag} grąžintas į darbą.`, `${tag} reopened.`, `${tag} возвращён в работу.`) }; } }] };
  }

  const target = parsed.status as JobStatus | null;
  if (target) {
    const needed: Permission = target === "done" ? "orders.handover" : target === "checkedIn" ? "orders.checkin" : "orders.read";
    if (!store.can(needed)) return deny();
    if (job.status === target) return { text: T(`${tag} jau: „${jobStatusTitle[target]}“.`, `${tag} is already “${jobStatusTitle[target]}”.`, `${tag} уже: «${jobStatusTitle[target]}».`), items: [jobLine(store, job)] };
    const items: AssistantItem[] = [jobLine(store, job)];
    if (target === "done" && due > 0 && canSeeMoney(store.role)) items.push({ title: T("Dėmesio", "Note", "Внимание"), detail: T(`Liko sumokėti ${fmt.money(due)}`, `${fmt.money(due)} still to pay`, `Осталось оплатить ${fmt.money(due)}`), tone: "warn" });
    return {
      text: T(`Pakeisti ${tag} būseną į „${jobStatusTitle[target]}“?`, `Change ${tag} to “${jobStatusTitle[target]}”?`, `Перевести ${tag} в «${jobStatusTitle[target]}»?`),
      items,
      actions: [{
        label: T("Patvirtinti", "Confirm", "Подтвердить"),
        kind: "confirm",
        run: () => {
          if (target === "done") store.handOver(job.id, { finishFirst: true });
          else if (target === "ready") store.completeWork(job.id);
          else store.setStatus(job.id, target);
          return {
            text: T(`${tag}: „${jobStatusTitle[target]}“.`, `${tag}: “${jobStatusTitle[target]}”.`, `${tag}: «${jobStatusTitle[target]}».`),
            suggestions: target === "done" && due > 0 ? [`${job.plate} ${T("apmokėjo", "paid", "оплатил")} ${fmt.moneyInput(due)}`] : undefined,
          };
        },
      }],
    };
  }

  // Details of the order.
  const doneSteps = job.steps.filter((step) => step.isDone).length;
  const nextStep = job.steps.find((step) => !step.isDone);
  const items: AssistantItem[] = [
    jobLine(store, job),
    { title: T("Klientas", "Client", "Клиент"), detail: `${job.customerName} · ${job.customerPhone}` },
    { title: T("Laikas", "Time", "Время"), detail: `${fmt.longDate(job.start)} ${fmt.time(job.start)}–${fmt.time(job.end)} · ${placeLabel(store.zones, store.bays, job)}` },
    { title: T("Eiga", "Progress", "Ход работ"), detail: `${Math.round(jobProgress(job) * 100)} % · ${doneSteps}/${job.steps.length}${nextStep ? ` · ${T("toliau", "next", "далее")}: ${nextStep.title}` : ""}` },
  ];
  if (canSeeMoney(store.role)) items.push({ title: T("Apmokėta", "Paid", "Оплачено"), detail: `${fmt.money(store.paidAmount(job))} / ${jobTotal(job) > 0 ? fmt.money(jobTotal(job)) : fmt.servicePrice(0)}${due > 0 ? ` · ${T("liko", "due", "осталось")} ${fmt.money(due)}` : ""}`, tone: due > 0 ? "warn" : "ok" });
  if (job.notes) items.push({ title: T("Pastabos", "Notes", "Заметки"), detail: job.notes });
  const next: Record<JobStatus, string> = {
    scheduled: T("priimtas", "checked in", "принят"),
    checkedIn: T("į darbą", "in progress", "в работу"),
    pending: T("į darbą", "in progress", "в работу"),
    inProgress: T("paruošta", "ready", "готово"),
    ready: T("atiduota", "handed over", "выдан"),
    done: T("išrašyk sąskaitą", "issue invoice", "выставь счёт"),
  };
  const chips = [`${job.plate} ${next[job.status]}`];
  if (due > 0) chips.push(`${job.plate} ${T("apmokėjo", "paid", "оплатил")} ${fmt.moneyInput(due)}`);
  return { text: `${tag}:`, items, actions: [openJobAction(ctx, job)], suggestions: chips };
};

/* ---------------------------------------------------------------- system */

const SECTION_TITLE = (id: string): string =>
  ({
    today: T("Šiandien", "Today", "Сегодня"), orders: T("Užsakymai", "Orders", "Заказы"), clients: T("Klientai", "Clients", "Клиенты"), team: T("Komanda", "Team", "Команда"), studio: T("Studija", "Studio", "Студия"),
    inventory: T("Sandėlis", "Stock", "Склад"), prices: T("Paslaugų kainoraštis", "Service prices", "Прайс услуг"), requisites: T("Studijos rekvizitai", "Studio details", "Реквизиты студии"), sync: T("Sinchronizavimas", "Sync", "Синхронизация"),
    appearance: T("Išvaizda", "Appearance", "Оформление"), staff: T("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"), permissions: T("Rolių teisės", "Role permissions", "Права ролей"), account: T("Paskyra", "Account", "Аккаунт"),
    reports: T("Ataskaitos", "Reports", "Отчёты"), payments: T("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты"), compliance: T("Atitiktis", "Compliance", "Соответствие"), requests: T("Duomenų prašymai", "Data requests", "Обращения по данным"),
    security: T("Saugumo centras", "Security centre", "Центр безопасности"), sessions: T("Aktyvios sesijos", "Active sessions", "Активные сессии"), notifications: T("Pranešimai", "Notifications", "Уведомления"), audit: T("Veiksmų žurnalas", "Audit journal", "Журнал действий"),
    integrations: T("Integracijos", "Integrations", "Интеграции"), system: T("Sistemos būklė", "System health", "Состояние системы"), support: T("Pagalba", "Support", "Поддержка"),
  } as Record<string, string>)[id] ?? id;

const openSection = (ctx: AssistantContext, section: string | null): AssistantReply => {
  if (!section) return { text: T("Kurią skiltį atidaryti?", "Which section should I open?", "Какой раздел открыть?"), suggestions: [T("Atidaryk sandėlį", "Open warehouse", "Открой склад"), T("Atidaryk ataskaitas", "Open reports", "Открой отчёты"), T("Atidaryk užsakymus", "Open orders", "Открой заказы")] };
  if (!ctx.navigate(section)) return deny();
  return { text: T(`Atidarau: ${SECTION_TITLE(section)}.`, `Opening: ${SECTION_TITLE(section)}.`, `Открываю: ${SECTION_TITLE(section)}.`) };
};

const shift = (ctx: AssistantContext, start: boolean): AssistantReply => {
  const { store } = ctx;
  if (start && store.isOnShift) return { text: T(`Pamaina jau vyksta: ${fmt.duration(store.shiftSeconds)}.`, `Your shift is already running: ${fmt.duration(store.shiftSeconds)}.`, `Смена уже идёт: ${fmt.duration(store.shiftSeconds)}.`) };
  if (!start && !store.isOnShift) return { text: T("Pamaina nepradėta.", "No shift is running.", "Смена не начата.") };
  return {
    text: start ? T("Pradėti pamainą?", "Start your shift?", "Начать смену?") : T(`Baigti pamainą (${fmt.duration(store.shiftSeconds)})?`, `End your shift (${fmt.duration(store.shiftSeconds)})?`, `Закончить смену (${fmt.duration(store.shiftSeconds)})?`),
    actions: [{ label: start ? T("Pradėti", "Start", "Начать") : T("Baigti", "End", "Закончить"), kind: "confirm", run: () => { if (start) store.startShift(); else store.endShift(); return { text: start ? T("Pamaina pradėta.", "Shift started.", "Смена начата.") : T("Pamaina baigta.", "Shift ended.", "Смена закончена.") }; } }],
  };
};

const sync = (ctx: AssistantContext): AssistantReply => {
  const { store } = ctx;
  if (!store.syncConfig) return { text: T("Įrenginys nesusietas su studija — sinchronizuoti nėra su kuo.", "This device is not linked to the studio — nothing to sync with.", "Устройство не привязано к студии — синхронизировать не с чем.") };
  void store.syncNow();
  return { text: T("Sinchronizuoju su kitais įrenginiais…", "Syncing with the other devices…", "Синхронизирую с другими устройствами…") };
};

const language = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const target = parsed.language as "lt" | "en" | "ru" | null;
  if (!target) return { text: T("Kokia kalba? Lietuvių, anglų ar rusų.", "Which language? Lithuanian, English or Russian.", "Какой язык? Литовский, английский или русский."), suggestions: ["Kalba lietuvių", "Language English", "Язык русский"] };
  ctx.store.setLanguage(target);
  return { text: target === "lt" ? "Kalba pakeista į lietuvių." : target === "en" ? "Language switched to English." : "Язык переключён на русский." };
};

const theme = (ctx: AssistantContext, parsed: Parsed): AssistantReply => {
  const target = parsed.theme as "light" | "hybrid" | "dark" | "system" | null;
  if (!target) return { text: T("Kokia tema? Šviesi, pusiau tamsi, tamsi ar sistemos.", "Which theme? Light, half-dark, dark or system.", "Какая тема? Светлая, полутёмная, тёмная или системная.") };
  ctx.store.setAppearance(target);
  const title = { light: T("šviesi", "light", "светлая"), hybrid: T("pusiau tamsi", "half-dark", "полутёмная"), dark: T("tamsi", "dark", "тёмная"), system: T("pagal sistemą", "system", "системная") }[target];
  return { text: T(`Tema: ${title}.`, `Theme: ${title}.`, `Тема: ${title}.`) };
};

const lock = (ctx: AssistantContext): AssistantReply => ({
  text: T("Užrakinti programėlę? Atrakinti reikės slaptažodžiu.", "Lock the app? You will need your password to unlock.", "Заблокировать приложение? Для разблокировки понадобится пароль."),
  actions: [{ label: T("Užrakinti", "Lock", "Заблокировать"), kind: "confirm", run: () => { ctx.store.setLocked(true); return { text: T("Užrakinta.", "Locked.", "Заблокировано.") }; } }],
});

/* ================================================================ dispatcher */

export const welcome = (store: Store, ctx?: AssistantContext): AssistantReply => {
  if (ctx) return Senis.greet(ctx, ctx.now ?? new Date());
  const name = store.account ? `, ${firstName(store.account.fullName)}` : "";
  return {
    text: T(`Labas${name}! Čia Senis. Ką darom?`, `Hi${name}! Senis here. What are we doing?`, `Привет${name}! Это Сенис. Что делаем?`),
    suggestions: SUGGEST(),
  };
};

/** Commands that are never about one specific car, even when a plate appears. */
const COMMANDS = new Set(["booking", "newClient", "addLead", "receipt", "supplierOrder", "openSection", "shiftStart", "shiftEnd", "sync", "language", "theme", "lock", "report",
  "task", "taskDone", "reminders", "remind", "recall", "remember", "decision", "forget", "biggestProblem", "recommend", "workload", "efficiency", "expenses", "approval", "history"]);
/** Order verbs that only ever mean "do this to the car we're talking about". */
const ORDER_ONLY = new Set(["payment", "note", "assign", "invoice", "reopen"]);

/** Commands whose free text may contain "ir" / "and" — never split. */
const FREE_TEXT = new Set(["booking", "newClient", "addLead", "task", "remind", "remember", "decision", "forget", "receipt"]);
const SPLIT = /\s*(?:[;?!]+|\.(?=\s)|\s(?:ir|bei|taip pat|and|also|и|а также|plius)\s)\s*/i;

/** "ABC123 paruošta ir apmokėjo 100 kortele", "Kas negerai? Kas vėluoja?" — several requests in one message. */
const compoundParts = (ctx: AssistantContext, text: string, parsed: Parsed, now: Date): string[] | null => {
  if (parsed.intent && FREE_TEXT.has(parsed.intent) && parsed.intentScore >= 2) return null;
  const parts = text.split(SPLIT).map((part) => part.trim()).filter((part) => part.length > 1);
  if (parts.length < 2 || parts.length > 4) return null;
  const data = nluData(ctx.store);
  const meaningful = parts.every((part) => {
    const p = understand(part, data, now);
    return (p.intent && p.intentScore >= 1 && !["greet", "thanks"].includes(p.intent)) || p.plate || p.status || p.verb;
  });
  return meaningful ? parts : null;
};

const merge = (replies: AssistantReply[]): AssistantReply => {
  const [first, ...rest] = replies;
  const items = [...(first.items ?? [])];
  for (const reply of rest) {
    items.push({ title: reply.text, tone: "accent" });
    items.push(...(reply.items ?? []));
  }
  return {
    text: first.text,
    plain: replies.some((reply) => reply.plain),
    items,
    actions: replies.flatMap((reply) => reply.actions ?? []),
    suggestions: replies[replies.length - 1].suggestions,
    supplierOrders: replies.flatMap((reply) => reply.supplierOrders ?? []),
  };
};

const LT_WORDS = new Set(["kas", "kiek", "kaip", "kokia", "koks", "kokie", "kur", "kada", "ar", "yra", "man", "mano", "dabar", "siandien", "rytoj", "vakar", "labas", "aciu", "primink", "parodyk", "sukurk", "seni", "ka", "nera", "dirba", "darbai", "uzsakymai", "noriu", "reikia"]);
const EN_WORDS = new Set(["what", "whats", "how", "who", "when", "where", "which", "why", "show", "today", "tomorrow", "is", "are", "the", "my", "please", "can", "do", "does", "many", "much", "date", "time", "working", "people", "orders", "order", "hello", "hi", "thanks", "thank", "you", "me", "need", "create", "add", "open", "it", "there", "any"]);

/** Senis answers in the language the question was asked in; unclear text keeps the app language. */
export const replyLanguage = (text: string, current: AppLanguage): AppLanguage => {
  if (/[\u0400-\u04FF]/.test(text)) return "ru";
  if (/[ąčęėįšųūž]/i.test(text)) return "lt";
  const words = text.toLowerCase().split(/[^a-z']+/).filter(Boolean);
  const lt = words.filter((w) => LT_WORDS.has(w)).length;
  const en = words.filter((w) => EN_WORDS.has(w)).length;
  if (en > lt) return "en";
  if (lt > en) return "lt";
  return current;
};

export const answer = (ctx: AssistantContext, raw: string): AssistantReply => {
  const previous = L10n.language;
  const parsed = understand(raw.trim(), nluData(ctx.store), ctx.now ?? new Date());
  if (parsed.intent === "language") return answerIn(ctx, raw);
  L10n.setLanguage(replyLanguage(raw, previous));
  try {
    return answerIn(ctx, raw);
  } finally {
    L10n.setLanguage(previous);
  }
};

const answerIn = (ctx: AssistantContext, raw: string): AssistantReply => {
  const now = ctx.now ?? new Date();
  const text = raw.trim();
  if (!text) return help();
  const parsed = understand(text, nluData(ctx.store), now);
  const mode = Senis.modeOf(parsed);
  const parts = mode === "serious" || mode === "urgent" ? null : compoundParts(ctx, text, parsed, now);
  if (parts) {
    const replies = parts.map((part) => {
      const p = understand(part, nluData(ctx.store), now);
      return route(ctx, part, p, mode, now).reply;
    });
    const merged = Senis.watch(ctx, now, merge(replies), mode);
    return Senis.voiceActions(ctx, mode, Senis.voice(ctx, mode, merged));
  }
  const { reply, beat } = route(ctx, text, parsed, mode, now);
  return Senis.voiceActions(ctx, mode, Senis.voice(ctx, mode, Senis.watch(ctx, now, reply, mode), beat));
};

/**
 * Intents whose words look like what was typed, with a looser match than the
 * understanding itself (two typos, or the same first four letters). Only used to
 * suggest — never to act.
 */
export const nearIntents = (tokens: string[]): string[] => {
  const scores: Array<{ key: string; score: number }> = [];
  for (const [key, entries] of LEX.intents) {
    if (["greet", "thanks", "vague", "help", "whoAreYou", "howAreYou", "dateTime"].includes(key)) continue;
    let score = 0;
    for (const entry of entries) {
      for (const word of entry.replace(/^!/, "").replace(/\$$/, "").split(" ")) {
        if (word.length < 4) continue;
        if (tokens.some((token) => token.length >= 4 && (token.slice(0, 4) === word.slice(0, 4) || (token.length >= 5 && word.length >= 5 && osa(token.slice(0, word.length), word) <= 2)))) score++;
      }
    }
    if (score > 0) scores.push({ key, score });
  }
  return scores.sort((a, b) => b.score - a.score).map((row) => row.key);
};

/** "Did you mean …?" — the closest things Senis can do, from the words he did recognise. */
const didYouMean = (parsed: Parsed): string[] => {
  const lang = L10n.language === "en" ? 1 : L10n.language === "ru" ? 2 : 0;
  const byIntent = new Map(LEX.examples.map(([key, phrases]) => [key, phrases[lang]]));
  const out: string[] = [];
  for (const key of [...parsed.ranking, ...nearIntents(parsed.tokens)]) {
    const phrase = byIntent.get(key);
    if (phrase && !out.includes(phrase)) out.push(phrase);
    if (out.length === 3) break;
  }
  return out;
};

type Beat = "found" | "action" | "done" | "problem";

const route = (ctx: AssistantContext, text: string, parsed: Parsed, mode: Senis.Mode, now: Date): { reply: AssistantReply; beat?: Beat } => {
  const r = (reply: AssistantReply, beat?: Beat) => ({ reply, beat });
  const reply = dispatch(ctx, text, parsed, mode, now);
  const problemIntents = new Set(["problems", "overdue", "biggestProblem", "approval"]);
  return r(reply, parsed.intent && problemIntents.has(parsed.intent) && (reply.items?.length ?? 0) > 0 ? "problem" : undefined);
};

const dispatch = (ctx: AssistantContext, text: string, parsed: Parsed, mode: Senis.Mode, now: Date): AssistantReply => {
  const { store } = ctx;
  const intent = parsed.intent;

  // 1. Explicit commands.
  if (intent && COMMANDS.has(intent) && parsed.intentScore >= 2 && !(intent === "taskDone" && (parsed.plate || parsed.question))) {
    switch (intent) {
      case "booking": return booking(ctx, parsed, now);
      case "newClient": return newClient(ctx, parsed);
      case "addLead": return addLead(ctx, parsed, now);
      case "receipt": return receipt(ctx, parsed);
      case "supplierOrder": return supplierOrder(ctx);
      case "openSection": return openSection(ctx, parsed.section);
      case "shiftStart": return shift(ctx, true);
      case "shiftEnd": return shift(ctx, false);
      case "sync": return sync(ctx);
      case "language": return language(ctx, parsed);
      case "theme": return theme(ctx, parsed);
      case "lock": return lock(ctx);
      case "report": return report(ctx, parsed.period ?? "day", now);
      case "task": return Senis.task(ctx, parsed, mode, now);
      case "taskDone": return Senis.taskDone(ctx, parsed);
      case "reminders": return Senis.reminders(ctx, now);
      case "remind": return Senis.remind(ctx, parsed, now);
      case "recall": return Senis.recall(ctx, parsed, now);
      case "remember": return Senis.remember(ctx, parsed, "note");
      case "decision": return parsed.question ? Senis.recall(ctx, parsed, now) : Senis.remember(ctx, parsed, "decision");
      case "forget": return Senis.forget(ctx, parsed);
      case "biggestProblem": return Senis.biggestProblem(ctx, now);
      case "recommend": return Senis.recommend(ctx, now);
      case "workload": return Senis.workload(ctx, now);
      case "efficiency": return Senis.efficiency(ctx, now);
      case "expenses": return Senis.expenses(ctx, parsed, now);
      case "approval": return Senis.approval(ctx, now);
      case "history": return Senis.history(ctx, parsed);
    }
  }

  // 1b. Serious or urgent matters take over before anything playful.
  if (mode === "serious") return Senis.serious(ctx, parsed);
  if (mode === "urgent") {
    const quick = Senis.urgent(ctx, parsed);
    if (quick) return quick;
  }

  // 2. One specific car: by plate, or the one we were just talking about.
  if (parsed.plate) {
    const job = findJobByPlate(store, parsed.plate);
    if (job) return orderActions(ctx, job, parsed);
    return {
      text: T(`Užsakymo su numeriu ${parsed.plate} neradau.`, `No order with plate ${parsed.plate}.`, `Заказа с номером ${parsed.plate} не нашёл.`),
      suggestions: [T(`Rezervacija ${parsed.plate}`, `Book ${parsed.plate}`, `Запись ${parsed.plate}`)],
    };
  }
  const contextJob = ctx.session.lastJobID ? store.job(ctx.session.lastJobID) : undefined;
  if (contextJob && ((parsed.verb !== null && ORDER_ONLY.has(parsed.verb)) || (parsed.status !== null && !parsed.question && (parsed.pronoun || parsed.tokens.length <= 3)))) {
    return orderActions(ctx, contextJob, parsed);
  }
  if (findVehicle(parsed.raw) && (parsed.verb || parsed.status || parsed.wake || parsed.question || !intent)) {
    const found = Senis.byMake(ctx, parsed);
    if (found) return found;
  }

  // 3. Questions about the studio.
  switch (intent) {
    case "focus": return Senis.focus(ctx, now);
    case "problems": return Senis.problems(ctx, now);
    case "overdue": return Senis.problems(ctx, now, true);
    case "unfinished": return Senis.unfinished(ctx, now);
    case "waiting": return Senis.waiting(ctx);
    case "activeOrders": return Senis.activeOrders(ctx, now);
    case "tasks": return Senis.tasks(ctx, parsed, now);
    case "whoAreYou": return Senis.whoAreYou();
    case "dateTime": return Senis.dateTime(now);
    case "howAreYou": return Senis.howAreYou(ctx, now);
    case "vague": return Senis.vague(ctx);
    // "How are we doing this week/month?" is a report for that period, not today's summary.
    case "summary": return parsed.period && parsed.period !== "day" ? report(ctx, parsed.period, now) : summary(ctx, now);
    case "schedule": return schedule(ctx, parsed.dayOffset ?? 0, now);
    case "freeSlots": return slotsReply(ctx, parsed.dayOffset ?? 0, parsed.service >= 0 ? store.services[parsed.service] ?? null : null, now);
    case "revenue": return revenue(ctx, parsed.period ?? "day", now);
    case "debts": return debts(ctx);
    case "ready": return ready(ctx);
    case "inStudio": return inStudio(ctx);
    case "stock": return stock(ctx, parsed);
    case "team": return team(ctx, parsed, now);
    case "topServices": return topServices(ctx, parsed.period, now);
    case "leads": return leads(ctx, now);
    case "price": return priceReply(ctx, parsed);
    case "repeat": return repeat(ctx, now);
    case "client": {
      if (!store.can("clients.read")) return deny();
      const matches = findClients(ctx, parsed);
      if (matches.length) return clientList(ctx, matches);
      const last = ctx.session.lastCustomerID ? store.customer(ctx.session.lastCustomerID) : undefined;
      if (last) return clientProfile(ctx, last);
      return { text: T(`Kurį klientą? Bazėje: ${store.customers.length}. Parašykite vardą, pavardę ar telefoną.`, `Which client? ${store.customers.length} in the database. Type a name or phone.`, `Какого клиента? В базе: ${store.customers.length}. Напишите имя или телефон.`) };
    }
    case "help": return help();
    case "greet": return Senis.greet(ctx, now);
    case "thanks": return { text: T("Visada prašom! Ką dar padaryti?", "Any time! What else can I do?", "Всегда пожалуйста! Что ещё сделать?"), suggestions: SUGGEST() };
    case "booking": return booking(ctx, parsed, now);
    case "newClient": return newClient(ctx, parsed);
    case "addLead": return addLead(ctx, parsed, now);
    case "receipt": return receipt(ctx, parsed);
    case "supplierOrder": return supplierOrder(ctx);
    case "report": return report(ctx, parsed.period ?? "day", now);
    case "openSection": return openSection(ctx, parsed.section);
    case "theme": return theme(ctx, parsed);
    case "language": return language(ctx, parsed);
  }

  // 4. Something the sentence names: a client, a phone, a service, an item, a person.
  if (store.can("clients.read")) {
    const matches = findClients(ctx, parsed);
    if (matches.length) return clientList(ctx, matches);
  }
  if (parsed.phone) {
    return {
      text: T(`Kliento su telefonu ${parsed.phone} neradau.`, `No client with phone ${parsed.phone}.`, `Клиента с телефоном ${parsed.phone} не нашёл.`),
      suggestions: [T(`Naujas klientas … ${parsed.phone}`, `New client … ${parsed.phone}`, `Новый клиент … ${parsed.phone}`), T(`Nauja užklausa … ${parsed.phone}`, `New lead … ${parsed.phone}`, `Новая заявка … ${parsed.phone}`)],
    };
  }
  if (parsed.service >= 0) return priceReply(ctx, parsed);
  if (parsed.item >= 0) return stock(ctx, parsed);
  if (parsed.staff >= 0) return team(ctx, parsed, now);
  if (parsed.section && parsed.tokens.length <= 2) return openSection(ctx, parsed.section);

  // 5. Plain search across orders and clients.
  const direct = store.search(text);
  const hits = direct.length ? direct : parsed.tokens.filter((token) => token.length >= 3).flatMap((token) => store.search(token));
  const unique = hits.filter((hit, index) => hits.findIndex((other) => other.id === hit.id) === index);
  if (unique.length) {
    return {
      text: T(`Radau: ${unique.length}.`, `Found ${unique.length}.`, `Найдено: ${unique.length}.`),
      items: unique.slice(0, 8).map((hit) => ({ title: hit.title, detail: hit.subtitle, jobID: hit.kind === "job" ? hit.id : undefined })),
    };
  }

  // 6. Not sure — say so, never guess; offer the closest things he can do.
  const guesses = didYouMean(parsed);
  if (guesses.length) {
    return {
      plain: true,
      unknown: true,
      text: T("Nesu tikras, ką turi omenyje, todėl nieko nedarau. Gal norėjai:", "I'm not sure what you mean, so I haven't done anything. Did you mean:", "Не уверен, что ты имеешь в виду, поэтому ничего не делаю. Может быть:"),
      suggestions: [...guesses, T("Ką moki?", "What can you do?", "Что умеешь?")],
    };
  }
  return {
    plain: true,
    unknown: true,
    text: T(
      "Nesu tikras, ką turite omenyje, todėl nieko nedarau. Pabandykite kitaip arba pasirinkite:",
      "I'm not sure what you mean, so I haven't done anything. Try rephrasing or pick one:",
      "Не уверен, что вы имеете в виду, поэтому ничего не делаю. Переформулируйте или выберите:",
    ),
    suggestions: [...SUGGEST(), T("Ką moki?", "What can you do?", "Что умеешь?")],
  };
};
