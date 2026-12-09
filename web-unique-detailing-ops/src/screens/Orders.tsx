import { CalendarDays, CarFront, List, Plus, Search } from "lucide-react";
import { useMemo, useState } from "react";

import {
  BrandCard,
  EmptyState,
  FilterPills,
  PrimaryButton,
  ProgressBar,
  Segmented,
  StatusBadge,
  VehicleThumb,
} from "@/components/brand";
import {
  CellStack,
  DataTable,
  Toolbar,
  ToolbarSearch,
  type Column,
} from "@/components/DataTable";
import { Screen } from "@/components/Shell";
import {
  canSeeMoney,
  completedStepCount,
  isInStudio,
  jobProgress,
  type Job,
  type JobStatus,
} from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

import { L10n, live } from "@/lib/domain";
type Filter = "all" | "scheduled" | "studio" | "ready" | "done";
type Mode = "list" | "schedule";

const filters: { id: Filter; label: string }[] = live(() => ([
  { id: "all", label: L10n.t("Visi", "All", "Все") },
  { id: "scheduled", label: L10n.t("Rezervacijos", "Bookings", "Записи") },
  { id: "studio", label: L10n.t("Studijoje", "In studio", "В студии") },
  { id: "ready", label: L10n.t("Paruošti", "Ready", "Готовы") },
  { id: "done", label: L10n.t("Atiduoti", "Handed over", "Выданы") },
]));

const matches = (job: Job, filter: Filter): boolean => {
  switch (filter) {
    case "all":
      return true;
    case "scheduled":
      return job.status === "scheduled";
    case "studio":
      return isInStudio(job.status) && job.status !== "ready";
    case "ready":
      return job.status === "ready";
    case "done":
      return job.status === "done";
  }
};

/**
 * Orders — today's queue with lifecycle filters and a List/Schedule toggle:
 * the bay schedule lives in the same section, it is not a separate module.
 */
