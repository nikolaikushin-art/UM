/**
 * Domain model for Unique Detailing Ops, ported 1:1 from the Swift sources.
 *
 * The studio runs through one object — the Order (`Job`). Client, vehicle,
 * service, bay, master, steps, materials, photos, check-in, handover, payments
 * and the invoice all hang off it; nothing lives in a separate module.
 */

export type UUID = string;

/* -------------------------------------------------------------------------- */
/* Localization                                                               */
/* -------------------------------------------------------------------------- */

export type AppLanguage = "lt" | "en" | "ru";

export const APP_LANGUAGES: { id: AppLanguage; title: string }[] = [
  { id: "lt", title: "Lietuvių" },
  { id: "en", title: "English" },
  { id: "ru", title: "Русский" },
];

/**
 * The language is read synchronously from saved settings when this module
 * loads, so the very first render — and every module-level label — already
 * speaks the studio's language. Lithuanian is the default.
 */
const initialLanguage = (): AppLanguage => {
  try {
    const raw = typeof localStorage !== "undefined" ? localStorage.getItem("umw.settings") : null;
    const saved = raw ? (JSON.parse(raw) as { language?: string }).language : undefined;
    if (saved === "lt" || saved === "en" || saved === "ru") return saved;
  } catch {
    /* fall through to the default */
  }
  return "lt";
};

let currentLanguage: AppLanguage = initialLanguage();

/**
 * Business logic never embeds a display string directly — it calls
 * `L10n.t(lt, en, ru)`, so every string ships in all three languages side by
 * side. The same strings, word for word, are used by the iOS and Android apps
 * (see `shared/i18n/catalog.json`).
 */
export const L10n = {
  get language(): AppLanguage {
    return currentLanguage;
  },
  setLanguage(language: AppLanguage): void {
    currentLanguage = language;
  },
  /** Picks the string for the active language. */
  t(lt: string, en: string, ru: string): string {
    return currentLanguage === "lt" ? lt : currentLanguage === "ru" ? ru : en;
  },
  get locale(): string {
    return currentLanguage === "lt" ? "lt-LT" : currentLanguage === "ru" ? "ru-RU" : "en-IE";
  },
};

/**
 * A table of labels that re-reads the active language on every access, so a
 * module-level lookup (`jobStatusTitle[status]`) follows a language switch
 * without a reload.
 */
export const live = <T extends object>(factory: () => T): T =>
  new Proxy(factory(), {
    get: (_target, key) => Reflect.get(factory(), key),
    has: (_target, key) => key in factory(),
    ownKeys: () => Reflect.ownKeys(factory()),
    getOwnPropertyDescriptor: (_target, key) => {
      const descriptor = Object.getOwnPropertyDescriptor(factory(), key);
      if (descriptor && key !== "length") descriptor.configurable = true;
      return descriptor;
    },
  });

/* -------------------------------------------------------------------------- */
/* Roles & permissions                                                        */
/* -------------------------------------------------------------------------- */

export type StaffRole = "master" | "reception" | "manager";

export const roleTitle = (role: StaffRole): string =>
  ({ master: L10n.t("Meistras", "Technician", "Мастер"), reception: L10n.t("Administratorius", "Front desk", "Приёмка"), manager: L10n.t("Vadovas", "Manager", "Руководитель") })[role];

export const roleSubtitle = (role: StaffRole): string =>
  ({
    master: L10n.t("Darbai boksuose", "Work in the bays", "Работы в боксах"),
    reception: L10n.t("Rezervacijos, priėmimas, atidavimas, mokėjimai", "Bookings, check-in, handover, payments", "Запись, приёмка, выдача, оплаты"),
    manager: L10n.t("Visa studija", "The whole studio", "Студия целиком"),
  })[role];

export const roleSortOrder = (role: StaffRole): number =>
  ({ manager: 0, reception: 1, master: 2 })[role];

/** Masters never see prices, revenue or client debts. */
export const canSeeMoney = (role: StaffRole): boolean => role !== "master";
/** Only reception and the manager run the front desk. */
export const runsFrontDesk = (role: StaffRole): boolean => role !== "master";

/** Every sensitive capability is one permission — views never compare roles. */
export type Permission =
  | "orders.read"
  | "orders.create"
  | "orders.checkin"
  | "orders.handover"
  | "orders.reopen"
  | "orders.delete"
  | "clients.read"
  | "clients.create"
  | "clients.update"
  | "payments.read"
  | "payments.create"
  | "payments.refund"
  | "invoices.issue"
  | "prices.read"
  | "prices.edit"
  | "inventory.read"
  | "inventory.manage"
  | "team.read"
  | "reports.read"
  | "audit.read"
  | "data.export"
  | "data.purge"
  | "compliance.read"
  | "datarequests.manage"
  | "staff.manage"
  | "structure.manage"
  | "offers.manage";

