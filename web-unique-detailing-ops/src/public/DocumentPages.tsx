import { CheckCircle2, Download, Gift, Repeat, ShieldCheck, XCircle } from "lucide-react";
import { useEffect, useState, type ReactNode } from "react";
import { useParams } from "react-router-dom";

import { BrandMark } from "@/components/brand";
import { PairingQR } from "@/components/PairingQR";
import { L10n } from "@/lib/domain";
import { cn } from "@/lib/utils";

import { euro, loadLink, localDate, PublicError, type CertificateLink, type GiftLink, type PublicLink } from "./api";
import { ActionLink, PublicMessage, PublicShell, PublicSpinner, t, usePublicPage } from "./PublicShell";

function useLink<K extends PublicLink["kind"]>(kind: K) {
  const { token = "" } = useParams();
  const [link, setLink] = useState<Extract<PublicLink, { kind: K }> | null>(null);
  const [failure, setFailure] = useState<number | null>(null);
  useEffect(() => {
    loadLink(token)
      .then((loaded) => (loaded.kind === kind ? setLink(loaded as Extract<PublicLink, { kind: K }>) : setFailure(404)))
      .catch((error) => setFailure(error instanceof PublicError ? error.status : 0));
  }, [token, kind]);
  return { link, failure };
}

function Missing({ failure }: { failure: number }) {
  return (
    <PublicShell>
      <PublicMessage
        title={
          failure === 410
            ? t("Šis dokumentas nebegalioja", "This document is no longer valid", "Этот документ больше не действителен")
            : t("Dokumentas nerastas", "Document not found", "Документ не найден")
        }
        detail={t("Jei manote, kad tai klaida, susisiekite su studija.", "If you think this is a mistake, contact the studio.", "Если это ошибка, свяжитесь со студией.")}
      />
    </PublicShell>
  );
}

/** A printed sheet: dark on screen, white on paper (Save as PDF from the print dialog). */
function Sheet({ children }: { children: ReactNode }) {
  return (
    <div className="certificate-sheet relative overflow-hidden rounded-[20px] border border-divider bg-surface p-6 sm:p-10 print:rounded-none print:border-0 print:p-0">
      <div aria-hidden className="pointer-events-none absolute -right-24 -top-24 h-72 w-72 rounded-full bg-accent/15 blur-3xl print:hidden" />
      <div aria-hidden className="pointer-events-none absolute inset-3 rounded-[14px] border border-accent/25 print:inset-0 print:border-[#c60a37]/40" />
      <div className="relative">{children}</div>
    </div>
  );
}

function Field({ label, value, mono = false }: { label: string; value: string; mono?: boolean }) {
  if (!value) return null;
  return (
    <div>
      <p className="text-[11px] font-semibold uppercase tracking-[0.12em] text-ink-tertiary">{label}</p>
      <p className={cn("mt-1 text-[17px] font-semibold", mono && "font-mono tracking-wider")}>{value}</p>
    </div>
  );
}

const productTitle = (link: CertificateLink) => {
  const lang = L10n.language;
  return link.productTitle?.[lang as "lt" | "en" | "ru"] ?? link.productTitle?.lt ?? link.product;
};