export function Orders({
  onOpenJob,
  onNewOrder,
}: {
  onOpenJob: (id: string) => void;
  onNewOrder: () => void;
}) {
  const store = useStore();
  const [filter, setFilter] = useState<Filter>("all");
  const [mode, setMode] = useState<Mode>("list");
  const [query, setQuery] = useState("");
  const showsMoney = canSeeMoney(store.role);

  const visible = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return store.todayJobs.filter((job) => {
      if (!matches(job, filter)) return false;
      if (!needle) return true;
      return (
        job.plate.toLowerCase().includes(needle) ||
        job.vehicle.toLowerCase().includes(needle) ||
        job.customerName.toLowerCase().includes(needle) ||
        job.service.toLowerCase().includes(needle)
      );
    });
  }, [filter, query, store.todayJobs]);

  /**
   * The desktop columns. A manager reconciling the day compares thirty orders
   * at once; thirty stacked cards make that impossible, so past 1280px the same
   * data becomes a sortable table with money in a tabular column.
   */
  const columns = useMemo<Column<Job>[]>(() => {
    const list: Column<Job>[] = [
      {
        id: "vehicle",
        header: L10n.t("Automobilis", "Car", "Машина"),
        sortValue: (job) => job.vehicle,
        cell: (job) => (
          <CellStack
            title={job.vehicle}
            subtitle={`${job.customerName} · ${job.plate}`}
            leading={<VehicleThumb assetName={job.assetName} size="sm" />}
          />
        ),
      },
      {
        id: "status",
        header: L10n.t("Etapas", "Stage", "Стадия"),
        width: "w-[122px]",
        sortValue: (job) => job.status,
        cell: (job) => <StatusBadge status={job.status} compact />,
      },
      {
        id: "time",
        header: L10n.t("Laikas", "Time", "Время"),
        width: "w-[118px]",
        sortValue: (job) => job.start,
        cell: (job) => (
          <span className="tnum whitespace-nowrap text-ink-secondary">
            {fmt.timeRange(job.start, job.end)}
          </span>
        ),
      },
      {
        id: "bay",
        header: L10n.t("Boksas", "Bay", "Бокс"),
        width: "w-[72px]",
        sortValue: (job) => job.bay,
        cell: (job) => <span className="tnum text-ink-secondary">{job.bay}</span>,
      },
      {
        id: "service",
        header: L10n.t("Paslauga", "Service", "Услуга"),
        hideBelow: "xl",
        sortValue: (job) => job.service,
        cell: (job) => (
          <span className="block max-w-[220px] truncate text-ink-secondary">{job.service}</span>
        ),
      },
      {
        id: "master",
        header: L10n.t("Meistras", "Technician", "Мастер"),
        hideBelow: "2xl",
        sortValue: (job) => job.assignedTo,
        cell: (job) => (
          <span className="block max-w-[150px] truncate text-ink-secondary">
            {job.assignedTo}
          </span>
        ),
      },
      {
        id: "progress",
        header: L10n.t("Etapai", "Steps", "Этапы"),
        width: "w-[128px]",
        sortValue: (job) => jobProgress(job),
        cell: (job) => (
          <div className="flex items-center gap-2">
            <ProgressBar
              value={jobProgress(job)}
              tone={job.status === "done" ? "success" : "accent"}
              height={5}
            />
            <span className="tnum w-[34px] shrink-0 text-right text-[11.5px] text-ink-secondary">
              {completedStepCount(job)}/{job.steps.length}
            </span>
          </div>
        ),
      },
    ];

    if (showsMoney) {
      list.push({
        id: "price",
        header: L10n.t("Suma", "Amount", "Сумма"),
        align: "right",
        width: "w-[118px]",
        sortValue: (job) => job.price,
        cell: (job) => {
          const due = store.dueAmount(job);
          return (
            <div className="flex flex-col items-end">
              <span className="tnum font-semibold">{fmt.money(job.price)}</span>
              {due > 0 ? (
                <span className="tnum text-[11px] font-semibold text-accent">
                  {L10n.t("skola", "debt", "долг")}{" "}{fmt.money(due)}
                </span>
              ) : null}
            </div>
          );
        },
      });
    }

    return list;
  }, [showsMoney, store]);

  const counts = useMemo(
    () =>
      filters.map((entry) => ({
        ...entry,
        count: store.todayJobs.filter((job) => matches(job, entry.id)).length,
      })),
    [store.todayJobs],
  );

  return (
    <Screen
      title={L10n.t("Užsakymai", "Orders", "Заказы")}
      subtitle={fmt.longDate(new Date())}
      wide
      actionBar={
        store.can("orders.create") ? (
          <PrimaryButton icon={Plus} onClick={onNewOrder}>
            {L10n.t("Nauja rezervacija", "New booking", "Новая запись")}
          </PrimaryButton>
        ) : undefined
      }
    >
      <div className="flex flex-col gap-3">
        <Segmented<Mode>
          value={mode}
          onChange={setMode}
          options={[
            { id: "list", label: L10n.t("Sąrašas", "List", "Список") },
            { id: "schedule", label: L10n.t("Grafikas", "Schedule", "График") },
          ]}
        />

        {mode === "list" ? (
          <>
            <Toolbar>
              <ToolbarSearch
                value={query}
                onChange={setQuery}
                placeholder={L10n.t("Valst. numeris, klientas, paslauga", "Plate, client, service", "Госномер, клиент, услуга")}
                icon={Search}
              />
            </Toolbar>
            <FilterPills<Filter> options={counts} value={filter} onChange={setFilter} />

            {/* Desktop: one scannable table. */}
            <div className="hidden xl:block">
              <DataTable<Job>
                rows={visible}
                columns={columns}
                onRowClick={(job) => onOpenJob(job.id)}
                initialSort={{ column: "time", direction: "asc" }}
                rowTone={(job) =>
                  showsMoney && store.dueAmount(job) > 0 && job.status === "done"
                    ? "accent"
                    : null
                }
                emptyState={
                  <EmptyState
                    icon={CarFront}
                    title={L10n.t("Įrašų nėra", "No records", "Записей нет")}
                    message={L10n.t("Šiame etape šiuo metu automobilių nėra.", "No cars at this stage right now.", "В этой стадии сейчас нет машин.")}
                  />
                }
              />
            </div>

            {/* Phone and tablet: the card list, which is the right shape for touch. */}
            <div className="xl:hidden">
            {visible.length === 0 ? (
              <BrandCard>
                <EmptyState
                  icon={CarFront}
                  title={L10n.t("Įrašų nėra", "No records", "Записей нет")}
                  message={L10n.t("Šiame etape šiuo metu automobilių nėra.", "No cars at this stage right now.", "В этой стадии сейчас нет машин.")}
                />
              </BrandCard>
            ) : (
              <div className="grid grid-cols-1 gap-3 lg:grid-cols-2">
                {visible.map((job) => (
                  <button
                    key={job.id}
                    type="button"
                    onClick={() => onOpenJob(job.id)}
                    className="brand-pressable w-full min-w-0 text-left"
                  >
                    <BrandCard className="card-hover h-full">
                      <div className="flex gap-3">
                        <VehicleThumb assetName={job.assetName} plate={job.plate} />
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
                            <span className="truncate">{L10n.t("Boksas", "Bay", "Бокс")}{" "}{job.bay} · {job.assignedTo}</span>
                            <span className="tnum">{fmt.timeRange(job.start, job.end)}</span>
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
                          {completedStepCount(job)}/{job.steps.length} {L10n.t("etapų", "steps", "этапов")}
                        </span>
                        <span className="flex-1" />
                        {showsMoney ? (
                          <span className="tnum text-[13px] font-semibold">
                            {fmt.money(job.price)}
                          </span>
                        ) : null}
                      </div>
                    </BrandCard>
                  </button>
                ))}
              </div>
            )}
            </div>
          </>
        ) : (
          <Schedule onOpenJob={onOpenJob} />
        )}
      </div>
    </Screen>
  );
}