export const permissionTitle: Record<Permission, string> = live(() => ({
  "orders.read": L10n.t("Užsakymų peržiūra", "View orders", "Просмотр заказов"),
  "offers.manage": L10n.t("Akcijų ir nuolaidų valdymas", "Manage offers and discounts", "Управление акциями и скидками"),
  "structure.manage": L10n.t("Zonų ir boksų valdymas", "Manage zones and bays", "Управление зонами и боксами"),
  "orders.create": L10n.t("Rezervacijų kūrimas", "Create bookings", "Создание записей"),
  "orders.checkin": L10n.t("Automobilio priėmimas", "Car check-in", "Приёмка авто"),
  "orders.handover": L10n.t("Automobilio atidavimas", "Car handover", "Выдача авто"),
  "orders.reopen": L10n.t("Grąžinimas į darbą", "Reopen work", "Возврат в работу"),
  "orders.delete": L10n.t("Užsakymų šalinimas", "Delete orders", "Удаление заказов"),
  "clients.read": L10n.t("Klientų peržiūra", "View clients", "Просмотр клиентов"),
  "clients.create": L10n.t("Klientų pridėjimas", "Add clients", "Добавление клиентов"),
  "clients.update": L10n.t("Klientų redagavimas", "Edit clients", "Изменение клиентов"),
  "payments.read": L10n.t("Mokėjimų peržiūra", "View payments", "Просмотр оплат"),
  "payments.create": L10n.t("Mokėjimų priėmimas", "Take payments", "Приём оплат"),
  "payments.refund": L10n.t("Mokėjimų grąžinimas", "Refund payments", "Возврат оплат"),
  "invoices.issue": L10n.t("Sąskaitų išrašymas", "Issue invoices", "Выставление счетов"),
  "prices.read": L10n.t("Kainoraščio peržiūra", "View price list", "Просмотр прайса"),
  "prices.edit": L10n.t("Kainų keitimas", "Change prices", "Изменение цен"),
  "inventory.read": L10n.t("Sandėlio peržiūra", "View inventory", "Просмотр склада"),
  "inventory.manage": L10n.t("Sandėlio valdymas", "Manage inventory", "Управление складом"),
  "team.read": L10n.t("Komandos peržiūra", "View team", "Просмотр команды"),
  "reports.read": L10n.t("Ataskaitos", "Reports", "Отчёты"),
  "audit.read": L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"),
  "data.export": L10n.t("Duomenų eksportas", "Data exported", "Выгрузка данных"),
  "data.purge": L10n.t("Duomenų bazės išvalymas", "Database purge", "Очистка базы"),
  "compliance.read": L10n.t("Atitikties skydelis", "Compliance panel", "Панель соответствия"),
  "datarequests.manage": L10n.t("Duomenų subjektų prašymai", "Data subject requests", "Обращения субъектов данных"),
  "staff.manage": L10n.t("Darbuotojų valdymas", "Staff management", "Управление сотрудниками"),
}));

export const allPermissions = Object.keys(permissionTitle) as Permission[];

/** Least privilege: each role gets exactly what the job requires. */
export const rolePermissions: Record<StaffRole, ReadonlySet<Permission>> = {
  master: new Set<Permission>(["orders.read", "inventory.read", "team.read"]),
  reception: new Set<Permission>([
    "orders.read",
    "orders.create",
    "orders.checkin",
    "orders.handover",
    "clients.read",
    "clients.create",
    "clients.update",
    "payments.read",
    "payments.create",
    "invoices.issue",
    "prices.read",
    "inventory.read",
    "inventory.manage",
    "team.read",
    // Reception receives the request, but a manager decides how it ends.
    "datarequests.manage",
  ]),
  manager: new Set<Permission>(allPermissions),
};

export const roleCan = (role: StaffRole, permission: Permission): boolean =>
  rolePermissions[role].has(permission);

/* -------------------------------------------------------------------------- */
/* Order lifecycle                                                            */
/* -------------------------------------------------------------------------- */

export type JobStatus =
  | "scheduled"
  | "checkedIn"
  | "pending"
  | "inProgress"
  | "ready"
  | "done";

export const jobStatusTitle: Record<JobStatus, string> = live(() => ({
  scheduled: L10n.t("Užregistruotas", "Booked", "Записан"),
  checkedIn: L10n.t("Priimtas", "Checked in", "Принят"),
  pending: L10n.t("Laukia", "Waiting", "Ожидает"),
  inProgress: L10n.t("Vykdoma", "In progress", "В работе"),
  ready: L10n.t("Paruoštas", "Ready", "Готова"),
  done: L10n.t("Atiduotas", "Handed over", "Выдан"),
}));

/** Semantic token name backing each status colour. */
export const jobStatusTint: Record<JobStatus, string> = {
  scheduled: "success",
  checkedIn: "warning",
  pending: "ink-secondary",
  inProgress: "accent",
  ready: "success",
  done: "success",
};

