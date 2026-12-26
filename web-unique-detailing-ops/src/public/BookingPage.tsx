import { CalendarPlus, Check, ChevronLeft, Clock, MessageCircle, Phone } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { useSearchParams } from "react-router-dom";

import { cn } from "@/lib/utils";

import {
  durationLabel,
  euro,
  icsFile,
  loadSlots,
  loadStudio,
  localDay,
  localTime,
  PublicError,
  sendBooking,
  telHref,
  vilniusDate,
  whatsappHref,
  type BookingResult,
  type PublicService,
  type StudioInfo,
} from "./api";
import { ActionLink, PublicCard, PublicMessage, PublicShell, PublicSpinner, t, usePublicPage } from "./PublicShell";

type Step = "service" | "time" | "contact" | "done";

const LT_MONTHS = ["saus.", "vas.", "kov.", "bal.", "geg.", "birž.", "liep.", "rugp.", "rugs.", "spal.", "lapkr.", "gruod."];

/** Short month; Lithuanian Intl gives "12", so the studio's own abbreviations are used. */
const monthShort = (date: string, language: string): string =>
  language === "lt"
    ? LT_MONTHS[Number(date.slice(5, 7)) - 1]
    : new Intl.DateTimeFormat(language === "ru" ? "ru-RU" : "en-GB", { month: "short", timeZone: "UTC" }).format(new Date(`${date}T12:00:00Z`));

const inputClass =
  "w-full rounded-control border border-divider bg-canvas px-4 py-3 text-[16px] text-ink placeholder:text-ink-tertiary focus:border-accent focus:outline-none";