/** The bay schedule: every bay fits without sideways scrolling on a tablet. */
function Schedule({ onOpenJob }: { onOpenJob: (id: string) => void }) {
  const store = useStore();
  const jobs = store.todayJobs;
  const bays = useMemo(() => {
    const set = new Set<number>(jobs.map((job) => job.bay));
    if (set.size === 0) return [1, 2, 3];
    return Array.from(set).sort((a, b) => a - b);
  }, [jobs]);

  const START_HOUR = 8;
  const END_HOUR = 21;
  const hours = END_HOUR - START_HOUR;

  const offset = (iso: string): number => {
    const date = new Date(iso);
    return ((date.getHours() + date.getMinutes() / 60 - START_HOUR) / hours) * 100;
  };
  const span = (start: string, end: string): number => {
    const from = new Date(start).getTime();
    const to = new Date(end).getTime();
    return Math.max(((to - from) / 3_600_000 / hours) * 100, 4);
  };

  if (jobs.length === 0) {
    return (
      <BrandCard>
        <EmptyState
          icon={CalendarDays}
          title={L10n.t("Grafikas tuščias", "Schedule is empty", "График пуст")}
          message={L10n.t("Šiandien boksuose suplanuotų automobilių nėra.", "No cars scheduled in the bays today.", "Сегодня в боксах нет запланированных машин.")}
        />
      </BrandCard>
    );
  }

  return (
    <BrandCard>
      <div className="flex flex-col gap-3">
        {/* Hour ruler */}
        <div className="flex pl-[68px]">
          {Array.from({ length: hours }, (_, index) => (
            <span
              key={index}
              className="tnum flex-1 text-[10px] text-ink-tertiary"
              style={{ minWidth: 0 }}
            >
              {`${START_HOUR + index}`.padStart(2, "0")}
            </span>
          ))}
        </div>

        {bays.map((bay) => (
          <div key={bay} className="flex items-center gap-3">
            <span className="w-[56px] shrink-0 text-[12px] font-semibold text-ink-secondary">
              {L10n.t("Boksas", "Bay", "Бокс")}{" "}{bay}
            </span>
            <div className="relative h-12 min-w-0 flex-1 overflow-hidden rounded-control bg-canvas">
              {jobs
                .filter((job) => job.bay === bay)
                .map((job) => (
                  <button
                    key={job.id}
                    type="button"
                    onClick={() => onOpenJob(job.id)}
                    title={`${job.vehicle} · ${fmt.timeRange(job.start, job.end)}`}
                    className={`brand-pressable absolute top-1 flex h-10 items-center overflow-hidden rounded-[9px] px-2 text-left ${
                      job.status === "done"
                        ? "bg-success/85"
                        : job.status === "inProgress"
                          ? "bg-accent"
                          : "bg-elevated"
                    }`}
                    style={{
                      left: `${Math.max(offset(job.start), 0)}%`,
                      width: `${span(job.start, job.end)}%`,
                    }}
                  >
                    <span
                      className={`truncate text-[11px] font-semibold ${
                        job.status === "scheduled" || job.status === "checkedIn"
                          ? "text-ink"
                          : "text-white"
                      }`}
                    >
                      {job.vehicle}
                    </span>
                  </button>
                ))}
            </div>
          </div>
        ))}

        <div className="flex flex-wrap gap-3 border-t border-divider pt-2.5 text-[11px] text-ink-secondary">
          <Legend tone="bg-elevated" label={L10n.t("Užregistruotas", "Booked", "Записан")} />
          <Legend tone="bg-accent" label={L10n.t("Vykdoma", "In progress", "В работе")} />
          <Legend tone="bg-success/85" label={L10n.t("Atiduotas", "Handed over", "Выдан")} />
        </div>
      </div>
    </BrandCard>
  );
}

function Legend({ tone, label }: { tone: string; label: string }) {
  return (
    <span className="flex items-center gap-1.5">
      <span className={`h-2.5 w-4 rounded-[3px] ${tone}`} />
      {label}
    </span>
  );
}

export { List as ListIcon };
export type { JobStatus };
