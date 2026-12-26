import { UMClients, UMOrders, UMStudio, UMTeam, UMToday } from "@/components/icons";
import {
  Contrast,
  Bell,
  LogOut,
  Moon,
  PanelLeft,
  Search,
  Sun,
  type LucideIcon,
} from "lucide-react";
import { useCallback, useEffect, useState, type ReactNode, createContext, useContext } from "react";

import { BrandMark } from "@/components/brand";
import { cn } from "@/lib/utils";
import { roleTitle, type StaffRole } from "@/lib/domain";
import { useStore } from "@/lib/store";

import { L10n, live } from "@/lib/domain";
/** The root sections of the app. Each role gets its own subset. */
export type AppTab = "today" | "orders" | "clients" | "team" | "studio";

export const tabTitle: Record<AppTab, string> = live(() => ({
  today: L10n.t("Šiandien", "Today", "Сегодня"),
  orders: L10n.t("Užsakymai", "Orders", "Заказы"),
  clients: L10n.t("Klientai", "Clients", "Клиенты"),
  team: L10n.t("Komanda", "Team", "Команда"),
  studio: L10n.t("Studija", "Studio", "Студия"),
}));

/**
 * A client is a record we hold, the team is a group of people: the two must
 * never share a silhouette in the bar. Lucide has no filled/outline pair, so the
 * active state is carried by weight, colour AND the elevated highlight — never
 * by colour alone, which fails under a colour-vision deficiency.
 */
export const tabIcon: Record<AppTab, LucideIcon> = {
  today: UMToday,
  orders: UMOrders,
  clients: UMClients,
  team: UMTeam,
  studio: UMStudio,
};

export const tabsForRole = (role: StaffRole): AppTab[] =>
  role === "master"
    ? ["today", "orders", "team", "studio"]
    : ["today", "orders", "clients", "team", "studio"];

const RAIL_KEY = "umw.web.rail";

/* -------------------------------------------------------------------------- */
/* Application shell                                                          */
/* -------------------------------------------------------------------------- */

/**
 * Two genuinely different products share this component.
 *
 * Below 1024px it is the studio's phone app: a custom bottom bar, one column,
 * thumb-reachable. From 1024px up it is a desktop operations console — a
 * persistent left rail with the wordmark, a global command bar, the account at
 * the foot of the rail. A desktop user never sees a stretched phone layout, and
 * a phone user never sees desktop chrome.
 */
