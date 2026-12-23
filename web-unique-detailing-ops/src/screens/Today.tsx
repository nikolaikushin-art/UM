import {
  AlarmClock,
  Bell,
  CarFront,
  CircleDollarSign,
  ClipboardList,
  Package,
  PhoneCall,
  Play,
  Plus,
  Search,
  Square,
  Users,
  Wallet,
} from "lucide-react";
import { useEffect, useMemo, useState } from "react";

import {
  BrandCard,
  EmptyState,
  IconButton,
  PrimaryButton,
  SectionHeader,
  Segmented,
  StatBlock,
  StatusBadge,
  VehicleThumb, coverPhoto,
  inputClass,
} from "@/components/brand";
import { Screen } from "@/components/Shell";
import { canSeeMoney, jobProgress, completedStepCount, type SupplierOrder } from "@/lib/domain";
import { SupplierOrdersSheet } from "@/screens/StudioPages";
import * as fmt from "@/lib/format";
import { nextBooking, placeLabel, workshopBoard, zoneQueue } from "@/lib/zones";
import { bayTitle, zoneTitle } from "@/lib/zoneTitles";
import { useStore } from "@/lib/store";

import { jobTotal, L10n } from "@/lib/domain";
/**
 * Today — what is happening right now, answered differently for each role.
 * Master: shift clock, low stock, their cars. Reception: search, counters,
 * bookings. Manager: revenue, debts, who is on shift.
 */
