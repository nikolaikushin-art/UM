import { L10n } from "./domain";

/**
 * Every readout in the app goes through here, so money, time and quantities
 * follow the language chosen in the studio rather than the browser's.
 */

const nbsp = "\u00A0";

/** Studio currency. Every amount in the app is an integer number of **cents**. */
export const CURRENCY = "€";

/** Standard Lithuanian VAT (PVM) rate, percent. Studio prices include VAT. */
export const VAT_RATE_PERCENT = 21;

const groupThousands = (value: number): string =>
  `${value}`.replace(/\B(?=(\d{3})+(?!\d))/g, nbsp);

/** "1 240" / "12,50" — the number part of a money readout. */
export const moneyNumber = (cents: number): string => {
  const absolute = Math.abs(Math.round(cents));
  const whole = groupThousands(Math.floor(absolute / 100));
  const rest = absolute % 100;
  const body = rest === 0 ? whole : `${whole},${`${rest}`.padStart(2, "0")}`;
  return cents < 0 ? `−${body}` : body;
};

/** "1 240 €" / "12,50 €" — Lithuanian style in every interface language. */
export const money = (cents: number): string => `${moneyNumber(cents)}${nbsp}${CURRENCY}`;

/** Catalogue price: the amount, or "price on request" when it is agreed per car (0). */
export const servicePrice = (cents: number): string =>
  cents > 0 ? money(cents) : L10n.t("Kaina derinama", "Price on request", "Цена по договорённости");

/** Hides euro amounts for roles that may not see money ("Likutis 70 €" → "Likutis •••"). */
export const hideMoney = (text: string): string => text.replace(/-?\d[\d\s\u00a0.,]*\s?€/g, "•••");

/** The same price as the website shows it: "150 € + PVM" (net of 21 % VAT). */
export const netPriceLabel = (cents: number): string => {
  const net = money(cents - vatIncluded(cents));
  return L10n.t(`${net} + PVM`, `${net} + VAT`, `${net} + НДС`);
};

/** Plain editable value for an input: "1240" / "12,50". */
export const moneyInput = (cents: number): string => {
  if (!cents) return "";
  const absolute = Math.abs(Math.round(cents));
  const rest = absolute % 100;
  const body = rest === 0 ? `${absolute / 100}` : `${Math.floor(absolute / 100)},${`${rest}`.padStart(2, "0")}`;
  return cents < 0 ? `-${body}` : body;
};

/** Machine-readable amount for CSV exports: "1240.00". */
export const moneyExport = (cents: number): string => {
  const absolute = Math.abs(Math.round(cents));
  return `${cents < 0 ? "-" : ""}${Math.floor(absolute / 100)}.${`${absolute % 100}`.padStart(2, "0")}`;
};

/** Parses "12,50", "12.5", "1 240 €" into cents; null when it is not an amount. */
export const parseMoney = (text: string): number | null => {
  let cleaned = text.replace(/[^\d.,-]/g, "").replace(/,/g, ".");
  if (!cleaned) return null;
  const last = cleaned.lastIndexOf(".");
  if (last >= 0) cleaned = cleaned.slice(0, last).replace(/\./g, "") + cleaned.slice(last);
  const value = Number(cleaned);
  if (!Number.isFinite(value)) return null;
  return Math.round(value * 100);
};

/**
 * Normalises a phone number to E.164, mirroring the iOS validator:
 * `+370 612 34567`, `8 612 34567` and `612 34567` all become `+37061234567`;
 * foreign numbers keep their `+` / `00` country code.
 */
export const normalizePhone = (value: string): string => {
  const trimmed = value.trim();
  let digits = trimmed.replace(/\D/g, "");
  if (!digits) return trimmed;
  const international = trimmed.startsWith("+") || digits.startsWith("00");
  if (digits.startsWith("00")) digits = digits.slice(2);
  if (digits.startsWith("370") && digits.length === 11) return `+${digits}`;
  if (international && digits.length >= 8 && digits.length <= 15) return `+${digits}`;
  if (digits.length === 9 && digits.startsWith("8")) return `+370${digits.slice(1)}`;
  if (digits.length === 8) return `+370${digits}`;
  return trimmed;
};

/** VAT contained in a VAT-inclusive amount, in cents. */
export const vatIncluded = (cents: number): number =>
  Math.round((cents * VAT_RATE_PERCENT) / (100 + VAT_RATE_PERCENT));

