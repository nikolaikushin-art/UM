import { CornerDownLeft, Search, User, Car } from "lucide-react";
import { useEffect, useMemo, useRef, useState } from "react";

import { Kbd } from "@/components/Shell";
import { cn } from "@/lib/utils";
import { type SearchHit } from "@/lib/domain";
import { useStore } from "@/lib/store";

import { L10n } from "@/lib/domain";
/**
 * Global search — the front desk's fastest way into the system.
 *
 * A car arrives before its paperwork does, so the plate is the primary key a
 * receptionist actually holds. This opens on ⌘K/Ctrl-K from anywhere, is driven
 * entirely from the keyboard (arrows + Enter), and closes on Escape.
 */
export function CommandPalette({
  onClose,
  onOpenJob,
  onOpenClient,
}: {
  onClose: () => void;
  onOpenJob: (id: string) => void;
  onOpenClient: (id: string) => void;
}) {
  const store = useStore();
  const [query, setQuery] = useState("");
  const [cursor, setCursor] = useState(0);
  const inputRef = useRef<HTMLInputElement>(null);

  const hits = useMemo<SearchHit[]>(() => {
    const trimmed = query.trim();
    if (trimmed.length === 0) return [];
    return store.search(trimmed).slice(0, 12);
  }, [query, store]);

  useEffect(() => {
    inputRef.current?.focus();
  }, []);

  useEffect(() => {
    setCursor(0);
  }, [query]);

  const choose = (hit: SearchHit) => {
    if (hit.kind === "job") onOpenJob(hit.id);
    else onOpenClient(hit.id);
    onClose();
  };

  const onKeyDown = (event: React.KeyboardEvent) => {
    if (event.key === "Escape") {
      event.preventDefault();
      onClose();
      return;
    }
    if (event.key === "ArrowDown") {
      event.preventDefault();
      setCursor((index) => Math.min(index + 1, Math.max(hits.length - 1, 0)));
      return;
    }
    if (event.key === "ArrowUp") {
      event.preventDefault();
      setCursor((index) => Math.max(index - 1, 0));
      return;
    }
    if (event.key === "Enter") {
      event.preventDefault();
      const hit = hits[cursor];
      if (hit) choose(hit);
    }
  };

  const isSearching = query.trim().length > 0;

  return (
    <div
      className="animate-fade fixed inset-0 z-[60] flex items-start justify-center bg-black/65 p-4 backdrop-blur-sm sm:pt-[12vh]"
      role="dialog"
      aria-modal="true"
      aria-label={L10n.t("Paieška", "Search", "Поиск")}
      onClick={onClose}
    >
      <div
        className="animate-rise flex max-h-[72vh] w-full max-w-[620px] flex-col overflow-hidden rounded-[18px] border border-divider bg-surface shadow-overlay"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="flex shrink-0 items-center gap-3 border-b border-divider px-4">
          <Search size={17} className="shrink-0 text-ink-tertiary" />
          <input
            ref={inputRef}
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            onKeyDown={onKeyDown}
            placeholder={L10n.t("Valst. numeris, klientas, telefonas…", "Plate, client, phone…", "Госномер, клиент, телефон…")}
            aria-label={L10n.t("Paieška studijoje", "Search the studio", "Поиск по студии")}
            className="h-14 flex-1 bg-transparent text-[16px] text-ink outline-none placeholder:text-ink-tertiary"
          />
          <Kbd>ESC</Kbd>
        </div>

        <div className="thin-scroll min-h-0 flex-1 overflow-y-auto p-2">
          {!isSearching ? (
            <p className="px-3 py-8 text-center text-[13px] text-ink-secondary">
              {L10n.t("Įveskite valst. numerį, kliento vardą ar telefoną.", "Enter a plate, client name or phone.", "Введите госномер, имя клиента или телефон.")}
            </p>
          ) : hits.length === 0 ? (
            <p className="px-3 py-8 text-center text-[13px] text-ink-secondary">
              {L10n.t("Pagal užklausą nieko nerasta „", "Nothing found for “", "Ничего не найдено по запросу «")}{query.trim()}».
            </p>
          ) : (
            <ul className="flex flex-col gap-0.5">
              {hits.map((hit, index) => {
                const isActive = index === cursor;
                const Icon = hit.kind === "job" ? Car : User;
                return (
                  <li key={`${hit.kind}-${hit.id}`}>
                    <button
                      type="button"
                      onMouseEnter={() => setCursor(index)}
                      onClick={() => choose(hit)}
                      className={cn(
                        "flex w-full items-center gap-3 rounded-control px-3 py-2.5 text-left transition-colors",
                        isActive ? "bg-elevated" : "hover:bg-elevated/60",
                      )}
                    >
                      <span
                        className={cn(
                          "flex h-8 w-8 shrink-0 items-center justify-center rounded-[8px]",
                          hit.kind === "job"
                            ? "bg-accent/15 text-accent"
                            : "bg-info/15 text-info",
                        )}
                      >
                        <Icon size={15} strokeWidth={2.2} />
                      </span>
                      <span className="flex min-w-0 flex-1 flex-col">
                        <span className="truncate text-[14px] font-semibold">{hit.title}</span>
                        <span className="truncate text-[12px] text-ink-secondary">
                          {hit.subtitle}
                        </span>
                      </span>
                      {isActive ? (
                        <CornerDownLeft size={14} className="shrink-0 text-ink-tertiary" />
                      ) : null}
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </div>

        <div className="hidden shrink-0 items-center gap-4 border-t border-divider px-4 py-2.5 text-[11px] text-ink-tertiary sm:flex">
          <span className="flex items-center gap-1.5">
            <Kbd>↑</Kbd>
            <Kbd>↓</Kbd>
            {L10n.t("Navigacija", "Navigation", "Навигация")}
          </span>
          <span className="flex items-center gap-1.5">
            <Kbd>↵</Kbd>
            {L10n.t("Atidaryti", "Open", "Открыть")}
          </span>
        </div>
      </div>
    </div>
  );
}