export function Today({
  onOpenJob,
  onNewOrder,
  onOpenNotifications,
}: {
  onOpenJob: (id: string) => void;
  onNewOrder: (prefill?: { start: Date; bay: string }) => void;
  onOpenNotifications: () => void;
}) {
  const store = useStore();
  const role = store.role;
  const showsMoney = canSeeMoney(role);

  // Apžvalga (the workshop floor) always opens first; Pajamos / Šiandien is the
  // existing day dashboard, one tap away.
  const [view, setView] = useState<"overview" | "day">("overview");
  // The zone shown in detail (bottom switches); null = all zones at a glance.
  const [zoneFocus, setZoneFocus] = useState<string | null>(null);
  const zoneRows = useMemo(
    () => workshopBoard(store.zones, store.bays, store.jobs).filter((row) => row.bays.length > 0),
    [store.zones, store.bays, store.jobs],
  );
  const focusedZone = zoneRows.find((row) => row.zone.id === zoneFocus) ? zoneFocus : null;

  const myJobs = useMemo(
    () =>
      role === "master"
        ? store.todayJobs.filter((job) => job.assignedTo === store.account?.fullName)
        : store.todayJobs,
    [role, store.account, store.todayJobs],
  );

  return (
    <Screen
      title={L10n.t("Šiandien", "Today", "Сегодня")}
      subtitle={`${fmt.weekdayName(new Date())}, ${fmt.longDate(new Date())}`}
      lead={
        <>
          <Segmented<"overview" | "day">
            compact
            label={L10n.t("Pradžios rodinys", "Home view", "Вид главной")}
            value={view}
            onChange={setView}
            options={[
              { id: "overview", label: L10n.t("Apžvalga", "Overview", "Обзор") },
              {
                id: "day",
                label: showsMoney ? L10n.t("Pajamos", "Revenue", "Выручка") : L10n.t("Šiandien", "Today", "Сегодня"),
              },
            ]}
          />
          <span className="hidden truncate text-[13px] text-ink-secondary lg:inline">
            {fmt.weekdayName(new Date())}, {fmt.longDate(new Date())}
          </span>
        </>
      }
      actionBar={
        zoneRows.length ? (
          <div
            className="flex gap-[3px] overflow-x-auto rounded-[12px] border border-divider bg-elevated/70 p-[3px]"
            role="tablist"
            aria-label={L10n.t("Zonos", "Zones", "Зоны")}
            data-testid="zone-switches"
          >
            {zoneRows.map(({ zone, bays, occupied }) => {
              const on = focusedZone === zone.id;
              return (
                <button
                  key={zone.id}
                  type="button"
                  role="tab"
                  aria-selected={on}
                  data-testid={`zone-switch-${zone.id}`}
                  onClick={() => {
                    setZoneFocus(on ? null : zone.id);
                    setView("overview");
                  }}
                  className={`flex min-h-[44px] flex-1 flex-col items-center justify-center rounded-[9px] px-1 transition-colors duration-200 ${
                    zoneRows.length > 3 ? "min-w-[112px]" : "min-w-0"
                  } ${on ? "bg-ink-tertiary/50 text-ink shadow-sm" : "text-ink-secondary hover:text-ink"}`}
                >
                  <span className={`max-w-full truncate text-[clamp(11px,3vw,14px)] tracking-tight ${on ? "font-semibold" : "font-medium"}`}>
                    {zoneTitle(zone.name)}
                  </span>
                  <span className={`tnum text-[11px] font-medium ${on ? "text-accent" : "text-ink-tertiary"}`}>
                    {occupied}/{bays.length}
                  </span>
                </button>
              );
            })}
          </div>
        ) : undefined
      }
      wide
      toolbar={
        <div className="flex items-center gap-1">
          {/* The desktop command bar owns notifications, so the in-screen bell
              would be a second control for the same thing on a wide window. */}
          <span className="lg:hidden">
            <IconButton
              icon={Bell}
              label={L10n.t("Pranešimai", "Notifications", "Уведомления")}
              badge={store.unreadNotificationCount}
              onClick={onOpenNotifications}
            />
          </span>
          {store.can("orders.create") ? (
            <IconButton icon={Plus} label={L10n.t("Nauja rezervacija", "New booking", "Новая запись")} onClick={onNewOrder} />
          ) : null}
        </div>
      }
    >
      {view === "overview" && focusedZone ? (
        <ZoneDashboard
          zoneID={focusedZone}
          onOpenJob={onOpenJob}
          onBook={store.can("orders.create") ? (bay) => onNewOrder({ start: nextSlot(), bay }) : undefined}
        />
      ) : view === "overview" ? (
        <WorkshopBoard onOpenJob={onOpenJob} onBook={store.can("orders.create") ? (bay) => onNewOrder({ start: nextSlot(), bay }) : undefined} />
      ) : (
      <div className="grid grid-cols-1 gap-3 lg:grid-cols-[minmax(0,380px)_minmax(0,1fr)] lg:items-start">
        {/* Two whole columns, never a full-width block above a split: money and
            counters spanning the top leave the summary column running out of
            content while the order list keeps scrolling. */}
        {/* Left column: everything the person acts on. */}
        <div className="flex flex-col gap-3">
          <ShiftCard />

          {showsMoney ? <MoneyCard /> : null}

          {store.can("orders.read") ? <CountersCard /> : null}

          {/* On a computer the top bar already searches everything (⌘K). */}
          {store.can("clients.read") ? (
            <div className="lg:hidden">
              <SearchCard onOpenJob={onOpenJob} />
            </div>
          ) : null}

          {store.can("clients.read") && store.leadsAwaitingCallback.length > 0 ? (
            <CallbacksCard />
          ) : null}

          {/* The low-stock warning fills the remaining space when the studio
              actually has a problem — a section with nothing to report is
              absent, not empty. */}
          {store.lowStockItems.length > 0 ? <LowStockCard /> : null}
        </div>

        {/* Right column: the day's work. */}
        <div className="flex flex-col gap-3">
          <SectionHeader
            title={role === "master" ? L10n.t("Mano automobiliai", "My cars", "Мои машины") : L10n.t("Dienos užsakymai", "Today's orders", "Заказы дня")}
            trailing={`${myJobs.length}`}
          />
          {myJobs.length === 0 ? (
            <BrandCard>
              <EmptyState
                icon={CarFront}
                title={L10n.t("Šiandien rezervacijų nėra", "No bookings today", "На сегодня записей нет")}
                message={
                  store.can("orders.create")
                    ? L10n.t("Sukurkite rezervaciją — ji atsiras čia ir boksų grafike.", "Create a booking — it will appear here and in the bay schedule.", "Создайте запись — она появится здесь и в графике боксов.")
                    : L10n.t("Nauji automobiliai atsiras čia, kai tik juos užregistruos administratorius.", "New cars appear here as soon as the front desk books them.", "Новые машины появятся здесь, как только их запишет приёмка.")
                }
              />
            </BrandCard>
          ) : (
            // Past 1536px the day's work goes two-up: one 1100px-wide column of
            // order cards on a large monitor is wasted width, not a design.
            <div className="grid grid-cols-1 gap-3 2xl:grid-cols-2">
            {myJobs.map((job) => (
              <button
                key={job.id}
                type="button"
                onClick={() => onOpenJob(job.id)}
                className="brand-pressable w-full min-w-0 text-left"
              >
                <BrandCard className="card-hover h-full">
                  <div className="flex gap-3">
                    <VehicleThumb assetName={job.assetName} plate={job.plate} photo={coverPhoto(job)} />
                    <div className="flex min-w-0 flex-1 flex-col gap-2">
                      <div className="flex items-start gap-2">
                        <div className="min-w-0 flex-1">
                          <p className="truncate text-[17px] font-bold leading-tight">
                            {job.vehicle}
                          </p>
                          <p className="truncate text-[12px] text-ink-secondary">
                            {job.customerName} · {job.plate}
                          </p>
                        </div>
                        <StatusBadge status={job.status} compact />
                      </div>

                      <div className="flex flex-col gap-1 text-[13px] text-ink-secondary">
                        <span className="truncate">{placeLabel(store.zones, store.bays, job)}</span>
                        <span className="tnum truncate">
                          {fmt.timeRange(job.start, job.end)}
                        </span>
                        <span className="truncate">{job.service}</span>
                      </div>

                      <div className="flex items-center gap-2 pt-0.5">
                        <div className="h-1.5 flex-1 overflow-hidden rounded-full bg-elevated">
                          <div
                            className={`h-full rounded-full transition-all duration-500 ${
                              job.status === "done" ? "bg-success" : "bg-accent"
                            }`}
                            style={{ width: `${jobProgress(job) * 100}%` }}
                          />
                        </div>
                        <span className="tnum w-10 shrink-0 text-right text-[12px] font-semibold text-ink-secondary">
                          {Math.round(jobProgress(job) * 100)}%
                        </span>
                      </div>
                    </div>
                  </div>

                  <div className="mt-2.5 flex items-center gap-2 border-t border-divider pt-2.5">
                    <span className="text-[13px] font-medium text-ink-secondary">
                      {completedStepCount(job)}/{job.steps.length} {L10n.t("etapų baigta", "steps done", "этапов завершено")}
                    </span>
                    <span className="flex-1" />
                    {showsMoney ? (
                      <span className="tnum text-[13px] font-semibold">
                        {fmt.money(jobTotal(job))}
                      </span>
                    ) : null}
                  </div>
                </BrandCard>
              </button>
            ))}
            </div>
          )}
        </div>
      </div>
      )}
    </Screen>
  );
}

