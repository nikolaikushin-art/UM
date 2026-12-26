import {
  AlertTriangle,
  Car,
  CheckCircle2,
  ChevronRight,
  type LucideIcon,
} from "lucide-react";
import { type ReactNode } from "react";

import { cn } from "@/lib/utils";
import { APP_LANGUAGES, type JobStatus, jobStatusTitle } from "@/lib/domain";
import { useStore } from "@/lib/store";

/* -------------------------------------------------------------------------- */
/* Brand mark                                                                 */
/* -------------------------------------------------------------------------- */

/**
 * The Unique Motorworks logo — the brand file itself, never a typographic
 * imitation. Both artworks ship; CSS picks one by theme, so the white "UNIQUE"
 * never lands on a light canvas. The mark is stacked and slanted (≈1.45 : 1),
 * so it needs more height than a one-line wordmark.
 */
export function BrandMark({ size = "md" }: { size?: "sm" | "md" | "xl" | "lg" }) {
  const height = { sm: "h-8", md: "h-10", xl: "h-[46px]", lg: "h-[104px]" }[size];
  return (
    <>
      <img
        src="/brand/logo-dark.png"
        alt="Unique Motorworks"
        className={cn("w-auto select-none object-contain dark-only", height)}
        draggable={false}
      />
      <img
        src="/brand/logo-light.png"
        alt="Unique Motorworks"
        className={cn("w-auto select-none object-contain light-only", height)}
        draggable={false}
      />
    </>
  );
}

/**
 * LT · EN · RU pill switcher, shown before sign-in so a new staff member can
 * read the app from the first screen. The same choice lives in Studio → Appearance.
 */
export function LanguageSwitcher({ compact = false }: { compact?: boolean }) {
  const store = useStore();
  return (
    <div className={cn("flex", compact ? "gap-1" : "gap-1.5")} role="radiogroup" aria-label="Kalba · Language · Язык">
      {APP_LANGUAGES.map(({ id, title }) => {
        const isSelected = store.settings.language === id;
        return (
          <button
            key={id}
            type="button"
            role="radio"
            aria-checked={isSelected}
            title={title}
            onClick={() => store.setLanguage(id)}
            className={cn(
              "rounded-full font-bold transition-colors",
              compact ? "min-h-7 min-w-9 px-2 text-[11px]" : "min-h-8 min-w-12 px-3 text-[13px]",
              isSelected
                ? compact ? "bg-elevated text-ink" : "bg-fill-accent text-white"
                : compact ? "text-ink-tertiary hover:text-ink" : "bg-elevated text-ink-secondary hover:text-ink",
            )}
          >
            {id.toUpperCase()}
          </button>
        );
      })}
    </div>
  );
}

/** Thin brand-red rule — the red of MOTORWORKS in the logo. */
export function AccentRule({ className }: { className?: string }) {
  return <span className={cn("block h-[2px] w-7 rounded-full bg-accent", className)} />;
}

/* -------------------------------------------------------------------------- */
/* Cards & sections                                                           */
/* -------------------------------------------------------------------------- */

export function BrandCard({
  children,
  className,
  padding = "p-[14px]",
}: {
  children: ReactNode;
  className?: string;
  padding?: string;
}) {
  return <div className={cn("brand-card", padding, className)}>{children}</div>;
}

export function SectionHeader({
  title,
  trailing,
  action,
}: {
  title: string;
  trailing?: string;
  action?: ReactNode;
}) {
  return (
    <div className="flex items-baseline justify-between gap-3">
      <div className="flex flex-col gap-1.5">
        <h2 className="text-[17px] font-bold leading-tight">{title}</h2>
        <AccentRule />
      </div>
      {trailing ? (
        <span className="text-[13px] font-medium text-ink-secondary">{trailing}</span>
      ) : null}
      {action}
    </div>
  );
}