/** The car has been accepted into the studio — real work or wait. */
export const isInStudio = (status: JobStatus): boolean =>
  status === "checkedIn" ||
  status === "pending" ||
  status === "inProgress" ||
  status === "ready";

export interface ChecklistStep {
  id: UUID;
  title: string;
  isDone: boolean;
  /** Accumulated work time in seconds, logged when the step is running. */
  elapsedSeconds: number;
  /** ISO date set while the step is actively being worked on. */
  startedAt: string | null;
}

/** Total logged time including the currently running interval. */
export const stepLiveSeconds = (step: ChecklistStep, now: number = Date.now()): number => {
  if (!step.startedAt) return step.elapsedSeconds;
  return step.elapsedSeconds + Math.floor((now - Date.parse(step.startedAt)) / 1000);
};

export interface MaterialUse {
  id: UUID;
  itemID: UUID;
  name: string;
  quantity: number;
  unit: string;
}

export type PhotoStage = "before" | "after";

export interface JobPhoto {
  id: UUID;
  stage: PhotoStage;
  /** Data URL — the browser equivalent of the protected photos folder. */
  data: string;
  date: string;
}

export interface CheckInRecord {
  mileage: number;
  damageNotes: string;
  /** Data URL of the finger signature the client draws on check-in. */
  signature: string | null;
  checkedAt: string;
  receivedBy: string;
}

export interface HandoverRecord {
  inspectionDone: boolean;
  handedAt: string;
  receivedBy: string;
}

export interface InvoiceRecord {
  number: number;
  issuedAt: string;
  sentTo: string;
}

/** One line in the order's timeline. Settles every dispute. */
export interface JobEvent {
  id: UUID;
  date: string;
  title: string;
  detail: string;
  actor: string;
}

export interface Job {
  id: UUID;
  vehicle: string;
  plate: string;
  customerName: string;
  customerPhone: string;
  service: string;
  /** Legacy bay number (shown by older app versions); `bayId` is authoritative. */
  bay: number;
  /** The bay (and through it the zone) — see lib/zones.ts. */
  bayId?: string | null;
  start: string;
  end: string;
  price: number;
  status: JobStatus;
  assetName: string;
  assignedTo: string;
  steps: ChecklistStep[];
  materials: MaterialUse[];
  photos: JobPhoto[];
  notes: string;
  completedAt: string | null;
  clientID: UUID | null;
  vehicleID: UUID | null;
  discount: number;
  /** Offer the discount came from (snapshot: later offer edits never reprice the order). */
  offerId?: string | null;
  offerName?: string | null;
  /** Why a manual discount was given. */
  discountReason?: string | null;
  checkIn: CheckInRecord | null;
  handover: HandoverRecord | null;
  invoice: InvoiceRecord | null;
  history: JobEvent[];
}

/** Final amount after discount. */
export const jobTotal = (job: Job): number => Math.max(job.price - job.discount, 0);

export const completedStepCount = (job: Job): number =>
  job.steps.filter((step) => step.isDone).length;

export const jobProgress = (job: Job): number => {
  // An order without a checklist is complete once the work is finished.
  if (job.steps.length === 0) return job.status === "ready" || job.status === "done" ? 1 : 0;
  return completedStepCount(job) / job.steps.length;
};

export const jobLoggedSeconds = (job: Job, now?: number): number =>
  job.steps.reduce((total, step) => total + stepLiveSeconds(step, now), 0);

/* -------------------------------------------------------------------------- */
/* People                                                                     */
/* -------------------------------------------------------------------------- */

export interface StaffMember {
  id: UUID;
  fullName: string;
  email: string;
  role: StaffRole;
  initials: string;
  /** Jobs the master aims to finish per shift; drives the profile ring gauge. */
  dailyTarget: number;
  /** A person who left keeps their orders and journal entries, but cannot sign in. */
  isActive: boolean;
  createdAt: string;
}

export interface ShiftRecord {
  id: UUID;
  staffID: UUID | null;
  start: string;
  end: string | null;
}

export const shiftDurationSeconds = (shift: ShiftRecord, now: number = Date.now()): number =>
  Math.floor(((shift.end ? Date.parse(shift.end) : now) - Date.parse(shift.start)) / 1000);

export interface Customer {
  id: UUID;
  fullName: string;
  phone: string;
  email: string;
  note: string;
  createdAt: string;
}

/**
 * A client whose personal data was erased (iPhone "Anonymise"): kept only as an
 * anonymous row behind old orders, never listed or counted. Same rule as iOS
 * AppStore.isErasedClient and Android.
 */
export const isErasedClient = (customer: Customer): boolean =>
  customer.phone.trim() === "" && ["Pašalintas klientas", "Deleted client", "Удалённый клиент"].includes(customer.fullName);

export const customerInitials = (customer: Customer): string =>
  customer.fullName
    .split(" ")
    .slice(0, 2)
    .map((part) => part.charAt(0))
    .join("")
    .toUpperCase();

