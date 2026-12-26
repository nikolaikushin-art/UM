/**
 * Booking calendar: Day (by bay), Week, Work week, Month and Agenda views over
 * the same `store.jobs`. Bookings are moved by drag and drop (day/week), edited
 * in a sheet (date, time, duration, bay, master, status, notes) or cancelled;
 * bay and master clashes are detected before anything is saved.
 */
import { CalendarDays, ChevronLeft, ChevronRight, Filter, GripVertical, X } from "lucide-react";
import { useMemo, useState, type DragEvent } from "react";

import { Sheet } from "@/components/Shell";
import {
  BrandCard,
  EmptyState,
  ErrorBanner,
  Field,
  FilterPills,
  PrimaryButton,
  SecondaryButton,
  Segmented,
  StatusBadge,
  SuccessBanner,
  inputClass,
} from "@/components/brand";
import {
  WORK_END,
  WORK_START,
  activeFilterCount,
  applyFilters,
  bayConflicts,
  emptyFilters,
  fromDateInput,
  jobsOnDay,
  moveJob,
  outsideHours,
  sameDay,
  shiftAnchor,
  snapToSlot,
  staffConflicts,
  startOfDay,
  calendarBays,
  type BayOption,
  toDateInput,
  toTimeInput,
  viewDays,
  type CalendarFilters,
  type CalendarView, hoursOnDay } from "@/lib/calendar";
import { L10n, jobStatusTitle, type Job, type JobStatus } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";
import { directStatuses } from "@/lib/rules";
import { activeZones, DEFAULT_ZONE_IDS, jobBayID, placeLabel } from "@/lib/zones";
import { zoneTitle } from "@/lib/zoneTitles";
import { ZoneBayPicker } from "@/components/ZoneBayPicker";
import { cn } from "@/lib/utils";

const HOURS = WORK_END - WORK_START;
const HOUR_PX = 52;

const STATUS_ORDER: JobStatus[] = ["scheduled", "checkedIn", "pending", "inProgress", "ready", "done"];

/** Colour per status, used by every view and the legend. */
const tone = (status: JobStatus): string => {
  switch (status) {
    case "scheduled":
      return "bg-elevated text-ink border border-divider";
    case "checkedIn":
      return "bg-info/85 text-white";
    case "pending":
      return "bg-warning/90 text-white";
    case "inProgress":
      return "bg-fill-accent text-white";
    case "ready":
      return "bg-fill-success text-white";
    case "done":
      return "bg-success/45 text-white";
  }
};

const dot = (status: JobStatus): string => {
  switch (status) {
    case "scheduled":
      return "bg-ink-tertiary";
    case "checkedIn":
      return "bg-info";
    case "pending":
      return "bg-warning";
    case "inProgress":
      return "bg-accent";
    case "ready":
      return "bg-success";
    case "done":
      return "bg-success/45";
  }
};

const hourOf = (iso: string): number => {
  const date = new Date(iso);
  return date.getHours() + date.getMinutes() / 60;
};

const durationHours = (job: Job): number => (new Date(job.end).getTime() - new Date(job.start).getTime()) / 3_600_000;

/** Side-by-side lanes for overlapping bookings in one day column. */
const lanes = (jobs: Job[]): Map<string, { lane: number; of: number }> => {
  const result = new Map<string, { lane: number; of: number }>();
  const sorted = [...jobs].sort((a, b) => a.start.localeCompare(b.start));
  let group: Job[] = [];
  let groupEnd = 0;
  const flush = () => {
    const ends: number[] = [];
    const assigned: [Job, number][] = [];
    for (const job of group) {
      const start = new Date(job.start).getTime();
      let lane = ends.findIndex((end) => end <= start);
      if (lane === -1) {
        lane = ends.length;
        ends.push(0);
      }
      ends[lane] = new Date(job.end).getTime();
      assigned.push([job, lane]);
    }
    for (const [job, lane] of assigned) result.set(job.id, { lane, of: ends.length });
    group = [];
  };
  for (const job of sorted) {
    const start = new Date(job.start).getTime();
    if (group.length && start >= groupEnd) flush();
    group.push(job);
    groupEnd = Math.max(groupEnd, new Date(job.end).getTime());
  }
  if (group.length) flush();
  return result;
};

const viewTitle = (view: CalendarView, anchor: Date): string => {
  const days = viewDays(view, anchor);
  if (view === "day") return `${fmt.weekdayName(anchor)}, ${fmt.longDate(anchor)}`;
  if (view === "month") {
    const name = anchor.toLocaleDateString(L10n.locale, { month: "long", year: "numeric" });
    return name.charAt(0).toUpperCase() + name.slice(1);
  }
  return `${fmt.longDate(days[0])} – ${fmt.longDate(days[days.length - 1])}`;
};

