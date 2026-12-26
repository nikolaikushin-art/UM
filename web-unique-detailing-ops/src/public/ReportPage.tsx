import { CalendarPlus, Check, Phone, Share2, Star, X } from "lucide-react";
import { useCallback, useEffect, useRef, useState } from "react";
import { useParams } from "react-router-dom";

import { cn } from "@/lib/utils";

import { loadLink, localDate, PublicError, telHref, type ReportLink, type ReportPhoto } from "./api";
import { ActionLink, PublicCard, PublicMessage, PublicShell, PublicSpinner, t, usePublicPage } from "./PublicShell";

/** The page a client gets after the car is handed over: before / after, the work done, what next. */
export default function ReportPage() {
  const { token = "" } = useParams();
  const [report, setReport] = useState<ReportLink | null>(null);
  const [failure, setFailure] = useState<number | null>(null);
  const [open, setOpen] = useState<ReportPhoto | null>(null);
  const language = usePublicPage(report ? `${report.vehicle}` : t("Darbų ataskaita", "Work report", "Отчёт о работе"));

  useEffect(() => {
    loadLink(token)
      .then((link) => (link.kind === "report" ? setReport(link) : setFailure(404)))
      .catch((error) => setFailure(error instanceof PublicError ? error.status : 0));
  }, [token]);

  if (failure !== null) {
    return (
      <PublicShell>
        <PublicMessage
          title={failure === 410 ? t("Ši nuoroda nebegalioja", "This link is no longer active", "Ссылка больше не действует") : t("Ataskaita nerasta", "Report not found", "Отчёт не найден")}
          detail={failure === 0 ? t("Patikrinkite interneto ryšį.", "Check your internet connection.", "Проверьте подключение к интернету.") : undefined}
        />
      </PublicShell>
    );
  }
  if (!report) {
    return (
      <PublicShell>
        <PublicSpinner />
      </PublicShell>
    );
  }

  const before = report.photos.filter((photo) => photo.stage === "before");
  const after = report.photos.filter((photo) => photo.stage === "after");
  const pair = before.length && after.length ? { before: before[0], after: after[after.length - 1] } : null;

  const share = async () => {
    const data = { title: `${report.vehicle} · Unique Motorworks`, url: window.location.href };
    try {
      if (navigator.share) await navigator.share(data);
      else await navigator.clipboard.writeText(window.location.href);
    } catch {
      /* the person closed the share sheet */
    }
  };

  return (
    <PublicShell studio={report.studio}>
      <div className="animate-rise">
        <p className="text-[13px] font-semibold uppercase tracking-[0.14em] text-accent">{t("Darbų ataskaita", "Work report", "Отчёт о работе")}</p>
        <h1 className="mt-2 text-[30px] font-bold leading-tight tracking-tight sm:text-[38px]">{report.vehicle}</h1>
        <p className="mt-2 flex flex-wrap items-center gap-x-3 gap-y-1 text-[15px] text-ink-secondary">
          {report.plate ? <span className="rounded-md border border-divider px-2 py-0.5 font-mono text-[13px] font-semibold tracking-wider text-ink">{report.plate}</span> : null}
          <span>{report.service}</span>
          {report.date ? <span>{localDate(report.date, language)}</span> : null}
        </p>
        {report.client ? (
          <p className="mt-4 text-[16px]">
            {t(`${report.client}, ačiū, kad patikėjote mums savo automobilį.`, `${report.client}, thank you for trusting us with your car.`, `${report.client}, спасибо, что доверили нам свой автомобиль.`)}
          </p>
        ) : null}
      </div>

      {pair ? (
        <section className="mt-7">
          <h2 className="mb-3 text-[13px] font-semibold uppercase tracking-wide text-ink-tertiary">{t("Prieš ir po", "Before and after", "До и после")}</h2>
          <BeforeAfter before={pair.before.data} after={pair.after.data} />
        </section>
      ) : null}

      {report.photos.length ? (
        <section className="mt-7">
          <h2 className="mb-3 text-[13px] font-semibold uppercase tracking-wide text-ink-tertiary">
            {t("Nuotraukos", "Photos", "Фото")} · {report.photos.length}
          </h2>
          <div className="grid grid-cols-2 gap-2 sm:grid-cols-3">
            {report.photos.map((photo, index) => (
              <button key={index} type="button" onClick={() => setOpen(photo)} className="group relative aspect-[4/3] overflow-hidden rounded-control bg-elevated">
                <img src={photo.data} alt="" loading="lazy" className="h-full w-full object-cover transition duration-300 group-hover:scale-[1.03]" />
                <span
                  className={cn(
                    "absolute left-2 top-2 rounded-full px-2 py-0.5 text-[11px] font-semibold uppercase tracking-wide",
                    photo.stage === "after" ? "bg-fill-success text-white" : "bg-black/60 text-white",
                  )}
                >
                  {photo.stage === "after" ? t("Po", "After", "После") : t("Prieš", "Before", "До")}
                </span>
              </button>
            ))}
          </div>
        </section>
      ) : null}

      {report.steps.length ? (
        <PublicCard className="mt-7">
          <h2 className="text-[17px] font-semibold">{t("Kas atlikta", "What we did", "Что сделано")}</h2>
          <ul className="mt-3 grid gap-2.5">
            {report.steps.map((step, index) => (
              <li key={index} className="flex items-start gap-3 text-[15px]">
                <span className="mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-success/15 text-success">
                  <Check size={13} strokeWidth={3} aria-hidden />
                </span>
                {step}
              </li>
            ))}
          </ul>
          {report.note ? <p className="mt-4 border-t border-divider pt-4 text-[14px] text-ink-secondary">{report.note}</p> : null}
        </PublicCard>
      ) : null}

      <PublicCard className="mt-7 text-center">
        <div className="flex justify-center gap-1 text-warning" aria-hidden>
          {Array.from({ length: 5 }).map((_, i) => (
            <Star key={i} size={22} fill="currentColor" />
          ))}
        </div>
        <h2 className="mt-3 text-[19px] font-bold">{t("Ar esate patenkinti?", "Happy with the result?", "Довольны результатом?")}</h2>
        <p className="mt-1 text-[14px] text-ink-secondary">
          {t("Jūsų atsiliepimas Google padeda kitiems mus rasti. Tai užtrunka 30 sekundžių.", "A Google review helps others find us. It takes 30 seconds.", "Отзыв в Google помогает другим нас найти. Это 30 секунд.")}
        </p>
        <div className="mt-4 grid gap-3">
          <ActionLink href={report.reviewUrl} external primary icon={<Star size={18} aria-hidden />}>
            {t("Palikti atsiliepimą", "Leave a review", "Оставить отзыв")}
          </ActionLink>
          <div className="grid gap-3 sm:grid-cols-2">
            <ActionLink href="/book" icon={<CalendarPlus size={18} aria-hidden />}>
              {t("Registruotis vėl", "Book again", "Записаться снова")}
            </ActionLink>
            <ActionLink onClick={share} icon={<Share2 size={18} aria-hidden />}>
              {t("Dalintis", "Share", "Поделиться")}
            </ActionLink>
          </div>
          <ActionLink href={telHref(report.studio.phone)} icon={<Phone size={18} aria-hidden />}>
            {report.studio.phone}
          </ActionLink>
        </div>
      </PublicCard>

      {open ? <Lightbox photo={open} onClose={() => setOpen(null)} /> : null}
    </PublicShell>
  );
}

