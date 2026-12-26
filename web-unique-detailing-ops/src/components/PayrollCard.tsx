import { Download, Pencil } from "lucide-react";
import { useEffect, useMemo, useState } from "react";

import { BrandCard, inputClass, PrimaryButton, SecondaryButton, SectionHeader } from "@/components/brand";
import { L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { payroll, payrollCsv, rateFor, type Rate } from "@/lib/payroll";
import { linkErrorText, linksAvailable, loadPayrollRates, savePayrollRates } from "@/lib/publicLinks";
import { useStore } from "@/lib/store";
import { cn } from "@/lib/utils";

const monthName = (date: Date) => {
  const lt = ["sausis", "vasaris", "kovas", "balandis", "gegužė", "birželis", "liepa", "rugpjūtis", "rugsėjis", "spalis", "lapkritis", "gruodis"];
  const language = L10n.language;
  if (language === "lt") return `${date.getFullYear()} m. ${lt[date.getMonth()]}`;
  return new Intl.DateTimeFormat(language === "ru" ? "ru-RU" : "en-GB", { month: "long", year: "numeric" }).format(date);
};

/** Reports → pay for the month: commission on handed-over orders + fixed pay, hours from shifts. */
export function PayrollCard() {
  const store = useStore();
  const [rates, setRates] = useState<Record<string, Rate> | null>(null);
  const [draft, setDraft] = useState<Record<string, { percent: string; base: string }>>({});
  const [editing, setEditing] = useState(false);
  const [offset, setOffset] = useState(0);
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (!linksAvailable()) return;
    loadPayrollRates()
      .then((loaded) => setRates(loaded.rates))
      .catch((failure) => setError(linkErrorText(failure)));
  }, []);

  const result = useMemo(() => (rates ? payroll(store.jobs, store.staff, store.shifts, rates, offset) : null), [store.jobs, store.staff, store.shifts, rates, offset]);
  if (!linksAvailable() || store.role !== "manager") return null;

  const people = store.staff.filter((person) => person.isActive);

  const startEdit = () => {
    const next: Record<string, { percent: string; base: string }> = {};
    for (const person of people) {
      const rate = rates ? rateFor(rates, person.id) : undefined;
      next[person.id] = { percent: rate ? String(rate.percent).replace(".", ",") : "", base: rate?.base ? String(rate.base / 100).replace(".", ",") : "" };
    }
    setDraft(next);
    setEditing(true);
  };

  const save = async () => {
    setError("");
    const next: Record<string, Rate> = {};
    for (const [id, value] of Object.entries(draft)) {
      const percent = value.percent.trim() ? Number(value.percent.replace(",", ".")) : 0;
      const base = value.base.trim() ? Math.round(Number(value.base.replace(",", ".")) * 100) : 0;
      if (!Number.isFinite(percent) || percent < 0 || percent > 100) return setError(L10n.t("Procentas turi būti nuo 0 iki 100.", "The percent must be 0–100.", "Процент должен быть от 0 до 100."));
      if (!Number.isFinite(base) || base < 0) return setError(L10n.t("Bazinė suma negali būti neigiama.", "Fixed pay can't be negative.", "Оклад не может быть отрицательным."));
      if (percent > 0 || base > 0) next[id.toLowerCase()] = { percent, base };
    }
    setBusy(true);
    try {
      const saved = await savePayrollRates(next);
      setRates(saved.rates);
      setEditing(false);
    } catch (failure) {
      setError(linkErrorText(failure));
    } finally {
      setBusy(false);
    }
  };

  const download = () => {
    if (!result) return;
    const csv = payrollCsv(result, {
      name: L10n.t("Darbuotojas", "Employee", "Сотрудник"),
      orders: L10n.t("Užsakymai", "Orders", "Заказы"),
      revenue: L10n.t("Pajamos, €", "Revenue, €", "Выручка, €"),
      percent: "%",
      commission: L10n.t("Komisinis, €", "Commission, €", "Процент, €"),
      base: L10n.t("Bazė, €", "Fixed, €", "Оклад, €"),
      total: L10n.t("Iš viso, €", "Total, €", "Итого, €"),
      hours: L10n.t("Valandos", "Hours", "Часы"),
    });
    const blob = new Blob([csv], { type: "text/csv;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = `atlyginimai-${result.from.getFullYear()}-${String(result.from.getMonth() + 1).padStart(2, "0")}.csv`;
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 2000);
  };

  return (
    <BrandCard>
      <div className="flex flex-col gap-4">
        <SectionHeader title={L10n.t("Atlyginimai", "Pay", "Зарплаты")} trailing={result ? monthName(result.from) : undefined} />
        <div className="grid grid-cols-2 gap-2">
          {[0, -1].map((value) => (
            <button
              key={value}
              type="button"
              onClick={() => setOffset(value)}
              className={cn("min-h-10 rounded-full text-[14px] font-semibold", offset === value ? "bg-fill-accent text-white" : "bg-elevated text-ink")}
            >
              {value === 0 ? L10n.t("Šis mėnuo", "This month", "Этот месяц") : L10n.t("Praėjęs mėnuo", "Last month", "Прошлый месяц")}
            </button>
          ))}
        </div>
        {error ? <p className="rounded-control bg-accent/10 px-3 py-2 text-[13px] text-accent">{error}</p> : null}

        {editing ? (
          <div className="flex flex-col gap-3">
            <p className="text-[13px] text-ink-secondary">
              {L10n.t(
                "Procentas — nuo meistrui priskirtų atiduotų užsakymų sumos (po nuolaidos). Bazė — fiksuota mėnesio suma.",
                "Percent — of the handed-over orders assigned to the person (after discount). Fixed — a monthly amount.",
                "Процент — от суммы выданных заказов, назначенных сотруднику (после скидки). Оклад — фиксированная сумма в месяц.",
              )}
            </p>
            {people.map((person) => (
              <div key={person.id} className="flex flex-col gap-1.5">
                <span className="truncate text-[14px] font-semibold">{person.fullName}</span>
                <div className="grid grid-cols-2 gap-2">
                <label className="relative">
                  <input
                    className={cn(inputClass, "h-10 pr-7 text-right tabular-nums")}
                    inputMode="decimal"
                    placeholder="0"
                    value={draft[person.id]?.percent ?? ""}
                    onChange={(e) => setDraft({ ...draft, [person.id]: { ...draft[person.id], percent: e.target.value } })}
                    aria-label={`${person.fullName} %`}
                  />
                  <span className="pointer-events-none absolute right-3 top-1/2 -translate-y-1/2 text-[13px] text-ink-tertiary">%</span>
                </label>
                <label className="relative">
                  <input
                    className={cn(inputClass, "h-10 pr-7 text-right tabular-nums")}
                    inputMode="decimal"
                    placeholder="0"
                    value={draft[person.id]?.base ?? ""}
                    onChange={(e) => setDraft({ ...draft, [person.id]: { ...draft[person.id], base: e.target.value } })}
                    aria-label={`${person.fullName} ${L10n.t("bazė", "fixed", "оклад")}`}
                  />
                  <span className="pointer-events-none absolute right-3 top-1/2 -translate-y-1/2 text-[13px] text-ink-tertiary">€</span>
                </label>
                </div>
              </div>
            ))}
            <div className="grid grid-cols-2 gap-2">
              <SecondaryButton onClick={() => setEditing(false)}>{L10n.t("Atšaukti", "Cancel", "Отмена")}</SecondaryButton>
              <PrimaryButton onClick={save} disabled={busy}>
                {busy ? L10n.t("Saugoma…", "Saving…", "Сохраняем…") : L10n.t("Išsaugoti", "Save", "Сохранить")}
              </PrimaryButton>
            </div>
          </div>
        ) : result ? (
          <>
            {result.rows.length === 0 ? (
              <p className="text-[13px] text-ink-secondary">
                {L10n.t("Šį mėnesį dar nėra atiduotų užsakymų. Nustatykite procentus — atlyginimai bus skaičiuojami automatiškai.", "No handed-over orders this month yet. Set the rates and pay is worked out automatically.", "В этом месяце ещё нет выданных заказов. Задайте ставки — зарплата посчитается автоматически.")}
              </p>
            ) : (
              <div className="flex flex-col">
                <div className="grid grid-cols-[1fr_auto_auto] gap-x-3 border-b border-divider pb-2 text-[11px] font-semibold uppercase tracking-wide text-ink-tertiary">
                  <span>{L10n.t("Darbuotojas", "Employee", "Сотрудник")}</span>
                  <span className="text-right">{L10n.t("Pajamos", "Revenue", "Выручка")}</span>
                  <span className="w-24 text-right">{L10n.t("Mokėti", "To pay", "К выплате")}</span>
                </div>
                {result.rows.map((row) => (
                  <div key={row.staffId ?? row.name} className="grid grid-cols-[1fr_auto_auto] items-center gap-x-3 border-b border-divider/60 py-2.5 last:border-0">
                    <div className="min-w-0">
                      <p className="truncate text-[14px] font-semibold">{row.name}</p>
                      <p className="line-clamp-2 text-[12px] text-ink-secondary">
                        {[
                          L10n.t(`${row.orders} užs.`, `${row.orders} orders`, `${row.orders} зак.`),
                          row.percent ? `${String(row.percent).replace(".", ",")}%` : "",
                          row.base ? `${L10n.t("bazė", "fixed", "оклад")} ${fmt.money(row.base)}` : "",
                          row.hours ? L10n.t(`${String(row.hours).replace(".", ",")} val.`, `${row.hours} h`, `${String(row.hours).replace(".", ",")} ч`) : "",
                          row.staffId ? "" : L10n.t("ne komandos narys", "not on the team", "не в команде"),
                        ]
                          .filter(Boolean)
                          .join(" · ")}
                      </p>
                    </div>
                    <span className="text-right text-[13px] tabular-nums text-ink-secondary">{fmt.money(row.revenue)}</span>
                    <span className="w-24 text-right text-[15px] font-bold tabular-nums">{fmt.money(row.total)}</span>
                  </div>
                ))}
                <div className="mt-1 grid grid-cols-[1fr_auto_auto] gap-x-3 border-t border-divider pt-3">
                  <span className="text-[14px] font-semibold">{L10n.t("Iš viso", "Total", "Итого")}</span>
                  <span className="text-right text-[13px] tabular-nums text-ink-secondary">{fmt.money(result.totals.revenue)}</span>
                  <span className="w-24 text-right text-[16px] font-bold tabular-nums text-accent">{fmt.money(result.totals.pay)}</span>
                </div>
              </div>
            )}
            <div className="grid grid-cols-2 gap-2">
              <SecondaryButton icon={Pencil} onClick={startEdit}>
                {L10n.t("Tarifai", "Rates", "Ставки")}
              </SecondaryButton>
              <SecondaryButton icon={Download} onClick={download} disabled={!result.rows.length}>
                CSV
              </SecondaryButton>
            </div>
          </>
        ) : !error ? (
          <p className="text-[13px] text-ink-secondary">…</p>
        ) : null}
      </div>
    </BrandCard>
  );
}
