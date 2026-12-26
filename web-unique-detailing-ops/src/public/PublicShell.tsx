import { MapPin, Phone } from "lucide-react";
import { useEffect, type ReactNode } from "react";
import { Link } from "react-router-dom";

import { BrandMark, LanguageSwitcher } from "@/components/brand";
import { L10n } from "@/lib/domain";
import { useStore } from "@/lib/store";
import { cn } from "@/lib/utils";

import { mapsHref, telHref, type StudioCard } from "./api";

export const t = (lt: string, en: string, ru: string) => L10n.t(lt, en, ru);

/** Re-render on language change and keep the page title in step. */
export function usePublicPage(title: string) {
  const store = useStore();
  useEffect(() => {
    document.title = title ? `${title} · Unique Motorworks` : "Unique Motorworks";
  }, [title, store.settings.language]);
  return store.settings.language;
}

/**
 * Frame of every page a client sees: the studio's mark, the language switch and
 * the contacts. Always dark, like the studio itself; prints on white.
 */
export function PublicShell({
  children,
  studio,
  wide = false,
  hideBook = false,
}: {
  children: ReactNode;
  studio?: StudioCard | null;
  wide?: boolean;
  hideBook?: boolean;
}) {
  useEffect(() => {
    const root = document.documentElement;
    const previous = root.getAttribute("data-theme");
    root.setAttribute("data-theme", "dark");
    return () => {
      if (previous) root.setAttribute("data-theme", previous);
    };
  }, []);

  return (
    <div className="public-page min-h-[100dvh] bg-canvas text-ink">
      <div aria-hidden className="pointer-events-none fixed inset-x-0 top-0 h-[420px] bg-[radial-gradient(ellipse_at_top,rgba(241,13,67,0.16),transparent_65%)] print:hidden" />
      <header className="relative z-10 mx-auto flex max-w-5xl items-center justify-between gap-3 px-5 pt-5 print:hidden">
        <Link to="/studio" aria-label="Unique Motorworks">
          <BrandMark size="md" />
        </Link>
        <div className="flex items-center gap-3">
          {!hideBook ? (
            <Link
              to="/book"
              className="hidden rounded-full bg-fill-accent px-4 py-2 text-[13px] font-semibold text-white transition hover:brightness-110 sm:inline-flex"
            >
              {t("Registruotis", "Book now", "Записаться")}
            </Link>
          ) : null}
          <LanguageSwitcher compact />
        </div>
      </header>

      <main className={cn("relative z-10 mx-auto px-5 pb-16 pt-6", wide ? "max-w-5xl" : "max-w-2xl")}>{children}</main>

      <footer className="relative z-10 border-t border-divider/70 print:hidden">
        <div className="mx-auto flex max-w-5xl flex-col gap-3 px-5 py-8 text-[13px] text-ink-secondary sm:flex-row sm:items-center sm:justify-between">
          <div className="space-y-1">
            <p className="font-semibold text-ink">{studio?.name ?? "Unique Motorworks"}</p>
            {studio ? (
              <a href={mapsHref(studio.address)} target="_blank" rel="noreferrer" className="flex items-center gap-1.5 hover:text-ink">
                <MapPin size={14} aria-hidden /> {studio.address}
              </a>
            ) : null}
          </div>
          <div className="flex flex-wrap items-center gap-4">
            {studio ? (
              <a href={telHref(studio.phone)} className="flex items-center gap-1.5 hover:text-ink">
                <Phone size={14} aria-hidden /> {studio.phone}
              </a>
            ) : null}
            <a href="/privacy.html" className="hover:text-ink">
              {t("Privatumo politika", "Privacy policy", "Политика конфиденциальности")}
            </a>
          </div>
        </div>
      </footer>
    </div>
  );
}

export function PublicCard({ children, className }: { children: ReactNode; className?: string }) {
  return <section className={cn("rounded-card border border-divider/70 bg-surface p-5 sm:p-6", className)}>{children}</section>;
}

export function PublicSpinner() {
  return (
    <div className="flex justify-center py-20" role="status" aria-label="…">
      <span className="h-8 w-8 animate-spin rounded-full border-2 border-accent border-t-transparent" />
    </div>
  );
}

export function PublicMessage({ title, detail }: { title: string; detail?: string }) {
  return (
    <PublicCard className="mt-10 text-center">
      <h1 className="text-[22px] font-bold">{title}</h1>
      {detail ? <p className="mt-2 text-[15px] text-ink-secondary">{detail}</p> : null}
      <Link to="/studio" className="mt-6 inline-flex rounded-full bg-fill-accent px-5 py-2.5 text-[14px] font-semibold text-white">
        Unique Motorworks
      </Link>
    </PublicCard>
  );
}

export function ActionLink({
  href,
  children,
  primary = false,
  icon,
  external = false,
  onClick,
}: {
  href?: string;
  children: ReactNode;
  primary?: boolean;
  icon?: ReactNode;
  external?: boolean;
  onClick?: () => void;
}) {
  const className = cn(
    "inline-flex min-h-12 w-full items-center justify-center gap-2 rounded-control px-5 text-[15px] font-semibold transition print:hidden",
    primary ? "bg-fill-accent text-white hover:brightness-110" : "border border-divider bg-elevated text-ink hover:bg-elevated/70",
  );
  if (!href) {
    return (
      <button type="button" onClick={onClick} className={className}>
        {icon}
        {children}
      </button>
    );
  }
  if (href.startsWith("/")) {
    return (
      <Link to={href} className={className} onClick={onClick}>
        {icon}
        {children}
      </Link>
    );
  }
  return (
    <a href={href} className={className} onClick={onClick} {...(external ? { target: "_blank", rel: "noreferrer" } : {})}>
      {icon}
      {children}
    </a>
  );
}