/** "45 900 km" — odometer reading; a missing value reads «—», never zero. */
export const mileage = (value: number): string => {
  if (value <= 0) return "—";
  const number = new Intl.NumberFormat(L10n.locale, { maximumFractionDigits: 0 })
    .format(value)
    .replace(/[\s\u202F]/g, nbsp);
  return L10n.t(`${number}${nbsp}km`, `${number}${nbsp}km`, `${number}${nbsp}км`);
};

/** "1,5" / "2" — quantity without a trailing ".0" on whole numbers. */
export const decimal = (value: number): string => {
  const rounded = Math.round(value);
  if (Math.abs(value - rounded) < 0.01) return `${rounded}`;
  return value.toFixed(1).replace(".", L10n.language === "en" ? "." : ",");
};

export const quantity = (value: number, unit: string): string =>
  `${decimal(value)} ${unit}`;

/** "3 val. 42 min." — compact duration. */
export const duration = (seconds: number): string => {
  const safe = Math.max(seconds, 0);
  const hours = Math.floor(safe / 3600);
  const minutes = Math.floor((safe % 3600) / 60);
  if (hours > 0) return L10n.t(`${hours} val. ${minutes} min.`, `${hours}h ${minutes}m`, `${hours} ч ${minutes} мин`);
  if (minutes > 0) return L10n.t(`${minutes} min.`, `${minutes}m`, `${minutes} мин`);
  return L10n.t(`${safe} s`, `${safe}s`, `${safe} сек`);
};

/** "02:14:09" — live shift and step timers. */
export const clock = (seconds: number): string => {
  const safe = Math.max(seconds, 0);
  const h = Math.floor(safe / 3600);
  const m = Math.floor((safe % 3600) / 60);
  const s = safe % 60;
  const pad = (n: number) => `${n}`.padStart(2, "0");
  return h > 0 ? `${pad(h)}:${pad(m)}:${pad(s)}` : `${pad(m)}:${pad(s)}`;
};

const asDate = (value: string | Date): Date =>
  value instanceof Date ? value : new Date(value);

/** "09:30" */
export const time = (value: string | Date): string =>
  new Intl.DateTimeFormat(L10n.locale, {
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  }).format(asDate(value));

/** "rugsėjo 12 d." */
export const longDate = (value: string | Date): string =>
  new Intl.DateTimeFormat(L10n.locale, { day: "numeric", month: "long" }).format(
    asDate(value),
  );

/** "2026 m. rugsėjo 12 d." — invoice header date. */
export const invoiceDate = (value: string | Date): string =>
  new Intl.DateTimeFormat(L10n.locale, {
    day: "numeric",
    month: "long",
    year: "numeric",
  }).format(asDate(value));

/** "rugs. 12 d. 14:30" — history timeline stamp. */
export const historyDate = (value: string | Date): string => {
  const date = asDate(value);
  const day = new Intl.DateTimeFormat(L10n.locale, {
    day: "numeric",
    month: "short",
  }).format(date);
  return `${day} ${time(date)}`;
};

export const weekdayName = (value: string | Date): string => {
  const name = new Intl.DateTimeFormat(L10n.locale, { weekday: "long" }).format(
    asDate(value),
  );
  return name.charAt(0).toUpperCase() + name.slice(1);
};

export const shortWeekday = (value: string | Date): string => {
  const name = new Intl.DateTimeFormat(L10n.locale, { weekday: "short" }).format(
    asDate(value),
  );
  return name.charAt(0).toUpperCase() + name.slice(1);
};

/** "09:30–12:00" — the order's window. */
export const timeRange = (start: string | Date, end: string | Date): string =>
  `${time(start)}–${time(end)}`;

export const isSameDay = (a: string | Date, b: string | Date): boolean => {
  const left = asDate(a);
  const right = asDate(b);
  return (
    left.getFullYear() === right.getFullYear() &&
    left.getMonth() === right.getMonth() &&
    left.getDate() === right.getDate()
  );
};

export const startOfDay = (value: Date = new Date()): Date => {
  const date = new Date(value);
  date.setHours(0, 0, 0, 0);
  return date;
};

export const addDays = (value: Date, days: number): Date => {
  const date = new Date(value);
  date.setDate(date.getDate() + days);
  return date;
};

/** Monday-based week start, as the studio's reports expect. */
export const startOfWeek = (value: Date = new Date()): Date => {
  const date = startOfDay(value);
  const weekday = (date.getDay() + 6) % 7;
  return addDays(date, -weekday);
};

export const startOfMonth = (value: Date = new Date()): Date => {
  const date = startOfDay(value);
  date.setDate(1);
  return date;
};
