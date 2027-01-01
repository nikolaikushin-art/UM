import { Bell, Trash2 } from "lucide-react";
import { useCallback, useEffect, useState } from "react";

import { BrandCard, EmptyState, SecondaryButton } from "@/components/brand";
import { CommandPalette } from "@/components/CommandPalette";
import { AppShell, PaneContext, Sheet, tabsForRole, type AppTab } from "@/components/Shell";
import { Clients, ClientDetail } from "@/screens/Clients";
import { JobDetail } from "@/screens/JobDetail";
import { Assistant } from "@/components/Assistant";
import { NewOrderSheet } from "@/screens/JobSheets";
import { whatsNewDue, WhatsNewSheet } from "@/components/WhatsNew";
import { AppLock, ConsentGate, ForcedPasswordChange } from "@/screens/Onboarding";
import { Orders } from "@/screens/Orders";
import { SignIn } from "@/screens/SignIn";
import { firstStudioRoute, Studio, type StudioRoute } from "@/screens/Studio";
import { StudioPage } from "@/screens/StudioPages";
import { StaffDetail, StaffManagement, Team } from "@/screens/Team";
import { Today } from "@/screens/Today";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

import { L10n, type Permission } from "@/lib/domain";
/** What is pushed on top of a section, if anything. */
type Detail =
  | { kind: "job"; id: string }
  | { kind: "client"; id: string }
  | { kind: "staff"; id: string }
  | { kind: "staffManagement" }
  | { kind: "studio"; route: StudioRoute }
  | null;

/** Desktop / tablet-landscape width: Studio shows its list and the open section side by side. */
const useWideLayout = () => {
  const query = "(min-width: 1024px)";
  const [isWide, setWide] = useState(() => typeof window !== "undefined" && window.matchMedia(query).matches);
  useEffect(() => {
    const list = window.matchMedia(query);
    const onChange = () => setWide(list.matches);
    list.addEventListener("change", onChange);
    return () => list.removeEventListener("change", onChange);
  }, []);
  return isWide;
};

/**
 * Root: gates the app behind sign-in, consent and the optional lock, then
 * serves the role's sections under navigation we draw ourselves.
 */