/**
 * Apžvalga — the workshop floor: every zone with its bays, the car in each and
 * whether it is free. Built from the synced zones, bays and jobs only, so a
 * zone or bay added in Studio appears here by itself.
 */
/** The next half hour: a free bay booked from Apžvalga starts now-ish. */
const nextSlot = (): Date => {
  const date = new Date();
  date.setMinutes(date.getMinutes() < 30 ? 30 : 60, 0, 0);
  return date;
};

function WorkshopBoard({ onOpenJob, onBook }: { onOpenJob: (id: string) => void; onBook?: (bayID: string) => void }) {
  const store = useStore();
  const board = useMemo(() => workshopBoard(store.zones, store.bays, store.jobs), [store.zones, store.bays, store.jobs]);

  // A tablet or screen mounted in a zone is a live board: keep it awake while
  // Apžvalga is showing (where the browser allows it; sync refreshes every 5 s).
  useEffect(() => {
    if (typeof window === "undefined" || window.innerWidth < 768) return;
    type Lock = { release: () => Promise<void> };
    const nav = navigator as Navigator & { wakeLock?: { request: (type: "screen") => Promise<Lock> } };
    let lock: Lock | null = null;
    let alive = true;
    const acquire = () => {
      if (document.visibilityState !== "visible") return;
      nav.wakeLock?.request("screen").then((l) => { if (alive) lock = l; else void l.release(); }).catch(() => undefined);
    };
    acquire();
    document.addEventListener("visibilitychange", acquire);
    return () => {
      alive = false;
      document.removeEventListener("visibilitychange", acquire);
      void lock?.release().catch(() => undefined);
    };
  }, []);
  const total = board.reduce((sum, row) => sum + row.bays.length, 0);
  const busy = board.reduce((sum, row) => sum + row.occupied, 0);

  if (board.length === 0 || total === 0) {
    return (
      <BrandCard>
        <EmptyState
          icon={CarFront}
          title={L10n.t("Zonų dar nėra", "No zones yet", "Зон пока нет")}
          message={L10n.t(
            "Zonas ir boksus administratorius sukuria skiltyje Studija → Zonos ir boksai.",
            "The administrator creates zones and bays in Studio → Zones and bays.",
            "Зоны и боксы администратор создаёт в разделе Студия → Зоны и боксы.",
          )}
        />
      </BrandCard>
    );
  }

  return (
    <div className="flex flex-col gap-3" data-testid="workshop-board">
      <p className="text-[13px] text-ink-secondary">
        <span className="tnum font-semibold text-ink">{busy}</span>{" "}
        {L10n.t(`iš ${total} boksų užimta`, `of ${total} bays occupied`, `из ${total} боксов занято`)}
      </p>
      <div className="grid grid-cols-1 gap-3 md:grid-cols-2 lg:grid-cols-[repeat(auto-fit,minmax(280px,1fr))]">
        {board.map(({ zone, bays, occupied }) => (
          <div key={zone.id} className="min-w-0" data-testid={`zone-${zone.id}`}>
          <BrandCard className="h-full">
            <SectionHeader title={zoneTitle(zone.name)} trailing={`${occupied}/${bays.length}`} />
            {bays.length === 0 ? (
              <p className="mt-3 text-[13px] text-ink-secondary">
                {L10n.t("Boksų nėra.", "No bays.", "Боксов нет.")}
              </p>
            ) : (
              <div className="mt-3 grid grid-cols-2 gap-2 sm:grid-cols-[repeat(auto-fill,minmax(140px,1fr))]">
                {bays.map(({ bay, job, more }) => {
                  const tile = (
                    <>
                      <div className="flex items-center gap-1.5">
                        <span className={`h-2 w-2 shrink-0 rounded-full ${job ? "bg-accent" : "bg-success"}`} aria-hidden />
                        <span className="truncate text-[12px] font-semibold text-ink-secondary">{bayTitle(bay.name)}</span>
                      </div>
                      <p className={`mt-1.5 truncate text-[15px] font-bold leading-tight ${job ? "text-ink" : "text-success"}`}>
                        {job ? job.vehicle : L10n.t("Laisvas", "Free", "Свободен")}
                      </p>
                      <p className="mt-0.5 truncate text-[12px] text-ink-secondary">
                        {job
                          ? more > 0
                            ? L10n.t(`Užimtas · +${more}`, `Occupied · +${more}`, `Занят · +${more}`)
                            : L10n.t("Užimtas", "Occupied", "Занят")
                          : L10n.t("Galima priimti", "Available", "Можно принять")}
                      </p>
                    </>
                  );
                  const base = "min-w-0 rounded-[12px] border px-3 py-2.5 text-left";
                  return job ? (
                    <button
                      key={bay.id}
                      type="button"
                      data-testid={`bay-${bay.id}`}
                      data-state="occupied"
                      onClick={() => onOpenJob(job.id)}
                      className={`${base} brand-pressable border-accent/40 bg-accent/10 hover:bg-accent/15`}
                    >
                      {tile}
                    </button>
                  ) : onBook ? (
                    <button
                      key={bay.id}
                      type="button"
                      data-testid={`bay-${bay.id}`}
                      data-state="free"
                      onClick={() => onBook(bay.id)}
                      aria-label={`${zoneTitle(zone.name)} · ${bayTitle(bay.name)}: ${L10n.t("laisvas, nauja rezervacija", "free, new booking", "свободен, новая запись")}`}
                      className={`${base} brand-pressable border-divider bg-elevated hover:border-success/50`}
                    >
                      {tile}
                    </button>
                  ) : (
                    <div key={bay.id} data-testid={`bay-${bay.id}`} data-state="free" className={`${base} border-divider bg-elevated`}>
                      {tile}
                    </div>
                  );
                })}
              </div>
            )}
          </BrandCard>
          </div>
        ))}
      </div>
    </div>
  );
}

