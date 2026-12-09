import { ArrowDown, ArrowUp, ChevronsUpDown, type LucideIcon } from "lucide-react";
import { useMemo, useState, type ReactNode } from "react";

import { cn } from "@/lib/utils";

/* -------------------------------------------------------------------------- */
/* Column model                                                               */
/* -------------------------------------------------------------------------- */

export interface Column<T> {
  id: string;
  header: string;
  /** Rendered cell. Keep it to one line — a table row is scanned, not read. */
  cell: (row: T) => ReactNode;
  /** Returning a value makes the column sortable. */
  sortValue?: (row: T) => string | number;
  align?: "left" | "right";
  /** Tailwind width utility, e.g. "w-[120px]". */
  width?: string;
  /** Hide below this breakpoint so narrow windows keep the columns that matter. */
  hideBelow?: "xl" | "2xl";
}

type Direction = "asc" | "desc";

/* -------------------------------------------------------------------------- */
/* Table                                                                      */
/* -------------------------------------------------------------------------- */

/**
 * The desktop table.
 *
 * A studio manager reconciling a day's money compares thirty rows at a glance;
 * thirty stacked cards make that impossible. Money and time columns are tabular
 * and right-aligned so the digits form a column the eye can add up, the header
 * stays put while the body scrolls, and the whole row is the click target.
 */