export interface Vehicle {
  id: UUID;
  customerID: UUID;
  model: string;
  plate: string;
  year: string;
  color: string;
  assetName: string;
}

export const vehicleTitle = (vehicle: Vehicle): string =>
  vehicle.year ? `${vehicle.model}, ${vehicle.year}` : vehicle.model;

/* -------------------------------------------------------------------------- */
/* Leads                                                                      */
/* -------------------------------------------------------------------------- */

export type LeadSource =
  | "phone"
  | "site"
  | "instagram"
  | "referral"
  | "walkIn"
  | "repeatVisit";

export const leadSourceTitle = (source: LeadSource): string =>
  ({
    phone: L10n.t("Telefonas", "Phone", "Телефон"),
    site: L10n.t("Svetainė", "Website", "Сайт"),
    instagram: L10n.t("Soc. tinklai", "Social", "Соцсети"),
    referral: L10n.t("Rekomendacija", "Referral", "Рекомендация"),
    walkIn: L10n.t("Atvyko pats", "Walk-in", "Приехал сам"),
    repeatVisit: L10n.t("Pakartotinis vizitas", "Returning", "Повторный визит"),
  })[source];

export const leadSources: LeadSource[] = [
  "phone",
  "site",
  "instagram",
  "referral",
  "walkIn",
  "repeatVisit",
];

export interface Lead {
  id: UUID;
  fullName: string;
  phone: string;
  vehicleModel: string;
  serviceName: string;
  source: LeadSource;
  callbackAt: string | null;
  note: string;
  createdAt: string;
  isConverted: boolean;
  convertedJobID: UUID | null;
}

/* -------------------------------------------------------------------------- */
/* Money                                                                      */
/* -------------------------------------------------------------------------- */

export type PaymentMethod = "cash" | "card" | "transfer" | "online";

export const paymentMethodTitle: Record<PaymentMethod, string> = live(() => ({
  cash: L10n.t("Grynieji", "Cash", "Наличные"),
  card: L10n.t("Kortelė", "Card", "Карта"),
  transfer: L10n.t("Pavedimas", "Bank transfer", "Перевод"),
  online: L10n.t("Internetu", "Online", "Онлайн"),
}));

export const paymentMethods: PaymentMethod[] = ["cash", "card", "transfer", "online"];

export type PaymentStatus = "paid" | "pending" | "failed" | "refunded";

/**
 * Money received against an order. Financial records are append-only: a refund
 * is a linked payment with a negative amount, never an edit or a deletion.
 */
export interface Payment {
  id: UUID;
  jobID: UUID;
  amount: number;
  method: PaymentMethod;
  note: string;
  date: string;
  receivedBy: string;
  status: PaymentStatus;
  externalID: string;
  provider: string;
  idempotencyKey: string;
  refundOf: UUID | null;
}

export const isRefund = (payment: Payment): boolean => payment.refundOf != null;

export interface ServiceItem {
  id: UUID;
  name: string;
  price: number;
  hours: number;
  steps: string[];
  assetName: string;
  repeatMonths: number | null;
  /** The physical zone this service is done in (Studio → Price list); older records have none. */
  zoneId?: string | null;
}

/* -------------------------------------------------------------------------- */
/* Warehouse                                                                  */
/* -------------------------------------------------------------------------- */

export type InventoryCategory = "chemicals" | "polish" | "consumables" | "equipment";

export const inventoryCategoryTitle: Record<InventoryCategory, string> = live(() => ({
  chemicals: L10n.t("Chemija", "Chemicals", "Химия"),
  polish: L10n.t("Poliravimo pastos", "Polishes", "Полироли"),
  consumables: L10n.t("Eksploatacinės medžiagos", "Consumables", "Расходники"),
  equipment: L10n.t("Įranga", "Equipment", "Инвентарь"),
}));

export const inventoryCategories: InventoryCategory[] = [
  "chemicals",
  "polish",
  "consumables",
  "equipment",
];

export interface InventoryItem {
  id: UUID;
  name: string;
  subtitle: string;
  category: InventoryCategory;
  unit: string;
  quantity: number;
  capacity: number;
  /** Below this level the item is flagged as running out. */
  lowThreshold: number;
  pricePerUnit: number;
  /** One product photo, shown as the list thumbnail in place of the glyph. */
  photo: string | null;
  /** Who the studio buys it from, and where the order e-mail goes. */
  supplier?: string | null;
  supplierEmail?: string | null;
}

/** One prepared order per supplier for everything that is running low. */
export interface SupplierOrder {
  supplier: string;
  email: string;
  lines: Array<{ name: string; amount: number; unit: string }>;
  subject: string;
  body: string;
  mailto: string | null;
}

