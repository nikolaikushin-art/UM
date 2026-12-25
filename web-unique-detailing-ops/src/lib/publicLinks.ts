/**
 * Staff side of the client pages (backend/sync/public.ts): publish a photo
 * report or a warranty certificate for an order, sell and redeem gift cards.
 * Every call needs the paired studio and a signed-in person on the server.
 */
import { L10n } from "./domain";
import { loadSyncConfig, userHeaders } from "./sync";

/** Where clients open the pages. The desktop app has no web origin of its own. */
export const PUBLIC_SITE = (() => {
  const configured = (import.meta.env.VITE_PUBLIC_SITE as string | undefined)?.trim();
  if (configured) return configured.replace(/\/+$/, "");
  if (typeof window !== "undefined" && /^https:\/\//.test(window.location.origin) && !/localhost|127\.0\.0\.1/.test(window.location.origin)) {
    return window.location.origin;
  }
  return "https://umw-web.vercel.app";
})();

export const reportUrl = (token: string) => `${PUBLIC_SITE}/r/${token}`;
export const certificateUrl = (token: string) => `${PUBLIC_SITE}/c/${token}`;
export const giftUrl = (token: string) => `${PUBLIC_SITE}/g/${token}`;
export const packageUrl = (token: string) => `${PUBLIC_SITE}/p/${token}`;
export const bookingUrl = () => `${PUBLIC_SITE}/book`;

export type WarrantyProduct = "ceramic" | "ppf" | "wrap" | "tint" | "polish" | "interior";

export const warrantyProducts = (): Array<{ id: WarrantyProduct; title: string; years: number }> => [
  { id: "ceramic", title: L10n.t("Keraminė danga", "Ceramic coating", "Керамическое покрытие"), years: 3 },
  { id: "ppf", title: L10n.t("Apsauginė plėvelė (PPF)", "Paint protection film (PPF)", "Защитная плёнка (PPF)"), years: 5 },
  { id: "wrap", title: L10n.t("Spalvos keitimo plėvelė", "Colour change wrap", "Плёнка для смены цвета"), years: 3 },
  { id: "tint", title: L10n.t("Langų tamsinimas", "Window tint", "Тонировка стёкол"), years: 5 },
  { id: "polish", title: L10n.t("Kėbulo poliravimas", "Paint correction", "Полировка кузова"), years: 1 },
  { id: "interior", title: L10n.t("Salono apsauga", "Interior protection", "Защита салона"), years: 1 },
];

/** A guess from the service name, so the usual case is one tap. */
export const guessProduct = (service: string): WarrantyProduct => {
  const name = service.toLocaleLowerCase("lt");
  if (/ppf|apsauginės ppf|plėvel.*apsaug/.test(name)) return "ppf";
  if (/spalvos keitim|wrap/.test(name)) return "wrap";
  if (/tamsin|tint/.test(name)) return "tint";
  if (/kerami|nano|dang/.test(name)) return "ceramic";
  if (/salon|interjer/.test(name)) return "interior";
  if (/polirav/.test(name)) return "polish";
  return "ceramic";
};

export class LinkError extends Error {
  constructor(
    public status: number,
    message: string,
  ) {
    super(message);
  }
}

/** A message a person can act on. */
export const linkErrorText = (error: unknown): string => {
  const status = error instanceof LinkError ? error.status : 0;
  if (status === 0) return L10n.t("Nėra ryšio su serveriu. Patikrinkite internetą.", "No connection to the server. Check the internet.", "Нет связи с сервером. Проверьте интернет.");
  if (status === 401) return L10n.t("Prisijunkite iš naujo ir bandykite dar kartą.", "Sign in again and retry.", "Войдите заново и повторите.");
  if (status === 403) return L10n.t("Jūsų rolė to daryti neleidžia.", "Your role doesn't allow this.", "Ваша роль этого не позволяет.");
  if (status === 404) return L10n.t("Užsakymas dar nesinchronizuotas. Palaukite kelias sekundes.", "The order hasn't synced yet. Wait a few seconds.", "Заказ ещё не синхронизирован. Подождите пару секунд.");
  if (status === 409) return L10n.t("Nepakanka likučio (kupono sumos ar abonemento vizitų).", "Not enough left (gift card balance or package visits).", "Недостаточно остатка (суммы сертификата или визитов абонемента).");
  if (status === 410) return L10n.t("Kuponas ar abonementas nebegalioja.", "The gift card or package is no longer valid.", "Сертификат или абонемент больше не действует.");
  return L10n.t("Nepavyko. Bandykite dar kartą.", "That didn't work. Try again.", "Не получилось. Попробуйте ещё раз.");
};

export const linksAvailable = (): boolean => loadSyncConfig() !== null;