/** The shift clock: one tap starts the day, one ends it. */
function ShiftCard() {
  const store = useStore();
  return (
    <BrandCard>
      <div className="flex items-center gap-3">
        <div className="flex min-w-0 flex-1 flex-col gap-0.5">
          <span className="text-[12px] text-ink-secondary">
            {store.isOnShift ? L10n.t("Pamaina vyksta", "Shift in progress", "Смена идёт") : L10n.t("Pamaina nepradėta", "Shift not started", "Смена не начата")}
          </span>
          <span className="tnum text-[26px] font-bold leading-none">
            {fmt.clock(store.shiftSeconds)}
          </span>
        </div>
        <button
          type="button"
          onClick={store.isOnShift ? store.endShift : store.startShift}
          className={`brand-pressable flex h-12 min-w-[132px] items-center justify-center gap-2 rounded-full px-4 text-[15px] font-bold text-white ${
            store.isOnShift ? "bg-elevated !text-ink" : "bg-accent"
          }`}
        >
          {store.isOnShift ? <Square size={15} /> : <Play size={15} />}
          {store.isOnShift ? L10n.t("Baigti", "End", "Завершить") : L10n.t("Pradėti pamainą", "Start shift", "Начать смену")}
        </button>
      </div>
    </BrandCard>
  );
}

