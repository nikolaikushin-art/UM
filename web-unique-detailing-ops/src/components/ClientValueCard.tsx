/**
 * Client page → what this client is worth and which protection or care
 * services come due on their cars (ceramic, PPF…), so the conversation at the
 * counter starts with "your coating is due in March".
 */
import { ShieldCheck } from "lucide-react";
import { useMemo } from "react";

import { BrandCard, SectionHeader, StatBlock } from "@/components/brand";
import { clientInsights, type PlanState } from "@/lib/clientInsights";
import type { Job } from "@/lib/domain";
import { canSeeMoney, L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

const stateLabel = (state: PlanState): string =>
  ({
    ok: L10n.t("Galioja", "Valid", "Действует"),
    soon: L10n.t("Netrukus", "Due soon", "Скоро"),
    overdue: L10n.t("Laikas kartoti", "Due now", "Пора повторить"),
  })[state];

const stateClass: Record<PlanState, string> = {
  ok: "bg-success/12 text-success",
  soon: "bg-warning/15 text-warning",
  overdue: "bg-accent/12 text-accent",
};

export function ClientValueCard({ jobs }: { jobs: Job[] }) {
  const store = useStore();
  const insights = useMemo(() => clientInsights(jobs, store.services), [jobs, store.services]);
  if (insights.visits === 0) return null;
  const money = canSeeMoney(store.role);

  return (
    <BrandCard>
      <div className="flex flex-col gap-4" data-testid="client-value">
        <SectionHeader
          title={L10n.t("Kliento vertė", "Client value", "Ценность клиента")}
          trailing={insights.firstVisit ? L10n.t(`nuo ${fmt.longDate(insights.firstVisit)}`, `since ${fmt.longDate(insights.firstVisit)}`, `с ${fmt.longDate(insights.firstVisit)}`) : undefined}
        />
        <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
          {money ? <StatBlock caption={L10n.t("Išleido", "Spent", "Потратил")} value={fmt.money(insights.spent)} /> : null}
          <StatBlock caption={L10n.t("Vizitai", "Visits", "Визиты")} value={String(insights.visits)} />
          {money ? <StatBlock caption={L10n.t("Vidutinis čekis", "Average check", "Средний чек")} value={fmt.money(insights.average)} /> : null}
          <StatBlock caption={L10n.t("Paskutinis vizitas", "Last visit", "Последний визит")} value={insights.lastVisit ? fmt.longDate(insights.lastVisit) : "—"} />
        </div>
        {money && insights.upcoming > 0 ? (
          <p className="text-[13px] text-ink-secondary">
            {L10n.t(`Užregistruota dar už ${fmt.money(insights.upcoming)}.`, `Booked for another ${fmt.money(insights.upcoming)}.`, `Записано ещё на ${fmt.money(insights.upcoming)}.`)}
          </p>
        ) : null}

        {insights.plan.length > 0 ? (
          <div className="flex flex-col gap-1 border-t border-divider pt-3">
            <span className="text-[12px] font-semibold uppercase tracking-wide text-ink-tertiary">
              {L10n.t("Priežiūros planas", "Care plan", "План ухода")}
            </span>
            <div className="flex flex-col divide-y divide-divider/60">
              {insights.plan.map((item) => (
                <div key={`${item.vehicle}|${item.service}`} className="flex items-center gap-3 py-2.5">
                  <ShieldCheck size={17} className="shrink-0 text-ink-tertiary" aria-hidden />
                  <div className="flex min-w-0 flex-1 flex-col">
                    <span className="line-clamp-2 text-[14px] font-semibold leading-snug">{item.service}</span>
                    <span className="truncate text-[12px] text-ink-secondary">
                      {item.vehicle} · {L10n.t("kartoti", "repeat by", "повторить")} {fmt.longDate(item.due)}
                    </span>
                  </div>
                  <span className={`shrink-0 rounded-full px-2 py-1 text-[11px] font-semibold ${stateClass[item.state]}`}>{stateLabel(item.state)}</span>
                </div>
              ))}
            </div>
          </div>
        ) : null}
      </div>
    </BrandCard>
  );
}
