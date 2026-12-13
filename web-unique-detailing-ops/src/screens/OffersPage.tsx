/**
 * Studio → Offers and discounts: the manager's catalogue of promotions.
 * An offer is a percent or an amount off, for every service or chosen ones,
 * within dates, optionally behind a code or for returning clients (N visits).
 * The front desk applies them on an order; the booking form suggests the best.
 */
import { Percent, Plus } from "lucide-react";
import { useState } from "react";

import { DetailScreen, Sheet } from "@/components/Shell";
import { BrandCard, ErrorBanner, Field, PrimaryButton, SecondaryButton, inputClass } from "@/components/brand";
import { L10n } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { offerBlock, type Offer } from "@/lib/pricing";
import { useStore } from "@/lib/store";
import { cn } from "@/lib/utils";

const blankOffer = (): Offer => ({
  id: crypto.randomUUID(),
  name: "",
  kind: "percent",
  value: 10,
  services: [],
  startsOn: null,
  endsOn: null,
  code: "",
  minVisits: 0,
  active: true,
  createdAt: new Date().toISOString(),
});

export const offerValueText = (offer: Pick<Offer, "kind" | "value">): string =>
  offer.kind === "percent" ? `−${offer.value} %` : `−${fmt.money(offer.value)}`;

/** One line describing who and when the offer is for. */
export const offerTerms = (offer: Offer): string => {
  const parts: string[] = [];
  parts.push(offer.services.length ? offer.services.join(", ") : L10n.t("Visos paslaugos", "All services", "Все услуги"));
  if (offer.startsOn || offer.endsOn) {
    parts.push(`${offer.startsOn ? fmt.invoiceDate(offer.startsOn) : "…"} – ${offer.endsOn ? fmt.invoiceDate(offer.endsOn) : "…"}`);
  }
  if (offer.code) parts.push(L10n.t(`kodas ${offer.code}`, `code ${offer.code}`, `код ${offer.code}`));
  if (offer.minVisits > 0) parts.push(L10n.t(`po ${offer.minVisits} atliktų vizitų`, `after ${offer.minVisits} completed visits`, `после ${offer.minVisits} выполненных визитов`));
  return parts.join(" · ");
};