function MoneyCard() {
  const store = useStore();
  return (
    <BrandCard>
      <div className="flex flex-col gap-3">
        <SectionHeader title={L10n.t("Pajamos", "Revenue", "Выручка")} />
        <div className="flex gap-3">
          <StatBlock caption={L10n.t("Dienos pajamos", "Revenue today", "Выручка за день")} value={fmt.money(store.todayRevenue)} />
          <StatBlock
            caption={L10n.t("Klientų skola", "Client debt", "Долг клиентов")}
            value={fmt.money(store.totalDebt)}
            tone={store.totalDebt > 0 ? "accent" : "ink"}
          />
        </div>
        {store.role === "manager" ? (
          <div className="flex gap-3 border-t border-divider pt-3">
            <StatBlock caption={L10n.t("Per savaitę", "This week", "За неделю")} value={fmt.money(store.revenueThisWeek)} />
            <StatBlock caption={L10n.t("Per mėnesį", "This month", "За месяц")} value={fmt.money(store.revenueThisMonth)} />
          </div>
        ) : null}
      </div>
    </BrandCard>
  );
}

function CountersCard() {
  const store = useStore();
  const scheduled = store.todayJobs.filter((job) => job.status === "scheduled").length;
  const counters = [
    { icon: ClipboardList, label: L10n.t("Užregistruoti", "Booked", "Записаны"), value: scheduled, tone: "info" as const },
    { icon: CarFront, label: L10n.t("Studijoje", "In studio", "В студии"), value: store.jobsInStudio.length, tone: "warning" as const },
    { icon: AlarmClock, label: L10n.t("Paruošti", "Ready", "Готовы"), value: store.readyJobs.length, tone: "success" as const },
    { icon: Wallet, label: L10n.t("Skolos", "Debts", "Долги"), value: store.debtJobs.length, tone: "accent" as const },
  ];
  return (
    <BrandCard>
      <div className="grid grid-cols-2 gap-3">
        {counters.map(({ icon: Icon, label, value, tone }) => (
          <div key={label} className="flex items-center gap-2.5">
            <span
              className={`flex h-9 w-9 shrink-0 items-center justify-center rounded-[9px] ${
                tone === "accent"
                  ? "bg-accent/12 text-accent"
                  : tone === "success"
                    ? "bg-success/12 text-success"
                    : tone === "warning"
                      ? "bg-warning/12 text-warning"
                      : "bg-info/12 text-info"
              }`}
            >
              <Icon size={16} />
            </span>
            <div className="flex min-w-0 flex-col">
              <span className="tnum text-[19px] font-bold leading-none">{value}</span>
              <span className="truncate text-[11px] text-ink-secondary">{label}</span>
            </div>
          </div>
        ))}
      </div>
    </BrandCard>
  );
}