export function CertificatePage() {
  const { link, failure } = useLink("certificate");
  const language = usePublicPage(link ? `${t("Garantijos sertifikatas", "Warranty certificate", "Гарантийный сертификат")} ${link.number}` : "");
  if (failure !== null) return <Missing failure={failure} />;
  if (!link) {
    return (
      <PublicShell>
        <PublicSpinner />
      </PublicShell>
    );
  }
  const valid = Date.parse(link.validUntil) > Date.now();
  return (
    <PublicShell studio={link.studio}>
      <Validity valid={valid} until={localDate(link.validUntil, language)} />
      <Sheet>
        <div className="flex items-start justify-between gap-4">
          <BrandMark size="xl" />
          <ShieldCheck className="text-accent" size={40} aria-hidden />
        </div>
        <p className="mt-8 text-[12px] font-semibold uppercase tracking-[0.2em] text-accent">{t("Garantijos sertifikatas", "Warranty certificate", "Гарантийный сертификат")}</p>
        <h1 className="mt-2 text-[30px] font-bold leading-tight tracking-tight sm:text-[36px]">{productTitle(link)}</h1>
        <p className="mt-1 font-mono text-[15px] tracking-wider text-ink-secondary">№ {link.number}</p>

        <div className="mt-8 grid grid-cols-2 gap-x-6 gap-y-5">
          <Field label={t("Automobilis", "Vehicle", "Автомобиль")} value={link.vehicle} />
          <Field label={t("Valstybinis numeris", "Plate", "Госномер")} value={link.plate} mono />
          <Field label={t("Savininkas", "Owner", "Владелец")} value={link.client} />
          <Field label={t("Garantija", "Warranty", "Гарантия")} value={t(`${link.years} m.`, `${link.years} ${link.years === 1 ? "year" : "years"}`, `${link.years} ${link.years === 1 ? "год" : link.years < 5 ? "года" : "лет"}`)} />
          <Field label={t("Išduota", "Issued", "Выдан")} value={localDate(link.issuedAt, language)} />
          <Field label={t("Galioja iki", "Valid until", "Действует до")} value={localDate(link.validUntil, language)} />
        </div>

        <div className="mt-8 rounded-control bg-elevated/70 p-4 text-[13px] leading-relaxed text-ink-secondary print:bg-transparent print:p-0">
          <p className="font-semibold text-ink">{t("Garantijos sąlygos", "Warranty terms", "Условия гарантии")}</p>
          <p className="mt-1">
            {link.care ||
              t(
                "Garantija galioja, jei automobilis plaunamas rankiniu būdu pH neutraliomis priemonėmis ir kasmet atvykstama į nemokamą patikrą studijoje. Garantija netaikoma mechaniniams pažeidimams, eismo įvykiams ir netinkamai priežiūrai.",
                "Valid when the car is hand-washed with pH-neutral products and inspected free of charge at the studio once a year. Not covered: mechanical damage, accidents and improper care.",
                "Гарантия действует при ручной мойке pH-нейтральными средствами и ежегодном бесплатном осмотре в студии. Не покрывает механические повреждения, ДТП и неправильный уход.",
              )}
          </p>
        </div>

        <div className="mt-8 flex items-end justify-between gap-6">
          <div className="text-[12px] leading-relaxed text-ink-tertiary">
            <p className="font-semibold text-ink-secondary">{link.studio.name}</p>
            <p>{link.studio.address}</p>
            <p>
              {link.studio.phone} · {link.studio.website}
            </p>
          </div>
          <div className="w-[104px] shrink-0 text-center">
            <PairingQR text={window.location.href} size={96} />
            <p className="mt-1 text-[10px] text-ink-tertiary">{t("Patikrinti", "Verify", "Проверить")}</p>
          </div>
        </div>
      </Sheet>
      <div className="mt-5 grid gap-3 sm:grid-cols-2">
        <ActionLink primary onClick={() => window.print()} icon={<Download size={18} aria-hidden />}>
          {t("Atsisiųsti PDF", "Download PDF", "Скачать PDF")}
        </ActionLink>
        <ActionLink href="/book">{t("Registruotis patikrai", "Book an inspection", "Записаться на осмотр")}</ActionLink>
      </div>
    </PublicShell>
  );
}

function Validity({ valid, until }: { valid: boolean; until: string }) {
  return (
    <div
      className={cn(
        "mb-4 flex items-center gap-2 rounded-control px-4 py-3 text-[14px] font-semibold print:hidden",
        valid ? "bg-success/12 text-success" : "bg-accent/10 text-accent",
      )}
    >
      {valid ? <CheckCircle2 size={18} aria-hidden /> : <XCircle size={18} aria-hidden />}
      {valid ? t(`Galioja iki ${until}`, `Valid until ${until}`, `Действует до ${until}`) : t(`Galiojo iki ${until}`, `Expired on ${until}`, `Истёк ${until}`)}
    </div>
  );
}