export function DataTable<T extends { id: string }>({
  rows,
  columns,
  onRowClick,
  emptyState,
  initialSort,
  isLoading = false,
  rowTone,
  skeletonRows = 6,
}: {
  rows: T[];
  columns: Column<T>[];
  onRowClick?: (row: T) => void;
  emptyState?: ReactNode;
  initialSort?: { column: string; direction: Direction };
  isLoading?: boolean;
  /** An optional accent stripe, e.g. crimson for an unpaid order. */
  rowTone?: (row: T) => "accent" | "warning" | "success" | null;
  skeletonRows?: number;
}) {
  const [sort, setSort] = useState<{ column: string; direction: Direction } | null>(
    initialSort ?? null,
  );

  const sorted = useMemo(() => {
    if (!sort) return rows;
    const column = columns.find((entry) => entry.id === sort.column);
    if (!column?.sortValue) return rows;
    const read = column.sortValue;
    return [...rows].sort((a, b) => {
      const left = read(a);
      const right = read(b);
      const order =
        typeof left === "number" && typeof right === "number"
          ? left - right
          : String(left).localeCompare(String(right), "ru");
      return sort.direction === "asc" ? order : -order;
    });
  }, [columns, rows, sort]);

  const toggleSort = (column: Column<T>) => {
    if (!column.sortValue) return;
    setSort((current) => {
      if (current?.column !== column.id) return { column: column.id, direction: "asc" };
      if (current.direction === "asc") return { column: column.id, direction: "desc" };
      return null;
    });
  };

  if (isLoading) {
    return <TableSkeleton columns={columns.length} rows={skeletonRows} />;
  }

  if (sorted.length === 0 && emptyState) {
    return (
      <div className="overflow-hidden rounded-card border border-divider bg-surface">
        {emptyState}
      </div>
    );
  }

  return (
    <div className="overflow-hidden rounded-card border border-divider bg-surface">
      <table className="w-full border-collapse text-left">
        <thead>
          <tr className="border-b border-divider">
            {columns.map((column) => {
              const isSorted = sort?.column === column.id;
              return (
                <th
                  key={column.id}
                  scope="col"
                  className={cn(
                    "table-head px-3 py-2.5 text-[11px] font-bold uppercase tracking-[0.08em] text-ink-tertiary first:pl-4 last:pr-4",
                    column.align === "right" && "text-right",
                    column.width,
                    column.hideBelow === "xl" && "hidden xl:table-cell",
                    column.hideBelow === "2xl" && "hidden 2xl:table-cell",
                  )}
                  aria-sort={
                    isSorted ? (sort.direction === "asc" ? "ascending" : "descending") : undefined
                  }
                >
                  {column.sortValue ? (
                    <button
                      type="button"
                      onClick={() => toggleSort(column)}
                      className={cn(
                        "brand-focus inline-flex items-center gap-1 rounded transition-colors hover:text-ink",
                        column.align === "right" && "flex-row-reverse",
                        isSorted && "text-ink",
                      )}
                    >
                      {column.header}
                      {isSorted ? (
                        sort.direction === "asc" ? (
                          <ArrowUp size={11} />
                        ) : (
                          <ArrowDown size={11} />
                        )
                      ) : (
                        <ChevronsUpDown size={11} className="opacity-40" />
                      )}
                    </button>
                  ) : (
                    column.header
                  )}
                </th>
              );
            })}
          </tr>
        </thead>
        <tbody className="divide-y divide-divider">
          {sorted.map((row) => {
            const tone = rowTone?.(row) ?? null;
            return (
              <tr
                key={row.id}
                onClick={onRowClick ? () => onRowClick(row) : undefined}
                tabIndex={onRowClick ? 0 : undefined}
                onKeyDown={
                  onRowClick
                    ? (event) => {
                        if (event.key === "Enter" || event.key === " ") {
                          event.preventDefault();
                          onRowClick(row);
                        }
                      }
                    : undefined
                }
                className={cn(
                  "row-hover brand-focus relative",
                  onRowClick && "cursor-pointer",
                )}
              >
                {columns.map((column, index) => (
                  <td
                    key={column.id}
                    className={cn(
                      "px-3 py-2.5 align-middle text-[13px] first:pl-4 last:pr-4",
                      column.align === "right" && "text-right",
                      column.hideBelow === "xl" && "hidden xl:table-cell",
                      column.hideBelow === "2xl" && "hidden 2xl:table-cell",
                    )}
                  >
                    {/* The tone stripe rides the first cell so it cannot shift
                        the grid the way a dedicated column would. */}
                    {index === 0 && tone ? (
                      <span
                        aria-hidden="true"
                        className={cn(
                          "absolute left-0 top-0 h-full w-[3px]",
                          tone === "accent" && "bg-accent",
                          tone === "warning" && "bg-warning",
                          tone === "success" && "bg-success",
                        )}
                      />
                    ) : null}
                    {column.cell(row)}
                  </td>
                ))}
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}

function TableSkeleton({ columns, rows }: { columns: number; rows: number }) {
  return (
    <div className="overflow-hidden rounded-card border border-divider bg-surface">
      <div className="flex gap-3 border-b border-divider px-4 py-3">
        {Array.from({ length: columns }, (_, index) => (
          <span key={index} className="skeleton h-3 flex-1" />
        ))}
      </div>
      <div className="divide-y divide-divider">
        {Array.from({ length: rows }, (_, row) => (
          <div key={row} className="flex gap-3 px-4 py-3.5">
            {Array.from({ length: columns }, (_, index) => (
              <span
                key={index}
                className="skeleton h-3.5 flex-1"
                style={{ opacity: 1 - row * 0.1 }}
              />
            ))}
          </div>
        ))}
      </div>
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Toolbar                                                                    */
/* -------------------------------------------------------------------------- */

/**
 * The bar above a list: search on the left, filters and actions on the right.
 * One component so every list screen in the app has its controls in the same
 * place — a person who learns Orders already knows Clients.
 */
export function Toolbar({
  children,
  trailing,
}: {
  children: ReactNode;
  trailing?: ReactNode;
}) {
  return (
    <div className="flex flex-wrap items-center gap-2">
      {children}
      {trailing ? (
        <>
          <span className="flex-1" />
          {trailing}
        </>
      ) : null}
    </div>
  );
}

/** Compact search input for a toolbar. */
export function ToolbarSearch({
  value,
  onChange,
  placeholder,
  icon: Icon,
}: {
  value: string;
  onChange: (value: string) => void;
  placeholder: string;
  icon: LucideIcon;
}) {
  return (
    <div className="relative min-w-[180px] flex-1 sm:max-w-[300px]">
      <Icon
        size={15}
        className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-ink-tertiary"
      />
      <input
        value={value}
        onChange={(event) => onChange(event.target.value)}
        placeholder={placeholder}
        aria-label={placeholder}
        className="brand-focus h-9 w-full rounded-control border border-divider bg-surface pl-8 pr-3 text-[13px] text-ink outline-none transition-colors placeholder:text-ink-tertiary hover:border-ink-tertiary focus:border-accent"
      />
    </div>
  );
}

/** A cell that carries a title over a quieter subtitle — the primary column. */
export function CellStack({
  title,
  subtitle,
  leading,
}: {
  title: string;
  subtitle?: string;
  leading?: ReactNode;
}) {
  return (
    <div className="flex items-center gap-2.5">
      {leading}
      <div className="flex min-w-0 flex-col">
        <span className="truncate text-[13px] font-semibold leading-tight">{title}</span>
        {subtitle ? (
          <span className="truncate text-[11.5px] leading-tight text-ink-secondary">
            {subtitle}
          </span>
        ) : null}
      </div>
    </div>
  );
}
