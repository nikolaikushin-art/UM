/**
 * Clients → "Time to come back": who to invite again, with a one-tap invitation
 * (WhatsApp or SMS) that leaves from the person's own apps. Sending records a
 * repeat-visit lead, so the client drops off the list on every device and
 * waits in Leads for a follow-up call in 3 days.
 */
import { CalendarClock, MessageCircle, MessageSquare } from "lucide-react";
import { useEffect, useMemo, useState } from "react";

import { BrandCard, SectionHeader } from "@/components/brand";
import { channelUrl, internationalPhone } from "@/components/ContactActions";
import { canSeeMoney, L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { bookingUrl, linksAvailable, loadBookingSettings } from "@/lib/publicLinks";
import { useStore } from "@/lib/store";
import { winBack, winBackLead, winBackText, type WinBackRow } from "@/lib/winback";

const COLLAPSED = 4;

export function WinBackCard() {
  const store = useStore();
  const [expanded, setExpanded] = useState(false);
  const [bookLink, setBookLink] = useState<string | null>(null);
  const [notice, setNotice] = useState<string | null>(null);

  useEffect(() => {
    if (!linksAvailable()) return;
    loadBookingSettings()
      .then((settings) => setBookLink(settings.enabled ? bookingUrl() : null))
      .catch(() => setBookLink(null));
  }, []);

  const rows = useMemo(() => winBack(store.jobs, store.services, store.leads, store.customers), [store.jobs, store.services, store.leads, store.customers]);
  if (!store.can("clients.create") || rows.length === 0) return null;

  const showMoney = canSeeMoney(store.role);
  const visible = expanded ? rows : rows.slice(0, COLLAPSED);

  const invite = (row: WinBackRow, channel: "whatsapp" | "sms") => {
    const number = internationalPhone(row.phone);
    if (!number) {
      setNotice(L10n.t(`${row.name}: neteisingas telefono numeris.`, `${row.name}: the phone number is not valid.`, `${row.name}: неверный номер телефона.`));
      return;
    }
    const text = winBackText(row, store.studioProfile.name, bookLink);
    window.open(channelUrl(channel, number, text), channel === "whatsapp" ? "_blank" : "_self");
    store.addLead(winBackLead(row, channel === "whatsapp" ? "WhatsApp" : "SMS"));
    setNotice(
      L10n.t(
        `${row.name.split(" ")[0]} pakviestas. Priminimas paskambinti — po 3 dienų, Užklausose.`,
        `${row.name.split(" ")[0]} invited. A call-back reminder is in Leads in 3 days.`,
        `${row.name.split(" ")[0]} приглашён. Напоминание перезвонить — через 3 дня, в Заявках.`,
      ),
    );
  };

  const reason = (row: WinBackRow): string => {
    const parts =
      row.kind === "repeat" && row.due
        ? [
            row.service,
            row.due.getTime() < Date.now()
              ? L10n.t(`terminas buvo ${fmt.longDate(row.due)}`, `was due ${fmt.longDate(row.due)}`, `срок был ${fmt.longDate(row.due)}`)
              : L10n.t(`terminas ${fmt.longDate(row.due)}`, `due ${fmt.longDate(row.due)}`, `срок ${fmt.longDate(row.due)}`),
          ]
        : [L10n.t(`nesilankė ${row.months} mėn.`, `no visit for ${row.months} months`, `не был ${row.months} мес.`)];
    if (row.vehicle) parts.unshift(row.vehicle);
    parts.push(L10n.t(`${row.visits} viz.`, `${row.visits} visits`, `${row.visits} виз.`));
    if (showMoney && row.spent > 0) parts.push(fmt.money(row.spent));
    return parts.join(" · ");
  };

  return (
    <BrandCard>
      <div className="flex flex-col gap-3" data-testid="win-back">
        <SectionHeader title={L10n.t("Laikas sugrįžti", "Time to come back", "Пора вернуться")} trailing={String(rows.length)} />
        <p className="-mt-1 text-[13px] text-ink-secondary">
          {L10n.t(
            "Klientai, kuriems laikas pakartoti paslaugą arba kurie seniai lankėsi. Kvietimas — vienu paspaudimu.",
            "Clients due for a repeat service or not seen for a while. One tap sends the invitation.",
            "Клиенты, которым пора повторить услугу или которые давно не были. Приглашение — в одно касание.",
          )}
        </p>
        <div className="flex flex-col">
          {visible.map((row) => (
            <div key={row.key} className="flex items-center gap-3 border-b border-divider/60 py-2.5 last:border-0">
              <span
                className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-full ${row.kind === "repeat" ? "bg-accent/12 text-accent" : "bg-elevated text-ink-secondary"}`}
                aria-hidden
              >
                <CalendarClock size={18} />
              </span>
              <div className="flex min-w-0 flex-1 flex-col">
                <span className="truncate text-[15px] font-semibold">{row.name}</span>
                <span className="line-clamp-2 text-[12px] text-ink-secondary">{reason(row)}</span>
              </div>
              <button
                type="button"
                onClick={() => invite(row, "whatsapp")}
                className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-elevated transition active:scale-95"
                aria-label={L10n.t(`Pakviesti per WhatsApp: ${row.name}`, `Invite on WhatsApp: ${row.name}`, `Пригласить в WhatsApp: ${row.name}`)}
              >
                <MessageCircle size={19} style={{ color: "#25D366" }} aria-hidden />
              </button>
              <button
                type="button"
                onClick={() => invite(row, "sms")}
                className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-elevated transition active:scale-95"
                aria-label={L10n.t(`Pakviesti SMS žinute: ${row.name}`, `Invite by SMS: ${row.name}`, `Пригласить по SMS: ${row.name}`)}
              >
                <MessageSquare size={18} style={{ color: "#34C759" }} aria-hidden />
              </button>
            </div>
          ))}
        </div>
        {rows.length > COLLAPSED ? (
          <button type="button" onClick={() => setExpanded(!expanded)} className="self-start text-[14px] font-semibold text-accent">
            {expanded ? L10n.t("Rodyti mažiau", "Show less", "Свернуть") : L10n.t(`Rodyti visus · ${rows.length}`, `Show all · ${rows.length}`, `Показать всех · ${rows.length}`)}
          </button>
        ) : null}
        {notice ? (
          <p className="rounded-control bg-success/10 px-3 py-2 text-[13px] text-success" role="status">
            {notice}
          </p>
        ) : null}
      </div>
    </BrandCard>
  );
}