export function OffersPage({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const canEdit = store.can("offers.manage");
  const [editing, setEditing] = useState<Offer | null>(null);
  const today = { service: "", date: new Date(), clientVisits: 999, code: "" };
  const sorted = [...store.offers].sort((a, b) => Number(b.active) - Number(a.active) || a.name.localeCompare(b.name, "lt"));

  return (
    <DetailScreen
      title={L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки")}
      subtitle={L10n.t(`Akcijų: ${store.offers.length}`, `${store.offers.length} offers`, `Акций: ${store.offers.length}`)}
      onBack={onBack}
    >
      <div className="flex flex-col gap-3" data-testid="offers-page">
        <p className="text-[13px] text-ink-secondary">
          {L10n.t(
            "Akcijas pritaiko administratorius užsakyme; rezervuojant sistema pati pasiūlo geriausią. Rankinė nuolaida — su priežastimi; administratoriui iki 10 %, daugiau — vadovui.",
            "The front desk applies offers on an order; the booking form suggests the best one. Manual discounts need a reason; the front desk may give up to 10 %, more needs a manager.",
            "Акции применяет администратор в заказе; при записи система сама предлагает лучшую. Ручная скидка — с причиной; администратору до 10 %, больше — руководителю.",
          )}
        </p>
        {canEdit ? (
          <PrimaryButton icon={Plus} onClick={() => setEditing(blankOffer())}>
            {L10n.t("Nauja akcija", "New offer", "Новая акция")}
          </PrimaryButton>
        ) : null}
        {sorted.length === 0 ? (
          <BrandCard>
            <p className="text-[13px] text-ink-tertiary">{L10n.t("Akcijų dar nėra.", "No offers yet.", "Акций пока нет.")}</p>
          </BrandCard>
        ) : null}
        {sorted.map((offer) => {
          const block = offerBlock(offer, { ...today, service: offer.services[0] ?? "" });
          const live = block === null || block === "code";
          return (
            <BrandCard key={offer.id}>
              <button
                type="button"
                className={cn("flex w-full items-center gap-3 text-left", canEdit && "brand-pressable")}
                onClick={canEdit ? () => setEditing(offer) : undefined}
                data-testid={`offer-${offer.id}`}
              >
                <span className={cn("flex h-11 w-11 shrink-0 items-center justify-center rounded-control", live ? "bg-accent/15 text-accent" : "bg-elevated text-ink-tertiary")}>
                  <Percent size={18} />
                </span>
                <span className="flex min-w-0 flex-1 flex-col">
                  <span className="truncate text-[15px] font-semibold">{offer.name}</span>
                  <span className="truncate text-[12px] text-ink-secondary">{offerTerms(offer)}</span>
                </span>
                <span className="flex shrink-0 flex-col items-end">
                  <span className="tnum text-[15px] font-bold text-accent">{offerValueText(offer)}</span>
                  <span className="text-[11px] text-ink-tertiary">
                    {!offer.active
                      ? L10n.t("Išjungta", "Off", "Выключена")
                      : block === "notStarted"
                        ? L10n.t("Dar neprasidėjo", "Not started", "Ещё не началась")
                        : block === "ended"
                          ? L10n.t("Pasibaigė", "Ended", "Закончилась")
                          : L10n.t("Galioja", "Active", "Действует")}
                  </span>
                </span>
              </button>
            </BrandCard>
          );
        })}
      </div>
      {editing ? <OfferSheet offer={editing} onClose={() => setEditing(null)} /> : null}
    </DetailScreen>
  );
}

function OfferSheet({ offer, onClose }: { offer: Offer; onClose: () => void }) {
  const store = useStore();
  const [draft, setDraft] = useState<Offer>(offer);
  const [valueText, setValueText] = useState(offer.kind === "percent" ? String(offer.value) : fmt.moneyInput(offer.value));
  const [confirmDelete, setConfirmDelete] = useState(false);
  const exists = store.offers.some((entry) => entry.id === offer.id);
  const value = draft.kind === "percent" ? Number.parseInt(valueText, 10) || 0 : fmt.parseMoney(valueText) ?? 0;

  const error = !draft.name.trim()
    ? L10n.t("Įveskite pavadinimą.", "Enter a name.", "Введите название.")
    : draft.kind === "percent" && (value < 1 || value > 100)
      ? L10n.t("Procentas nuo 1 iki 100.", "Percent from 1 to 100.", "Процент от 1 до 100.")
      : draft.kind === "amount" && value <= 0
        ? L10n.t("Suma turi būti didesnė už nulį.", "The amount must be above zero.", "Сумма должна быть больше нуля.")
        : draft.startsOn && draft.endsOn && draft.endsOn < draft.startsOn
          ? L10n.t("Pabaiga negali būti anksčiau už pradžią.", "The end cannot be before the start.", "Конец не может быть раньше начала.")
          : store.offers.some((entry) => entry.id !== draft.id && entry.name.trim().toLowerCase() === draft.name.trim().toLowerCase())
            ? L10n.t("Tokia akcija jau yra.", "An offer with this name exists.", "Такая акция уже есть.")
            : null;

  const toggleService = (name: string) =>
    setDraft((current) => ({
      ...current,
      services: current.services.includes(name) ? current.services.filter((entry) => entry !== name) : [...current.services, name],
    }));

  return (
    <Sheet
      title={exists ? L10n.t("Akcija", "Offer", "Акция") : L10n.t("Nauja akcija", "New offer", "Новая акция")}
      onClose={onClose}
      footer={
        <div className="flex flex-wrap gap-2">
          <PrimaryButton
            disabled={Boolean(error)}
            onClick={() => {
              store.saveOffer({ ...draft, value });
              onClose();
            }}
          >
            {L10n.t("Išsaugoti", "Save", "Сохранить")}
          </PrimaryButton>
          {exists ? (
            confirmDelete ? (
              <SecondaryButton
                onClick={() => {
                  store.deleteOffer(draft.id);
                  onClose();
                }}
              >
                {L10n.t("Patvirtinti pašalinimą", "Confirm delete", "Подтвердить удаление")}
              </SecondaryButton>
            ) : (
              <SecondaryButton onClick={() => setConfirmDelete(true)}>{L10n.t("Pašalinti", "Delete", "Удалить")}</SecondaryButton>
            )
          ) : null}
        </div>
      }
    >
      <div className="flex flex-col gap-4" data-testid="offer-sheet">
        <Field label={L10n.t("Pavadinimas", "Name", "Название")}>
          <input className={inputClass} value={draft.name} maxLength={60} onChange={(e) => setDraft({ ...draft, name: e.target.value })} placeholder={L10n.t("pvz. Žiemos poliravimas", "e.g. Winter polish", "напр. Зимняя полировка")} />
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label={L10n.t("Nuolaidos tipas", "Discount type", "Тип скидки")}>
            <select
              className={inputClass}
              value={draft.kind}
              onChange={(e) => {
                const kind = e.target.value as Offer["kind"];
                setDraft({ ...draft, kind });
                setValueText(kind === "percent" ? "10" : "20,00");
              }}
            >
              <option value="percent">{L10n.t("Procentai", "Percent", "Проценты")}</option>
              <option value="amount">{L10n.t("Suma, €", "Amount, €", "Сумма, €")}</option>
            </select>
          </Field>
          <Field label={draft.kind === "percent" ? "%" : "€"}>
            <input className={inputClass} inputMode="decimal" value={valueText} onChange={(e) => setValueText(e.target.value)} data-testid="offer-value" />
          </Field>
          <Field label={L10n.t("Nuo", "From", "С")}>
            <input type="date" className={inputClass} value={draft.startsOn ?? ""} onChange={(e) => setDraft({ ...draft, startsOn: e.target.value || null })} />
          </Field>
          <Field label={L10n.t("Iki (imtinai)", "Until (inclusive)", "По (включительно)")}>
            <input type="date" className={inputClass} value={draft.endsOn ?? ""} onChange={(e) => setDraft({ ...draft, endsOn: e.target.value || null })} />
          </Field>
          <Field label={L10n.t("Kodas (nebūtina)", "Code (optional)", "Код (необязательно)")}>
            <input className={inputClass} value={draft.code} maxLength={20} onChange={(e) => setDraft({ ...draft, code: e.target.value.toUpperCase().replace(/\s/g, "") })} placeholder="ZIEMA" />
          </Field>
          <Field label={L10n.t("Atliktų vizitų (nuolatiniams)", "Completed visits (loyalty)", "Выполненных визитов (постоянным)")}>
            <input className={inputClass} inputMode="numeric" value={draft.minVisits || ""} onChange={(e) => setDraft({ ...draft, minVisits: Number.parseInt(e.target.value, 10) || 0 })} placeholder="0" />
          </Field>
        </div>
        <Field label={L10n.t("Paslaugos (nepažymėjus — visos)", "Services (none ticked = all)", "Услуги (ничего не выбрано — все)")}>
          <div className="flex max-h-[220px] flex-col gap-1 overflow-y-auto rounded-control border border-divider p-2">
            {store.services.map((service) => (
              <label key={service.id} className="flex min-h-[36px] items-center gap-2 text-[14px]">
                <input type="checkbox" checked={draft.services.includes(service.name)} onChange={() => toggleService(service.name)} />
                <span className="truncate">{service.name}</span>
              </label>
            ))}
          </div>
        </Field>
        <label className="flex min-h-[40px] items-center gap-2 text-[14px]">
          <input type="checkbox" checked={draft.active} onChange={(e) => setDraft({ ...draft, active: e.target.checked })} />
          {L10n.t("Akcija aktyvi", "Offer active", "Акция активна")}
        </label>
        {error ? <ErrorBanner message={error} /> : null}
      </div>
    </Sheet>
  );
}