export const supplierOrders = (items: InventoryItem[], studioName: string, phone: string): SupplierOrder[] => {
  const groups = new Map<string, InventoryItem[]>();
  for (const item of items) {
    const key = `${(item.supplier ?? "").trim()}\u0000${(item.supplierEmail ?? "").trim().toLowerCase()}`;
    groups.set(key, [...(groups.get(key) ?? []), item]);
  }
  return [...groups.entries()].map(([key, list]) => {
    const [supplier, email] = key.split("\u0000");
    const lines = list.map((item) => ({
      name: item.name,
      amount: Math.max(Math.round((item.capacity - item.quantity) * 100) / 100, 0) || 1,
      unit: item.unit,
    }));
    const subject = `Užsakymas — ${studioName}`;
    const body = [
      "Laba diena,",
      "",
      "norėtume užsakyti:",
      ...lines.map((line) => `• ${line.name} — ${String(line.amount).replace(".", ",")} ${line.unit}`),
      "",
      "Ačiū,",
      studioName,
      phone,
    ].join("\n");
    const valid = /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
    return {
      supplier: supplier || L10n.t("Tiekėjas nenurodytas", "No supplier set", "Поставщик не указан"),
      email,
      lines,
      subject,
      body,
      mailto: valid ? `mailto:${email}?subject=${encodeURIComponent(subject)}&body=${encodeURIComponent(body)}` : null,
    };
  });
};

export const fillRatio = (item: InventoryItem): number => {
  if (item.capacity <= 0) return 0;
  return Math.min(1, Math.max(0, item.quantity / item.capacity));
};

export const isLow = (item: InventoryItem): boolean => item.quantity <= item.lowThreshold;

export interface StockMovement {
  id: UUID;
  itemName: string;
  kind: "issued" | "received";
  quantity: number;
  unit: string;
  reason: string;
  date: string;
}

export const movementKindTitle = (kind: StockMovement["kind"]): string =>
  kind === "issued" ? L10n.t("Nurašymas", "Write-off", "Списание") : L10n.t("Gavimas", "Receipt", "Поступление");

/* -------------------------------------------------------------------------- */
/* Audit, consent, sessions, settings                                         */
/* -------------------------------------------------------------------------- */

export type AuditAction =
  | "signIn"
  | "signInFailed"
  | "signOut"
  | "jobCreated"
  | "jobUpdated"
  | "jobDeleted"
  | "jobCheckedIn"
  | "jobHandedOver"
  | "jobReopened"
  | "paymentTaken"
  | "paymentRefunded"
  | "invoiceIssued"
  | "clientCreated"
  | "clientUpdated"
  | "leadCreated"
  | "leadConverted"
  | "leadDeleted"
  | "priceChanged"
  | "structureChanged"
  | "discountApplied"
  | "cashClosed"
  | "offerChanged"
  | "inventoryCreated"
  | "inventoryUpdated"
  | "inventoryDeleted"
  | "materialUsed"
  | "stockOrdered"
  | "photoAdded"
  | "photoRemoved"
  | "dataExported"
  | "consentGranted"
  | "consentRevoked"
  | "sessionRevoked"
  | "staffCreated"
  | "staffUpdated"
  | "staffDeactivated"
  | "passwordChanged"
  | "settingsChanged"
  | "assistantAction";

export type AuditGroup = "all" | "operations" | "money" | "access";