/** Small key/value stat used in dashboard headers. */
export function StatBlock({
  caption,
  value,
  tone = "ink",
}: {
  caption: string;
  value: string;
  tone?: "ink" | "accent" | "success" | "warning" | "info";
}) {
  const toneClass = {
    ink: "text-ink",
    accent: "text-accent",
    success: "text-success",
    warning: "text-warning",
    info: "text-info",
  }[tone];
  return (
    <div className="flex min-w-0 flex-1 flex-col gap-[3px]">
      <span className="text-[12px] text-ink-secondary">{caption}</span>
      <span className={cn("tnum text-[19px] font-bold leading-tight", toneClass)}>
        {value}
      </span>
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Status & progress                                                          */
/* -------------------------------------------------------------------------- */

const statusClass: Record<JobStatus, string> = {
  scheduled: "bg-fill-success text-white",
  checkedIn: "bg-fill-warning text-white",
  pending: "bg-elevated text-ink",
  inProgress: "bg-fill-accent text-white",
  ready: "bg-fill-success text-white",
  done: "bg-fill-success text-white",
};

export function StatusBadge({
  status,
  compact = false,
}: {
  status: JobStatus;
  compact?: boolean;
}) {
  return (
    <span
      className={cn(
        "inline-flex shrink-0 items-center rounded-full font-semibold",
        compact ? "px-2 py-1 text-[11px]" : "px-2.5 py-[5px] text-[12px]",
        statusClass[status],
      )}
    >
      {jobStatusTitle[status]}
    </span>
  );
}

export function ProgressBar({
  value,
  tone = "accent",
  height = 6,
}: {
  value: number;
  tone?: "accent" | "success" | "warning";
  height?: number;
}) {
  const fill = { accent: "bg-accent", success: "bg-success", warning: "bg-warning" }[tone];
  const clamped = Math.min(Math.max(value, 0), 1);
  return (
    <div
      className="w-full overflow-hidden rounded-full bg-elevated"
      style={{ height }}
      role="progressbar"
      aria-valuenow={Math.round(clamped * 100)}
      aria-valuemin={0}
      aria-valuemax={100}
    >
      <div
        className={cn("h-full rounded-full transition-[width] duration-500 ease-out", fill)}
        style={{ width: `${Math.max(clamped * 100, clamped > 0 ? 4 : 0)}%` }}
      />
    </div>
  );
}

/** Circular progress dial used for the daily target. */
export function RingGauge({
  progress,
  value,
  caption,
  size = 108,
}: {
  progress: number;
  value: string;
  caption: string;
  size?: number;
}) {
  const stroke = 10;
  const radius = (size - stroke) / 2;
  const circumference = 2 * Math.PI * radius;
  const clamped = Math.min(Math.max(progress, 0), 1);
  return (
    <div className="relative shrink-0" style={{ width: size, height: size }}>
      <svg width={size} height={size} className="-rotate-90">
        <circle
          cx={size / 2}
          cy={size / 2}
          r={radius}
          fill="none"
          strokeWidth={stroke}
          className="stroke-elevated"
        />
        <circle
          cx={size / 2}
          cy={size / 2}
          r={radius}
          fill="none"
          strokeWidth={stroke}
          strokeLinecap="round"
          strokeDasharray={circumference}
          strokeDashoffset={circumference * (1 - clamped)}
          className="stroke-accent transition-[stroke-dashoffset] duration-700 ease-out"
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center gap-0.5">
        <span className="tnum text-[22px] font-bold leading-none">{value}</span>
        <span className="text-[11px] text-ink-secondary">{caption}</span>
      </div>
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Buttons                                                                    */
/* -------------------------------------------------------------------------- */

/** Full-width primary action in the brand red. */
export function PrimaryButton({
  children,
  icon: Icon,
  onClick,
  disabled = false,
  tone = "accent",
  type = "button",
  className,
}: {
  children: ReactNode;
  icon?: LucideIcon;
  onClick?: () => void;
  disabled?: boolean;
  tone?: "accent" | "success" | "neutral";
  type?: "button" | "submit";
  className?: string;
}) {
  const toneClass = disabled
    ? "bg-elevated text-ink-tertiary"
    : { accent: "bg-fill-accent text-white", success: "bg-fill-success text-white", neutral: "bg-elevated text-ink" }[tone];
  return (
    <button
      type={type}
      onClick={onClick}
      disabled={disabled}
      className={cn(
        "brand-pressable brand-focus flex h-[54px] w-full items-center justify-center gap-2.5 rounded-full text-[17px] font-bold",
        "transition-[filter,background-color] duration-150 disabled:cursor-not-allowed",
        // A pointer user gets a clear pre-click signal; touch users lose nothing.
        !disabled && "hover:brightness-110",
        toneClass,
        className,
      )}
    >
      {Icon ? <Icon size={18} strokeWidth={2.4} /> : null}
      {children}
    </button>
  );
}

/** Secondary action: same metrics, quieter surface. */
export function SecondaryButton({
  children,
  icon: Icon,
  onClick,
  disabled = false,
  className,
}: {
  children: ReactNode;
  icon?: LucideIcon;
  onClick?: () => void;
  disabled?: boolean;
  className?: string;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className={cn(
        "brand-pressable brand-focus flex h-11 items-center justify-center gap-2 rounded-control border border-divider bg-surface px-4",
        "text-[14px] font-semibold text-ink transition-colors duration-150",
        "disabled:cursor-not-allowed disabled:text-ink-tertiary",
        !disabled && "hover:border-ink-tertiary hover:bg-elevated",
        className,
      )}
    >
      {Icon ? <Icon size={16} /> : null}
      {children}
    </button>
  );
}

/**
 * A control whose visible disc may be small, but whose hit area never drops
 * below the 44pt minimum.
 */
export function IconButton({
  icon: Icon,
  label,
  onClick,
  badge,
  tone = "ink",
  size = 34,
}: {
  icon: LucideIcon;
  label: string;
  onClick?: () => void;
  badge?: number;
  tone?: "ink" | "accent";
  size?: number;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={label}
      title={label}
      className="brand-pressable brand-focus group relative flex h-11 w-11 shrink-0 items-center justify-center"
    >
      <span
        className={cn(
          "flex items-center justify-center rounded-full border border-divider bg-surface transition-colors duration-150",
          "group-hover:border-ink-tertiary group-hover:bg-elevated",
          tone === "accent" ? "text-accent" : "text-ink",
        )}
        style={{ width: size, height: size }}
      >
        <Icon size={16} strokeWidth={2.2} />
      </span>
      {badge && badge > 0 ? (
        <span className="tnum absolute right-1 top-1 flex h-[17px] min-w-[17px] items-center justify-center rounded-full bg-fill-accent px-1 text-[10px] font-bold text-white">
          {Math.min(badge, 9)}
        </span>
      ) : null}
    </button>
  );
}

/* -------------------------------------------------------------------------- */
/* Banners, rows, empty states                                                */
/* -------------------------------------------------------------------------- */

/** Inline failure. The person sees what to do next — never an error code. */
export function ErrorBanner({ message }: { message: string }) {
  return (
    <div className="animate-rise flex items-start gap-2.5 rounded-control border border-accent/35 bg-accent/10 p-3 text-accent">
      <AlertTriangle size={15} className="mt-px shrink-0" />
      <p className="text-[13px] font-medium">{message}</p>
    </div>
  );
}

/** The mirror of the error banner, so success and failure read the same way. */
export function SuccessBanner({ message }: { message: string }) {
  return (
    <div className="animate-rise flex items-start gap-2.5 rounded-control border border-success/35 bg-success/10 p-3 text-success">
      <CheckCircle2 size={15} className="mt-px shrink-0" />
      <p className="text-[13px] font-medium">{message}</p>
    </div>
  );
}

export function InfoRow({
  icon: Icon,
  title,
  value,
  tone = "ink",
}: {
  icon: LucideIcon;
  title: string;
  value?: string;
  tone?: "ink" | "accent" | "success" | "warning";
}) {
  const toneClass = {
    ink: "text-ink",
    accent: "text-accent",
    success: "text-success",
    warning: "text-warning",
  }[tone];
  return (
    <div className="flex items-center gap-3 py-[5px]">
      <Icon size={14} className="shrink-0 text-ink-tertiary" />
      <span className="text-[13px] text-ink-secondary">{title}</span>
      <span className="flex-1" />
      {value ? (
        <span className={cn("text-right text-[13px] font-medium", toneClass)}>{value}</span>
      ) : null}
    </div>
  );
}

export function EmptyState({
  icon: Icon,
  title,
  message,
}: {
  icon: LucideIcon;
  title: string;
  message: string;
}) {
  return (
    <div className="flex flex-col items-center gap-3 px-6 py-11 text-center">
      <Icon size={34} strokeWidth={1.2} className="text-ink-tertiary" />
      <h3 className="text-[16px] font-semibold">{title}</h3>
      <p className="max-w-sm text-[14px] text-ink-secondary">{message}</p>
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Vehicle thumbnail                                                          */
/* -------------------------------------------------------------------------- */

/**
 * A neutral car mark with the plate. No stock or generated car pictures: the
 * studio only ever shows the customer's own check-in photos.
 */
export function VehicleThumb({
  assetName,
  plate,
  className,
  size = "md",
  photo,
}: {
  assetName: string;
  plate?: string;
  /** The order's own photo (data URL), shown instead of the neutral mark. */
  photo?: string;
  className?: string;
  size?: "sm" | "md" | "lg";
}) {
  const dimensions = {
    sm: "h-14 w-14",
    md: "h-[118px] w-[92px]",
    lg: "h-40 w-full",
  }[size];
  void assetName;
  return (
    <div
      className={cn(
        "relative shrink-0 overflow-hidden rounded-control border border-divider bg-elevated",
        dimensions,
        className,
      )}
    >
      {photo ? (
        <img src={photo} alt="" loading="lazy" decoding="async" className="absolute inset-0 h-full w-full object-cover" />
      ) : null}
      <div className={cn("absolute inset-0 flex items-center justify-center", photo && "hidden")}>
        <Car
          size={size === "sm" ? 20 : size === "lg" ? 40 : 28}
          strokeWidth={1.4}
          className="text-ink-tertiary"
        />
      </div>
      {plate && size !== "sm" ? (
        <span className="tnum absolute bottom-1.5 left-1/2 -translate-x-1/2 whitespace-nowrap rounded bg-black/55 px-1.5 py-0.5 text-[10px] font-semibold text-white/90">
          {plate}
        </span>
      ) : null}
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Navigation row (Studio, settings-idiom lists)                              */
/* -------------------------------------------------------------------------- */

export function NavRow({
  icon: Icon,
  tint = "accent",
  title,
  detail,
  value,
  onClick,
  trailing,
  accessory,
  active = false,
}: {
  icon: LucideIcon;
  tint?: "accent" | "success" | "warning" | "info" | "neutral";
  title: string;
  detail?: string;
  value?: string;
  onClick?: () => void;
  trailing?: ReactNode;
  /** A control of its own (e.g. a pin) — kept outside the row's button, never nested in it. */
  accessory?: ReactNode;
  /** Highlighted as the open section (desktop two-column Studio). */
  active?: boolean;
}) {
  const tintClass = {
    accent: "bg-accent",
    success: "bg-success",
    warning: "bg-warning",
    info: "bg-info",
    // Solid grey like the system settings: white glyph stays legible in light and dark.
    neutral: "bg-ink-tertiary",
  }[tint];
  const core = (
    <>
      <span
        className={cn(
          "flex h-[30px] w-[30px] shrink-0 items-center justify-center rounded-[7px] text-white",
          tintClass,
        )}
      >
        <Icon size={16} strokeWidth={2.2} />
      </span>
      <span className="flex min-w-0 flex-1 flex-col items-start">
        <span className="max-w-full truncate text-[15px] font-medium text-ink">{title}</span>
        {detail ? (
          <span className="max-w-full truncate text-[12px] text-ink-secondary">{detail}</span>
        ) : null}
      </span>
      {value ? (
        <span className="tnum shrink-0 text-[14px] text-ink-secondary">{value}</span>
      ) : null}
    </>
  );
  const content = (
    <>
      {core}
      {trailing ?? (onClick ? <ChevronRight size={16} className="shrink-0 text-ink-tertiary" /> : null)}
    </>
  );

  if (!onClick) {
    return <div className="flex min-h-[44px] items-center gap-3 px-4 py-2.5">{content}</div>;
  }
  if (accessory) {
    // The whole row opens the section through one full-size button underneath;
    // the accessory sits above it as a sibling, so no control is nested in another.
    return (
      <div className={cn("row-hover relative flex min-h-[44px] w-full items-center gap-3 px-4 py-2.5", active && "bg-elevated shadow-[inset_3px_0_0_rgb(var(--accent))]")}>
        <button
          type="button"
          onClick={onClick}
          aria-current={active ? "page" : undefined}
          aria-label={detail ? `${title}. ${detail}` : title}
          className="brand-focus absolute inset-0 h-full w-full"
        />
        <span className="pointer-events-none flex min-w-0 flex-1 items-center gap-3" aria-hidden>
          {core}
        </span>
        <span className="relative z-10 flex shrink-0 items-center">{accessory}</span>
        <ChevronRight size={16} className="pointer-events-none shrink-0 text-ink-tertiary" aria-hidden />
      </div>
    );
  }
  return (
    <button
      type="button"
      onClick={onClick}
      aria-current={active ? "page" : undefined}
      className={cn("brand-pressable brand-focus row-hover flex min-h-[44px] w-full items-center gap-3 px-4 py-2.5 text-left", active && "bg-elevated shadow-[inset_3px_0_0_rgb(var(--accent))]")}
    >
      {content}
    </button>
  );
}

/** Inset-grouped list, the iPhone Settings idiom the Studio screen uses. */
export function GroupedList({
  title,
  children,
  footer,
}: {
  title?: string;
  children: ReactNode;
  footer?: string;
}) {
  return (
    <section className="flex flex-col gap-2">
      {title ? (
        <h3 className="px-4 text-[13px] font-semibold uppercase tracking-wide text-ink-secondary">
          {title}
        </h3>
      ) : null}
      <div className="divide-y divide-divider overflow-hidden rounded-card border border-divider bg-surface">
        {children}
      </div>
      {footer ? <p className="px-4 text-[12px] text-ink-tertiary">{footer}</p> : null}
    </section>
  );
}

/* -------------------------------------------------------------------------- */
/* Filter pills & segmented control                                           */
/* -------------------------------------------------------------------------- */

export function FilterPills<T extends string>({
  options,
  value,
  onChange,
}: {
  options: { id: T; label: string; count?: number }[];
  value: T;
  onChange: (id: T) => void;
}) {
  return (
    <div className="thin-scroll -mx-4 flex gap-2 overflow-x-auto px-4 pb-1">
      {options.map((option) => {
        const isActive = option.id === value;
        return (
          <button
            key={option.id}
            type="button"
            onClick={() => onChange(option.id)}
            className={cn(
              "brand-pressable brand-focus flex h-9 shrink-0 items-center gap-1.5 whitespace-nowrap rounded-full px-3.5 text-[13px] font-semibold transition-colors duration-150",
              isActive
                ? "bg-fill-accent text-white"
                : "border border-divider bg-surface text-ink-secondary hover:border-ink-tertiary hover:text-ink",
            )}
          >
            {option.label}
            {option.count !== undefined ? (
              <span className={cn("tnum", isActive ? "text-white/80" : "text-ink-tertiary")}>
                {option.count}
              </span>
            ) : null}
          </button>
        );
      })}
    </div>
  );
}

export function Segmented<T extends string>({
  options,
  value,
  onChange,
  compact = false,
  label,
}: {
  options: { id: T; label: string }[];
  value: T;
  onChange: (id: T) => void;
  /** Header size: hugs its labels instead of filling the row. */
  compact?: boolean;
  label?: string;
}) {
  return (
    <div
      role="tablist"
      aria-label={label}
      className={cn(
        "flex gap-1 rounded-control border border-divider bg-surface p-1",
        compact && "shrink-0 rounded-full p-[3px]",
      )}
    >
      {options.map((option) => {
        const isActive = option.id === value;
        return (
          <button
            key={option.id}
            type="button"
            role="tab"
            aria-selected={isActive}
            data-testid={`segment-${option.id}`}
            onClick={() => onChange(option.id)}
            className={cn(
              "brand-pressable font-semibold transition-colors duration-200",
              compact
                ? "min-h-[34px] whitespace-nowrap rounded-full px-3.5 text-[13px]"
                : "min-h-[36px] flex-1 rounded-[9px] px-3 text-[13px]",
              isActive ? "bg-fill-accent text-white" : "text-ink-secondary hover:text-ink",
            )}
          >
            {option.label}
          </button>
        );
      })}
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Form controls                                                              */
/* -------------------------------------------------------------------------- */

export function Field({
  label,
  children,
  hint,
}: {
  label: string;
  children: ReactNode;
  hint?: string;
}) {
  return (
    <label className="flex flex-col gap-1.5">
      <span className="text-[12px] font-semibold uppercase tracking-wide text-ink-secondary">
        {label}
      </span>
      {children}
      {hint ? <span className="text-[11px] text-ink-tertiary">{hint}</span> : null}
    </label>
  );
}

export const inputClass =
  "min-h-[44px] w-full rounded-control border border-divider bg-canvas px-3 text-[15px] text-ink outline-none transition-colors duration-150 placeholder:text-ink-tertiary hover:border-ink-tertiary focus:border-accent focus:ring-2 focus:ring-accent/25";

/* -------------------------------------------------------------------------- */
/* Loading                                                                    */
/* -------------------------------------------------------------------------- */

/**
 * Loading looks like the shape of the content that is about to arrive, never a
 * spinner in the middle of an empty screen.
 */
export function SkeletonCard({ lines = 3 }: { lines?: number }) {
  return (
    <div className="brand-card flex flex-col gap-3 p-[14px]">
      <div className="flex items-center gap-3">
        <span className="skeleton h-10 w-10 rounded-full" />
        <div className="flex flex-1 flex-col gap-2">
          <span className="skeleton h-3.5 w-2/5" />
          <span className="skeleton h-3 w-1/4" />
        </div>
      </div>
      {Array.from({ length: lines }, (_, index) => (
        <span
          key={index}
          className="skeleton h-3"
          style={{ width: `${90 - index * 18}%` }}
        />
      ))}
    </div>
  );
}

/** The order's picture for lists: the newest "after" photo, else the newest. */
export function coverPhoto(job: { photos?: { stage: string; data: string; date: string }[] }): string | undefined {
  const photos = job.photos ?? [];
  const newest = (list: typeof photos) => [...list].sort((a, b) => b.date.localeCompare(a.date))[0];
  return (newest(photos.filter((p) => p.stage === "after")) ?? newest(photos))?.data;
}