/** Online booking: service → day and time → contacts → confirmed, straight into the studio's calendar. */
export default function BookingPage() {
  const language = usePublicPage(t("Registracija", "Booking", "Запись"));
  const [params] = useSearchParams();
  const [info, setInfo] = useState<StudioInfo | null>(null);
  const [loadError, setLoadError] = useState(false);
  const [step, setStep] = useState<Step>("service");
  const [service, setService] = useState<PublicService | null>(null);
  const [date, setDate] = useState<string>("");
  const [slots, setSlots] = useState<string[] | null>(null);
  const [slot, setSlot] = useState<string | null>(null);
  const [form, setForm] = useState({ name: "", phone: "", vehicle: "", plate: "", note: "", consent: false, website: "" });
  const [sending, setSending] = useState(false);
  const [error, setError] = useState("");
  const [result, setResult] = useState<BookingResult | null>(null);

  useEffect(() => {
    loadStudio()
      .then((loaded) => {
        setInfo(loaded);
        const wanted = params.get("service");
        const match = wanted ? loaded.services.find((s) => s.id === wanted) : null;
        if (match) choose(match);
      })
      .catch(() => setLoadError(true));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const days = useMemo(() => {
    if (!info) return [];
    const list: { date: string; open: boolean; iso: string }[] = [];
    for (let i = 0; i < Math.min(info.booking.maxDaysAhead, 28); i += 1) {
      const at = new Date(Date.now() + i * 86_400_000);
      const day = vilniusDate(at);
      const weekday = new Date(`${day}T12:00:00Z`).getUTCDay();
      const holiday = (info.booking.holidays ?? []).includes(day);
      list.push({ date: day, open: !holiday && Boolean(info.booking.hours[String(weekday)]), iso: `${day}T12:00:00Z` });
    }
    return list;
  }, [info]);

  // While the day was picked for the client (not by a tap), a full day moves on
  // to the next open one, so the first screen always shows times.
  const [autoPicked, setAutoPicked] = useState(true);
  useEffect(() => {
    if (!service || !date || !service.bookable) return;
    let alive = true;
    setSlots(null);
    setSlot(null);
    loadSlots(service.id, date)
      .then((answer) => {
        if (!alive) return;
        if (!answer.slots.length && autoPicked) {
          const index = days.findIndex((d) => d.date === date);
          const next = days.slice(index + 1, index + 15).find((d) => d.open);
          if (next) {
            setDate(next.date);
            return;
          }
        }
        setSlots(answer.slots);
      })
      .catch(() => alive && setSlots([]));
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [service, date]);

  function choose(next: PublicService) {
    setService(next);
    setDate("");
    setAutoPicked(true);
    setError("");
    if (next.bookable) {
      setStep("time");
    } else {
      setSlot(null);
      setStep("contact");
    }
    window.scrollTo({ top: 0, behavior: "smooth" });
  }

  useEffect(() => {
    if (step === "time" && !date && days.length) {
      const firstOpen = days.find((d) => d.open);
      if (firstOpen) setDate(firstOpen.date);
    }
  }, [step, date, days]);

  const submit = async () => {
    if (!service) return;
    setError("");
    if (form.name.trim().length < 2) return setError(t("Įrašykite vardą.", "Enter your name.", "Введите имя."));
    if (form.phone.replace(/\D/g, "").length < 7) return setError(t("Įrašykite telefono numerį.", "Enter your phone number.", "Введите номер телефона."));
    if (!form.consent) return setError(t("Pažymėkite sutikimą.", "Please tick the consent box.", "Отметьте согласие."));
    setSending(true);
    try {
      const answer = await sendBooking({ ...form, serviceId: service.id, start: service.bookable ? slot : null });
      setResult(answer);
      setStep("done");
      window.scrollTo({ top: 0, behavior: "smooth" });
    } catch (failure) {
      if (failure instanceof PublicError && failure.status === 409) {
        setError(t("Šis laikas ką tik buvo užimtas. Pasirinkite kitą.", "That time was just taken. Please pick another.", "Это время только что заняли. Выберите другое."));
        setStep("time");
        setDate((d) => d);
        setSlots(null);
        if (service && date) loadSlots(service.id, date).then((a) => setSlots(a.slots)).catch(() => setSlots([]));
      } else if (failure instanceof PublicError && failure.status === 429) {
        setError(t("Per daug bandymų. Paskambinkite mums.", "Too many attempts. Please call us.", "Слишком много попыток. Позвоните нам."));
      } else {
        setError(t("Nepavyko išsiųsti. Patikrinkite ryšį ir bandykite dar kartą.", "Could not send. Check your connection and try again.", "Не удалось отправить. Проверьте связь и попробуйте снова."));
      }
    } finally {
      setSending(false);
    }
  };

  if (loadError) {
    return (
      <PublicShell hideBook>
        <PublicMessage
          title={t("Registracija laikinai nepasiekiama", "Booking is temporarily unavailable", "Запись временно недоступна")}
          detail={t("Paskambinkite: +370 616 72999", "Please call: +370 616 72999", "Позвоните: +370 616 72999")}
        />
      </PublicShell>
    );
  }
  if (!info) {
    return (
      <PublicShell hideBook>
        <PublicSpinner />
      </PublicShell>
    );
  }
  if (!info.booking.enabled) {
    return (
      <PublicShell studio={info.studio} hideBook>
        <PublicMessage title={t("Registracija internetu šiuo metu išjungta", "Online booking is off right now", "Онлайн-запись сейчас выключена")} detail={info.studio.phone} />
      </PublicShell>
    );
  }

  const back = () => {
    setError("");
    if (step === "contact" && service?.bookable) setStep("time");
    else setStep("service");
  };

  return (
    <PublicShell studio={info.studio} hideBook>
      {step !== "done" ? (
        <>
          <Progress step={step} />
          {step !== "service" ? (
            <button type="button" onClick={back} className="mb-3 inline-flex items-center gap-1 text-[14px] text-ink-secondary hover:text-ink">
              <ChevronLeft size={16} aria-hidden /> {t("Atgal", "Back", "Назад")}
            </button>
          ) : null}
        </>
      ) : null}

      {step === "service" ? (
        <div className="animate-rise">
          <h1 className="text-[28px] font-bold leading-tight tracking-tight sm:text-[34px]">
            {t("Užsiregistruokite internetu", "Book online", "Запишитесь онлайн")}
          </h1>
          <p className="mt-2 text-[15px] text-ink-secondary">
            {t("Pasirinkite paslaugą — laisvą laiką parodysime iškart.", "Pick a service — we'll show free times right away.", "Выберите услугу — свободное время покажем сразу.")}
          </p>
          {info.booking.note ? <p className="mt-3 rounded-control bg-elevated px-4 py-3 text-[14px] text-ink-secondary">{info.booking.note}</p> : null}
          <ul className="mt-6 grid gap-3">
            {info.services.map((item) => (
              <li key={item.id}>
                <button
                  type="button"
                  onClick={() => choose(item)}
                  className="group flex w-full items-center gap-4 rounded-card border border-divider/70 bg-surface p-4 text-left transition hover:border-accent/60 hover:bg-elevated/60"
                >
                  <div className="min-w-0 flex-1">
                    <p className="text-[16px] font-semibold leading-snug">{item.name}</p>
                    <p className="mt-1 flex flex-wrap items-center gap-x-3 gap-y-1 text-[13px] text-ink-secondary">
                      <span className="inline-flex items-center gap-1">
                        <Clock size={13} aria-hidden /> {durationLabel(item.hours, t)}
                      </span>
                      {!item.bookable ? <span className="text-warning">{t("Laiką suderinsime telefonu", "We'll agree the time by phone", "Время согласуем по телефону")}</span> : null}
                    </p>
                  </div>
                  <span className="shrink-0 text-right text-[15px] font-bold">
                    {item.price > 0 ? (
                      <>
                        <span className="block text-[11px] font-medium text-ink-tertiary">{t("nuo", "from", "от")}</span>
                        {euro(item.price)}
                      </>
                    ) : (
                      <span className="text-[13px] font-medium text-ink-secondary">{t("Kaina pagal užklausą", "Price on request", "Цена по запросу")}</span>
                    )}
                  </span>
                </button>
              </li>
            ))}
          </ul>
        </div>
      ) : null}

      {step === "time" && service ? (
        <div className="animate-rise">
          <h1 className="text-[24px] font-bold leading-tight">{t("Pasirinkite laiką", "Choose a time", "Выберите время")}</h1>
          <p className="mt-1 text-[14px] text-ink-secondary">
            {service.name} · {durationLabel(service.hours, t)}
          </p>
          <div className="-mx-5 mt-5 flex snap-x gap-2 overflow-x-auto px-5 pb-2" role="listbox" aria-label={t("Diena", "Day", "День")}>
            {days.map((day) => (
              <button
                key={day.date}
                type="button"
                role="option"
                aria-selected={day.date === date}
                disabled={!day.open}
                onClick={() => {
                  setAutoPicked(false);
                  setDate(day.date);
                }}
                className={cn(
                  "flex min-w-[64px] snap-start flex-col items-center rounded-control border px-3 py-2.5 transition",
                  day.date === date ? "border-accent bg-fill-accent text-white" : "border-divider bg-surface text-ink hover:border-accent/50",
                  !day.open && "cursor-not-allowed opacity-35",
                )}
              >
                <span className="text-[11px] font-semibold uppercase tracking-wide opacity-80">
                  {new Intl.DateTimeFormat(language === "en" ? "en-GB" : language === "ru" ? "ru-RU" : "lt-LT", { weekday: "short", timeZone: "Europe/Vilnius" }).format(new Date(day.iso))}
                </span>
                <span className="text-[19px] font-bold leading-tight">{Number(day.date.slice(8))}</span>
                <span className="text-[11px] opacity-80">{monthShort(day.date, language)}</span>
              </button>
            ))}
          </div>

          {error ? <p className="mt-4 rounded-control bg-accent/10 px-4 py-3 text-[14px] text-accent">{error}</p> : null}

          <div className="mt-5">
            {slots === null ? (
              <div className="grid grid-cols-3 gap-2 sm:grid-cols-4">
                {Array.from({ length: 8 }).map((_, i) => (
                  <span key={i} className="h-12 animate-pulse rounded-control bg-elevated" />
                ))}
              </div>
            ) : slots.length === 0 ? (
              <PublicCard className="text-center">
                <p className="text-[15px] font-semibold">{t("Šią dieną laisvo laiko nėra", "No free time on this day", "В этот день свободного времени нет")}</p>
                <p className="mt-1 text-[14px] text-ink-secondary">{t("Pasirinkite kitą dieną arba paskambinkite.", "Pick another day or give us a call.", "Выберите другой день или позвоните.")}</p>
              </PublicCard>
            ) : (
              <div className="grid grid-cols-3 gap-2 sm:grid-cols-4">
                {slots.map((value) => (
                  <button
                    key={value}
                    type="button"
                    onClick={() => setSlot(value)}
                    aria-pressed={slot === value}
                    className={cn(
                      "h-12 rounded-control border text-[16px] font-semibold tabular-nums transition",
                      slot === value ? "border-accent bg-fill-accent text-white" : "border-divider bg-surface hover:border-accent/50",
                    )}
                  >
                    {localTime(value, language)}
                  </button>
                ))}
              </div>
            )}
          </div>

          <div className="sticky bottom-4 mt-6">
            <button
              type="button"
              disabled={!slot}
              onClick={() => {
                setError("");
                setStep("contact");
                window.scrollTo({ top: 0, behavior: "smooth" });
              }}
              className="flex min-h-14 w-full items-center justify-center rounded-control bg-fill-accent text-[16px] font-semibold text-white shadow-lg shadow-black/40 transition enabled:hover:brightness-110 disabled:opacity-40"
            >
              {slot ? `${t("Toliau", "Continue", "Далее")} · ${localDay(slot, language)} ${localTime(slot, language)}` : t("Pasirinkite laiką", "Choose a time", "Выберите время")}
            </button>
          </div>
        </div>
      ) : null}

      {step === "contact" && service ? (
        <div className="animate-rise">
          <h1 className="text-[24px] font-bold leading-tight">
            {service.bookable ? t("Jūsų kontaktai", "Your details", "Ваши контакты") : t("Paliksite užklausą — perskambinsime", "Leave a request — we'll call you back", "Оставьте заявку — мы перезвоним")}
          </h1>
          <PublicCard className="mt-4 !p-4">
            <p className="text-[15px] font-semibold">{service.name}</p>
            <p className="mt-0.5 text-[14px] text-ink-secondary">
              {slot ? `${localDay(slot, language, true)}, ${localTime(slot, language)}` : t("Laiką suderinsime telefonu", "We'll agree the time by phone", "Время согласуем по телефону")}
              {service.price > 0 ? ` · ${t("nuo", "from", "от")} ${euro(service.price)}` : ""}
            </p>
          </PublicCard>

          <form
            className="mt-5 grid gap-3"
            onSubmit={(event) => {
              event.preventDefault();
              void submit();
            }}
          >
            <label className="grid gap-1.5">
              <span className="text-[13px] font-medium text-ink-secondary">{t("Vardas", "Name", "Имя")} *</span>
              <input className={inputClass} autoComplete="name" value={form.name} maxLength={80} onChange={(e) => setForm({ ...form, name: e.target.value })} />
            </label>
            <label className="grid gap-1.5">
              <span className="text-[13px] font-medium text-ink-secondary">{t("Telefonas", "Phone", "Телефон")} *</span>
              <input className={inputClass} type="tel" inputMode="tel" autoComplete="tel" placeholder="+370 6…" value={form.phone} maxLength={40} onChange={(e) => setForm({ ...form, phone: e.target.value })} />
            </label>
            <div className="grid grid-cols-[1fr_auto] gap-3">
              <label className="grid gap-1.5">
                <span className="text-[13px] font-medium text-ink-secondary">{t("Automobilis", "Car", "Автомобиль")}</span>
                <input className={inputClass} placeholder="BMW X5" value={form.vehicle} maxLength={80} onChange={(e) => setForm({ ...form, vehicle: e.target.value })} />
              </label>
              <label className="grid w-32 gap-1.5">
                <span className="text-[13px] font-medium text-ink-secondary">{t("Numeris", "Plate", "Номер")}</span>
                <input className={cn(inputClass, "uppercase")} placeholder="ABC123" value={form.plate} maxLength={16} onChange={(e) => setForm({ ...form, plate: e.target.value })} />
              </label>
            </div>
            <label className="grid gap-1.5">
              <span className="text-[13px] font-medium text-ink-secondary">{t("Pastaba", "Note", "Комментарий")}</span>
              <textarea className={cn(inputClass, "min-h-[88px] resize-y")} value={form.note} maxLength={600} onChange={(e) => setForm({ ...form, note: e.target.value })} />
            </label>
            {/* Hidden from people; bots fill it in. */}
            <input tabIndex={-1} autoComplete="off" aria-hidden className="absolute -left-[9999px] h-0 w-0 opacity-0" value={form.website} onChange={(e) => setForm({ ...form, website: e.target.value })} />
            <label className="mt-1 flex items-start gap-3 text-[13px] leading-relaxed text-ink-secondary">
              <input type="checkbox" className="mt-0.5 h-5 w-5 shrink-0 accent-[rgb(241,13,67)]" checked={form.consent} onChange={(e) => setForm({ ...form, consent: e.target.checked })} />
              <span>
                {t("Sutinku, kad studija tvarkytų mano duomenis registracijai.", "I agree that the studio processes my details for this booking.", "Согласен(на) на обработку моих данных для записи.")}{" "}
                <a href="/privacy.html" target="_blank" rel="noreferrer" className="underline hover:text-ink">
                  {t("Privatumo politika", "Privacy policy", "Политика конфиденциальности")}
                </a>
              </span>
            </label>
            {error ? <p className="rounded-control bg-accent/10 px-4 py-3 text-[14px] text-accent">{error}</p> : null}
            <button
              type="submit"
              disabled={sending}
              className="mt-2 flex min-h-14 items-center justify-center rounded-control bg-fill-accent text-[16px] font-semibold text-white transition hover:brightness-110 disabled:opacity-60"
            >
              {sending ? t("Siunčiama…", "Sending…", "Отправка…") : service.bookable ? t("Patvirtinti registraciją", "Confirm booking", "Подтвердить запись") : t("Siųsti užklausą", "Send request", "Отправить заявку")}
            </button>
          </form>
        </div>
      ) : null}

      {step === "done" && result ? <Confirmed result={result} info={info} language={language} name={form.name} /> : null}
    </PublicShell>
  );
}

function Progress({ step }: { step: Step }) {
  const steps: Step[] = ["service", "time", "contact"];
  const index = steps.indexOf(step);
  return (
    <div className="mb-5 flex gap-1.5" aria-hidden>
      {steps.map((item, i) => (
        <span key={item} className={cn("h-1 flex-1 rounded-full transition-colors", i <= index ? "bg-accent" : "bg-elevated")} />
      ))}
    </div>
  );
}

function Confirmed({ result, info, language, name }: { result: BookingResult; info: StudioInfo; language: string; name: string }) {
  const booked = result.kind === "booking" && result.start && result.end;
  const addToCalendar = () => {
    if (!result.start || !result.end) return;
    const blob = new Blob([icsFile(`${result.service} · Unique Motorworks`, result.start, result.end, info.studio.address)], { type: "text/calendar" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = "unique-motorworks.ics";
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
  };
  return (
    <div className="animate-rise pt-4 text-center">
      <span className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-success/15 text-success">
        <Check size={34} strokeWidth={2.5} aria-hidden />
      </span>
      <h1 className="mt-5 text-[28px] font-bold leading-tight">
        {booked ? t("Jūs užregistruoti!", "You're booked!", "Вы записаны!") : t("Užklausa gauta!", "Request received!", "Заявка получена!")}
      </h1>
      <p className="mt-2 text-[15px] text-ink-secondary">
        {booked
          ? t(`Ačiū, ${name.split(" ")[0]}. Laukiame jūsų.`, `Thank you, ${name.split(" ")[0]}. See you soon.`, `Спасибо, ${name.split(" ")[0]}. Ждём вас.`)
          : t("Perskambinsime per darbo valandas ir suderinsime laiką.", "We'll call you back during opening hours to agree the time.", "Перезвоним в рабочее время и согласуем время.")}
      </p>
      <PublicCard className="mt-6 text-left">
        <p className="text-[13px] font-medium uppercase tracking-wide text-ink-tertiary">{t("Paslauga", "Service", "Услуга")}</p>
        <p className="mt-1 text-[17px] font-semibold">{result.service}</p>
        {booked ? (
          <>
            <p className="mt-4 text-[13px] font-medium uppercase tracking-wide text-ink-tertiary">{t("Laikas", "Time", "Время")}</p>
            <p className="mt-1 text-[17px] font-semibold first-letter:uppercase">
              {localDay(result.start!, language, true)}, {localTime(result.start!, language)}
            </p>
          </>
        ) : null}
        <p className="mt-4 text-[13px] font-medium uppercase tracking-wide text-ink-tertiary">{t("Adresas", "Address", "Адрес")}</p>
        <p className="mt-1 text-[15px]">{info.studio.address}</p>
      </PublicCard>
      <div className="mt-5 grid gap-3">
        {booked ? (
          <ActionLink primary onClick={addToCalendar} icon={<CalendarPlus size={18} aria-hidden />}>
            {t("Įsidėti į kalendorių", "Add to calendar", "Добавить в календарь")}
          </ActionLink>
        ) : null}
        <div className="grid grid-cols-2 gap-3">
          <ActionLink href={telHref(info.studio.phone)} icon={<Phone size={18} aria-hidden />}>
            {t("Skambinti", "Call", "Позвонить")}
          </ActionLink>
          <ActionLink href={whatsappHref(info.studio.phone)} external icon={<MessageCircle size={18} aria-hidden />}>
            WhatsApp
          </ActionLink>
        </div>
      </div>
    </div>
  );
}
