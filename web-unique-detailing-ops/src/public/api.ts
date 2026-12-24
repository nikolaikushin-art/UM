/**
 * The studio's public API (backend/sync/public.ts). Public pages need no
 * account: the server answers only what a client may see.
 */
const DEFAULT_API = "https://br-withered-thunder-beknq3w4-sync.compute.c-9.us-east-2.aws.neon.tech";

export const PUBLIC_API = (
  (import.meta.env.VITE_PUBLIC_API as string | undefined) ||
  (import.meta.env.VITE_SYNC_URL as string | undefined) ||
  DEFAULT_API
).replace(/\/+$/, "");

export const TIME_ZONE = "Europe/Vilnius";

export interface StudioCard {
  name: string;
  phone: string;
  email: string;
  address: string;
  website: string;
}

export interface PublicService {
  id: string;
  name: string;
  price: number;
  hours: number;
  bookable: boolean;
  steps: string[];
}

export interface StudioInfo {
  studio: StudioCard;
  booking: { enabled: boolean; hours: Record<string, [string, string] | null>; note: string; maxDaysAhead: number; holidays?: string[] };
  reviewUrl: string;
  services: PublicService[];
}

export interface ReportPhoto {
  stage: "before" | "after";
  data: string;
  date: string;
}

interface LinkBase {
  studio: StudioCard;
  publishedAt: string;
}

export interface ReportLink extends LinkBase {
  kind: "report";
  reviewUrl: string;
  vehicle: string;
  plate: string;
  client: string;
  service: string;
  date: string;
  steps: string[];
  photos: ReportPhoto[];
  note: string;
}

export interface CertificateLink extends LinkBase {
  kind: "certificate";
  number: string;
  product: string;
  productTitle: { lt: string; en: string; ru: string };
  years: number;
  issuedAt: string;
  validUntil: string;
  vehicle: string;
  plate: string;
  client: string;
  service: string;
  care: string;
}

export interface GiftLink extends LinkBase {
  kind: "gift";
  code: string;
  amount: number;
  balance: number;
  recipient: string;
  buyer: string;
  message: string;
  issuedAt: string;
  validUntil: string;
}

export interface PackageLink extends LinkBase {
  kind: "package";
  code: string;
  title: string;
  visits: number;
  remaining: number;
  client: string;
  note: string;
  issuedAt: string;
  validUntil: string;
}

export type PublicLink = ReportLink | CertificateLink | GiftLink | PackageLink;

export class PublicError extends Error {
  constructor(
    public status: number,
    message: string,
  ) {
    super(message);
  }
}

async function call<T>(path: string, init?: RequestInit): Promise<T> {
  const response = await fetch(`${PUBLIC_API}${path}`, init);
  const body = (await response.json().catch(() => ({}))) as { message?: string };
  if (!response.ok) throw new PublicError(response.status, body.message ?? `HTTP ${response.status}`);
  return body as T;
}

export const loadStudio = () => call<StudioInfo>("/public/studio");

export const loadSlots = (serviceId: string, date: string) =>
  call<{ date: string; slots: string[] }>(`/public/availability?service=${encodeURIComponent(serviceId)}&date=${date}`);

export interface BookingInput {
  serviceId: string;
  start: string | null;
  name: string;
  phone: string;
  vehicle: string;
  plate: string;
  note: string;
  consent: boolean;
  website: string;
}

export interface BookingResult {
  ok: true;
  kind: "booking" | "request";
  start: string | null;
  end: string | null;
  service: string;
  bay: string;
}

export const sendBooking = (input: BookingInput) =>
  call<BookingResult>("/public/booking", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(input),
  });

export const loadLink = (token: string) => call<PublicLink>(`/public/link/${encodeURIComponent(token)}`);

/* ----------------------------------------------------------- formatting */

export const euro = (cents: number): string =>
  new Intl.NumberFormat("lt-LT", { style: "currency", currency: "EUR", maximumFractionDigits: cents % 100 ? 2 : 0 }).format(cents / 100);

const locale = (language: string) => (language === "en" ? "en-GB" : language === "ru" ? "ru-RU" : "lt-LT");

export const localTime = (iso: string, language: string): string =>
  new Intl.DateTimeFormat(locale(language), { timeZone: TIME_ZONE, hour: "2-digit", minute: "2-digit" }).format(new Date(iso));

export const localDay = (iso: string, language: string, long = false): string =>
  new Intl.DateTimeFormat(locale(language), {
    timeZone: TIME_ZONE,
    weekday: long ? "long" : "short",
    day: "numeric",
    month: long ? "long" : "short",
    ...(long ? { year: "numeric" } : {}),
  }).format(new Date(iso));

export const localDate = (iso: string, language: string): string =>
  new Intl.DateTimeFormat(locale(language), { timeZone: TIME_ZONE, day: "numeric", month: "long", year: "numeric" }).format(new Date(iso));

/** YYYY-MM-DD in Vilnius. */
export const vilniusDate = (at: Date): string =>
  new Intl.DateTimeFormat("en-CA", { timeZone: TIME_ZONE, year: "numeric", month: "2-digit", day: "2-digit" }).format(at);

export const durationLabel = (hours: number, t: (lt: string, en: string, ru: string) => string): string => {
  if (hours < 1) return t(`${Math.round(hours * 60)} min.`, `${Math.round(hours * 60)} min`, `${Math.round(hours * 60)} мин`);
  const whole = Number.isInteger(hours) ? String(hours) : hours.toFixed(1).replace(".", ",");
  return t(`${whole} val.`, `${whole} h`, `${whole} ч`);
};

/** A calendar file for the client's phone. */
export function icsFile(title: string, start: string, end: string, location: string): string {
  const stamp = (iso: string) => new Date(iso).toISOString().replace(/[-:]/g, "").replace(/\.\d{3}/, "");
  return [
    "BEGIN:VCALENDAR",
    "VERSION:2.0",
    "PRODID:-//Unique Motorworks//Booking//LT",
    "BEGIN:VEVENT",
    `UID:${stamp(start)}-${Math.random().toString(36).slice(2)}@uniquemotorworks.lt`,
    `DTSTAMP:${stamp(new Date().toISOString())}`,
    `DTSTART:${stamp(start)}`,
    `DTEND:${stamp(end)}`,
    `SUMMARY:${title.replace(/[,;]/g, " ")}`,
    `LOCATION:${location.replace(/[,;]/g, " ")}`,
    "BEGIN:VALARM",
    "TRIGGER:-PT2H",
    "ACTION:DISPLAY",
    "DESCRIPTION:Unique Motorworks",
    "END:VALARM",
    "END:VEVENT",
    "END:VCALENDAR",
  ].join("\r\n");
}

export const telHref = (phone: string) => `tel:${phone.replace(/[^\d+]/g, "")}`;
export const whatsappHref = (phone: string, text = "") =>
  `https://wa.me/${phone.replace(/\D/g, "")}${text ? `?text=${encodeURIComponent(text)}` : ""}`;
export const mapsHref = (address: string) => `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(address)}`;