/** Search by plate, phone or name — the fastest way to greet a client. */
function SearchCard({ onOpenJob }: { onOpenJob: (id: string) => void }) {
  const store = useStore();
  const [query, setQuery] = useState("");
  const hits = useMemo(() => store.search(query), [query, store]);

  return (
    <BrandCard>
      <div className="flex flex-col gap-2.5">
        <div className="relative">
          <Search
            size={16}
            className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-ink-tertiary"
          />
          <input
            className={`${inputClass} pl-9`}
            placeholder={L10n.t("Valst. numeris, telefonas ar vardas", "Plate, phone or name", "Госномер, телефон или имя")}
            value={query}
            onChange={(event) => setQuery(event.target.value)}
          />
        </div>
        {hits.length > 0 ? (
          <div className="flex flex-col divide-y divide-divider">
            {hits.map((hit) => (
              <button
                key={`${hit.kind}-${hit.id}`}
                type="button"
                onClick={() => {
                  if (hit.kind === "job") onOpenJob(hit.id);
                }}
                className="brand-pressable flex min-h-[44px] items-center gap-2.5 py-2 text-left"
              >
                {hit.kind === "job" ? (
                  <CarFront size={15} className="shrink-0 text-ink-tertiary" />
                ) : (
                  <Users size={15} className="shrink-0 text-ink-tertiary" />
                )}
                <span className="flex min-w-0 flex-1 flex-col">
                  <span className="truncate text-[14px] font-semibold">{hit.title}</span>
                  <span className="truncate text-[12px] text-ink-secondary">
                    {hit.subtitle}
                  </span>
                </span>
              </button>
            ))}
          </div>
        ) : query.trim().length >= 2 ? (
          <p className="py-2 text-[13px] text-ink-secondary">{L10n.t("Nieko nerasta.", "Nothing found.", "Ничего не найдено.")}</p>
        ) : null}
      </div>
    </BrandCard>
  );
}

function CallbacksCard() {
  const store = useStore();
  return (
    <BrandCard>
      <div className="flex flex-col gap-2.5">
        <SectionHeader title={L10n.t("Perskambinti", "Call back", "Перезвонить")} trailing={`${store.leadsAwaitingCallback.length}`} />
        <div className="flex flex-col divide-y divide-divider">
          {store.leadsAwaitingCallback.slice(0, 4).map((lead) => (
            <div key={lead.id} className="flex items-center gap-2.5 py-2">
              <PhoneCall size={15} className="shrink-0 text-ink-tertiary" />
              <div className="flex min-w-0 flex-1 flex-col">
                <span className="truncate text-[14px] font-semibold">{lead.fullName}</span>
                <span className="truncate text-[12px] text-ink-secondary">
                  {lead.serviceName || lead.vehicleModel || lead.phone}
                </span>
              </div>
              {lead.callbackAt ? (
                <span className="tnum shrink-0 text-[13px] font-semibold text-accent">
                  {fmt.time(lead.callbackAt)}
                </span>
              ) : null}
            </div>
          ))}
        </div>
      </div>
    </BrandCard>
  );
}