/** Drag (or tap) to reveal: the "after" photo over the "before" one. */
function BeforeAfter({ before, after }: { before: string; after: string }) {
  const [split, setSplit] = useState(50);
  const box = useRef<HTMLDivElement>(null);
  const move = useCallback((clientX: number) => {
    const rect = box.current?.getBoundingClientRect();
    if (!rect) return;
    setSplit(Math.min(100, Math.max(0, ((clientX - rect.left) / rect.width) * 100)));
  }, []);
  return (
    <div
      ref={box}
      className="relative aspect-[4/3] touch-pan-y select-none overflow-hidden rounded-card bg-elevated"
      onPointerDown={(e) => {
        (e.target as HTMLElement).setPointerCapture?.(e.pointerId);
        move(e.clientX);
      }}
      onPointerMove={(e) => e.buttons && move(e.clientX)}
    >
      <img src={before} alt={t("Prieš", "Before", "До")} className="absolute inset-0 h-full w-full object-cover" draggable={false} />
      <div className="absolute inset-0" style={{ clipPath: `inset(0 0 0 ${split}%)` }}>
        <img src={after} alt={t("Po", "After", "После")} className="h-full w-full object-cover" draggable={false} />
      </div>
      <div className="absolute inset-y-0 w-0.5 bg-white shadow-[0_0_12px_rgba(0,0,0,0.6)]" style={{ left: `${split}%` }}>
        <span className="absolute left-1/2 top-1/2 flex h-10 w-10 -translate-x-1/2 -translate-y-1/2 items-center justify-center rounded-full bg-white text-[15px] font-bold text-black shadow-lg">
          ⇆
        </span>
      </div>
      <span className="absolute left-3 top-3 rounded-full bg-black/60 px-2.5 py-1 text-[11px] font-semibold uppercase tracking-wide text-white">{t("Prieš", "Before", "До")}</span>
      <span className="absolute right-3 top-3 rounded-full bg-fill-success px-2.5 py-1 text-[11px] font-semibold uppercase tracking-wide text-white">{t("Po", "After", "После")}</span>
      <input
        type="range"
        min={0}
        max={100}
        value={split}
        onChange={(e) => setSplit(Number(e.target.value))}
        aria-label={t("Prieš / po", "Before / after", "До / после")}
        className="absolute inset-x-0 bottom-0 h-8 w-full cursor-ew-resize opacity-0"
      />
    </div>
  );
}

function Lightbox({ photo, onClose }: { photo: ReportPhoto; onClose: () => void }) {
  useEffect(() => {
    const key = (e: KeyboardEvent) => e.key === "Escape" && onClose();
    window.addEventListener("keydown", key);
    return () => window.removeEventListener("keydown", key);
  }, [onClose]);
  return (
    <div role="dialog" aria-modal className="fixed inset-0 z-50 flex items-center justify-center bg-black/90 p-4" onClick={onClose}>
      <button type="button" aria-label={t("Uždaryti", "Close", "Закрыть")} className="absolute right-4 top-4 rounded-full bg-white/10 p-2 text-white" onClick={onClose}>
        <X size={22} />
      </button>
      <img src={photo.data} alt="" className="max-h-full max-w-full rounded-control object-contain" />
    </div>
  );
}
