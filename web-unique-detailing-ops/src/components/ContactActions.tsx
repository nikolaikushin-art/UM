/**
 * Call, SMS, WhatsApp, Viber and Telegram for one client, with ready-made
 * texts. Same channels and texts as iOS (ContactActions.swift) and Android.
 * Messages leave from the person's own apps — no SMS provider involved.
 */
import { MessageCircle, MessageSquare, Phone, Send, Smartphone } from "lucide-react";
import { useState } from "react";

import { L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

export type ClientMessage = "blank" | "bookingConfirmed" | "carReady" | "reminder";

/** "+37061234567", or null when the number cannot be dialled. */
export const internationalPhone = (raw: string): string | null => {
  const trimmed = raw.trim();
  let digits = trimmed.replace(/\D/g, "");
  if (!trimmed.startsWith("+")) {
    if (digits.startsWith("00")) digits = digits.slice(2);
    else if (digits.startsWith("8") && digits.length === 9) digits = `370${digits.slice(1)}`;
    else if (digits.startsWith("6") && digits.length === 8) digits = `370${digits}`;
  }
  return digits.length >= 8 ? `+${digits}` : null;
};

const messageTitle = (message: ClientMessage): string =>
  ({
    blank: L10n.t("Tuščia žinutė", "Empty message", "Пустое сообщение"),
    bookingConfirmed: L10n.t("Rezervacija patvirtinta", "Booking confirmed", "Запись подтверждена"),
    carReady: L10n.t("Automobilis paruoštas", "Car is ready", "Машина готова"),
    reminder: L10n.t("Priminimas apie paslaugą", "Service reminder", "Напоминание об услуге"),
  })[message];

export const messageText = (message: ClientMessage, name: string, vehicle: string, start: string | null, studio: string): string => {
  const first = name.split(" ")[0] || name;
  const car = vehicle || L10n.t("automobilis", "car", "автомобиль");
  const when = start ? `${fmt.historyDate(start)}, ${fmt.time(start)}` : "";
  switch (message) {
    case "blank":
      return "";
    case "bookingConfirmed":
      return L10n.t(
        `Sveiki, ${first}! Jūsų ${car} rezervacija ${when} patvirtinta. Iki pasimatymo! ${studio}`,
        `Hello ${first}! Your booking for the ${car} on ${when} is confirmed. See you soon! ${studio}`,
        `Здравствуйте, ${first}! Ваша запись на ${car} ${when} подтверждена. До встречи! ${studio}`,
      );
    case "carReady":
      return L10n.t(
        `Sveiki, ${first}! Jūsų ${car} paruoštas — galite atsiimti. Ačiū! ${studio}`,
        `Hello ${first}! Your ${car} is ready for collection. Thank you! ${studio}`,
        `Здравствуйте, ${first}! Ваш ${car} готов, можно забирать. Спасибо! ${studio}`,
      );
    case "reminder":
      return L10n.t(
        `Sveiki, ${first}! Atėjo laikas pakartotinei ${car} priežiūrai. Parašykite, kada jums patogu. ${studio}`,
        `Hello ${first}! It's time for your ${car}'s next service. Let us know when suits you. ${studio}`,
        `Здравствуйте, ${first}! Пора на повторное обслуживание ${car}. Напишите, когда вам удобно. ${studio}`,
      );
  }
};

type Channel = "call" | "sms" | "whatsapp" | "viber" | "telegram";

export const channelUrl = (channel: Channel, phone: string, text: string): string => {
  const digits = phone.replace(/\D/g, "");
  const body = encodeURIComponent(text);
  switch (channel) {
    case "call":
      return `tel:${phone}`;
    case "sms":
      return text ? `sms:${phone}?&body=${body}` : `sms:${phone}`;
    case "whatsapp":
      return text ? `https://wa.me/${digits}?text=${body}` : `https://wa.me/${digits}`;
    case "viber":
      return `viber://chat?number=%2B${digits}`;
    case "telegram":
      return `https://t.me/+${digits}`;
  }
};

const channels = (): { id: Channel; label: string; icon: typeof Phone; color: string }[] => [
  { id: "call", label: L10n.t("Skambinti", "Call", "Звонок"), icon: Phone, color: "var(--color-accent, #E8123F)" },
  { id: "sms", label: "SMS", icon: MessageSquare, color: "#34C759" },
  { id: "whatsapp", label: "WhatsApp", icon: MessageCircle, color: "#25D366" },
  { id: "viber", label: "Viber", icon: Smartphone, color: "#7360F2" },
  { id: "telegram", label: "Telegram", icon: Send, color: "#2AABEE" },
];

export function ContactActions({
  name,
  phone,
  vehicle = "",
  start = null,
  suggested = ["blank", "bookingConfirmed", "carReady", "reminder"],
}: {
  name: string;
  phone: string;
  vehicle?: string;
  start?: string | null;
  suggested?: ClientMessage[];
}) {
  const store = useStore();
  const [message, setMessage] = useState<ClientMessage>(suggested[0] ?? "blank");
  const [notice, setNotice] = useState<string | null>(null);
  const number = internationalPhone(phone);

  if (!number) {
    return <p className="text-[12px] text-warning">{L10n.t("Telefono numeris neteisingas", "The phone number is not valid", "Неверный номер телефона")}</p>;
  }

  const open = (channel: Channel) => {
    const text = channel === "call" ? "" : messageText(message, name, vehicle, start, store.studioProfile.name);
    if (text && (channel === "viber" || channel === "telegram")) {
      void navigator.clipboard?.writeText(text);
      setNotice(L10n.t("Tekstas nukopijuotas — įklijuokite jį pokalbyje.", "Text copied — paste it into the chat.", "Текст скопирован — вставьте его в чат."));
    } else {
      setNotice(null);
    }
    window.open(channelUrl(channel, number, text), channel === "whatsapp" || channel === "telegram" ? "_blank" : "_self");
  };

  return (
    <div className="flex flex-col gap-2" data-testid="contact-actions">
      <select
        className="h-9 rounded-xl border border-divider bg-elevated px-3 text-[13px] text-ink"
        value={message}
        onChange={(event) => setMessage(event.target.value as ClientMessage)}
        aria-label={L10n.t("Žinutės šablonas", "Message template", "Шаблон сообщения")}
      >
        {suggested.map((option) => (
          <option key={option} value={option}>
            {messageTitle(option)}
          </option>
        ))}
      </select>
      <div className="grid grid-cols-5 gap-2">
        {channels().map(({ id, label, icon: Icon, color }) => (
          <button
            key={id}
            type="button"
            onClick={() => open(id)}
            className="flex min-h-[58px] flex-col items-center justify-center gap-1 rounded-xl bg-elevated px-1 transition active:scale-95"
            aria-label={`${label}: ${name}`}
          >
            <Icon size={18} style={{ color }} aria-hidden />
            <span className="truncate text-[11px] font-medium text-ink-secondary">{label}</span>
          </button>
        ))}
      </div>
      {notice ? <p className="text-[12px] text-ink-secondary">{notice}</p> : null}
    </div>
  );
}