function LowStockCard() {
  const store = useStore();
  const canOrder = store.can("inventory.manage");
  const [orders, setOrders] = useState<SupplierOrder[] | null>(null);
  return (
    <BrandCard className="border-warning/35">
      {orders ? <SupplierOrdersSheet orders={orders} onClose={() => setOrders(null)} /> : null}
      <div className="flex flex-col gap-2.5">
        <div className="flex items-center gap-2">
          <Package size={16} className="text-warning" />
          <h3 className="text-[15px] font-bold">{L10n.t("Sandėlis baigiasi", "Stock running low", "Склад на исходе")}</h3>
          <span className="flex-1" />
          <span className="tnum text-[13px] font-semibold text-warning">
            {store.lowStockItems.length}
          </span>
        </div>
        <div className="flex flex-col divide-y divide-divider">
          {store.lowStockItems.slice(0, 5).map((item) => (
            <div key={item.id} className="flex items-center gap-2 py-2">
              <span className="min-w-0 flex-1 truncate text-[13px]">{item.name}</span>
              <span className="tnum shrink-0 text-[13px] font-semibold text-warning">
                {fmt.quantity(item.quantity, item.unit)}
              </span>
            </div>
          ))}
        </div>
        {canOrder ? (
          <PrimaryButton
            icon={CircleDollarSign}
            tone="neutral"
            onClick={() => setOrders(store.reorderLowStock())}
          >
            {L10n.t("Užsakyti tiekėjui", "Order from supplier", "Заказать поставщику")}
          </PrimaryButton>
        ) : null}
      </div>
    </BrandCard>
  );
}


/**
 * One zone in detail: every bay with the car, client, service, who is working,
 * the time, progress and (for roles that see money) the amount — then today's
 * queue for the zone.
 */
