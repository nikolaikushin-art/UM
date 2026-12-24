import { ArrowRight, CalendarCheck, Clock, Gift, MapPin, MessageCircle, Phone, ShieldCheck, Sparkles } from "lucide-react";
import { useEffect, useState } from "react";
import { Link } from "react-router-dom";

import { BrandMark } from "@/components/brand";

import { durationLabel, euro, loadStudio, mapsHref, telHref, whatsappHref, type StudioInfo } from "./api";
import { ActionLink, PublicCard, PublicShell, PublicSpinner, t, usePublicPage } from "./PublicShell";

const DAY_NAMES = (): string[] => [
  t("Sekmadienis", "Sunday", "Воскресенье"),
  t("Pirmadienis", "Monday", "Понедельник"),
  t("Antradienis", "Tuesday", "Вторник"),
  t("Trečiadienis", "Wednesday", "Среда"),
  t("Ketvirtadienis", "Thursday", "Четверг"),
  t("Penktadienis", "Friday", "Пятница"),
  t("Šeštadienis", "Saturday", "Суббота"),
];

/** The studio's card on the web: what it does, what it costs, when it's open, one tap to book. */
export default function StudioPage() {
  usePublicPage("");
  const [info, setInfo] = useState<StudioInfo | null>(null);
  const [failed, setFailed] = useState(false);
  useEffect(() => {
    loadStudio().then(setInfo).catch(() => setFailed(true));
  }, []);

  if (!info && !failed) {
    return (
      <PublicShell wide>
        <PublicSpinner />
      </PublicShell>
    );
  }
  const studio = info?.studio ?? { name: "Unique Motorworks", phone: "+370 616 72999", email: "labas@uniquemotorworks.lt", address: "Priestočio g. 9, LT-92228 Klaipėda", website: "uniquemotorworks.lt" };
  const services = info?.services ?? [];
  const order = [1, 2, 3, 4, 5, 6, 0];

  return (
    <PublicShell studio={studio} wide>
      <section className="animate-rise pb-6 pt-8 text-center sm:pt-14">
        <div className="flex justify-center">
          <BrandMark size="lg" />
        </div>
        <h1 className="mx-auto mt-8 max-w-2xl text-[32px] font-bold leading-[1.1] tracking-tight sm:text-[48px]">
          {t("Automobilio priežiūra, kuri matosi.", "Car care you can see.", "Уход за автомобилем, который видно.")}
        </h1>
        <p className="mx-auto mt-4 max-w-xl text-[16px] text-ink-secondary sm:text-[18px]">
          {t(
            "Detailingas, keraminės dangos, PPF plėvelė ir spalvos keitimas Klaipėdoje. Kiekvienas darbas — su nuotraukomis ir garantija.",
            "Detailing, ceramic coatings, PPF and colour change in Klaipėda. Every job comes with photos and a warranty.",
            "Детейлинг, керамика, PPF и смена цвета в Клайпеде. Каждая работа — с фотоотчётом и гарантией.",
          )}
        </p>
        <div className="mx-auto mt-8 grid max-w-md gap-3 sm:grid-cols-2">
          <ActionLink href="/book" primary icon={<CalendarCheck size={18} aria-hidden />}>
            {t("Registruotis internetu", "Book online", "Записаться онлайн")}
          </ActionLink>
          <ActionLink href={telHref(studio.phone)} icon={<Phone size={18} aria-hidden />}>
            {studio.phone}
          </ActionLink>
        </div>
      </section>

      <section className="mt-10 grid gap-3 sm:grid-cols-3">
        {[
          { icon: <Sparkles size={22} aria-hidden />, title: t("Foto ataskaita", "Photo report", "Фотоотчёт"), text: t("Po darbo gausite nuorodą su nuotraukomis prieš ir po.", "After the job you get a link with before-and-after photos.", "После работы — ссылка с фото до и после.") },
          { icon: <ShieldCheck size={22} aria-hidden />, title: t("Garantijos sertifikatas", "Warranty certificate", "Гарантийный сертификат"), text: t("Dangoms ir plėvelėms — sertifikatas su patikros QR kodu.", "Coatings and films come with a certificate you can verify by QR.", "На покрытия и плёнки — сертификат с QR-проверкой.") },
          { icon: <Gift size={22} aria-hidden />, title: t("Dovanų kuponai", "Gift cards", "Подарочные сертификаты"), text: t("Puiki dovana automobilio mylėtojui. Paklauskite studijoje.", "A great present for a car lover. Ask at the studio.", "Отличный подарок автолюбителю. Спросите в студии.") },
        ].map((item) => (
          <PublicCard key={item.title} className="!p-5">
            <span className="flex h-10 w-10 items-center justify-center rounded-full bg-accent/12 text-accent">{item.icon}</span>
            <h2 className="mt-3 text-[17px] font-semibold">{item.title}</h2>
            <p className="mt-1 text-[14px] text-ink-secondary">{item.text}</p>
          </PublicCard>
        ))}
      </section>

      {services.length ? (
        <section className="mt-14">
          <div className="flex items-end justify-between gap-3">
            <h2 className="text-[24px] font-bold tracking-tight sm:text-[28px]">{t("Paslaugos ir kainos", "Services and prices", "Услуги и цены")}</h2>
            <Link to="/book" className="hidden items-center gap-1 text-[14px] font-semibold text-accent sm:inline-flex">
              {t("Registruotis", "Book", "Записаться")} <ArrowRight size={16} aria-hidden />
            </Link>
          </div>
          <ul className="mt-5 grid gap-2 sm:grid-cols-2">
            {services.map((item) => (
              <li key={item.id}>
                <Link
                  to={`/book?service=${encodeURIComponent(item.id)}`}
                  className="flex h-full items-center gap-4 rounded-card border border-divider/70 bg-surface p-4 transition hover:border-accent/60"
                >
                  <div className="min-w-0 flex-1">
                    <p className="text-[15px] font-semibold leading-snug">{item.name}</p>
                    <p className="mt-1 inline-flex items-center gap-1 text-[13px] text-ink-secondary">
                      <Clock size={13} aria-hidden /> {durationLabel(item.hours, t)}
                    </p>
                  </div>
                  <span className="shrink-0 text-[15px] font-bold">
                    {item.price > 0 ? `${t("nuo", "from", "от")} ${euro(item.price)}` : <span className="text-[13px] font-medium text-ink-secondary">{t("Pagal užklausą", "On request", "По запросу")}</span>}
                  </span>
                </Link>
              </li>
            ))}
          </ul>
        </section>
      ) : null}

      <section className="mt-14 grid gap-3 sm:grid-cols-2">
        <PublicCard>
          <h2 className="text-[17px] font-semibold">{t("Darbo laikas", "Opening hours", "Часы работы")}</h2>
          <ul className="mt-3 grid gap-1.5 text-[14px]">
            {order.map((day) => {
              const hours = info?.booking.hours[String(day)];
              return (
                <li key={day} className="flex justify-between gap-3">
                  <span className="text-ink-secondary">{DAY_NAMES()[day]}</span>
                  <span className="font-medium tabular-nums">{hours ? `${hours[0]}–${hours[1]}` : t("Nedirbame", "Closed", "Выходной")}</span>
                </li>
              );
            })}
          </ul>
        </PublicCard>
        <PublicCard>
          <h2 className="text-[17px] font-semibold">{t("Kontaktai", "Contacts", "Контакты")}</h2>
          <div className="mt-3 grid gap-3">
            <ActionLink href={mapsHref(studio.address)} external icon={<MapPin size={18} aria-hidden />}>
              {studio.address}
            </ActionLink>
            <div className="grid grid-cols-2 gap-3">
              <ActionLink href={telHref(studio.phone)} icon={<Phone size={18} aria-hidden />}>
                {t("Skambinti", "Call", "Позвонить")}
              </ActionLink>
              <ActionLink href={whatsappHref(studio.phone)} external icon={<MessageCircle size={18} aria-hidden />}>
                WhatsApp
              </ActionLink>
            </div>
            <a href={`mailto:${studio.email}`} className="text-center text-[14px] text-ink-secondary hover:text-ink">
              {studio.email}
            </a>
          </div>
        </PublicCard>
      </section>

      <div className="sticky bottom-4 mt-10 sm:hidden">
        <ActionLink href="/book" primary icon={<CalendarCheck size={18} aria-hidden />}>
          {t("Registruotis internetu", "Book online", "Записаться онлайн")}
        </ActionLink>
      </div>
    </PublicShell>
  );
}