async function call<T>(path: string, init: RequestInit = {}): Promise<T> {
  const config = loadSyncConfig();
  if (!config) throw new LinkError(0, "not paired");
  let response: Response;
  try {
    response = await fetch(`${config.url.trim().replace(/\/+$/, "")}${path}`, {
      ...init,
      headers: {
        apikey: config.anonKey.trim(),
        "x-studio-key": config.studioKey.trim(),
        "Content-Type": "application/json",
        ...userHeaders(),
        ...(init.headers ?? {}),
      },
    });
  } catch {
    throw new LinkError(0, "offline");
  }
  const body = (await response.json().catch(() => ({}))) as T & { message?: string };
  if (!response.ok) throw new LinkError(response.status, body.message ?? "");
  return body;
}

export const publishReport = (jobId: string, note = "") =>
  call<{ token: string }>("/public/publish", { method: "POST", body: JSON.stringify({ kind: "report", jobId, note }) });

export const publishCertificate = (jobId: string, product: WarrantyProduct, years: number) =>
  call<{ token: string; number: string }>("/public/publish", { method: "POST", body: JSON.stringify({ kind: "certificate", jobId, product, years }) });

export interface GiftInput {
  amount: number;
  recipient: string;
  buyer: string;
  message: string;
  months: number;
}

export const createGift = (input: GiftInput) =>
  call<{ token: string; code: string; amount: number; validUntil: string }>("/public/gift", { method: "POST", body: JSON.stringify(input) });

export const redeemGift = (code: string, amount: number, jobId?: string) =>
  call<{ ok: true; balance: number; code: string }>("/public/redeem", { method: "POST", body: JSON.stringify({ code, amount, jobId }) });

export interface PackageInput {
  title: string;
  visits: number;
  amount: number;
  client: string;
  months: number;
}

export const createPackage = (input: PackageInput) =>
  call<{ token: string; code: string; visits: number; validUntil: string }>("/public/package", { method: "POST", body: JSON.stringify(input) });

export const markVisit = (code: string, jobId?: string) =>
  call<{ ok: true; remaining: number; visits: number; code: string; title: string }>("/public/visit", { method: "POST", body: JSON.stringify({ code, jobId }) });

export const packageMessage = (url: string) =>
  L10n.t(`Jūsų Unique Motorworks abonementas: ${url}`, `Your Unique Motorworks package: ${url}`, `Ваш абонемент Unique Motorworks: ${url}`);

export type WeekHours = Record<string, [string, string] | null>;

export interface BookingSettings {
  enabled: boolean;
  hours: WeekHours;
  reviewUrl: string;
  bookingNote: string;
  defaultReviewUrl?: string;
}

export const loadBookingSettings = () => call<BookingSettings>("/public/settings");

export const saveBookingSettings = (settings: Omit<BookingSettings, "defaultReviewUrl">) =>
  call<BookingSettings>("/public/settings", { method: "POST", body: JSON.stringify(settings) });

/** Pay rates (manager only; kept on the server outside sync). */
export const loadPayrollRates = () =>
  call<{ rates: Record<string, { percent: number; base: number }>; updatedBy: string | null; updatedAt: string | null }>("/private/payroll");

export const savePayrollRates = (rates: Record<string, { percent: number; base: number }>) =>
  call<{ rates: Record<string, { percent: number; base: number }> }>("/private/payroll", { method: "POST", body: JSON.stringify({ rates }) });

export const revokeLink = (token: string) => call<{ ok: true }>("/public/revoke", { method: "POST", body: JSON.stringify({ token }) });

export interface StoredLink {
  token: string;
  kind: "report" | "certificate" | "gift" | "package";
  ref: string;
  revoked: boolean;
  created_at: string;
  updated_at: string;
  data: Record<string, unknown>;
}

export const listLinks = (kind: StoredLink["kind"] | "" = "", ref = "") =>
  call<StoredLink[]>(`/public/links?kind=${kind}&ref=${encodeURIComponent(ref)}`);

/** The client message that carries a link, ready for WhatsApp, Viber, Telegram or SMS. */
export const reportMessage = (firstName: string, vehicle: string, url: string) =>
  L10n.t(
    `Sveiki${firstName ? `, ${firstName}` : ""}! Jūsų ${vehicle} paruoštas. Darbų nuotraukos ir ataskaita: ${url}\nAčiū, kad renkatės Unique Motorworks!`,
    `Hello${firstName ? ` ${firstName}` : ""}! Your ${vehicle} is ready. Photos and the work report: ${url}\nThank you for choosing Unique Motorworks!`,
    `Здравствуйте${firstName ? `, ${firstName}` : ""}! Ваш ${vehicle} готов. Фото и отчёт о работе: ${url}\nСпасибо, что выбрали Unique Motorworks!`,
  );

export const certificateMessage = (firstName: string, vehicle: string, url: string) =>
  L10n.t(
    `Sveiki${firstName ? `, ${firstName}` : ""}! Jūsų ${vehicle} garantijos sertifikatas: ${url}\nJį galite atsisiųsti PDF formatu.`,
    `Hello${firstName ? ` ${firstName}` : ""}! The warranty certificate for your ${vehicle}: ${url}\nYou can download it as a PDF.`,
    `Здравствуйте${firstName ? `, ${firstName}` : ""}! Гарантийный сертификат на ваш ${vehicle}: ${url}\nЕго можно скачать в PDF.`,
  );