export const auditActionTitle: Record<AuditAction, string> = live(() => ({
  assistantAction: L10n.t("Senio veiksmas", "Senis action", "Действие Сениса"),
  signIn: L10n.t("Prisijungimas", "Signed in", "Вход в систему"),
  signInFailed: L10n.t("Nepavykęs prisijungimas", "Sign-in failed", "Неудачный вход"),
  signOut: L10n.t("Atsijungimas", "Signed out", "Выход из системы"),
  jobCreated: L10n.t("Užsakymas sukurtas", "Order created", "Заказ создан"),
  jobUpdated: L10n.t("Užsakymas pakeistas", "Order updated", "Заказ изменён"),
  jobDeleted: L10n.t("Užsakymas pašalintas", "Order removed", "Заказ удалён"),
  jobCheckedIn: L10n.t("Automobilis priimtas", "Car checked in", "Авто принято"),
  jobHandedOver: L10n.t("Automobilis atiduotas", "Car handed over", "Авто выдано"),
  jobReopened: L10n.t("Grąžinimas į darbą", "Reopen work", "Возврат в работу"),
  paymentTaken: L10n.t("Mokėjimas priimtas", "Payment received", "Принята оплата"),
  paymentRefunded: L10n.t("Mokėjimo grąžinimas", "Payment refund", "Возврат оплаты"),
  invoiceIssued: L10n.t("Išrašyta sąskaita", "Invoice issued", "Выставлен счёт"),
  clientCreated: L10n.t("Klientas pridėtas", "Client added", "Клиент добавлен"),
  clientUpdated: L10n.t("Klientas pakeistas", "Client updated", "Клиент изменён"),
  leadCreated: L10n.t("Užklausa priimta", "Lead received", "Заявка принята"),
  leadConverted: L10n.t("Užklausa užregistruota", "Lead booked", "Заявка записана"),
  leadDeleted: L10n.t("Užklausa pašalinta", "Lead deleted", "Заявка удалена"),
  priceChanged: L10n.t("Pakeista kaina", "Price changed", "Изменена цена"),
  cashClosed: L10n.t("Kasa uždaryta", "Cash drawer closed", "Касса закрыта"),
  discountApplied: L10n.t("Pritaikyta nuolaida", "Discount applied", "Применена скидка"),
  offerChanged: L10n.t("Pakeista akcija", "Offer changed", "Изменена акция"),
  structureChanged: L10n.t("Pakeistos zonos ir boksai", "Zones and bays changed", "Изменены зоны и боксы"),
  inventoryCreated: L10n.t("Pozicija pridėta", "Item added", "Позиция добавлена"),
  inventoryUpdated: L10n.t("Pozicija pakeista", "Item updated", "Позиция изменена"),
  inventoryDeleted: L10n.t("Pozicija pašalinta", "Item removed", "Позиция удалена"),
  materialUsed: L10n.t("Nurašyta medžiaga", "Material written off", "Списан материал"),
  stockOrdered: L10n.t("Užsakymas tiekėjui", "Supplier order", "Заказ поставщику"),
  photoAdded: L10n.t("Pridėta nuotrauka", "Photo added", "Добавлено фото"),
  photoRemoved: L10n.t("Pašalinta nuotrauka", "Photo removed", "Удалено фото"),
  dataExported: L10n.t("Duomenų eksportas", "Data exported", "Выгрузка данных"),
  consentGranted: L10n.t("Sutikimas duotas", "Consent given", "Согласие дано"),
  consentRevoked: L10n.t("Sutikimas atšauktas", "Consent withdrawn", "Согласие отозвано"),
  sessionRevoked: L10n.t("Sesija baigta", "Session ended", "Сессия завершена"),
  staffCreated: L10n.t("Darbuotojas pridėtas", "Staff member added", "Сотрудник добавлен"),
  staffUpdated: L10n.t("Darbuotojas pakeistas", "Staff member updated", "Сотрудник изменён"),
  staffDeactivated: L10n.t("Prieiga uždaryta", "Access closed", "Доступ закрыт"),
  passwordChanged: L10n.t("Slaptažodis pakeistas", "Password changed", "Пароль изменён"),
  settingsChanged: L10n.t("Pakeisti nustatymai", "Settings changed", "Изменены настройки"),
}));

/** Security-sensitive events are drawn in crimson in the journal. */
export const auditActionGroup: Record<AuditAction, Exclude<AuditGroup, "all">> = {
  assistantAction: "operations",
  signIn: "access",
  signInFailed: "access",
  signOut: "access",
  jobCreated: "operations",
  jobUpdated: "operations",
  jobDeleted: "operations",
  jobCheckedIn: "operations",
  jobHandedOver: "operations",
  jobReopened: "operations",
  paymentTaken: "money",
  paymentRefunded: "money",
  invoiceIssued: "money",
  clientCreated: "operations",
  clientUpdated: "operations",
  leadCreated: "operations",
  leadConverted: "operations",
  leadDeleted: "operations",
  priceChanged: "money",
  structureChanged: "operations",
  discountApplied: "money",
  cashClosed: "money",
  offerChanged: "money",
  inventoryCreated: "operations",
  inventoryUpdated: "operations",
  inventoryDeleted: "operations",
  materialUsed: "operations",
  stockOrdered: "operations",
  photoAdded: "operations",
  photoRemoved: "operations",
  dataExported: "access",
  consentGranted: "access",
  consentRevoked: "access",
  sessionRevoked: "access",
  staffCreated: "access",
  staffUpdated: "access",
  staffDeactivated: "access",
  passwordChanged: "access",
  settingsChanged: "access",
};

export const isSecurityAction = (action: AuditAction): boolean =>
  auditActionGroup[action] === "access";

export interface AuditEvent {
  id: UUID;
  date: string;
  action: AuditAction;
  actor: string;
  actorRole: StaffRole;
  object: string;
  details: string;
  objectID: UUID | null;
}

export type ConsentType = "dataProcessing" | "marketing" | "analytics";

export const consentTitle: Record<ConsentType, string> = live(() => ({
  dataProcessing: L10n.t("Asmens duomenų tvarkymas", "Personal data processing", "Обработка персональных данных"),
  marketing: L10n.t("Naujienlaiškiai ir priminimai", "Newsletters and reminders", "Рассылки и напоминания"),
  analytics: L10n.t("Naudojimo analitika", "Usage analytics", "Аналитика использования"),
}));