function ZoneDashboard({ zoneID, onOpenJob, onBook }: { zoneID: string; onOpenJob: (id: string) => void; onBook?: (bayID: string) => void }) {
  const store = useStore();
  const row = workshopBoard(store.zones, store.bays, store.jobs).find((item) => item.zone.id === zoneID);
  if (!row) return null;
  const queue = zoneQueue(zoneID, store.bays, store.jobs);
  const ready = row.bays.filter((item) => item.job?.status === "ready").length;
  const money = canSeeMoney(store.role);
  const clients = store.can("clients.read");
  const stat = (value: number, label: string, tone: string) => (
    <BrandCard className="flex-1 !p-3 text-center">
      <p className={`tnum text-[22px] font-bold ${tone}`}>{value}</p>
      <p className="truncate text-[12px] text-ink-secondary">{label}</p>
    </BrandCard>
  );
  return (
    <div className="flex flex-col gap-3" data-testid={`zone-dashboard-${zoneID}`}>
      <div className="flex items-baseline justify-between gap-3">
        <h2 className="truncate text-[24px] font-bold">{zoneTitle(row.zone.name)}</h2>
        <span className="tnum text-[14px] font-semibold text-ink-secondary">
          {L10n.t(`${row.occupied} iš ${row.bays.length} užimta`, `${row.occupied} of ${row.bays.length} occupied`, `${row.occupied} из ${row.bays.length} занято`)}
        </span>
      </div>
      <div className="flex gap-2">
        {stat(row.occupied, L10n.t("Viduje", "Inside", "Внутри"), "text-accent")}
        {stat(ready, L10n.t("Paruošti", "Ready", "Готовы"), "text-success")}
        {stat(queue.length, L10n.t("Atvyks šiandien", "Due today", "Приедут сегодня"), "text-warning")}
      </div>
      <div className="grid grid-cols-1 gap-3 md:grid-cols-2 xl:grid-cols-3">
        {row.bays.map(({ bay, job, more }) => {
          const next = job ? null : nextBooking(bay.id, store.jobs);
          const body = (
            <>
              <div className="flex items-center gap-2">
                <span className={`h-2 w-2 shrink-0 rounded-full ${job ? "bg-accent" : "bg-success"}`} aria-hidden />
                <span className="flex-1 truncate text-[15px] font-bold">{bayTitle(bay.name)}</span>
                {job ? <StatusBadge status={job.status} compact /> : <span className="text-[12px] font-semibold text-success">{L10n.t("Laisvas", "Free", "Свободен")}</span>}
              </div>
              {job ? (
                <div className="mt-2 flex flex-col gap-1 text-[14px] text-ink-secondary">
                  <p className="truncate text-[19px] font-bold text-ink">{job.vehicle}</p>
                  {job.plate ? <p className="font-mono text-[13px] font-semibold">{job.plate}</p> : null}
                  <p className="truncate">{job.service}</p>
                  {clients ? <p className="truncate">{job.customerName}{job.customerPhone ? ` · ${job.customerPhone}` : ""}</p> : null}
                  <p className="tnum">{fmt.timeRange(job.start, job.end)}</p>
                  <p className="truncate">{job.assignedTo || L10n.t("Meistras nepriskirtas", "No technician yet", "Мастер не назначен")}</p>
                  {job.steps.length ? (
                    <div className="mt-1">
                      <div className="h-1.5 overflow-hidden rounded-full bg-elevated">
                        <div className="h-full bg-accent" style={{ width: `${Math.round(jobProgress(job) * 100)}%` }} />
                      </div>
                      <p className="mt-1 text-[12px]">
                        {L10n.t(`Etapai: ${completedStepCount(job)} iš ${job.steps.length}`, `Steps: ${completedStepCount(job)} of ${job.steps.length}`, `Этапы: ${completedStepCount(job)} из ${job.steps.length}`)}
                      </p>
                    </div>
                  ) : null}
                  <div className="mt-1 flex items-center justify-between">
                    <span className="text-[12px] font-semibold text-warning">
                      {more > 0 ? L10n.t(`Dar ${more} bokse`, `+${more} more in bay`, `Ещё ${more} в боксе`) : ""}
                    </span>
                    {money ? <span className="tnum text-[17px] font-bold text-ink">{fmt.money(jobTotal(job))}</span> : null}
                  </div>
                </div>
              ) : (
                <div className="mt-2 flex flex-col gap-1 text-[14px] text-ink-secondary">
                  <p className="truncate">
                    {next
                      ? L10n.t(`Kitas: ${fmt.time(next.start)} · ${next.vehicle}`, `Next: ${fmt.time(next.start)} · ${next.vehicle}`, `Следующий: ${fmt.time(next.start)} · ${next.vehicle}`)
                      : L10n.t("Šiandien daugiau rezervacijų nėra", "No more bookings today", "Сегодня записей больше нет")}
                  </p>
                  {onBook ? <p className="text-[12px] font-semibold text-success">{L10n.t("Paspauskite – nauja rezervacija", "Tap to book", "Нажмите – новая запись")}</p> : null}
                </div>
              )}
            </>
          );
          const base = `min-w-0 rounded-[16px] border p-4 text-left ${job ? "border-accent/40 bg-accent/5" : "border-divider bg-surface"}`;
          return job ? (
            <button key={bay.id} type="button" className={`${base} brand-pressable`} onClick={() => onOpenJob(job.id)} data-testid={`zone-bay-${bay.id}`}>
              {body}
            </button>
          ) : onBook ? (
            <button key={bay.id} type="button" className={`${base} brand-pressable`} onClick={() => onBook(bay.id)} data-testid={`zone-bay-${bay.id}`}>
              {body}
            </button>
          ) : (
            <div key={bay.id} className={base} data-testid={`zone-bay-${bay.id}`}>
              {body}
            </div>
          );
        })}
      </div>
      {queue.length ? (
        <BrandCard>
          <SectionHeader title={L10n.t("Eilė šiandien", "Today's queue", "Очередь на сегодня")} trailing={String(queue.length)} />
          <div className="mt-2 flex flex-col divide-y divide-divider">
            {queue.map((job) => (
              <button key={job.id} type="button" className="brand-pressable flex items-center gap-3 py-2.5 text-left" onClick={() => onOpenJob(job.id)}>
                <span className="tnum w-12 shrink-0 text-[15px] font-bold text-accent">{fmt.time(job.start)}</span>
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-[15px] font-semibold">{job.vehicle}</span>
                  <span className="block truncate text-[12px] text-ink-secondary">
                    {[job.service, clients ? job.customerName : "", job.assignedTo].filter(Boolean).join(" · ")}
                  </span>
                </span>
                <span className="shrink-0 text-[12px] font-semibold text-ink-tertiary">{placeLabel(store.zones, store.bays, job).split(" · ").pop()}</span>
              </button>
            ))}
          </div>
        </BrandCard>
      ) : null}
    </div>
  );
}