export function AppShell({
  tabs,
  selection,
  onSelect,
  onOpenSearch,
  onOpenNotifications,
  children,
}: {
  tabs: AppTab[];
  selection: AppTab;
  onSelect: (tab: AppTab) => void;
  onOpenSearch: () => void;
  onOpenNotifications: () => void;
  children: ReactNode;
}) {
  const store = useStore();
  const [isRailOpen, setRailOpen] = useState<boolean>(() => {
    if (typeof window === "undefined") return true;
    return window.localStorage.getItem(RAIL_KEY) !== "collapsed";
  });

  const toggleRail = useCallback(() => {
    setRailOpen((open) => {
      const next = !open;
      try {
        window.localStorage.setItem(RAIL_KEY, next ? "open" : "collapsed");
      } catch {
        // A browser with storage disabled still gets a working rail.
      }
      return next;
    });
  }, []);

  return (
    <div className="flex h-full min-h-0 flex-col bg-canvas lg:flex-row">
      <DesktopRail
        tabs={tabs}
        selection={selection}
        onSelect={onSelect}
        isOpen={isRailOpen}
        onToggle={toggleRail}
      />

      <div className="flex min-h-0 min-w-0 flex-1 flex-col">
        <DesktopBar
          onOpenSearch={onOpenSearch}
          onOpenNotifications={onOpenNotifications}
          unread={store.unreadNotificationCount}
        />
        {/* The canvas is the scroll container's background, never a sibling that
            ignores the safe area — that is what sliced the last row on iOS. */}
        <main className="thin-scroll min-h-0 flex-1 overflow-y-auto bg-canvas">
          {children}
          {/* Room so the floating Senis button never covers the last row. */}
          <div aria-hidden className="h-20" />
        </main>
      </div>

      <MobileTabBar tabs={tabs} selection={selection} onSelect={onSelect} />
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Desktop rail                                                               */
/* -------------------------------------------------------------------------- */

function DesktopRail({
  tabs,
  selection,
  onSelect,
  isOpen,
  onToggle,
}: {
  tabs: AppTab[];
  selection: AppTab;
  onSelect: (tab: AppTab) => void;
  isOpen: boolean;
  onToggle: () => void;
}) {
  const store = useStore();
  const account = store.account;

  return (
    <nav
      aria-label={L10n.t("Skiltys", "Sections", "Разделы")}
      className={cn(
        "sidebar-scope text-ink",
        "hidden shrink-0 flex-col border-r border-divider bg-surface lg:flex",
        "transition-[width] duration-200 ease-out",
        isOpen ? "w-[236px]" : "w-[72px]",
      )}
    >
      <div
        className={cn(
          "relative flex shrink-0 items-center justify-center border-b border-divider",
          "h-[60px]", isOpen ? "px-4" : "px-2",
        )}
      >
        {isOpen ? (
          <BrandMark size="xl" />
        ) : (
          <button
            type="button"
            onClick={onToggle}
            aria-label={L10n.t("Išskleisti skydelį", "Expand panel", "Развернуть панель")}
            title={L10n.t("Išskleisti skydelį", "Expand panel", "Развернуть панель")}
            className="brand-focus overflow-hidden rounded-[10px] shadow-[0_0_0_1px_rgb(var(--divider))] transition-transform hover:scale-[1.04]"
          >
            <img src="/icon-192.png" alt="" className="h-9 w-9" draggable={false} />
          </button>
        )}
      </div>

      <div className="flex min-h-0 flex-1 flex-col gap-1 overflow-y-auto p-3">
        {isOpen ? (
          <p className="px-3 pb-1 pt-1 text-[10px] font-bold uppercase tracking-[0.16em] text-ink-tertiary">
            {L10n.t("Skiltys", "Sections", "Разделы")}
          </p>
        ) : null}
        {tabs.map((tab) => (
          <RailItem
            key={tab}
            tab={tab}
            isActive={tab === selection}
            isOpen={isOpen}
            onSelect={onSelect}
          />
        ))}
      </div>

      <div className="shrink-0 border-t border-divider p-3">
        <div className={cn("flex gap-2", isOpen ? "items-stretch" : "flex-col items-center")}>
          {!isOpen ? (
            <button
              type="button"
              onClick={onToggle}
              aria-label={L10n.t("Išskleisti skydelį", "Expand panel", "Развернуть панель")}
              title={L10n.t("Išskleisti skydelį", "Expand panel", "Развернуть панель")}
              className="brand-focus flex h-9 w-9 shrink-0 items-center justify-center rounded-control border border-divider text-ink-tertiary transition-colors hover:bg-elevated hover:text-ink"
            >
              <PanelLeft size={16} />
            </button>
          ) : null}
          <div className={isOpen ? "min-w-0 flex-1" : ""}>
            <AppearanceToggle isOpen={isOpen} />
          </div>
          {isOpen ? (
            <button
              type="button"
              onClick={onToggle}
              aria-label={L10n.t("Suskleisti skydelį", "Collapse panel", "Свернуть панель")}
              title={L10n.t("Suskleisti skydelį", "Collapse panel", "Свернуть панель")}
              className="brand-focus flex w-10 shrink-0 items-center justify-center rounded-control border border-divider text-ink-tertiary transition-colors hover:bg-elevated hover:text-ink"
            >
              <PanelLeft size={16} />
            </button>
          ) : null}
        </div>
        <div className={cn("mt-2 flex items-center gap-2.5", isOpen ? "px-1" : "justify-center")}>
          <Avatar initials={account?.initials ?? "—"} />
          {isOpen ? (
            <>
              <span className="flex min-w-0 flex-1 flex-col">
                <span className="truncate text-[13px] font-semibold leading-tight">
                  {account?.fullName ?? "—"}
                </span>
                <span className="truncate text-[11px] text-ink-secondary">
                  {roleTitle(store.role)}
                </span>
              </span>
              <button
                type="button"
                onClick={store.signOut}
                aria-label={L10n.t("Atsijungti", "Sign out", "Выйти")}
                title={L10n.t("Atsijungti", "Sign out", "Выйти")}
                className="brand-focus flex h-9 w-9 shrink-0 items-center justify-center rounded-control text-ink-tertiary transition-colors hover:bg-elevated hover:text-accent"
              >
                <LogOut size={16} />
              </button>
            </>
          ) : null}
        </div>
      </div>
    </nav>
  );
}

function RailItem({
  tab,
  isActive,
  isOpen,
  onSelect,
}: {
  tab: AppTab;
  isActive: boolean;
  isOpen: boolean;
  onSelect: (tab: AppTab) => void;
}) {
  const Icon = tabIcon[tab];
  return (
    <button
      type="button"
      onClick={() => onSelect(tab)}
      aria-current={isActive ? "page" : undefined}
      title={isOpen ? undefined : tabTitle[tab]}
      className={cn(
        "brand-focus group relative flex min-h-[42px] items-center rounded-control text-[14px] font-semibold transition-colors duration-150",
        isOpen ? "gap-3 px-3" : "justify-center px-0",
        isActive
          ? "bg-elevated text-ink"
          : "text-ink-secondary hover:bg-elevated/60 hover:text-ink",
      )}
    >
      {/* The open section is marked by a crimson bar, not by colour alone. */}
      <span
        className={cn(
          "absolute left-0 top-1/2 h-5 w-[3px] -translate-y-1/2 rounded-r-full bg-accent transition-all duration-200",
          isActive ? "opacity-100" : "scale-y-0 opacity-0",
        )}
      />
      <Icon
        size={18}
        strokeWidth={isActive ? 2.5 : 2}
        className={isActive ? "text-accent" : undefined}
      />
      {isOpen ? <span className="truncate">{tabTitle[tab]}</span> : null}
    </button>
  );
}

function Avatar({ initials }: { initials: string }) {
  return (
    <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-full border border-accent/40 bg-accent/12 text-[12px] font-bold text-accent">
      {initials}
    </span>
  );
}

function AppearanceToggle({ isOpen }: { isOpen: boolean }) {
  const store = useStore();
  const current = store.settings.appearance;
  const options: { id: "light" | "hybrid" | "dark"; label: string; icon: LucideIcon }[] = [
    { id: "light", label: L10n.t("Šviesi", "Light", "Светлая"), icon: Sun },
    { id: "hybrid", label: L10n.t("Pusiau tamsi", "Half dark", "Полутёмная"), icon: Contrast },
    { id: "dark", label: L10n.t("Tamsi", "Dark", "Тёмная"), icon: Moon },
  ];

  if (!isOpen) {
    const next = current === "light" ? "hybrid" : current === "hybrid" ? "dark" : "light";
    return (
      <button
        type="button"
        onClick={() => store.setAppearance(next)}
        aria-label={L10n.t("Keisti išvaizdą", "Change appearance", "Сменить оформление")}
        title={L10n.t("Keisti išvaizdą", "Change appearance", "Сменить оформление")}
        className="brand-focus mx-auto flex h-9 w-9 items-center justify-center rounded-control text-ink-tertiary transition-colors hover:bg-elevated hover:text-ink"
      >
        {current === "dark" ? <Moon size={16} /> : <Sun size={16} />}
      </button>
    );
  }

  return (
    <div
      role="group"
      aria-label={L10n.t("Išvaizda", "Appearance", "Оформление")}
      className="flex gap-1 rounded-control border border-divider bg-canvas p-1"
    >
      {options.map((option) => {
        const Icon = option.icon;
        const isActive = option.id === current;
        return (
          <button
            key={option.id}
            type="button"
            onClick={() => store.setAppearance(option.id)}
            aria-pressed={isActive}
            title={option.label}
            className={cn(
              "brand-focus flex h-8 flex-1 items-center justify-center rounded-[8px] transition-colors",
              isActive
                ? "bg-elevated text-ink shadow-sm"
                : "text-ink-tertiary hover:text-ink-secondary",
            )}
          >
            <Icon size={14} />
          </button>
        );
      })}
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Desktop command bar                                                        */
/* -------------------------------------------------------------------------- */

/**
 * The desktop bar exists for one reason: at the front desk the car arrives
 * before the paperwork does, so the plate is the fastest way into the system.
 * It is always one keystroke away and never scrolls out of reach.
 */
function DesktopBar({
  onOpenSearch,
  onOpenNotifications,
  unread,
}: {
  onOpenSearch: () => void;
  onOpenNotifications: () => void;
  unread: number;
}) {
  return (
    <header className="hidden h-[60px] shrink-0 items-center gap-3 border-b border-divider bg-surface px-5 lg:flex">
      <button
        type="button"
        onClick={onOpenSearch}
        className="brand-focus group flex h-9 w-full max-w-[420px] items-center gap-2.5 rounded-control border border-divider bg-canvas px-3 text-left transition-colors hover:border-ink-tertiary"
      >
        <Search size={15} className="shrink-0 text-ink-tertiary" />
        <span className="flex-1 truncate text-[13px] text-ink-tertiary">
          {L10n.t("Valst. numeris, klientas, telefonas…", "Plate, client, phone…", "Госномер, клиент, телефон…")}
        </span>
        <Kbd>⌘K</Kbd>
      </button>

      <span className="flex-1" />

      <button
        type="button"
        onClick={onOpenNotifications}
        aria-label={L10n.t("Pranešimai", "Notifications", "Уведомления")}
        title={L10n.t("Pranešimai", "Notifications", "Уведомления")}
        className="brand-focus relative flex h-9 w-9 items-center justify-center rounded-control text-ink-secondary transition-colors hover:bg-elevated hover:text-ink"
      >
        <Bell size={17} />
        {unread > 0 ? (
          <span className="tnum absolute right-0.5 top-0.5 flex h-[16px] min-w-[16px] items-center justify-center rounded-full bg-fill-accent px-1 text-[9px] font-bold text-white">
            {Math.min(unread, 9)}
          </span>
        ) : null}
      </button>
    </header>
  );
}

export function Kbd({ children }: { children: ReactNode }) {
  return (
    <kbd className="hidden shrink-0 rounded-[5px] border border-divider bg-surface px-1.5 py-0.5 font-sans text-[10px] font-semibold text-ink-tertiary sm:block">
      {children}
    </kbd>
  );
}

/* -------------------------------------------------------------------------- */
/* Mobile tab bar                                                             */
/* -------------------------------------------------------------------------- */

function MobileTabBar({
  tabs,
  selection,
  onSelect,
}: {
  tabs: AppTab[];
  selection: AppTab;
  onSelect: (tab: AppTab) => void;
}) {
  return (
    <nav
      aria-label={L10n.t("Skiltys", "Sections", "Разделы")}
      className="shrink-0 border-t border-divider bg-surface lg:hidden"
      style={{ paddingBottom: "env(safe-area-inset-bottom)" }}
    >
      <div className="mx-auto flex max-w-[540px] gap-1 px-2.5 pb-1 pt-2">
        {tabs.map((tab) => {
          const Icon = tabIcon[tab];
          const isActive = tab === selection;
          return (
            <button
              key={tab}
              type="button"
              onClick={() => onSelect(tab)}
              aria-current={isActive ? "page" : undefined}
              aria-label={tabTitle[tab]}
              className={cn(
                // A minimum, not a fixed height: a fixed one crops the label
                // outright once the person raises the system text size.
                "brand-pressable brand-focus relative flex min-h-[48px] flex-1 flex-col items-center justify-center gap-1 rounded-[14px] px-1 py-1 transition-colors",
                isActive ? "bg-elevated text-accent" : "text-ink-secondary",
              )}
            >
              <Icon size={18} strokeWidth={isActive ? 2.6 : 2} />
              <span
                className={cn(
                  "truncate text-[11px] leading-none",
                  isActive ? "font-semibold" : "font-medium",
                )}
              >
                {tabTitle[tab]}
              </span>
            </button>
          );
        })}
      </div>
    </nav>
  );
}

/* -------------------------------------------------------------------------- */
/* Screens                                                                    */
/* -------------------------------------------------------------------------- */

/**
 * Every screen is built from this: a sticky header, a scrolling body capped to a
 * readable measure, and an optional action bar pinned to the bottom.
 *
 * The action bar is a flex sibling of the scroll area, never an overlay with
 * hand-tuned padding — the browser reserves its height, so the last row can
 * never end up underneath it.
 *
 * `wide` screens open right out to the window on a desktop: an operations list
 * in a 820px ribbon with grey margins either side is the single clearest sign
 * of a phone layout that was stretched rather than designed.
 */
/**
 * Set by the desktop two-column Studio: "list" for the left column, "detail"
 * for the right one. Screens then fill their column instead of centring, and a
 * detail drops its back button (the list is always visible beside it).
 */
export const PaneContext = createContext<"list" | "detail" | null>(null);

export function Screen({
  title,
  subtitle,
  lead,
  toolbar,
  children,
  actionBar,
  measure = "max-w-[820px]",
  wide = false,
}: {
  title: string;
  subtitle?: string;
  /** Replaces the visible title (e.g. a view switcher); the title stays for screen readers. */
  lead?: ReactNode;
  toolbar?: ReactNode;
  children: ReactNode;
  actionBar?: ReactNode;
  measure?: string;
  wide?: boolean;
}) {
  const pane = useContext(PaneContext);
  const width = pane ? "max-w-none" : wide ? "max-w-[1560px]" : measure;
  return (
    <div className="flex h-full min-h-0 flex-col">
      <header className="sticky top-0 z-20 shrink-0 border-b border-divider bg-canvas/95 backdrop-blur">
        <div
          className={cn(
            "mx-auto flex min-h-[56px] items-center gap-3 px-4 py-2.5 lg:min-h-[64px] lg:px-7",
            width,
          )}
        >
          {lead ? (
            <>
              <h1 className="sr-only">{title}</h1>
              <div className="flex min-w-0 items-center gap-3">{lead}</div>
            </>
          ) : (
            <div className="flex min-w-0 flex-col">
              <h1 className="truncate text-[20px] font-bold leading-tight lg:text-[24px]">
                {title}
              </h1>
              {subtitle ? (
                <p className="truncate text-[12px] text-ink-secondary lg:text-[13px]">{subtitle}</p>
              ) : null}
            </div>
          )}
          <div className="flex-1" />
          {toolbar}
        </div>
      </header>

      <div className="thin-scroll min-h-0 flex-1 overflow-y-auto">
        {/* Without an action bar, Senis floats over the content: leave room so the last row is never covered. */}
        <div className={cn("mx-auto px-4 pt-3 lg:px-7 lg:pt-5", actionBar ? "pb-6" : "pb-28 lg:pb-6", width)}>{children}</div>
      </div>

      {actionBar ? (
        <div className="shrink-0 border-t border-divider bg-canvas/95 px-4 py-3 backdrop-blur lg:px-7">
          {/* Right padding keeps the bar's button clear of Senis' floating button. */}
          <div className={cn("mx-auto pr-[68px] lg:pr-[76px]", width)}>{actionBar}</div>
        </div>
      ) : null}
    </div>
  );
}

/** A pushed detail view: back affordance in place of the tab title. */
export function DetailScreen({
  title,
  subtitle,
  onBack,
  toolbar,
  children,
  actionBar,
  measure = "max-w-[820px]",
}: {
  title: string;
  subtitle?: string;
  onBack: () => void;
  toolbar?: ReactNode;
  children: ReactNode;
  actionBar?: ReactNode;
  measure?: string;
}) {
  const pane = useContext(PaneContext);
  if (pane) measure = "max-w-[1100px] !mx-0";
  // Escape is how a desktop user closes a pushed view; on a phone the back
  // button in the header is the affordance.
  useEffect(() => {
    if (pane) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") onBack();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onBack, pane]);

  return (
    <div className="flex h-full min-h-0 flex-col">
      <header className="sticky top-0 z-20 shrink-0 border-b border-divider bg-canvas/95 backdrop-blur">
        <div
          className={cn(
            "mx-auto flex min-h-[56px] items-center gap-2 px-4 py-2.5 lg:min-h-[64px] lg:px-7",
            measure,
          )}
        >
          <button
            type="button"
            onClick={onBack}
            aria-label={L10n.t("Atgal", "Back", "Назад")}
            className={cn("brand-pressable brand-focus -ml-2 flex h-11 items-center gap-1 rounded-control px-2 text-[15px] font-semibold text-accent", pane && "hidden")}
          >
            <svg width="9" height="15" viewBox="0 0 9 15" fill="none" aria-hidden="true">
              <path
                d="M7.5 1.5 1.5 7.5l6 6"
                stroke="currentColor"
                strokeWidth="2.2"
                strokeLinecap="round"
                strokeLinejoin="round"
              />
            </svg>
            {L10n.t("Atgal", "Back", "Назад")}
          </button>
          <div className={cn("min-w-0 flex-1 text-center lg:text-left", pane && "text-left")}>
            <p className="truncate text-[15px] font-bold leading-tight lg:text-[17px]">{title}</p>
            {subtitle ? (
              <p className="truncate text-[11px] text-ink-secondary lg:text-[12px]">{subtitle}</p>
            ) : null}
          </div>
          <div className="flex min-w-[44px] justify-end">{toolbar}</div>
        </div>
      </header>

      <div className="thin-scroll min-h-0 flex-1 overflow-y-auto">
        <div className={cn("mx-auto px-4 pb-6 pt-3 lg:px-7 lg:pt-5", measure)}>{children}</div>
      </div>

      {actionBar ? (
        <div className="shrink-0 border-t border-divider bg-canvas/95 px-4 py-3 backdrop-blur lg:px-7">
          <div className={cn("mx-auto", measure)}>{actionBar}</div>
        </div>
      ) : null}
    </div>
  );
}

/**
 * Modal sheet. A bottom sheet on a phone, a centred dialog on a desktop —
 * the same component, because the content is identical and only the physics of
 * the device differ.
 */
export function Sheet({
  title,
  onClose,
  children,
  footer,
  dismissible = true,
  width = "max-w-[560px]",
}: {
  title: string;
  onClose: () => void;
  children: ReactNode;
  footer?: ReactNode;
  dismissible?: boolean;
  width?: string;
}) {
  useEffect(() => {
    if (!dismissible) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key === "Escape") {
        event.stopPropagation();
        onClose();
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [dismissible, onClose]);

  return (
    <div
      className="animate-fade fixed inset-0 z-50 flex items-end justify-center bg-black/60 p-0 backdrop-blur-sm sm:items-center sm:p-6"
      role="dialog"
      aria-modal="true"
      aria-label={title}
      onClick={dismissible ? onClose : undefined}
    >
      <div
        className={cn(
          "animate-rise flex max-h-[92vh] w-full flex-col overflow-hidden rounded-t-[20px] border border-divider bg-surface shadow-overlay sm:rounded-[20px]",
          width,
        )}
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex shrink-0 items-center gap-3 border-b border-divider px-4 py-3 sm:px-5">
          <h2 className="min-w-0 flex-1 truncate text-[17px] font-bold">{title}</h2>
          {dismissible ? (
            <button
              type="button"
              onClick={onClose}
              aria-label={L10n.t("Uždaryti", "Close", "Закрыть")}
              className="brand-pressable brand-focus flex h-11 w-11 items-center justify-center rounded-full text-ink-secondary transition-colors hover:bg-elevated hover:text-ink"
            >
              <svg width="15" height="15" viewBox="0 0 15 15" fill="none" aria-hidden="true">
                <path
                  d="m1.5 1.5 12 12m0-12-12 12"
                  stroke="currentColor"
                  strokeWidth="2"
                  strokeLinecap="round"
                />
              </svg>
            </button>
          ) : null}
        </div>

        <div className="thin-scroll min-h-0 flex-1 overflow-y-auto px-4 py-4 sm:px-5">
          {children}
        </div>

        {footer ? (
          <div className="shrink-0 border-t border-divider px-4 py-3 sm:px-5">{footer}</div>
        ) : null}
      </div>
    </div>
  );
}