export function GiftPage() {
  const { link, failure } = useLink("gift");
  const language = usePublicPage(t("Dovanų kuponas", "Gift card", "Подарочный сертификат"));
  if (failure !== null) return <Missing failure={failure} />;
  if (!link) {
    return (
      <PublicShell>
        <PublicSpinner />
      </PublicShell>
    );
  }
  const valid = Date.parse(link.validUntil) > Date.now() && link.balance > 0;
  return (
    <PublicShell studio={link.studio}>
      <Validity valid={valid} until={localDate(link.validUntil, language)} />
      <Sheet>
        <div className="flex items-start justify-between gap-4">
          <BrandMark size="xl" />
          <Gift className="text-accent" size={38} aria-hidden />
        </div>
        <p className="mt-8 text-[12px] font-semibold uppercase tracking-[0.2em] text-accent">{t("Dovanų kuponas", "Gift card", "Подарочный сертификат")}</p>
        <p className="mt-3 text-[56px] font-bold leading-none tracking-tight tabular-nums">{euro(link.amount)}</p>
        {link.balance !== link.amount ? (
          <p className="mt-2 text-[15px] text-ink-secondary">
            {t("Likutis", "Balance", "Остаток")}: <span className="font-semibold text-ink">{euro(link.balance)}</span>
          </p>
        ) : null}
        {link.recipient ? <p className="mt-6 text-[20px] font-semibold">{t(`Skirta: ${link.recipient}`, `For ${link.recipient}`, `Для: ${link.recipient}`)}</p> : null}
        {link.message ? <p className="mt-2 text-[16px] italic text-ink-secondary">“{link.message}”</p> : null}
        <div className="mt-8 flex items-end justify-between gap-6">
          <div className="space-y-4">
            <Field label={t("Kodas", "Code", "Код")} value={link.code} mono />
            <Field label={t("Galioja iki", "Valid until", "Действует до")} value={localDate(link.validUntil, language)} />
          </div>
          <div className="w-[104px] shrink-0 text-center">
            <PairingQR text={window.location.href} size={96} />
          </div>
        </div>
        <p className="mt-8 text-[12px] leading-relaxed text-ink-tertiary">
          {t(
            "Kuponą galima panaudoti bet kuriai studijos paslaugai. Parodykite jį atvykę arba nurodykite kodą registruodamiesi.",
            "Use it for any studio service. Show it on arrival or mention the code when booking.",
            "Можно использовать для любой услуги студии. Покажите при визите или назовите код при записи.",
          )}{" "}
          {link.studio.name} · {link.studio.address} · {link.studio.phone}
        </p>
      </Sheet>
      <div className="mt-5 grid gap-3 sm:grid-cols-2">
        <ActionLink primary onClick={() => window.print()} icon={<Download size={18} aria-hidden />}>
          {t("Atsisiųsti PDF", "Download PDF", "Скачать PDF")}
        </ActionLink>
        <ActionLink href="/book">{t("Registruotis", "Book now", "Записаться")}</ActionLink>
      </div>
    </PublicShell>
  );
}

/** A prepaid package: visits left as dots, the code and a QR to show at the desk. */
export function PackagePage() {
  const { link, failure } = useLink("package");
  const language = usePublicPage(link ? link.title : t("Abonementas", "Package", "Абонемент"));
  if (failure !== null) return <Missing failure={failure} />;
  if (!link) {
    return (
      <PublicShell>
        <PublicSpinner />
      </PublicShell>
    );
  }
  const valid = Date.parse(link.validUntil) > Date.now() && link.remaining > 0;
  return (
    <PublicShell studio={link.studio}>
      <Validity valid={valid} until={localDate(link.validUntil, language)} />
      <Sheet>
        <div className="flex items-start justify-between gap-4">
          <BrandMark size="xl" />
          <Repeat className="text-accent" size={36} aria-hidden />
        </div>
        <p className="mt-8 text-[12px] font-semibold uppercase tracking-[0.2em] text-accent">{t("Abonementas", "Package", "Абонемент")}</p>
        <h1 className="mt-2 text-[28px] font-bold leading-tight tracking-tight sm:text-[34px]">{link.title}</h1>
        {link.client ? <p className="mt-1 text-[16px] text-ink-secondary">{link.client}</p> : null}
        <div className="mt-7">
          <p className="text-[40px] font-bold leading-none tabular-nums">
            {link.remaining}
            <span className="text-[20px] font-semibold text-ink-secondary"> / {link.visits}</span>
          </p>
          <p className="mt-1 text-[14px] text-ink-secondary">{t("liko vizitų", "visits left", "визитов осталось")}</p>
          <div className="mt-4 flex flex-wrap gap-2" aria-hidden>
            {Array.from({ length: link.visits }).map((_, i) => (
              <span key={i} className={cn("h-4 w-4 rounded-full border-2", i < link.visits - link.remaining ? "border-ink-tertiary bg-ink-tertiary/40" : "border-accent bg-accent")} />
            ))}
          </div>
        </div>
        <div className="mt-8 flex items-end justify-between gap-6">
          <div className="space-y-4">
            <Field label={t("Kodas", "Code", "Код")} value={link.code} mono />
            <Field label={t("Galioja iki", "Valid until", "Действует до")} value={localDate(link.validUntil, language)} />
          </div>
          <div className="w-[104px] shrink-0 text-center">
            <PairingQR text={window.location.href} size={96} />
          </div>
        </div>
        <p className="mt-8 text-[12px] leading-relaxed text-ink-tertiary">
          {t("Parodykite šį puslapį atvykę — vizitą pažymėsime.", "Show this page when you arrive — we'll mark the visit.", "Покажите эту страницу при визите — мы отметим посещение.")}{" "}
          {link.studio.name} · {link.studio.address} · {link.studio.phone}
        </p>
      </Sheet>
      <div className="mt-5 grid gap-3 sm:grid-cols-2">
        <ActionLink href="/book" primary>
          {t("Registruotis vizitui", "Book a visit", "Записаться на визит")}
        </ActionLink>
        <ActionLink onClick={() => window.print()} icon={<Download size={18} aria-hidden />}>
          {t("Atsisiųsti PDF", "Download PDF", "Скачать PDF")}
        </ActionLink>
      </div>
    </PublicShell>
  );
}