export default function Index() {
  const store = useStore();
  const [tab, setTab] = useState<AppTab>("today");
  const [detail, setDetail] = useState<Detail>(null);
  const [isCreatingOrder, setCreatingOrder] = useState<false | { start?: Date; bay?: string }>(false);
  const [isShowingNotifications, setShowingNotifications] = useState(false);
  const [isSearching, setSearching] = useState(false);
  const [studioPick, setStudioPick] = useState<StudioRoute | null>(null);
  const isWide = useWideLayout();

  const tabs = tabsForRole(store.role);

  // A section the role cannot see must never stay selected after a role change.
  useEffect(() => {
    if (!tabs.includes(tab)) setTab("today");
  }, [tab, tabs]);

  // Switching sections closes whatever was pushed on the previous one.
  const selectTab = useCallback((next: AppTab) => {
    setTab(next);
    setDetail(null);
  }, []);

  const openJob = useCallback((id: string) => setDetail({ kind: "job", id }), []);
  const openClient = useCallback((id: string) => setDetail({ kind: "client", id }), []);
  const back = useCallback(() => setDetail(null), []);

  /** The assistant opens any tab or studio section the role may see. */
  const assistantNavigate = useCallback(
    (target: string): boolean => {
      const asTab = target as AppTab;
      if (["today", "orders", "clients", "team", "studio"].includes(target)) {
        if (!tabsForRole(store.role).includes(asTab)) return false;
        selectTab(asTab);
        return true;
      }
      const route = target as StudioRoute;
      const needs: Partial<Record<string, Permission>> = { inventory: "inventory.read", prices: "prices.read", offers: "prices.read", requisites: "staff.manage", staff: "staff.manage", permissions: "staff.manage", reports: "reports.read", payments: "payments.read", compliance: "compliance.read", requests: "datarequests.manage", audit: "audit.read" };
      const permission = needs[target];
      if (permission && !store.can(permission)) return false;
      setTab("studio");
      if (route === "staff") setDetail({ kind: "staffManagement" });
      else {
        setStudioPick(route);
        setDetail({ kind: "studio", route });
      }
      return true;
    },
    [selectTab, store],
  );

  /**
   * Icon shortcuts: the installed web app's long-press menu (manifest
   * "shortcuts"), the Mac Dock menu and the Windows taskbar list open the app
   * with ?action=… — the same actions as the iPhone and Android icon menus.
   * Performed once the person is signed in and past consent, then removed from
   * the address so a reload does not repeat it.
   */
  const isReady = store.isSignedIn && !store.needsConsent && !store.requiresPasswordChange;
  // "What's new" once per release, after sign-in and consent — never over an icon action.
  const [showsWhatsNew, setShowsWhatsNew] = useState(false);
  useEffect(() => {
    if (!isReady || !whatsNewDue() || new URLSearchParams(window.location.search).has("action")) return;
    const timer = window.setTimeout(() => setShowsWhatsNew(true), 900);
    return () => window.clearTimeout(timer);
  }, [isReady]);
  useEffect(() => {
    if (!isReady) return;
    const action = new URLSearchParams(window.location.search).get("action");
    if (!action) return;
    window.history.replaceState(null, "", window.location.pathname);
    if (action === "new-order") {
      if (store.can("orders.create")) {
        selectTab("orders");
        setCreatingOrder({});
      }
    } else if (action === "search") {
      setSearching(true);
    } else if ((["today", "orders", "clients"] as string[]).includes(action) && tabsForRole(store.role).includes(action as AppTab)) {
      selectTab(action as AppTab);
    }
  }, [isReady, selectTab, store]);

  /**
   * Desktop shortcuts. ⌘K/Ctrl-K opens search from anywhere — at the front desk
   * the plate is the fastest route into the system, and reaching for the mouse
   * while a customer is standing there is the slowest.
   */
  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      const isSearchKey = event.key.toLowerCase() === "k" && (event.metaKey || event.ctrlKey);
      if (isSearchKey) {
        event.preventDefault();
        setSearching(true);
        return;
      }
      // "/" is the other muscle memory, but never while typing into a field.
      const target = event.target as HTMLElement | null;
      const isTyping =
        target?.tagName === "INPUT" ||
        target?.tagName === "TEXTAREA" ||
        target?.isContentEditable === true;
      if (event.key === "/" && !isTyping) {
        event.preventDefault();
        setSearching(true);
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  if (!store.isSignedIn) {
    return <SignIn />;
  }

  if (store.isLocked) return <AppLock />;

  const section = (() => {
    // Desktop: Studio is two columns — the list on the left stays visible and
    // the chosen section opens on the right (same sections as on the phones).
    const studioInPane =
      isWide && tab === "studio" && (detail === null || detail.kind === "studio" || detail.kind === "staffManagement");
    if (studioInPane) {
      const current: StudioRoute =
        detail?.kind === "studio" ? detail.route : detail?.kind === "staffManagement" ? "staff" : studioPick ?? firstStudioRoute(store.can);
      const pick = (route: StudioRoute) => {
        setDetail(null);
        setStudioPick(route);
      };
      return (
        <div className="grid h-full min-h-0 grid-cols-[320px_minmax(0,1fr)] xl:grid-cols-[380px_minmax(0,1fr)]">
          <div className="min-h-0 border-r border-divider">
            <PaneContext.Provider value="list">
              <Studio selected={current} onOpen={pick} />
            </PaneContext.Provider>
          </div>
          <div className="min-h-0 min-w-0">
            <PaneContext.Provider value="detail">
              {current === "staff" ? (
                <StaffManagement onBack={() => pick(firstStudioRoute(store.can))} />
              ) : (
                <StudioPage key={current} route={current} onBack={() => pick(firstStudioRoute(store.can))} onOpen={pick} />
              )}
            </PaneContext.Provider>
          </div>
        </div>
      );
    }

    if (detail?.kind === "job") return <JobDetail jobID={detail.id} onBack={back} />;
    if (detail?.kind === "client") {
      return <ClientDetail customerID={detail.id} onBack={back} onOpenJob={openJob} />;
    }

    if (detail?.kind === "staff") return <StaffDetail staffID={detail.id} onBack={back} />;
    if (detail?.kind === "staffManagement") return <StaffManagement onBack={back} />;
    if (detail?.kind === "studio") {
      return (
        <StudioPage
          route={detail.route}
          onBack={back}
          onOpen={(route) => setDetail({ kind: "studio", route })}
        />
      );
    }

    switch (tab) {
      case "today":
        return (
          <Today
            onOpenJob={openJob}
            onNewOrder={(prefill) => setCreatingOrder(prefill ?? {})}
            onOpenNotifications={() => setShowingNotifications(true)}
          />
        );
      case "orders":
        return <Orders onOpenJob={openJob} onNewOrder={(prefill) => setCreatingOrder(prefill ?? {})} />;
      case "clients":
        return (
          <Clients
            onOpenClient={(id) => setDetail({ kind: "client", id })}
            onOpenJob={openJob}
          />
        );
      case "team":
        return (
          <Team
            onOpenStaff={(id) => setDetail({ kind: "staff", id })}
            onOpenStaffManagement={() => setDetail({ kind: "staffManagement" })}
          />
        );
      case "studio":
        return (
          <Studio
            onOpen={(route) => {
              // Staff and access lives in Team, so the row opens the same
              // screen rather than a second copy of it.
              if (route === "staff") setDetail({ kind: "staffManagement" });
              else setDetail({ kind: "studio", route });
            }}
          />
        );
    }
  })();

  return (
    <>
      <AppShell
        tabs={tabs}
        selection={tab}
        onSelect={selectTab}
        onOpenSearch={() => setSearching(true)}
        onOpenNotifications={() => setShowingNotifications(true)}
      >
        {section}
      </AppShell>

      {isSearching ? (
        <CommandPalette
          onClose={() => setSearching(false)}
          onOpenJob={openJob}
          onOpenClient={openClient}
        />
      ) : null}

      {/* Consent is a gate, asked once, with nothing pre-ticked. */}
      {store.needsConsent ? <ConsentGate /> : null}
      {showsWhatsNew && !store.needsConsent ? <WhatsNewSheet onClose={() => setShowsWhatsNew(false)} /> : null}
      {!store.needsConsent && store.requiresPasswordChange ? <ForcedPasswordChange /> : null}

      {isCreatingOrder ? (
        <NewOrderSheet
          initialStart={isCreatingOrder.start}
          initialBay={isCreatingOrder.bay}
          onClose={() => setCreatingOrder(false)}
          onCreated={(id) => {
            setTab("orders");
            openJob(id);
          }}
        />
      ) : null}

      {isShowingNotifications ? (
        <NotificationsSheet onClose={() => setShowingNotifications(false)} />
      ) : null}

      {!store.needsConsent && !store.requiresPasswordChange ? <Assistant onOpenJob={openJob} onNavigate={assistantNavigate} hideLauncher={!isWide && detail !== null} /> : null}
    </>
  );
}

function NotificationsSheet({ onClose }: { onClose: () => void }) {
  const store = useStore();

  // Opening the list is what marks it read — a badge that survives the person
  // looking at it is noise.
  useEffect(() => {
    store.markNotificationsRead();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return (
    <Sheet title={L10n.t("Pranešimai", "Notifications", "Уведомления")} onClose={onClose}>
      {store.notifications.length === 0 ? (
        <BrandCard>
          <EmptyState
            icon={Bell}
            title={L10n.t("Pranešimų nėra", "No notifications", "Уведомлений нет")}
            message={L10n.t("Čia atsiras užsakymų, sandėlio ir mokėjimų įvykiai.", "Order, stock and payment events will appear here.", "Здесь появятся события по заказам, складу и оплатам.")}
          />
        </BrandCard>
      ) : (
        <div className="flex flex-col gap-3">
          <div className="flex flex-col divide-y divide-divider">
            {store.notifications.map((entry) => (
              <div key={entry.id} className="flex items-start gap-2.5 py-2.5">
                <span
                  className={`mt-1.5 h-2 w-2 shrink-0 rounded-full ${
                    entry.isRead ? "bg-ink-tertiary" : "bg-accent"
                  }`}
                />
                <div className="flex min-w-0 flex-1 flex-col">
                  <span className="text-[14px] font-semibold">{entry.title}</span>
                  <span className="text-[12px] text-ink-secondary">{entry.message}</span>
                  <span className="tnum text-[11px] text-ink-tertiary">
                    {fmt.historyDate(entry.date)}
                  </span>
                </div>
              </div>
            ))}
          </div>
          <SecondaryButton icon={Trash2} onClick={store.clearNotifications}>
            {L10n.t("Išvalyti viską", "Clear all", "Очистить всё")}
          </SecondaryButton>
        </div>
      )}
    </Sheet>
  );
}