export const consentDetail: Record<ConsentType, string> = live(() => ({
  dataProcessing:
    L10n.t("Studijos klientų vardų, telefonų, automobilių ir aptarnavimo istorijos saugojimas.", "Storing the names, phones, cars and service history of studio clients.", "Хранение имён, телефонов, автомобилей и истории обслуживания клиентов студии."),
  marketing: L10n.t("Priminimai apie pakartotinį vizitą ir specialius studijos pasiūlymus.", "Reminders about repeat visits and special studio offers.", "Напоминания о повторном визите и специальных предложениях студии."),
  analytics: L10n.t("Nuasmeninta programėlės veikimo statistika studijos viduje.", "Anonymised in-studio app usage statistics.", "Обезличенная статистика работы приложения внутри студии."),
}));

export const consentTypes: ConsentType[] = ["dataProcessing", "marketing", "analytics"];
/** Nothing is pre-ticked; exactly one item is required. */
export const isConsentRequired = (type: ConsentType): boolean => type === "dataProcessing";

export interface ConsentRecord {
  id: UUID;
  type: ConsentType;
  isGranted: boolean;
  date: string;
  email: string;
  source: string;
  policyVersion: string;
}

export type SessionEndReason = "active" | "signedOut" | "revoked" | "expired";

export const sessionEndReasonTitle: Record<SessionEndReason, string> = live(() => ({
  active: L10n.t("Aktyvi", "Active", "Активна"),
  signedOut: L10n.t("Atsijungta", "Signed out", "Выход"),
  revoked: L10n.t("Atšaukta", "Revoked", "Отозвана"),
  expired: L10n.t("Pasibaigusi", "Expired", "Истекла"),
}));

export interface SessionRecord {
  id: UUID;
  accountEmail: string;
  deviceName: string;
  startedAt: string;
  lastSeenAt: string;
  endedAt: string | null;
  endReason: SessionEndReason;
}

export const isSessionActive = (session: SessionRecord): boolean => session.endedAt === null;

export type NotificationKind = "security" | "orders" | "inventory" | "money";

export const notificationKindTitle: Record<NotificationKind, string> = live(() => ({
  security: L10n.t("Saugumas", "Security", "Безопасность"),
  orders: L10n.t("Užsakymai ir rezervacijos", "Orders and bookings", "Заказы и записи"),
  inventory: L10n.t("Sandėlis", "Stock", "Склад"),
  money: L10n.t("Mokėjimai ir skolos", "Payments and debts", "Оплаты и долги"),
}));

export const notificationKindDetail: Record<NotificationKind, string> = live(() => ({
  security: L10n.t("Prisijungimai, slaptažodžio keitimas, atšauktos sesijos.", "Sign-ins, password changes, revoked sessions.", "Входы, смена пароля, отозванные сессии."),
  orders: L10n.t("Naujos rezervacijos, automobilių priėmimas ir atidavimas.", "New bookings, car check-in and handover.", "Новые записи, приёмка и выдача авто."),
  inventory: L10n.t("Baigiančios medžiagos ir tiekimai.", "Materials running low and deliveries.", "Материалы на исходе и поставки."),
  money: L10n.t("Mokėjimai, grąžinimai ir neapmokėti užsakymai.", "Payments, refunds and unpaid orders.", "Оплаты, возвраты и неоплаченные заказы."),
}));

export const notificationKinds: NotificationKind[] = [
  "security",
  "orders",
  "inventory",
  "money",
];

export interface AppNotification {
  id: UUID;
  kind: NotificationKind;
  title: string;
  message: string;
  date: string;
  isRead: boolean;
}

export type AppAppearance = "system" | "light" | "hybrid" | "dark";

export const appearanceTitle = (appearance: AppAppearance): string =>
  ({
    system: L10n.t("Sistemos", "System", "Системная"),
    light: L10n.t("Šviesi", "Light", "Светлая"),
    hybrid: L10n.t("Pusiau tamsi", "Half dark", "Полутёмная"),
    dark: L10n.t("Tamsi", "Dark", "Тёмная"),
  })[appearance];

export interface AppSettings {
  isAppLockEnabled: boolean;
  enabledNotificationKinds: NotificationKind[];
  auditRetentionDays: number;
  appearance: AppAppearance;
  language: AppLanguage;
  pinnedStudioSections: string[];
}

export const defaultSettings = (): AppSettings => ({
  isAppLockEnabled: false,
  // Security notifications are always on and have no switch.
  enabledNotificationKinds: ["security", "orders", "inventory", "money"],
  auditRetentionDays: 180,
  // The app opens DARK: dark is the designed palette and the app lives in a bay.
  appearance: "dark",
  language: "lt",
  pinnedStudioSections: [],
});

/* -------------------------------------------------------------------------- */
/* Data subject requests                                                      */
/* -------------------------------------------------------------------------- */

export type DataRequestKind = "access" | "correction" | "deletion" | "objection";