export function Calendar({
  onOpenJob,
  onCreateAt,
}: {
  onOpenJob: (id: string) => void;
  onCreateAt?: (start: Date, bayID: string) => void;
}) {
  const store = useStore();
  const [view, setView] = useState<CalendarView>("day");
  const [anchor, setAnchor] = useState(() => startOfDay(new Date()));
  const [filters, setFilters] = useState<CalendarFilters>(emptyFilters);
  const [showFilters, setShowFilters] = useState(false);
  const [editing, setEditing] = useState<Job | null>(null);
  const [notice, setNotice] = useState<{ kind: "ok" | "error"; text: string } | null>(null);
  const canEdit = store.can("orders.create");

  const allJobs = store.jobs;
  const jobs = useMemo(() => applyFilters(allJobs, filters, store.bays), [allJobs, filters, store.bays]);
  // Bays come from Studio → Zones and bays; a bay kept only for old bookings still shows them.
  const allBays = useMemo(() => calendarBays(store.zones, store.bays, allJobs), [store.zones, store.bays, allJobs]);
  const bays = useMemo(
    () => allBays.filter((bay) => (!filters.zone || bay.zoneId === filters.zone) && (!filters.bay || bay.id === filters.bay)),
    [allBays, filters.zone, filters.bay],
  );
  const bookable = useMemo(() => allBays.filter((bay) => bay.bookable), [allBays]);
  const zonesInUse = useMemo(() => activeZones(store.zones), [store.zones]);
  const label = (job: Job) => placeLabel(store.zones, store.bays, job, L10n.t("Boksas", "Bay", "Бокс"));
  const days = viewDays(view, anchor);
  const masters = useMemo(
    () => Array.from(new Set(store.staff.filter((m) => m.isActive).map((m) => m.fullName))).sort(),
    [store.staff],
  );
  const services = useMemo(() => Array.from(new Set(store.services.map((s) => s.name))).sort(), [store.services]);
  const filterCount = activeFilterCount(filters);

  /** Reschedules after checking bay clashes; master clashes only warn. */
  const reschedule = (job: Job, start: Date, bay?: BayOption) => {
    if (bay && !bay.bookable) {
      setNotice({ kind: "error", text: L10n.t(`${bay.label} išjungtas — rezervuoti negalima.`, `${bay.label} is deactivated — no bookings.`, `${bay.label} отключён — запись невозможна.`) });
      return;
    }
    const moved = moveJob(job, start, bay);
    const from = new Date(moved.start);
    const to = new Date(moved.end);
    const clash = bayConflicts(allJobs, jobBayID(moved), from, to, job.id);
    if (clash.length) {
      setNotice({
        kind: "error",
        text: L10n.t(
          `${label(moved)} užimtas: ${clash[0].vehicle} ${fmt.timeRange(clash[0].start, clash[0].end)}.`,
          `${label(moved)} is taken: ${clash[0].vehicle} ${fmt.timeRange(clash[0].start, clash[0].end)}.`,
          `${label(moved)} занят: ${clash[0].vehicle} ${fmt.timeRange(clash[0].start, clash[0].end)}.`,
        ),
      });
      return;
    }
    store.updateJob(moved);
    const busy = staffConflicts(allJobs, moved.assignedTo, from, to, job.id);
    setNotice({
      kind: busy.length ? "error" : "ok",
      text: busy.length
        ? L10n.t(
            `Perkelta, bet ${moved.assignedTo} tuo metu dirba su ${busy[0].vehicle}.`,
            `Moved, but ${moved.assignedTo} is busy with ${busy[0].vehicle} then.`,
            `Перенесено, но ${moved.assignedTo} в это время занят ${busy[0].vehicle}.`,
          )
        : L10n.t(
            `${moved.vehicle}: ${fmt.longDate(from)} ${fmt.timeRange(moved.start, moved.end)}, ${label(moved)}.`,
            `${moved.vehicle}: ${fmt.longDate(from)} ${fmt.timeRange(moved.start, moved.end)}, ${label(moved)}.`,
            `${moved.vehicle}: ${fmt.longDate(from)} ${fmt.timeRange(moved.start, moved.end)}, ${label(moved)}.`,
          ),
    });
  };

  const onDragStart = (event: DragEvent, job: Job) => {
    event.dataTransfer.setData("text/plain", job.id);
    event.dataTransfer.effectAllowed = "move";
  };
  const dropped = (event: DragEvent): Job | undefined => {
    event.preventDefault();
    const id = event.dataTransfer.getData("text/plain");
    return allJobs.find((job) => job.id === id);
  };

  const firstFreeBay = (start: Date): string => {
    const end = new Date(start.getTime() + 2 * 3_600_000);
    const pool = bays.filter((bay) => bay.bookable).length ? bays.filter((bay) => bay.bookable) : bookable;
    return (pool.find((bay) => bayConflicts(allJobs, bay.id, start, end).length === 0) ?? pool[0])?.id ?? "";
  };

  const viewOptions: { id: CalendarView; label: string }[] = [
    { id: "day", label: L10n.t("Diena", "Day", "День") },
    { id: "week", label: L10n.t("Savaitė", "Week", "Неделя") },
    { id: "workweek", label: L10n.t("Darbo d.", "Work week", "Будни") },
    { id: "month", label: L10n.t("Mėnuo", "Month", "Месяц") },
    { id: "agenda", label: L10n.t("Darbotvarkė", "Agenda", "Повестка") },
  ];

  return (
    <div className="flex flex-col gap-3" data-testid="calendar">
      {/* Navigation */}
      <BrandCard>
        <div className="flex flex-col gap-3">
          <div className="flex flex-wrap items-center gap-2">
            <button
              type="button"
              aria-label={L10n.t("Ankstesnis", "Previous", "Назад")}
              onClick={() => setAnchor((a) => shiftAnchor(view, a, -1))}
              className="brand-pressable brand-focus flex h-10 w-10 items-center justify-center rounded-control border border-divider text-ink"
            >
              <ChevronLeft size={18} />
            </button>
            <button
              type="button"
              onClick={() => setAnchor(startOfDay(new Date()))}
              className="brand-pressable brand-focus h-10 rounded-control border border-divider px-3 text-[13px] font-semibold text-ink"
            >
              {L10n.t("Šiandien", "Today", "Сегодня")}
            </button>
            <button
              type="button"
              aria-label={L10n.t("Kitas", "Next", "Вперёд")}
              onClick={() => setAnchor((a) => shiftAnchor(view, a, 1))}
              className="brand-pressable brand-focus flex h-10 w-10 items-center justify-center rounded-control border border-divider text-ink"
            >
              <ChevronRight size={18} />
            </button>
            <h2
              className="order-last min-w-0 basis-full truncate px-1 text-[16px] font-bold text-ink sm:order-none sm:flex-1 sm:basis-auto"
              data-testid="calendar-title"
            >
              {viewTitle(view, anchor)}
            </h2>
            <input
              type="date"
              aria-label={L10n.t("Pasirinkti datą", "Pick a date", "Выбрать дату")}
              value={toDateInput(anchor)}
              onChange={(event) => {
                const date = fromDateInput(event.target.value);
                if (date) setAnchor(date);
              }}
              className={cn(inputClass, "h-10 min-h-0 w-auto flex-1 text-[13px] sm:flex-none")}
            />
            <button
              type="button"
              onClick={() => setShowFilters((v) => !v)}
              className={cn(
                "brand-pressable brand-focus flex h-10 items-center gap-1.5 rounded-control border px-3 text-[13px] font-semibold",
                filterCount ? "border-accent text-accent" : "border-divider text-ink",
              )}
            >
              <Filter size={15} />
              {L10n.t("Filtrai", "Filters", "Фильтры")}
              {filterCount ? <span className="tnum">({filterCount})</span> : null}
            </button>
          </div>
          {/* Pills scroll sideways on a phone instead of squeezing the labels. */}
          <div className="sm:hidden">
            <FilterPills<CalendarView> options={viewOptions} value={view} onChange={setView} />
          </div>
          <div className="hidden sm:block">
            <Segmented<CalendarView> options={viewOptions} value={view} onChange={setView} />
          </div>

          {showFilters ? (
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-6" data-testid="calendar-filters">
              <input
                className={cn(inputClass, "min-h-[40px] text-[14px]")}
                placeholder={L10n.t("Klientas, auto, numeris, tel.", "Client, car, plate, phone", "Клиент, авто, номер, тел.")}
                value={filters.query}
                onChange={(e) => setFilters((f) => ({ ...f, query: e.target.value }))}
              />
              <select
                className={cn(inputClass, "min-h-[40px] text-[14px]")}
                value={filters.assignee}
                aria-label={L10n.t("Meistras", "Master", "Мастер")}
                onChange={(e) => setFilters((f) => ({ ...f, assignee: e.target.value }))}
              >
                <option value="">{L10n.t("Visi meistrai", "All masters", "Все мастера")}</option>
                {masters.map((name) => (
                  <option key={name} value={name}>
                    {name}
                  </option>
                ))}
              </select>
              <select
                className={cn(inputClass, "min-h-[40px] text-[14px]")}
                value={filters.service}
                aria-label={L10n.t("Paslauga", "Service", "Услуга")}
                onChange={(e) => setFilters((f) => ({ ...f, service: e.target.value }))}
              >
                <option value="">{L10n.t("Visos paslaugos", "All services", "Все услуги")}</option>
                {services.map((name) => (
                  <option key={name} value={name}>
                    {name}
                  </option>
                ))}
              </select>
              <select
                className={cn(inputClass, "min-h-[40px] text-[14px]")}
                value={filters.status}
                aria-label={L10n.t("Būsena", "Status", "Статус")}
                onChange={(e) => setFilters((f) => ({ ...f, status: e.target.value as JobStatus | "" }))}
              >
                <option value="">{L10n.t("Visos būsenos", "All statuses", "Все статусы")}</option>
                {STATUS_ORDER.map((status) => (
                  <option key={status} value={status}>
                    {jobStatusTitle[status]}
                  </option>
                ))}
              </select>
              <select
                className={cn(inputClass, "min-h-[40px] text-[14px]")}
                value={filters.zone}
                aria-label={L10n.t("Zona", "Zone", "Зона")}
                onChange={(e) => setFilters((f) => ({ ...f, zone: e.target.value, bay: "" }))}
              >
                <option value="">{L10n.t("Visos zonos", "All zones", "Все зоны")}</option>
                {zonesInUse.map((zone) => (
                  <option key={zone.id} value={zone.id}>
                    {zoneTitle(zone.name)}
                  </option>
                ))}
              </select>
              <div className="flex gap-2">
                <select
                  className={cn(inputClass, "min-h-[40px] text-[14px]")}
                  value={filters.bay}
                  aria-label={L10n.t("Boksas", "Bay", "Бокс")}
                  onChange={(e) => setFilters((f) => ({ ...f, bay: e.target.value }))}
                >
                  <option value="">{L10n.t("Visi boksai", "All bays", "Все боксы")}</option>
                  {allBays
                    .filter((bay) => !filters.zone || bay.zoneId === filters.zone)
                    .map((bay) => (
                      <option key={bay.id} value={bay.id}>
                        {filters.zone ? bay.bayName : bay.label}
                      </option>
                    ))}
                </select>
                {filterCount ? (
                  <button
                    type="button"
                    aria-label={L10n.t("Išvalyti filtrus", "Clear filters", "Сбросить фильтры")}
                    onClick={() => setFilters(emptyFilters)}
                    className="brand-pressable flex h-10 w-10 shrink-0 items-center justify-center rounded-control border border-divider text-ink-secondary"
                  >
                    <X size={16} />
                  </button>
                ) : null}
              </div>
            </div>
          ) : null}
        </div>
      </BrandCard>

      {notice ? (
        <div onClick={() => setNotice(null)} role="status">
          {notice.kind === "ok" ? <SuccessBanner message={notice.text} /> : <ErrorBanner message={notice.text} />}
        </div>
      ) : null}

      {view === "day" ? (
        <DayView
          day={days[0]}
          jobs={jobsOnDay(jobs, days[0])}
          bays={bays.filter((bay) => bay.bookable || jobsOnDay(jobs, days[0]).some((job) => jobBayID(job) === bay.id))}
          canEdit={canEdit}
          onOpen={(job) => (canEdit ? setEditing(job) : onOpenJob(job.id))}
          onDragStart={onDragStart}
          onDrop={(event, bay, hour) => {
            const job = dropped(event);
            if (job) reschedule(job, snapToSlot(days[0], hour), bay);
          }}
          onCreate={(bay, hour) => onCreateAt?.(snapToSlot(days[0], hour), bay.id)}
        />
      ) : null}

      {view === "week" || view === "workweek" ? (
        <WeekView
          days={days}
          jobs={jobs}
          canEdit={canEdit}
          onOpen={(job) => (canEdit ? setEditing(job) : onOpenJob(job.id))}
          onDragStart={onDragStart}
          onDrop={(event, day, hour) => {
            const job = dropped(event);
            if (job) reschedule(job, snapToSlot(day, hour));
          }}
          onCreate={(day, hour) => {
            const start = snapToSlot(day, hour);
            onCreateAt?.(start, firstFreeBay(start));
          }}
          onPickDay={(day) => {
            setAnchor(day);
            setView("day");
          }}
        />
      ) : null}

      {view === "month" ? (
        <MonthView
          anchor={anchor}
          days={days}
          jobs={jobs}
          onPickDay={(day) => {
            setAnchor(day);
            setView("day");
          }}
          onOpen={(job) => (canEdit ? setEditing(job) : onOpenJob(job.id))}
        />
      ) : null}

      {view === "agenda" ? (
        <AgendaView days={days} jobs={jobs} onOpen={(job) => onOpenJob(job.id)} onEdit={canEdit ? setEditing : undefined} />
      ) : null}

      <div className="flex flex-wrap gap-3 px-1 text-[11px] text-ink-secondary">
        {STATUS_ORDER.map((status) => (
          <span key={status} className="flex items-center gap-1.5">
            <span className={cn("h-2.5 w-2.5 rounded-full", dot(status))} />
            {jobStatusTitle[status]}
          </span>
        ))}
        {canEdit ? (
          <span className="flex items-center gap-1 text-ink-tertiary">
            <GripVertical size={12} />
            {L10n.t("Tempkite rezervaciją, kad perkeltumėte", "Drag a booking to move it", "Перетащите запись, чтобы перенести")}
          </span>
        ) : null}
      </div>

      {editing ? (
        <BookingSheet
          job={editing}
          bays={allBays.filter((bay) => bay.bookable || bay.id === jobBayID(editing))}
          masters={masters}
          onClose={() => setEditing(null)}
          onOpenOrder={() => {
            const id = editing.id;
            setEditing(null);
            onOpenJob(id);
          }}
          onSaved={(text) => setNotice({ kind: "ok", text })}
        />
      ) : null}
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Day: one row per bay, hours across                                         */
/* -------------------------------------------------------------------------- */

function DayView({
  day,
  jobs,
  bays,
  canEdit,
  onOpen,
  onDragStart,
  onDrop,
  onCreate,
}: {
  day: Date;
  jobs: Job[];
  bays: BayOption[];
  canEdit: boolean;
  onOpen: (job: Job) => void;
  onDragStart: (event: DragEvent, job: Job) => void;
  onDrop: (event: DragEvent, bay: BayOption, hour: number) => void;
  onCreate: (bay: BayOption, hour: number) => void;
}) {
  const hourAt = (event: { clientX: number; currentTarget: EventTarget }) => {
    const rect = (event.currentTarget as HTMLElement).getBoundingClientRect();
    return WORK_START + ((event.clientX - rect.left) / rect.width) * HOURS;
  };
  const now = new Date();
  const nowPct = sameDay(now, day) ? ((now.getHours() + now.getMinutes() / 60 - WORK_START) / HOURS) * 100 : -1;
  const booked = jobs.reduce((sum, job) => sum + durationHours(job), 0);

  return (
    <BrandCard>
      <div className="thin-scroll overflow-x-auto">
        <div className="flex min-w-[720px] flex-col gap-2">
          <div className="flex items-center justify-between pb-1 text-[12px] text-ink-secondary">
            <span>
              {L10n.t(`Rezervacijų: ${jobs.length}`, `Bookings: ${jobs.length}`, `Записей: ${jobs.length}`)}
              {" · "}
              {L10n.t(
                `užimta ${booked.toFixed(1)} h iš ${bays.length * HOURS} h`,
                `booked ${booked.toFixed(1)} h of ${bays.length * HOURS} h`,
                `занято ${booked.toFixed(1)} ч из ${bays.length * HOURS} ч`,
              )}
            </span>
          </div>
          <div className="flex pl-[108px]">
            {Array.from({ length: HOURS }, (_, i) => (
              <span key={i} className="tnum flex-1 text-[10px] text-ink-tertiary">
                {`${WORK_START + i}`.padStart(2, "0")}
              </span>
            ))}
          </div>
          {bays.map((bay, index) => (
            <div key={bay.id} className="flex flex-col gap-1">
              {bay.zoneName && bay.zoneId !== bays[index - 1]?.zoneId ? (
                <span className="pt-2 text-[11px] font-bold uppercase tracking-wide text-ink-tertiary" data-testid={`zone-header-${bay.zoneId}`}>
                  {bay.zoneName}
                </span>
              ) : null}
            <div className="flex items-center gap-3">
              <span
                className={cn("w-[96px] shrink-0 truncate text-[12px] font-semibold", bay.bookable ? "text-ink-secondary" : "text-ink-tertiary line-through")}
                title={bay.label}
              >
                {bay.bayName}
              </span>
              <div
                data-testid={`bay-row-${bay.id}`}
                className="relative h-14 min-w-0 flex-1 overflow-hidden rounded-control bg-canvas"
                style={{
                  backgroundImage: `repeating-linear-gradient(to right, rgb(var(--divider)) 0 1px, transparent 1px calc(100% / ${HOURS}))`,
                }}
                onDragOver={(event) => canEdit && bay.bookable && event.preventDefault()}
                onDrop={(event) => canEdit && onDrop(event, bay, hourAt(event))}
                onClick={(event) => {
                  if (canEdit && bay.bookable && event.target === event.currentTarget) onCreate(bay, hourAt(event));
                }}
              >
                {nowPct >= 0 && nowPct <= 100 ? (
                  <span className="pointer-events-none absolute inset-y-0 w-0.5 bg-accent" style={{ left: `${nowPct}%` }} />
                ) : null}
                {jobs
                  .filter((job) => jobBayID(job) === bay.id)
                  .map((job) => (
                    <button
                      key={job.id}
                      type="button"
                      draggable={canEdit}
                      onDragStart={(event) => onDragStart(event, job)}
                      onClick={() => onOpen(job)}
                      title={`${job.vehicle} · ${job.plate} · ${job.service} · ${fmt.timeRange(job.start, job.end)} · ${job.assignedTo}`}
                      className={cn(
                        "brand-pressable absolute top-1 flex h-12 flex-col justify-center overflow-hidden rounded-[9px] px-2 text-left",
                        tone(job.status),
                        canEdit && "cursor-grab active:cursor-grabbing",
                      )}
                      style={{
                        left: `${((hoursOnDay(job, day).from - WORK_START) / HOURS) * 100}%`,
                        width: `${Math.max(((hoursOnDay(job, day).to - hoursOnDay(job, day).from) / HOURS) * 100, 4)}%`,
                      }}
                    >
                      <span className="truncate text-[11px] font-semibold">{job.vehicle}</span>
                      <span className="truncate text-[10px] opacity-80">
                        {fmt.timeRange(job.start, job.end)} · {job.assignedTo}
                      </span>
                    </button>
                  ))}
              </div>
            </div>
            </div>
          ))}
          {bays.length === 0 ? (
            <p className="pt-1 text-center text-[12px] text-ink-tertiary">
              {L10n.t(
                "Nėra aktyvių boksų. Juos sukonfigūruokite: Studija → Zonos ir boksai.",
                "No active bays. Set them up in Studio → Zones and bays.",
                "Нет активных боксов. Настройте их: Студия → Зоны и боксы.",
              )}
            </p>
          ) : null}
          {jobs.length === 0 ? (
            <p className="pt-1 text-center text-[12px] text-ink-tertiary">
              {L10n.t(
                "Šią dieną rezervacijų nėra. Spustelėkite laisvą vietą, kad sukurtumėte.",
                "No bookings this day. Click a free slot to create one.",
                "В этот день записей нет. Нажмите на свободное место, чтобы создать.",
              )}
            </p>
          ) : null}
        </div>
      </div>
    </BrandCard>
  );
}

/* -------------------------------------------------------------------------- */
/* Week / work week: one column per day, hours down                           */
/* -------------------------------------------------------------------------- */

function WeekView({
  days,
  jobs,
  canEdit,
  onOpen,
  onDragStart,
  onDrop,
  onCreate,
  onPickDay,
}: {
  days: Date[];
  jobs: Job[];
  canEdit: boolean;
  onOpen: (job: Job) => void;
  onDragStart: (event: DragEvent, job: Job) => void;
  onDrop: (event: DragEvent, day: Date, hour: number) => void;
  onCreate: (day: Date, hour: number) => void;
  onPickDay: (day: Date) => void;
}) {
  const store = useStore();
  const hourAt = (event: { clientY: number; currentTarget: EventTarget }) => {
    const rect = (event.currentTarget as HTMLElement).getBoundingClientRect();
    return WORK_START + (event.clientY - rect.top) / HOUR_PX;
  };
  const today = new Date();

  return (
    <BrandCard>
      <div className="thin-scroll overflow-x-auto">
        <div className="flex" style={{ minWidth: days.length * 120 + 48 }}>
          <div className="w-12 shrink-0 pt-[52px]">
            {Array.from({ length: HOURS }, (_, i) => (
              <div key={i} className="tnum text-[10px] text-ink-tertiary" style={{ height: HOUR_PX }}>
                {`${WORK_START + i}`.padStart(2, "0")}:00
              </div>
            ))}
          </div>
          {days.map((day) => {
            const dayJobs = jobsOnDay(jobs, day);
            const layout = lanes(dayJobs);
            const booked = dayJobs.reduce((sum, job) => sum + durationHours(job), 0);
            const isToday = sameDay(day, today);
            return (
              <div key={day.toISOString()} className="min-w-0 flex-1 border-l border-divider">
                <button
                  type="button"
                  onClick={() => onPickDay(day)}
                  className={cn("flex h-[52px] w-full flex-col items-center justify-center", isToday && "text-accent")}
                >
                  <span className="text-[11px] font-semibold uppercase">
                    {day.toLocaleDateString(L10n.locale, { weekday: "short" })}
                  </span>
                  <span className="tnum text-[15px] font-bold">{day.getDate()}</span>
                  <span className="tnum text-[10px] text-ink-tertiary">
                    {dayJobs.length ? `${dayJobs.length} · ${booked.toFixed(1)} h` : ""}
                  </span>
                </button>
                <div
                  className="relative"
                  style={{
                    height: HOURS * HOUR_PX,
                    backgroundImage: `repeating-linear-gradient(to bottom, rgb(var(--divider)) 0 1px, transparent 1px ${HOUR_PX}px)`,
                  }}
                  onDragOver={(event) => canEdit && event.preventDefault()}
                  onDrop={(event) => canEdit && onDrop(event, day, hourAt(event))}
                  onClick={(event) => {
                    if (canEdit && event.target === event.currentTarget) onCreate(day, hourAt(event));
                  }}
                >
                  {dayJobs.map((job) => {
                    const place = layout.get(job.id) ?? { lane: 0, of: 1 };
                    const span = hoursOnDay(job, day);
                    const top = (span.from - WORK_START) * HOUR_PX;
                    const height = Math.max((span.to - span.from) * HOUR_PX - 2, 22);
                    return (
                      <button
                        key={job.id}
                        type="button"
                        draggable={canEdit}
                        onDragStart={(event) => onDragStart(event, job)}
                        onClick={() => onOpen(job)}
                        title={`${job.vehicle} · ${job.plate} · ${job.service} · ${fmt.timeRange(job.start, job.end)} · ${job.assignedTo}`}
                        className={cn(
                          "brand-pressable absolute overflow-hidden rounded-[8px] px-1.5 py-1 text-left",
                          tone(job.status),
                          canEdit && "cursor-grab active:cursor-grabbing",
                        )}
                        style={{
                          top,
                          height,
                          left: `calc(${(place.lane / place.of) * 100}% + 2px)`,
                          width: `calc(${100 / place.of}% - 4px)`,
                        }}
                      >
                        <span className="block truncate text-[11px] font-semibold">{job.vehicle}</span>
                        <span className="block truncate text-[10px] opacity-80">
                          {fmt.time(job.start)} · {placeLabel(store.zones, store.bays, job)}
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>
            );
          })}
        </div>
      </div>
    </BrandCard>
  );
}

/* -------------------------------------------------------------------------- */
/* Month                                                                      */
/* -------------------------------------------------------------------------- */

function MonthView({
  anchor,
  days,
  jobs,
  onPickDay,
  onOpen,
}: {
  anchor: Date;
  days: Date[];
  jobs: Job[];
  onPickDay: (day: Date) => void;
  onOpen: (job: Job) => void;
}) {
  const today = new Date();
  return (
    <BrandCard>
      <div className="grid grid-cols-7 gap-px overflow-hidden rounded-control bg-divider">
        {days.slice(0, 7).map((day) => (
          <div key={`h${day.toISOString()}`} className="bg-surface py-1.5 text-center text-[11px] font-semibold uppercase text-ink-secondary">
            {day.toLocaleDateString(L10n.locale, { weekday: "short" })}
          </div>
        ))}
        {days.map((day) => {
          const dayJobs = jobsOnDay(jobs, day);
          const inMonth = day.getMonth() === anchor.getMonth();
          return (
            <div
              key={day.toISOString()}
              className={cn("flex min-h-[86px] flex-col gap-0.5 bg-surface p-1", !inMonth && "opacity-45")}
            >
              <button
                type="button"
                onClick={() => onPickDay(day)}
                className={cn(
                  "tnum self-start rounded-full px-1.5 text-[12px] font-semibold",
                  sameDay(day, today) ? "bg-fill-accent text-white" : "text-ink",
                )}
              >
                {day.getDate()}
              </button>
              {dayJobs.slice(0, 3).map((job) => (
                <button
                  key={job.id}
                  type="button"
                  onClick={() => onOpen(job)}
                  className={cn("truncate rounded-[5px] px-1 text-left text-[10px] font-semibold", tone(job.status))}
                  title={`${fmt.timeRange(job.start, job.end)} ${job.vehicle} · ${job.service}`}
                >
                  {fmt.time(job.start)} {job.vehicle}
                </button>
              ))}
              {dayJobs.length > 3 ? (
                <button type="button" onClick={() => onPickDay(day)} className="text-left text-[10px] text-ink-secondary">
                  {L10n.t(`+${dayJobs.length - 3} dar`, `+${dayJobs.length - 3} more`, `ещё +${dayJobs.length - 3}`)}
                </button>
              ) : null}
            </div>
          );
        })}
      </div>
    </BrandCard>
  );
}

/* -------------------------------------------------------------------------- */
/* Agenda: upcoming two weeks                                                 */
/* -------------------------------------------------------------------------- */

function AgendaView({
  days,
  jobs,
  onOpen,
  onEdit,
}: {
  days: Date[];
  jobs: Job[];
  onOpen: (job: Job) => void;
  onEdit?: (job: Job) => void;
}) {
  const store = useStore();
  const groups = days.map((day) => ({ day, jobs: jobsOnDay(jobs, day) })).filter((group) => group.jobs.length);
  if (!groups.length) {
    return (
      <BrandCard>
        <EmptyState
          icon={CalendarDays}
          title={L10n.t("Rezervacijų nėra", "No bookings", "Записей нет")}
          message={L10n.t("Per šias dvi savaites rezervacijų nėra.", "No bookings in these two weeks.", "За эти две недели записей нет.")}
        />
      </BrandCard>
    );
  }
  return (
    <div className="flex flex-col gap-3">
      {groups.map((group) => (
        <BrandCard key={group.day.toISOString()}>
          <p className="pb-2 text-[13px] font-bold text-ink">
            {fmt.weekdayName(group.day)}, {fmt.longDate(group.day)}
            <span className="tnum pl-2 font-normal text-ink-tertiary">{group.jobs.length}</span>
          </p>
          <div className="flex flex-col divide-y divide-divider">
            {group.jobs.map((job) => (
              <div key={job.id} className="flex items-center gap-3 py-2">
                <span className="tnum w-[92px] shrink-0 text-[13px] font-semibold text-ink">{fmt.timeRange(job.start, job.end)}</span>
                <button type="button" onClick={() => onOpen(job)} className="min-w-0 flex-1 text-left">
                  <span className="block truncate text-[14px] font-semibold text-ink">
                    {job.vehicle} <span className="font-normal text-ink-secondary">{job.plate}</span>
                  </span>
                  <span className="block truncate text-[12px] text-ink-secondary">
                    {job.service} · {job.customerName} · {placeLabel(store.zones, store.bays, job)} · {job.assignedTo}
                  </span>
                </button>
                <StatusBadge status={job.status} />
                {onEdit ? (
                  <button
                    type="button"
                    onClick={() => onEdit(job)}
                    className="brand-pressable rounded-control border border-divider px-2.5 py-1.5 text-[12px] font-semibold text-ink"
                  >
                    {L10n.t("Keisti", "Edit", "Изменить")}
                  </button>
                ) : null}
              </div>
            ))}
          </div>
        </BrandCard>
      ))}
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Edit / reschedule / cancel                                                 */
/* -------------------------------------------------------------------------- */

const DURATIONS = [0.5, 1, 1.5, 2, 3, 4, 5, 6, 8, 10, 12, 16, 24];
/** Klijavimas (wrapping) runs 6–72 h, so it gets its own, longer list. */
const WRAP_DURATIONS = [6, 8, 10, 12, 16, 24, 36, 48, 60, 72];

function BookingSheet({
  job,
  bays,
  masters,
  onClose,
  onOpenOrder,
  onSaved,
}: {
  job: Job;
  bays: BayOption[];
  masters: string[];
  onClose: () => void;
  onOpenOrder: () => void;
  onSaved: (text: string) => void;
}) {
  const store = useStore();
  const [date, setDate] = useState(toDateInput(new Date(job.start)));
  const [time, setTime] = useState(toTimeInput(new Date(job.start)));
  const [hours, setHours] = useState(() => {
    const d = durationHours(job);
    return DURATIONS.includes(d) ? d : Math.round(d * 2) / 2;
  });
  const [bay, setBay] = useState(jobBayID(job));
  const bayOption = bays.find((option) => option.id === bay);
  const where = bayOption?.label ?? placeLabel(store.zones, store.bays, job);
  const [assignee, setAssignee] = useState(job.assignedTo);
  const [status, setStatus] = useState<JobStatus>(job.status);
  const [notes, setNotes] = useState(job.notes);
  const [confirmCancel, setConfirmCancel] = useState(false);

  const day = fromDateInput(date);
  const [h, m] = time.split(":").map((part) => Number.parseInt(part, 10));
  const start = day ? new Date(day.getFullYear(), day.getMonth(), day.getDate(), h || 0, m || 0) : null;
  const end = start ? new Date(start.getTime() + hours * 3_600_000) : null;
  const bayClash = start && end ? bayConflicts(store.jobs, bay, start, end, job.id) : [];
  const staffClash = start && end ? staffConflicts(store.jobs, assignee, start, end, job.id) : [];
  const late = start && end ? outsideHours(start, end) : false;
  const canCancel = (job.status === "scheduled" || job.status === "checkedIn") && store.can("orders.delete");
  const masterOptions = masters.includes(job.assignedTo) || !job.assignedTo ? masters : [job.assignedTo, ...masters];

  const save = () => {
    if (!start || !end || bayClash.length) return;
    store.updateJob({
      ...job,
      start: start.toISOString(),
      end: end.toISOString(),
      bay: bayOption?.number ?? job.bay,
      bayId: bay,
      assignedTo: assignee,
      notes,
    });
    if (status !== job.status) store.setStatus(job.id, status);
    onSaved(
      L10n.t(
        `Išsaugota: ${job.vehicle}, ${fmt.longDate(start)} ${fmt.timeRange(start, end)}, ${where}.`,
        `Saved: ${job.vehicle}, ${fmt.longDate(start)} ${fmt.timeRange(start, end)}, ${where}.`,
        `Сохранено: ${job.vehicle}, ${fmt.longDate(start)} ${fmt.timeRange(start, end)}, ${where}.`,
      ),
    );
    onClose();
  };

  const cancelBooking = () => {
    if (store.deleteJob(job.id)) {
      // A deposit was taken: the money has to be refunded first, then the booking goes.
      onSaved(L10n.t(`${job.vehicle}: rezervacija turi mokėjimą — pirmiausia jį grąžinkite.`, `${job.vehicle}: the booking has a payment — refund it first.`, `${job.vehicle}: у записи есть оплата — сначала оформите возврат.`));
    } else {
      onSaved(L10n.t(`Rezervacija atšaukta: ${job.vehicle}.`, `Booking cancelled: ${job.vehicle}.`, `Запись отменена: ${job.vehicle}.`));
    }
    onClose();
  };

  return (
    <Sheet
      title={`${job.vehicle}${job.plate ? ` · ${job.plate}` : ""}`}
      onClose={onClose}
      footer={
        <div className="flex flex-wrap gap-2">
          <PrimaryButton onClick={save} disabled={!start || bayClash.length > 0}>
            {L10n.t("Išsaugoti", "Save", "Сохранить")}
          </PrimaryButton>
          <SecondaryButton onClick={onOpenOrder}>{L10n.t("Atidaryti užsakymą", "Open order", "Открыть заказ")}</SecondaryButton>
        </div>
      }
    >
      <div className="flex flex-col gap-4" data-testid="booking-sheet">
        <p className="text-[13px] text-ink-secondary">
          {job.service} · {job.customerName} {job.customerPhone}
        </p>
        <div className="grid grid-cols-2 gap-3">
          <Field label={L10n.t("Data", "Date", "Дата")}>
            <input type="date" className={inputClass} value={date} onChange={(e) => setDate(e.target.value)} />
          </Field>
          <Field label={L10n.t("Pradžia", "Start", "Начало")}>
            <input type="time" step={900} className={inputClass} value={time} onChange={(e) => setTime(e.target.value)} />
          </Field>
          <Field label={L10n.t("Trukmė", "Duration", "Длительность")}>
            <select className={inputClass} value={hours} onChange={(e) => setHours(Number(e.target.value))}>
              {Array.from(new Set([...(bayOption?.zoneId === DEFAULT_ZONE_IDS.wrap ? WRAP_DURATIONS : DURATIONS), hours]))
                .sort((a, b) => a - b)
                .map((value) => (
                <option key={value} value={value}>
                  {L10n.t(`${value} val.`, `${value} h`, `${value} ч`)}
                </option>
              ))}
            </select>
          </Field>
          <ZoneBayPicker options={bays} value={bay} onChange={setBay} selectClass={inputClass} />
          <Field label={L10n.t("Meistras", "Master", "Мастер")}>
            <select className={inputClass} value={assignee} onChange={(e) => setAssignee(e.target.value)}>
              <option value="">{L10n.t("Nepriskirta", "Unassigned", "Не назначен")}</option>
              {masterOptions.map((name) => (
                <option key={name} value={name}>
                  {name}
                </option>
              ))}
            </select>
          </Field>
          <Field label={L10n.t("Būsena", "Status", "Статус")}>
            {/* "Ready" and "handed over" are reached through the order's own flow
                (finish work, hand over), never by picking them here. */}
            <select
              className={inputClass}
              value={status}
              disabled={!directStatuses.includes(job.status)}
              onChange={(e) => setStatus(e.target.value as JobStatus)}
            >
              {(directStatuses.includes(job.status) ? STATUS_ORDER.filter((value) => directStatuses.includes(value)) : [job.status]).map((value) => (
                <option key={value} value={value}>
                  {jobStatusTitle[value]}
                </option>
              ))}
            </select>
          </Field>
        </div>
        <Field label={L10n.t("Vidinės pastabos", "Internal notes", "Внутренние заметки")}>
          <textarea className={cn(inputClass, "min-h-[80px] py-2")} value={notes} onChange={(e) => setNotes(e.target.value)} />
        </Field>

        {bayClash.length ? (
          <ErrorBanner
            message={L10n.t(
              `${where} tuo metu užimtas: ${bayClash.map((j) => `${j.vehicle} ${fmt.timeRange(j.start, j.end)}`).join(", ")}.`,
              `${where} is taken then: ${bayClash.map((j) => `${j.vehicle} ${fmt.timeRange(j.start, j.end)}`).join(", ")}.`,
              `${where} в это время занят: ${bayClash.map((j) => `${j.vehicle} ${fmt.timeRange(j.start, j.end)}`).join(", ")}.`,
            )}
          />
        ) : null}
        {staffClash.length ? (
          <ErrorBanner
            message={L10n.t(
              `${assignee} tuo metu dirba su ${staffClash[0].vehicle}.`,
              `${assignee} is busy with ${staffClash[0].vehicle} then.`,
              `${assignee} в это время занят ${staffClash[0].vehicle}.`,
            )}
          />
        ) : null}
        {late ? (
          <p className="text-[12px] text-warning">
            {L10n.t(
              `Už darbo valandų (${WORK_START}:00–${WORK_END}:00).`,
              `Outside working hours (${WORK_START}:00–${WORK_END}:00).`,
              `Вне рабочего времени (${WORK_START}:00–${WORK_END}:00).`,
            )}
          </p>
        ) : null}

        {canCancel ? (
          confirmCancel ? (
            <div className="flex flex-col gap-2 rounded-control border border-accent/40 p-3">
              <p className="text-[13px] text-ink">
                {L10n.t(
                  "Atšaukti šią rezervaciją? Ji bus pašalinta iš grafiko visuose įrenginiuose.",
                  "Cancel this booking? It will be removed from the schedule on every device.",
                  "Отменить эту запись? Она исчезнет из графика на всех устройствах.",
                )}
              </p>
              <div className="flex gap-2">
                <button
                  type="button"
                  onClick={cancelBooking}
                  className="brand-pressable rounded-control bg-fill-accent px-3 py-2 text-[13px] font-semibold text-white"
                >
                  {L10n.t("Taip, atšaukti", "Yes, cancel", "Да, отменить")}
                </button>
                <button
                  type="button"
                  onClick={() => setConfirmCancel(false)}
                  className="brand-pressable rounded-control border border-divider px-3 py-2 text-[13px] font-semibold text-ink"
                >
                  {L10n.t("Ne", "No", "Нет")}
                </button>
              </div>
            </div>
          ) : (
            <button
              type="button"
              onClick={() => setConfirmCancel(true)}
              className="self-start text-[13px] font-semibold text-accent"
            >
              {L10n.t("Atšaukti rezervaciją", "Cancel booking", "Отменить запись")}
            </button>
          )
        ) : null}
      </div>
    </Sheet>
  );
}
