import { Ban, CalendarCheck, Check, Copy, ExternalLink, Gift, Globe, MessageCircle, Plus, QrCode, Repeat } from "lucide-react";
import { useCallback, useEffect, useMemo, useState } from "react";

import { BrandCard, EmptyState, Field, inputClass, PrimaryButton, SecondaryButton, SectionHeader } from "@/components/brand";
import { internationalPhone } from "@/components/ContactActions";
import { PairingQR } from "@/components/PairingQR";
import { DetailScreen } from "@/components/Shell";
import { L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import {
  bookingUrl,
  createGift,
  createPackage,
  giftUrl,
  markVisit,
  packageMessage,
  packageUrl,
  linkErrorText,
  linksAvailable,
  listLinks,
  loadBookingSettings,
  saveBookingSettings,
  type BookingSettings,
  PUBLIC_SITE,
  redeemGift,
  revokeLink,
  type StoredLink,
} from "@/lib/publicLinks";
import { useStore } from "@/lib/store";
import { cn } from "@/lib/utils";

function NotPaired() {
  return (
    <BrandCard>
      <EmptyState
        icon={Globe}
        title={L10n.t("Reikia sinchronizavimo", "Sync is needed", "Нужна синхронизация")}
        message={L10n.t(
          "Klientų puslapius kuria serveris. Susiekite šį įrenginį: Studija → Sinchronizavimas.",
          "Client pages are made by the server. Link this device: Studio → Sync.",
          "Страницы для клиентов создаёт сервер. Подключите устройство: Студия → Синхронизация.",
        )}
      />
    </BrandCard>
  );
}

function CopyButton({ text, label }: { text: string; label?: string }) {
  const [copied, setCopied] = useState(false);
  return (
    <SecondaryButton
      icon={copied ? Check : Copy}
      onClick={() => {
        void navigator.clipboard?.writeText(text);
        setCopied(true);
        setTimeout(() => setCopied(false), 1600);
      }}
    >
      {copied ? L10n.t("Nukopijuota", "Copied", "Скопировано") : label ?? L10n.t("Kopijuoti nuorodą", "Copy link", "Копировать ссылку")}
    </SecondaryButton>
  );
}

/* -------------------------------------------------------------------------- */
/* Online booking and the studio's web page                                   */
/* -------------------------------------------------------------------------- */

export function OnlineBookingPage({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [showQR, setShowQR] = useState(false);
  const online = useMemo(
    () => store.leads.filter((lead) => lead.source === "site").sort((a, b) => b.createdAt.localeCompare(a.createdAt)),
    [store.leads],
  );
  const monthStart = new Date(new Date().getFullYear(), new Date().getMonth(), 1).toISOString();
  const thisMonth = online.filter((lead) => lead.createdAt >= monthStart);
  const booked = thisMonth.filter((lead) => lead.isConverted).length;
  const value = store.jobs.filter((job) => thisMonth.some((lead) => lead.convertedJobID === job.id)).reduce((sum, job) => sum + Math.max(job.price - job.discount, 0), 0);

  return (
    <DetailScreen title={L10n.t("Registracija internetu", "Online booking", "Онлайн-запись")} onBack={onBack}>
      <BrandCard>
        <div className="flex flex-col gap-3">
          <div className="flex items-start gap-3">
            <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-success/15 text-success">
              <CalendarCheck size={20} aria-hidden />
            </span>
            <div className="min-w-0 flex-1">
              <p className="text-[16px] font-semibold">{L10n.t("Klientai registruojasi patys, 24/7", "Clients book themselves, 24/7", "Клиенты записываются сами, 24/7")}</p>
              <p className="mt-0.5 text-[13px] text-ink-secondary">
                {L10n.t(
                  "Laisvi laikai skaičiuojami pagal boksų užimtumą. Registracija iškart atsiranda kalendoriuje ir užklausose (šaltinis „Svetainė“). Ilgos paslaugos (>9 val.) tampa užklausa perskambinti.",
                  "Free times come from bay occupancy. A booking lands in the calendar and in leads (source “Website”) at once. Long services (>9 h) become a call-back request.",
                  "Свободное время считается по загрузке боксов. Запись сразу попадает в календарь и в заявки (источник «Сайт»). Длинные услуги (>9 ч) становятся заявкой на звонок.",
                )}
              </p>
            </div>
          </div>
          <code className="block break-all rounded-control border border-divider bg-canvas p-3 font-mono text-[13px] text-ink">{bookingUrl()}</code>
          <div className="grid gap-2 sm:grid-cols-3">
            <CopyButton text={bookingUrl()} />
            <SecondaryButton icon={QrCode} onClick={() => setShowQR((v) => !v)}>
              {showQR ? L10n.t("Slėpti QR", "Hide QR", "Скрыть QR") : L10n.t("QR kodas", "QR code", "QR-код")}
            </SecondaryButton>
            <SecondaryButton icon={ExternalLink} onClick={() => window.open(bookingUrl(), "_blank")}>
              {L10n.t("Atidaryti", "Open", "Открыть")}
            </SecondaryButton>
          </div>
          {showQR ? (
            <div className="flex flex-col items-center gap-2 pt-1">
              <PairingQR text={bookingUrl()} size={220} />
              <p className="text-center text-[12px] text-ink-secondary">
                {L10n.t("Atspausdinkite prie kasos, ant vizitinių ar „Instagram“ istorijoje.", "Print it at the desk, on business cards or in an Instagram story.", "Распечатайте на ресепшене, на визитках или в сторис Instagram.")}
              </p>
            </div>
          ) : null}
        </div>
      </BrandCard>

      {store.role === "manager" && linksAvailable() ? <BookingSettingsCard /> : null}

      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader title={L10n.t("Studijos puslapis", "Studio web page", "Страница студии")} />
          <p className="text-[13px] text-ink-secondary">
            {L10n.t("Paslaugos, kainos, darbo laikas, kontaktai ir registracijos mygtukas — viename puslapyje.", "Services, prices, hours, contacts and a booking button — on one page.", "Услуги, цены, часы работы, контакты и кнопка записи — на одной странице.")}
          </p>
          <code className="block break-all rounded-control border border-divider bg-canvas p-3 font-mono text-[13px] text-ink">{`${PUBLIC_SITE}/studio`}</code>
          <div className="grid gap-2 sm:grid-cols-2">
            <CopyButton text={`${PUBLIC_SITE}/studio`} />
            <SecondaryButton icon={ExternalLink} onClick={() => window.open(`${PUBLIC_SITE}/studio`, "_blank")}>
              {L10n.t("Atidaryti", "Open", "Открыть")}
            </SecondaryButton>
          </div>
        </div>
      </BrandCard>

      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader title={L10n.t("Šį mėnesį", "This month", "В этом месяце")} />
          <div className="grid grid-cols-3 gap-2 text-center">
            {[
              { label: L10n.t("Užklausos", "Requests", "Заявки"), value: String(thisMonth.length) },
              { label: L10n.t("Registracijos", "Bookings", "Записи"), value: String(booked) },
              { label: L10n.t("Vertė", "Value", "Сумма"), value: fmt.money(value) },
            ].map((item) => (
              <div key={item.label} className="rounded-control bg-elevated px-2 py-3">
                <p className="text-[20px] font-bold tabular-nums">{item.value}</p>
                <p className="text-[12px] text-ink-secondary">{item.label}</p>
              </div>
            ))}
          </div>
          {online.slice(0, 8).map((lead) => (
            <div key={lead.id} className="flex items-center gap-3 border-t border-divider pt-3 text-[13px]">
              <span className={cn("h-2 w-2 shrink-0 rounded-full", lead.isConverted ? "bg-success" : "bg-warning")} />
              <div className="min-w-0 flex-1">
                <p className="truncate font-semibold">{lead.fullName} · {lead.serviceName}</p>
                <p className="truncate text-ink-secondary">{lead.note}</p>
              </div>
              <span className="shrink-0 text-ink-tertiary">{fmt.invoiceDate(lead.createdAt)}</span>
            </div>
          ))}
        </div>
      </BrandCard>
    </DetailScreen>
  );
}

/* -------------------------------------------------------------------------- */
/* Gift cards                                                                 */
/* -------------------------------------------------------------------------- */

const AMOUNTS = [5000, 10000, 15000, 25000, 50000];

export function GiftCardsPage({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [links, setLinks] = useState<StoredLink[] | null>(null);
  const [error, setError] = useState("");
  const [creating, setCreating] = useState(false);
  const [form, setForm] = useState({ amount: 10000, custom: "", recipient: "", buyer: "", message: "", months: 12, phone: "" });
  const [made, setMade] = useState<{ url: string; code: string; phone: string } | null>(null);
  const [redeem, setRedeem] = useState({ code: "", amount: "" });
  const [redeemNote, setRedeemNote] = useState("");

  const reload = useCallback(() => {
    listLinks("gift")
      .then(setLinks)
      .catch((failure) => setError(linkErrorText(failure)));
  }, []);
  useEffect(() => {
    if (linksAvailable()) reload();
  }, [reload]);

  if (!linksAvailable()) {
    return (
      <DetailScreen title={L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы")} onBack={onBack}>
        <NotPaired />
      </DetailScreen>
    );
  }

  const amount = form.custom ? Math.round(Number(form.custom.replace(",", ".")) * 100) : form.amount;
  const sold = (links ?? []).filter((link) => !link.revoked);
  const outstanding = sold.reduce((sum, link) => sum + (Date.parse(String(link.data.validUntil)) > Date.now() ? Number(link.data.balance) || 0 : 0), 0);

  const create = async () => {
    setError("");
    if (!(amount >= 500)) return setError(L10n.t("Mažiausia suma 5 €.", "The minimum is €5.", "Минимум 5 €."));
    setCreating(true);
    try {
      const result = await createGift({ amount, recipient: form.recipient.trim(), buyer: form.buyer.trim(), message: form.message.trim(), months: form.months });
      setMade({ url: giftUrl(result.token), code: result.code, phone: form.phone });
      setForm({ ...form, recipient: "", buyer: "", message: "", custom: "", phone: "" });
      reload();
    } catch (failure) {
      setError(linkErrorText(failure));
    } finally {
      setCreating(false);
    }
  };

  const spend = async () => {
    setRedeemNote("");
    setError("");
    const cents = Math.round(Number(redeem.amount.replace(",", ".")) * 100);
    if (!redeem.code.trim() || !(cents > 0)) return;
    try {
      const result = await redeemGift(redeem.code.trim().toUpperCase(), cents);
      setRedeemNote(L10n.t(`Nurašyta ${fmt.money(cents)}. Likutis ${fmt.money(result.balance)}.`, `Charged ${fmt.money(cents)}. Balance ${fmt.money(result.balance)}.`, `Списано ${fmt.money(cents)}. Остаток ${fmt.money(result.balance)}.`));
      setRedeem({ code: "", amount: "" });
      reload();
    } catch (failure) {
      setError(linkErrorText(failure));
    }
  };

  const giftText = (url: string) =>
    L10n.t(`Jūsų Unique Motorworks dovanų kuponas: ${url}`, `Your Unique Motorworks gift card: ${url}`, `Ваш подарочный сертификат Unique Motorworks: ${url}`);

  return (
    <DetailScreen title={L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы")} onBack={onBack}>
      {error ? <p className="rounded-control bg-accent/10 px-4 py-3 text-[14px] text-accent">{error}</p> : null}

      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader title={L10n.t("Naujas kuponas", "New gift card", "Новый сертификат")} />
          <div className="flex flex-wrap gap-2">
            {AMOUNTS.map((value) => (
              <button
                key={value}
                type="button"
                onClick={() => setForm({ ...form, amount: value, custom: "" })}
                className={cn(
                  "min-h-10 rounded-full px-4 text-[14px] font-semibold",
                  !form.custom && form.amount === value ? "bg-fill-accent text-white" : "bg-elevated text-ink",
                )}
              >
                {fmt.money(value)}
              </button>
            ))}
            <input
              className={cn(inputClass, "h-10 w-28")}
              inputMode="decimal"
              placeholder={L10n.t("Kita €", "Other €", "Другая €")}
              value={form.custom}
              onChange={(e) => setForm({ ...form, custom: e.target.value })}
            />
          </div>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label={L10n.t("Kam skirta", "For", "Кому")}>
              <input className={inputClass} value={form.recipient} maxLength={80} onChange={(e) => setForm({ ...form, recipient: e.target.value })} />
            </Field>
            <Field label={L10n.t("Pirkėjas", "Bought by", "Покупатель")}>
              <input className={inputClass} value={form.buyer} maxLength={80} onChange={(e) => setForm({ ...form, buyer: e.target.value })} />
            </Field>
          </div>
          <Field label={L10n.t("Palinkėjimas", "Message", "Пожелание")}>
            <input className={inputClass} value={form.message} maxLength={300} onChange={(e) => setForm({ ...form, message: e.target.value })} />
          </Field>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label={L10n.t("Galioja", "Valid for", "Действует")}>
              <select className={inputClass} value={form.months} onChange={(e) => setForm({ ...form, months: Number(e.target.value) })}>
                {[6, 12, 24].map((m) => (
                  <option key={m} value={m}>
                    {L10n.t(`${m} mėn.`, `${m} months`, `${m} мес.`)}
                  </option>
                ))}
              </select>
            </Field>
            <Field label={L10n.t("Siųsti telefonu (neprivaloma)", "Send to phone (optional)", "Отправить на телефон (необязательно)")}>
              <input className={inputClass} type="tel" value={form.phone} maxLength={40} onChange={(e) => setForm({ ...form, phone: e.target.value })} />
            </Field>
          </div>
          <PrimaryButton icon={Plus} onClick={create} disabled={creating}>
            {creating ? L10n.t("Kuriama…", "Creating…", "Создаём…") : L10n.t(`Sukurti kuponą · ${fmt.money(amount || 0)}`, `Create gift card · ${fmt.money(amount || 0)}`, `Создать сертификат · ${fmt.money(amount || 0)}`)}
          </PrimaryButton>
          <p className="text-[12px] text-ink-tertiary">
            {L10n.t("Mokėjimą už kuponą užregistruokite kaip įprastai (kasa).", "Record the payment for the card as usual (cash desk).", "Оплату за сертификат проведите как обычно (касса).")}
          </p>
          {made ? (
            <div className="flex flex-col gap-2 rounded-control border border-success/40 bg-success/10 p-3">
              <p className="text-[14px] font-semibold">
                {L10n.t("Kuponas sukurtas", "Gift card created", "Сертификат создан")} · <span className="font-mono">{made.code}</span>
              </p>
              <div className="grid gap-2 sm:grid-cols-3">
                {internationalPhone(made.phone) ? (
                  <SecondaryButton icon={MessageCircle} onClick={() => window.open(`https://wa.me/${internationalPhone(made.phone)!.replace(/\D/g, "")}?text=${encodeURIComponent(giftText(made.url))}`, "_blank")}>
                    WhatsApp
                  </SecondaryButton>
                ) : null}
                <CopyButton text={giftText(made.url)} label={L10n.t("Kopijuoti", "Copy", "Копировать")} />
                <SecondaryButton icon={ExternalLink} onClick={() => window.open(made.url, "_blank")}>
                  {L10n.t("Atidaryti / PDF", "Open / PDF", "Открыть / PDF")}
                </SecondaryButton>
              </div>
            </div>
          ) : null}
        </div>
      </BrandCard>

      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader title={L10n.t("Panaudoti kuponą", "Redeem a gift card", "Погасить сертификат")} />
          <div className="grid grid-cols-[1fr_120px] gap-2">
            <input
              className={cn(inputClass, "font-mono uppercase")}
              placeholder="ABCD-EFGH"
              value={redeem.code}
              maxLength={12}
              onChange={(e) => setRedeem({ ...redeem, code: e.target.value })}
              aria-label={L10n.t("Kodas", "Code", "Код")}
            />
            <input
              className={inputClass}
              inputMode="decimal"
              placeholder="€"
              value={redeem.amount}
              onChange={(e) => setRedeem({ ...redeem, amount: e.target.value })}
              aria-label={L10n.t("Suma", "Amount", "Сумма")}
            />
          </div>
          <SecondaryButton icon={Gift} onClick={spend} disabled={!store.can("payments.create")}>
            {L10n.t("Nurašyti", "Charge", "Списать")}
          </SecondaryButton>
          {redeemNote ? <p className="text-[13px] font-semibold text-success">{redeemNote}</p> : null}
        </div>
      </BrandCard>

      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader
            title={L10n.t("Parduoti kuponai", "Gift cards sold", "Проданные сертификаты")}
            trailing={L10n.t(`Neišnaudota ${fmt.money(outstanding)}`, `Outstanding ${fmt.money(outstanding)}`, `Не погашено ${fmt.money(outstanding)}`)}
          />
          {links === null ? (
            <p className="text-[13px] text-ink-secondary">…</p>
          ) : sold.length === 0 ? (
            <p className="text-[13px] text-ink-secondary">{L10n.t("Kuponų dar nėra.", "No gift cards yet.", "Сертификатов пока нет.")}</p>
          ) : (
            sold.map((link) => {
              const expired = Date.parse(String(link.data.validUntil)) < Date.now();
              const balance = Number(link.data.balance) || 0;
              return (
                <div key={link.token} className="flex items-center gap-3 border-t border-divider pt-3 first:border-0 first:pt-0">
                  <div className="min-w-0 flex-1">
                    <p className="text-[14px] font-semibold">
                      <span className="font-mono">{String(link.data.code)}</span> · {fmt.money(Number(link.data.amount) || 0)}
                    </p>
                    <p className="truncate text-[12px] text-ink-secondary">
                      {[String(link.data.recipient ?? ""), `${L10n.t("iki", "until", "до")} ${fmt.invoiceDate(String(link.data.validUntil))}`].filter(Boolean).join(" · ")}
                    </p>
                  </div>
                  <span className={cn("shrink-0 text-[13px] font-semibold tabular-nums", expired || balance === 0 ? "text-ink-tertiary" : "text-success")}>
                    {expired ? L10n.t("Pasibaigęs", "Expired", "Истёк") : fmt.money(balance)}
                  </span>
                  <button type="button" className="rounded-full p-2 text-ink-tertiary hover:text-ink" aria-label={L10n.t("Atidaryti", "Open", "Открыть")} onClick={() => window.open(giftUrl(link.token), "_blank")}>
                    <ExternalLink size={16} />
                  </button>
                  {store.role === "manager" ? (
                    <button
                      type="button"
                      className="rounded-full p-2 text-ink-tertiary hover:text-accent"
                      aria-label={L10n.t("Anuliuoti", "Cancel card", "Аннулировать")}
                      onClick={async () => {
                        if (!window.confirm(L10n.t("Anuliuoti šį kuponą?", "Cancel this gift card?", "Аннулировать сертификат?"))) return;
                        try {
                          await revokeLink(link.token);
                          reload();
                        } catch (failure) {
                          setError(linkErrorText(failure));
                        }
                      }}
                    >
                      <Ban size={16} />
                    </button>
                  ) : null}
                </div>
              );
            })
          )}
        </div>
      </BrandCard>
      <PackagesSection />
    </DetailScreen>
  );
}

/* -------------------------------------------------------------------------- */
/* Packages (prepaid visits)                                                  */
/* -------------------------------------------------------------------------- */

const PACKAGE_PRESETS = () => [
  { title: L10n.t("4 plovimai", "4 washes", "4 мойки"), visits: 4, months: 6 },
  { title: L10n.t("Keraminės dangos priežiūra (metai)", "Ceramic coating care (a year)", "Уход за керамикой (год)"), visits: 4, months: 12 },
  { title: L10n.t("10 plovimų", "10 washes", "10 моек"), visits: 10, months: 12 },
];

function PackagesSection() {
  const store = useStore();
  const [links, setLinks] = useState<StoredLink[] | null>(null);
  const [error, setError] = useState("");
  const [form, setForm] = useState({ title: PACKAGE_PRESETS()[0].title, visits: 4, months: 6, price: "", client: "", phone: "" });
  const [made, setMade] = useState<{ url: string; code: string; phone: string } | null>(null);
  const [busy, setBusy] = useState(false);
  const [code, setCode] = useState("");
  const [note, setNote] = useState("");

  const reload = useCallback(() => {
    listLinks("package").then(setLinks).catch((failure) => setError(linkErrorText(failure)));
  }, []);
  useEffect(() => reload(), [reload]);

  const create = async () => {
    setError("");
    setBusy(true);
    try {
      const amount = Math.round(Number(form.price.replace(",", ".")) * 100) || 0;
      const result = await createPackage({ title: form.title.trim(), visits: form.visits, amount, client: form.client.trim(), months: form.months });
      setMade({ url: packageUrl(result.token), code: result.code, phone: form.phone });
      setForm({ ...form, client: "", phone: "", price: "" });
      reload();
    } catch (failure) {
      setError(linkErrorText(failure));
    } finally {
      setBusy(false);
    }
  };

  const visit = async () => {
    setError("");
    setNote("");
    try {
      const result = await markVisit(code.trim().toUpperCase());
      setNote(L10n.t(`Vizitas pažymėtas: ${result.title}. Liko ${result.remaining} iš ${result.visits}.`, `Visit marked: ${result.title}. ${result.remaining} of ${result.visits} left.`, `Визит отмечен: ${result.title}. Осталось ${result.remaining} из ${result.visits}.`));
      setCode("");
      reload();
    } catch (failure) {
      setError(linkErrorText(failure));
    }
  };

  const live = (links ?? []).filter((link) => !link.revoked);

  return (
    <>
      {error ? <p className="rounded-control bg-accent/10 px-4 py-3 text-[14px] text-accent">{error}</p> : null}
      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader title={L10n.t("Naujas abonementas", "New package", "Новый абонемент")} />
          <div className="flex flex-wrap gap-2">
            {PACKAGE_PRESETS().map((preset) => (
              <button
                key={preset.title}
                type="button"
                onClick={() => setForm({ ...form, title: preset.title, visits: preset.visits, months: preset.months })}
                className={cn("min-h-10 rounded-full px-4 text-[13px] font-semibold", form.title === preset.title ? "bg-fill-accent text-white" : "bg-elevated text-ink")}
              >
                {preset.title}
              </button>
            ))}
          </div>
          <Field label={L10n.t("Pavadinimas", "Name", "Название")}>
            <input className={inputClass} value={form.title} maxLength={120} onChange={(e) => setForm({ ...form, title: e.target.value })} />
          </Field>
          <div className="grid grid-cols-3 gap-3">
            <Field label={L10n.t("Vizitai", "Visits", "Визиты")}>
              <input className={inputClass} type="number" min={1} max={100} value={form.visits} onChange={(e) => setForm({ ...form, visits: Math.max(1, Math.min(100, Number(e.target.value) || 1)) })} />
            </Field>
            <Field label={L10n.t("Kaina, €", "Price, €", "Цена, €")}>
              <input className={inputClass} inputMode="decimal" value={form.price} onChange={(e) => setForm({ ...form, price: e.target.value })} />
            </Field>
            <Field label={L10n.t("Galioja, mėn.", "Valid, months", "Срок, мес.")}>
              <input className={inputClass} type="number" min={1} max={36} value={form.months} onChange={(e) => setForm({ ...form, months: Math.max(1, Math.min(36, Number(e.target.value) || 1)) })} />
            </Field>
          </div>
          <div className="grid gap-3 sm:grid-cols-2">
            <Field label={L10n.t("Klientas", "Client", "Клиент")}>
              <input className={inputClass} value={form.client} maxLength={80} onChange={(e) => setForm({ ...form, client: e.target.value })} />
            </Field>
            <Field label={L10n.t("Siųsti telefonu (neprivaloma)", "Send to phone (optional)", "Отправить на телефон (необязательно)")}>
              <input className={inputClass} type="tel" value={form.phone} maxLength={40} onChange={(e) => setForm({ ...form, phone: e.target.value })} />
            </Field>
          </div>
          <PrimaryButton icon={Repeat} onClick={create} disabled={busy || form.title.trim().length < 2 || !store.can("payments.create")}>
            {busy ? L10n.t("Kuriama…", "Creating…", "Создаём…") : L10n.t("Sukurti abonementą", "Create package", "Создать абонемент")}
          </PrimaryButton>
          {made ? (
            <div className="flex flex-col gap-2 rounded-control border border-success/40 bg-success/10 p-3">
              <p className="text-[14px] font-semibold">
                {L10n.t("Abonementas sukurtas", "Package created", "Абонемент создан")} · <span className="font-mono">{made.code}</span>
              </p>
              <div className="grid gap-2 sm:grid-cols-3">
                {internationalPhone(made.phone) ? (
                  <SecondaryButton icon={MessageCircle} onClick={() => window.open(`https://wa.me/${internationalPhone(made.phone)!.replace(/\D/g, "")}?text=${encodeURIComponent(packageMessage(made.url))}`, "_blank")}>
                    WhatsApp
                  </SecondaryButton>
                ) : null}
                <CopyButton text={packageMessage(made.url)} label={L10n.t("Kopijuoti", "Copy", "Копировать")} />
                <SecondaryButton icon={ExternalLink} onClick={() => window.open(made.url, "_blank")}>
                  {L10n.t("Atidaryti / PDF", "Open / PDF", "Открыть / PDF")}
                </SecondaryButton>
              </div>
            </div>
          ) : null}
        </div>
      </BrandCard>

      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader title={L10n.t("Pažymėti vizitą", "Mark a visit", "Отметить визит")} />
          <input className={cn(inputClass, "font-mono uppercase")} placeholder="ABCD-EFGH" value={code} maxLength={12} onChange={(e) => setCode(e.target.value)} aria-label={L10n.t("Kodas", "Code", "Код")} />
          <SecondaryButton icon={Check} onClick={visit} disabled={!code.trim()}>
            {L10n.t("Nurašyti vieną vizitą", "Use one visit", "Списать один визит")}
          </SecondaryButton>
          {note ? <p className="text-[13px] font-semibold text-success">{note}</p> : null}
        </div>
      </BrandCard>

      <BrandCard>
        <div className="flex flex-col gap-3">
          <SectionHeader title={L10n.t("Parduoti abonementai", "Packages sold", "Проданные абонементы")} />
          {links === null ? (
            <p className="text-[13px] text-ink-secondary">…</p>
          ) : live.length === 0 ? (
            <p className="text-[13px] text-ink-secondary">{L10n.t("Abonementų dar nėra.", "No packages yet.", "Абонементов пока нет.")}</p>
          ) : (
            live.map((link) => {
              const remaining = Number(link.data.remaining) || 0;
              const visits = Number(link.data.visits) || 0;
              const expired = Date.parse(String(link.data.validUntil)) < Date.now();
              return (
                <div key={link.token} className="flex items-center gap-3 border-t border-divider pt-3 first:border-0 first:pt-0">
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-[14px] font-semibold">
                      <span className="font-mono">{String(link.data.code)}</span> · {String(link.data.title)}
                    </p>
                    <p className="truncate text-[12px] text-ink-secondary">
                      {[String(link.data.client ?? ""), `${L10n.t("iki", "until", "до")} ${fmt.invoiceDate(String(link.data.validUntil))}`].filter(Boolean).join(" · ")}
                    </p>
                  </div>
                  <span className={cn("shrink-0 text-[13px] font-semibold tabular-nums", expired || remaining === 0 ? "text-ink-tertiary" : "text-success")}>
                    {expired ? L10n.t("Pasibaigęs", "Expired", "Истёк") : `${remaining}/${visits}`}
                  </span>
                  <button type="button" className="rounded-full p-2 text-ink-tertiary hover:text-ink" aria-label={L10n.t("Atidaryti", "Open", "Открыть")} onClick={() => window.open(packageUrl(link.token), "_blank")}>
                    <ExternalLink size={16} />
                  </button>
                  {store.role === "manager" ? (
                    <button
                      type="button"
                      className="rounded-full p-2 text-ink-tertiary hover:text-accent"
                      aria-label={L10n.t("Anuliuoti", "Cancel", "Аннулировать")}
                      onClick={async () => {
                        if (!window.confirm(L10n.t("Anuliuoti šį abonementą?", "Cancel this package?", "Аннулировать абонемент?"))) return;
                        try {
                          await revokeLink(link.token);
                          reload();
                        } catch (failure) {
                          setError(linkErrorText(failure));
                        }
                      }}
                    >
                      <Ban size={16} />
                    </button>
                  ) : null}
                </div>
              );
            })
          )}
        </div>
      </BrandCard>
    </>
  );
}

/* -------------------------------------------------------------------------- */
/* Online booking settings (manager)                                          */
/* -------------------------------------------------------------------------- */

const WEEK_ORDER = [1, 2, 3, 4, 5, 6, 0];
/** Half-hour steps, 24-hour clock: no AM/PM in any browser language. */
const TIMES = Array.from({ length: 37 }, (_, i) => {
  const minutes = 5 * 60 + i * 30;
  return `${String(Math.floor(minutes / 60)).padStart(2, "0")}:${minutes % 60 ? "30" : "00"}`;
});

function TimeSelect({ value, onChange, label }: { value: string; onChange: (value: string) => void; label: string }) {
  const options = TIMES.includes(value) ? TIMES : [...TIMES, value].sort();
  return (
    <select className={cn(inputClass, "h-10 w-[92px] px-2 tabular-nums")} value={value} onChange={(e) => onChange(e.target.value)} aria-label={label}>
      {options.map((time) => (
        <option key={time} value={time}>
          {time}
        </option>
      ))}
    </select>
  );
}
const dayName = (day: number) =>
  [
    L10n.t("Sekmadienis", "Sunday", "Воскресенье"),
    L10n.t("Pirmadienis", "Monday", "Понедельник"),
    L10n.t("Antradienis", "Tuesday", "Вторник"),
    L10n.t("Trečiadienis", "Wednesday", "Среда"),
    L10n.t("Ketvirtadienis", "Thursday", "Четверг"),
    L10n.t("Penktadienis", "Friday", "Пятница"),
    L10n.t("Šeštadienis", "Saturday", "Суббота"),
  ][day];

function BookingSettingsCard() {
  const [settings, setSettings] = useState<BookingSettings | null>(null);
  const [error, setError] = useState("");
  const [saved, setSaved] = useState(false);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    loadBookingSettings()
      .then((loaded) => setSettings({ ...loaded, reviewUrl: loaded.reviewUrl === loaded.defaultReviewUrl ? "" : loaded.reviewUrl }))
      .catch((failure) => setError(linkErrorText(failure)));
  }, []);

  if (!settings) return error ? <p className="rounded-control bg-accent/10 px-4 py-3 text-[14px] text-accent">{error}</p> : null;

  const setDay = (day: number, value: [string, string] | null) => {
    setSaved(false);
    setSettings({ ...settings, hours: { ...settings.hours, [String(day)]: value } });
  };

  const save = async () => {
    setError("");
    setSaved(false);
    for (const day of WEEK_ORDER) {
      const hours = settings.hours[String(day)];
      if (hours && !(hours[0] < hours[1])) {
        return setError(L10n.t(`${dayName(day)}: pabaiga turi būti vėliau nei pradžia.`, `${dayName(day)}: closing must be after opening.`, `${dayName(day)}: закрытие должно быть позже открытия.`));
      }
    }
    if (settings.reviewUrl && !/^https:\/\//.test(settings.reviewUrl.trim())) {
      return setError(L10n.t("Atsiliepimo nuoroda turi prasidėti https://", "The review link must start with https://", "Ссылка на отзыв должна начинаться с https://"));
    }
    setBusy(true);
    try {
      const next = await saveBookingSettings({ enabled: settings.enabled, hours: settings.hours, reviewUrl: settings.reviewUrl.trim(), bookingNote: settings.bookingNote.trim() });
      setSettings({ ...next, reviewUrl: next.reviewUrl === settings.defaultReviewUrl ? "" : next.reviewUrl, defaultReviewUrl: settings.defaultReviewUrl });
      setSaved(true);
    } catch (failure) {
      setError(linkErrorText(failure));
    } finally {
      setBusy(false);
    }
  };

  return (
    <BrandCard>
      <div className="flex flex-col gap-4">
        <SectionHeader title={L10n.t("Nustatymai", "Settings", "Настройки")} />
        <label className="flex items-center justify-between gap-3">
          <span className="text-[15px] font-semibold">{L10n.t("Registracija internetu įjungta", "Online booking is on", "Онлайн-запись включена")}</span>
          <input
            type="checkbox"
            className="h-6 w-6 accent-[rgb(var(--accent))]"
            checked={settings.enabled}
            onChange={(e) => {
              setSaved(false);
              setSettings({ ...settings, enabled: e.target.checked });
            }}
          />
        </label>
        <div className="flex flex-col gap-2">
          <p className="text-[12px] font-semibold uppercase tracking-wide text-ink-secondary">{L10n.t("Darbo laikas", "Opening hours", "Часы работы")}</p>
          {WEEK_ORDER.map((day) => {
            const hours = settings.hours[String(day)];
            return (
              <div key={day} className="grid grid-cols-[1fr_auto] items-center gap-2 sm:grid-cols-[160px_auto_1fr]">
                <span className="text-[14px]">{dayName(day)}</span>
                <label className="flex items-center gap-2 text-[13px] text-ink-secondary">
                  <input type="checkbox" className="h-5 w-5 accent-[rgb(var(--accent))]" checked={hours !== null && hours !== undefined} onChange={(e) => setDay(day, e.target.checked ? ["09:00", "18:00"] : null)} />
                  {L10n.t("Dirbame", "Open", "Работаем")}
                </label>
                {hours ? (
                  <div className="col-span-2 flex items-center gap-2 sm:col-span-1">
                    <TimeSelect value={hours[0]} onChange={(value) => setDay(day, [value, hours[1]])} label={`${dayName(day)} ${L10n.t("nuo", "from", "с")}`} />
                    <span className="text-ink-tertiary">–</span>
                    <TimeSelect value={hours[1]} onChange={(value) => setDay(day, [hours[0], value])} label={`${dayName(day)} ${L10n.t("iki", "to", "до")}`} />
                  </div>
                ) : (
                  <span className="hidden text-[13px] text-ink-tertiary sm:block">{L10n.t("Nedirbame", "Closed", "Выходной")}</span>
                )}
              </div>
            );
          })}
          <p className="text-[12px] text-ink-tertiary">{L10n.t("Valstybinėmis šventėmis registracija uždaryta automatiškai.", "Public holidays are closed automatically.", "В государственные праздники запись закрыта автоматически.")}</p>
        </div>
        <Field label={L10n.t("Google atsiliepimo nuoroda", "Google review link", "Ссылка на отзыв в Google")}>
          <input
            className={inputClass}
            type="url"
            placeholder="https://g.page/r/…/review"
            value={settings.reviewUrl}
            onChange={(e) => {
              setSaved(false);
              setSettings({ ...settings, reviewUrl: e.target.value });
            }}
          />
        </Field>
        <p className="-mt-2 text-[12px] text-ink-tertiary">
          {L10n.t(
            "Google verslo profilis → „Gauti daugiau atsiliepimų“ → nukopijuokite nuorodą. Tuščia — atidaroma studijos paieška Google Maps.",
            "Google Business Profile → “Get more reviews” → copy the link. Empty — opens the studio in Google Maps.",
            "Профиль компании Google → «Получить больше отзывов» → скопируйте ссылку. Пусто — откроется поиск студии в Google Maps.",
          )}
        </p>
        <Field label={L10n.t("Pastaba klientams registracijos puslapyje", "Note for clients on the booking page", "Заметка для клиентов на странице записи")}>
          <input
            className={inputClass}
            maxLength={400}
            value={settings.bookingNote}
            onChange={(e) => {
              setSaved(false);
              setSettings({ ...settings, bookingNote: e.target.value });
            }}
          />
        </Field>
        {error ? <p className="rounded-control bg-accent/10 px-3 py-2 text-[13px] text-accent">{error}</p> : null}
        <PrimaryButton icon={saved ? Check : undefined} onClick={save} disabled={busy}>
          {busy ? L10n.t("Saugoma…", "Saving…", "Сохраняем…") : saved ? L10n.t("Išsaugota", "Saved", "Сохранено") : L10n.t("Išsaugoti", "Save", "Сохранить")}
        </PrimaryButton>
      </div>
    </BrandCard>
  );
}
