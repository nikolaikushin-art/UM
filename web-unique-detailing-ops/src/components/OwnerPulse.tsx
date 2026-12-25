import { TrendingDown, TrendingUp } from "lucide-react";
import { useMemo } from "react";

import { BrandCard, SectionHeader } from "@/components/brand";
import { L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { ownerPulse, type PeriodFigure } from "@/lib/pulse";
import { useStore } from "@/lib/store";
import { cn } from "@/lib/utils";

function Figure({ label, figure }: { label: string; figure: PeriodFigure }) {
  const up = (figure.change ?? 0) >= 0;
  return (
    <div className="flex min-w-0 flex-col gap-1 rounded-control bg-elevated px-3 py-3">
      <span className="text-[12px] font-medium text-ink-secondary">{label}</span>
      <span className="truncate text-[22px] font-bold leading-tight tabular-nums">{fmt.money(figure.revenue)}</span>
      <span className="flex items-center gap-1 text-[12px] text-ink-secondary">
        {figure.change === null ? (
          L10n.t(`${figure.orders} užs.`, `${figure.orders} orders`, `${figure.orders} зак.`)
        ) : (
          <>
            <span className={cn("inline-flex items-center gap-0.5 font-semibold", up ? "text-success" : "text-accent")}>
              {up ? <TrendingUp size={13} aria-hidden /> : <TrendingDown size={13} aria-hidden />}
              {up ? "+" : ""}
              {figure.change}%
            </span>
            <span className="truncate">· {figure.orders} {L10n.t("užs.", "orders", "зак.")}</span>
          </>
        )}
      </span>
    </div>
  );
}

/** Reports → the owner's morning numbers (lib/pulse.ts). */
export function OwnerPulse() {
  const store = useStore();
  const pulse = useMemo(() => ownerPulse(store.jobs), [store.jobs]);
  const peak = Math.max(...pulse.trend.map((day) => day.revenue), 1);
  const topMaster = pulse.masters[0]?.revenue || 1;
  return (
    <BrandCard>
      <div className="flex flex-col gap-4">
        <SectionHeader title={L10n.t("Savininko pulsas", "Owner's pulse", "Пульс владельца")} />
        <p className="-mt-2 text-[12px] text-ink-secondary">
          {L10n.t(
            "Atiduotų užsakymų suma (po nuolaidų). % — palyginimas su tuo pačiu ankstesnio periodo laiku.",
            "Value of handed-over orders (after discounts). % — against the same stretch of the previous period.",
            "Сумма выданных заказов (после скидок). % — сравнение с тем же отрезком прошлого периода.",
          )}
        </p>
        <div className="grid grid-cols-1 gap-2 sm:grid-cols-3">
          <Figure label={L10n.t("Šiandien", "Today", "Сегодня")} figure={pulse.today} />
          <Figure label={L10n.t("Ši savaitė", "This week", "Эта неделя")} figure={pulse.week} />
          <Figure label={L10n.t("Šis mėnuo", "This month", "Этот месяц")} figure={pulse.month} />
        </div>

        <div className="grid grid-cols-3 gap-2 text-center">
          {[
            { label: L10n.t("Vidutinis čekis", "Average check", "Средний чек"), value: fmt.money(pulse.averageCheck) },
            { label: L10n.t("Grįžtantys klientai", "Returning clients", "Постоянные клиенты"), value: `${Math.round(pulse.returning * 100)}%` },
            { label: L10n.t("Užsakyta šį mėn.", "Booked this month", "Записано в мес."), value: fmt.money(pulse.pipeline) },
          ].map((item) => (
            <div key={item.label} className="flex flex-col gap-0.5">
              <span className="text-[17px] font-bold tabular-nums">{item.value}</span>
              <span className="text-[11px] text-ink-secondary">{item.label}</span>
            </div>
          ))}
        </div>

        <div>
          <p className="mb-2 text-[12px] font-semibold uppercase tracking-wide text-ink-secondary">{L10n.t("Pajamos per 30 dienų", "Revenue, last 30 days", "Выручка за 30 дней")}</p>
          <div className="flex h-24 items-end gap-[3px]" role="img" aria-label={L10n.t("Pajamų grafikas", "Revenue chart", "График выручки")}>
            {pulse.trend.map((day, index) => (
              <div
                key={day.day}
                title={`${fmt.longDate(day.day)}: ${fmt.money(day.revenue)}`}
                className={cn("flex-1 rounded-t-[3px]", index === pulse.trend.length - 1 ? "bg-accent" : day.revenue > 0 ? "bg-ink-secondary/50" : "bg-elevated")}
                style={{ height: `${Math.max(4, (day.revenue / peak) * 100)}%` }}
              />
            ))}
          </div>
        </div>

        {pulse.masters.length ? (
          <div className="flex flex-col gap-2">
            <p className="text-[12px] font-semibold uppercase tracking-wide text-ink-secondary">{L10n.t("Meistrai šį mėnesį", "Masters this month", "Мастера в этом месяце")}</p>
            {pulse.masters.slice(0, 6).map((master) => (
              <div key={master.name} className="flex items-center gap-3 text-[13px]">
                <span className="w-28 truncate font-semibold">{master.name}</span>
                <span className="h-2 flex-1 overflow-hidden rounded-full bg-elevated">
                  <span className="block h-full rounded-full bg-accent" style={{ width: `${(master.revenue / topMaster) * 100}%` }} />
                </span>
                <span className="w-24 text-right tabular-nums">{fmt.money(master.revenue)}</span>
                <span className="w-10 text-right text-ink-secondary tabular-nums">{master.orders}</span>
              </div>
            ))}
          </div>
        ) : null}
      </div>
    </BrandCard>
  );
}