export const dataRequestKindTitle: Record<DataRequestKind, string> = live(() => ({
  access: L10n.t("Pateikti duomenis", "Provide data", "Выдать данные"),
  correction: L10n.t("Ištaisyti duomenis", "Correct data", "Исправить данные"),
  deletion: L10n.t("Ištrinti duomenis", "Delete data", "Удалить данные"),
  objection: L10n.t("Atšaukti sutikimą", "Withdraw consent", "Отозвать согласие"),
}));

export const dataRequestKinds: DataRequestKind[] = [
  "access",
  "correction",
  "deletion",
  "objection",
];

export type DataRequestStatus = "new" | "inProgress" | "completed" | "rejected";

export const dataRequestStatusTitle: Record<DataRequestStatus, string> = live(() => ({
  new: L10n.t("Naujas", "New", "Новое"),
  inProgress: L10n.t("Vykdoma", "In progress", "В работе"),
  completed: L10n.t("Įvykdyta", "Completed", "Выполнено"),
  rejected: L10n.t("Atmesta", "Rejected", "Отклонено"),
}));

export interface DataRequest {
  id: UUID;
  kind: DataRequestKind;
  subjectName: string;
  contact: string;
  details: string;
  status: DataRequestStatus;
  createdAt: string;
  dueAt: string;
  closedAt: string | null;
  resolution: string;
}

/** Statutory answer window in days (GDPR Art. 12: one month). */
export const DATA_REQUEST_DEADLINE_DAYS = 30;

export const isDataRequestOverdue = (request: DataRequest): boolean =>
  request.closedAt == null && Date.parse(request.dueAt) < Date.now();

export const dataRequestDaysLeft = (request: DataRequest): number =>
  Math.ceil((Date.parse(request.dueAt) - Date.now()) / 86_400_000);

/* -------------------------------------------------------------------------- */
/* Studio profile                                                             */
/* -------------------------------------------------------------------------- */

export interface StudioProfile {
  name: string;
  legalName: string;
  /** Lithuanian company code (įmonės kodas). Key name kept for stored data. */
  inn: string;
  /** VAT payer code (PVM mokėtojo kodas). Invoices show VAT only when set. */
  vatCode?: string;
  address: string;
  phone: string;
  email: string;
  website?: string;
  operatorName: string;
}

/**
 * Picture for a car, from the make the front desk typed ("Audi A6" → audi).
 * Unknown makes get the neutral placeholder rather than somebody else's car.
 */
/** Kept for the data format; the apps show no stock car pictures, so it is always empty. */
export const vehicleAsset = (model: string): string => {
  void model;
  return "";
};

/** Seller requisites printed on invoices: legal name, company code, VAT code. */
export const studioRequisites = (profile: StudioProfile): string =>
  [
    profile.legalName,
    profile.inn ? L10n.t(`Įmonės kodas ${profile.inn}`, `Company code ${profile.inn}`, `Код предприятия ${profile.inn}`) : "",
    profile.vatCode ? L10n.t(`PVM kodas ${profile.vatCode}`, `VAT code ${profile.vatCode}`, `Код НДС ${profile.vatCode}`) : "",
  ]
    .filter(Boolean)
    .join(" · ");

export const defaultStudioProfile = (): StudioProfile => ({
  name: "Unique Motorworks",
  legalName: "UAB „Estetika automobiliui“",
  inn: "305094323",
  vatCode: "",
  address: "Priestočio g. 9, LT-92228 Klaipėda",
  phone: "+370 616 72999",
  email: "labas@uniquemotorworks.lt",
  website: "uniquemotorworks.lt",
  operatorName: "",
});

/* -------------------------------------------------------------------------- */
/* Search                                                                     */
/* -------------------------------------------------------------------------- */

export interface SearchHit {
  id: UUID;
  kind: "job" | "customer";
  title: string;
  subtitle: string;
}

/* -------------------------------------------------------------------------- */
/* Helpers                                                                    */
/* -------------------------------------------------------------------------- */

export const uuid = (): UUID =>
  typeof crypto !== "undefined" && "randomUUID" in crypto
    ? crypto.randomUUID()
    : `${Date.now().toString(16)}-${Math.random().toString(16).slice(2, 10)}`;

/* -------------------------------------------------------------------------- */
/* Senis — the studio agent's own records                                     */
/* -------------------------------------------------------------------------- */

export type SenisKind = "task" | "reminder" | "note" | "decision" | "issue" | "chat";
export type SenisPriority = "critical" | "high" | "normal" | "low";

/**
 * Tasks, reminders, notes, decisions, logged issues and the conversation
 * history of Senis. Synced between devices like every other collection, so a
 * task created on a phone is on the computer too.
 */
export interface SenisRecord {
  id: UUID;
  kind: SenisKind;
  text: string;
  createdAt: string;
  createdBy: string;
  createdByID: string;
  assignee: string;
  dueAt: string | null;
  closedAt: string | null;
  priority: SenisPriority;
  status: "open" | "done";
  jobID: UUID | null;
  plate: string;
  customerID: UUID | null;
}
