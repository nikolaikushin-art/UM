import { PayrollCard } from "@/components/PayrollCard";
import { OwnerPulse } from "@/components/OwnerPulse";
import { GiftCardsPage, OnlineBookingPage } from "@/screens/ClientServices";
import {
  Activity,
  Boxes,
  CheckCircle2,
  Circle,
  CreditCard,
  Inbox,
  Languages,
  ListChecks,
  Lock,
  LogOut,
  MonitorCog,
  Moon,
  Package,
  PackagePlus,
  Plus,
  ScrollText,
  ShieldCheck,
  Sun,
  Contrast,
  SunMoon,
  Tags,
  Trash2,
  TriangleAlert,
  KeyRound,
  Mail,
  Truck,
} from "lucide-react";
import { cashUp, closingFor, dayKey, type ClosingBlock } from "@/lib/pricing";
import { useMemo, useState } from "react";

import { activeZones, durationRange, placeLabel, serviceZoneID, zoneStats } from "@/lib/zones";
import { zoneTitle } from "@/lib/zoneTitles";
import { canRefund } from "@/lib/rules";
import { passkeysSupported } from "@/lib/passkeys";
import { Fingerprint } from "lucide-react";
import { type StudioRoute } from "./Studio";
import { ZonesPage } from "./ZonesPage";
import { OffersPage } from "./OffersPage";
import { SyncPage } from "./SyncPage";
import { ChangePasswordSheet } from "./Team";
import {
  BrandCard,
  EmptyState,
  ErrorBanner,
  Field,
  FilterPills,
  GroupedList,
  InfoRow,
  NavRow,
  PrimaryButton,
  ProgressBar,
  SecondaryButton,
  SectionHeader,
  StatBlock,
  inputClass,
  IconButton,
  Segmented,
  SuccessBanner,
} from "@/components/brand";
import { DetailScreen, Sheet } from "@/components/Shell";
import {
  type AppAppearance,
  type AuditGroup,
  type ConsentType,
  type DataRequestKind,
  type InventoryCategory,
  type InventoryItem,
  type NotificationKind,
  type Permission,
  allPermissions,
  appearanceTitle,
  auditActionTitle,
  consentTitle,
  consentTypes,
  dataRequestKindTitle,
  dataRequestKinds,
  dataRequestStatusTitle,
  fillRatio,
  inventoryCategories,
  inventoryCategoryTitle,
  isLow,
  isSecurityAction,
  isSessionActive,
  jobTotal,
  movementKindTitle,
  notificationKindDetail,
  notificationKindTitle,
  notificationKinds,
  paymentMethodTitle,
  permissionTitle,
  roleCan,
  roleTitle,
  sessionEndReasonTitle,
  type PaymentMethod,
  type SupplierOrder,
} from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

import { APP_LANGUAGES, L10n, live, uuid } from "@/lib/domain";
const titles: Record<StudioRoute, string> = live(() => ({
  inventory: L10n.t("Sandėlis", "Stock", "Склад"),
  zones: L10n.t("Zonos ir boksai", "Zones and bays", "Зоны и боксы"),
  offers: L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"),
  online: L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"),
  gifts: L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"),
  requisites: L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии"),
  prices: L10n.t("Paslaugų kainoraštis", "Service prices", "Прайс услуг"),
  reports: L10n.t("Ataskaitos", "Reports", "Отчёты"),
  security: L10n.t("Saugumo centras", "Security centre", "Центр безопасности"),
  audit: L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"),
  compliance: L10n.t("Atitiktis", "Compliance", "Соответствие"),
  requests: L10n.t("Duomenų prašymai", "Data requests", "Обращения по данным"),
  staff: L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"),
  appearance: L10n.t("Išvaizda", "Appearance", "Оформление"),
  notifications: L10n.t("Pranešimai", "Notifications", "Уведомления"),
  sessions: L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии"),
  permissions: L10n.t("Rolių teisės", "Role permissions", "Права ролей"),
  payments: L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты"),
  integrations: L10n.t("Integracijos", "Integrations", "Интеграции"),
  system: L10n.t("Sistemos būklė", "System health", "Состояние системы"),
  support: L10n.t("Pagalba", "Support", "Поддержка"),
  account: L10n.t("Paskyra", "Account", "Аккаунт"),
  sync: L10n.t("Sinchronizavimas", "Sync between devices", "Синхронизация"),
}));

/** Routes the catalogue in one place, so navigation cannot disagree with it. */
export function StudioPage({
  route,
  onBack,
  onOpen,
}: {
  route: StudioRoute;
  onBack: () => void;
  onOpen: (route: StudioRoute) => void;
}) {
  switch (route) {
    case "inventory":
      return <Inventory onBack={onBack} />;
    case "zones":
      return <ZonesPage onBack={onBack} />;
    case "offers":
      return <OffersPage onBack={onBack} />;
    case "prices":
      return <Prices onBack={onBack} />;
    case "online":
      return <OnlineBookingPage onBack={onBack} />;
    case "gifts":
      return <GiftCardsPage onBack={onBack} />;
    case "reports":
      return <Reports onBack={onBack} />;
    case "security":
      return <Security onBack={onBack} onOpen={onOpen} />;
    case "audit":
      return <AuditJournal onBack={onBack} />;
    case "compliance":
      return <Compliance onBack={onBack} />;
    case "requests":
      return <DataRequests onBack={onBack} />;
    case "appearance":
      return <Appearance onBack={onBack} />;
    case "notifications":
      return <Notifications onBack={onBack} />;
    case "sessions":
      return <Sessions onBack={onBack} />;
    case "permissions":
      return <Permissions onBack={onBack} />;
    case "payments":
      return <Payments onBack={onBack} />;
    case "system":
      return <SystemStatus onBack={onBack} />;
    case "integrations":
      return <Integrations onBack={onBack} />;
    case "support":
      return <Support onBack={onBack} />;
    case "requisites":
      return <StudioDetails onBack={onBack} />;
    case "account":
      return <Account onBack={onBack} />;
    case "sync":
      return <SyncPage onBack={onBack} />;
    default:
      return (
        <DetailScreen title={titles[route]} onBack={onBack}>
          <BrandCard>
            <EmptyState
              icon={Activity}
              title={L10n.t("Skiltis nepasiekiama", "Section unavailable", "Раздел недоступен")}
              message={L10n.t("Neturite teisių į šią skiltį.", "You don't have rights to this section.", "У вас нет прав на этот раздел.")}
            />
          </BrandCard>
        </DetailScreen>
      );
  }
}

/* -------------------------------------------------------------------------- */
/* Warehouse                                                                  */
/* -------------------------------------------------------------------------- */

function Inventory({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [filter, setFilter] = useState<InventoryCategory | "all">("all");
  const [selected, setSelected] = useState<InventoryItem | null>(null);
  const [isAdding, setAdding] = useState(false);
  const [orders, setOrders] = useState<SupplierOrder[] | null>(null);

  const visible = useMemo(
    () =>
      filter === "all"
        ? store.inventory
        : store.inventory.filter((item) => item.category === filter),
    [filter, store.inventory],
  );

  return (
    <>
      <DetailScreen
        title={L10n.t("Sandėlis", "Stock", "Склад")}
        subtitle={L10n.t(`Pozicijų: ${store.inventory.length}`, `${store.inventory.length} items`, `${store.inventory.length} позиций`)}
        onBack={onBack}
        actionBar={
          // Shown only when there is genuinely something to order — an
          // always-disabled control is worse than an absent one.
          store.lowStockItems.length > 0 && store.can("inventory.manage") ? (
            <PrimaryButton icon={PackagePlus} onClick={() => setOrders(store.reorderLowStock())}>
              {L10n.t("Užsakyti", "Order", "Заказать")}{" "}{store.lowStockItems.length} {L10n.t("poz.", "items", "позиц.")}
            </PrimaryButton>
          ) : undefined
        }
      >
        <div className="flex flex-col gap-3">
          <FilterPills<InventoryCategory | "all">
            value={filter}
            onChange={setFilter}
            options={[
              { id: "all" as const, label: L10n.t("Visi", "All", "Все"), count: store.inventory.length },
              ...inventoryCategories.map((category) => ({
                id: category,
                label: inventoryCategoryTitle[category],
                count: store.inventory.filter((item) => item.category === category).length,
              })),
            ]}
          />

          {store.can("inventory.manage") ? (
            <SecondaryButton icon={Plus} onClick={() => setAdding(true)}>
              {L10n.t("Nauja pozicija", "New item", "Новая позиция")}
            </SecondaryButton>
          ) : null}

          {visible.length === 0 ? (
            <BrandCard>
              <EmptyState
                icon={Package}
                title={L10n.t("Pozicijų nėra", "No items", "Позиций нет")}
                message={L10n.t("Pridėkite medžiagas, kurias studija nurašo darbuose.", "Add the materials the studio uses in its work.", "Добавьте материалы, которые студия списывает в работах.")}
              />
            </BrandCard>
          ) : (
            <div className="flex flex-col gap-2">
              {visible.map((item) => (
                <button
                  key={item.id}
                  type="button"
                  onClick={() => setSelected(item)}
                  className="brand-pressable w-full min-w-0 text-left"
                >
                  <BrandCard>
                    <div className="flex items-center gap-3">
                      {/* A position is identified at a glance on a shelf: its
                          photo replaces the category glyph when there is one. */}
                      {item.photo ? (
                        <img
                          src={item.photo}
                          alt=""
                          className="h-11 w-11 shrink-0 rounded-control border border-divider object-cover"
                        />
                      ) : (
                        <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-control bg-elevated text-ink-tertiary">
                          <Boxes size={18} />
                        </span>
                      )}
                      <div className="flex min-w-0 flex-1 flex-col gap-1.5">
                        <div className="flex items-center gap-2">
                          <span className="min-w-0 flex-1 truncate text-[15px] font-semibold">
                            {item.name}
                          </span>
                          <span
                            className={`tnum shrink-0 text-[13px] font-semibold ${
                              isLow(item) ? "text-warning" : "text-ink-secondary"
                            }`}
                          >
                            {fmt.quantity(item.quantity, item.unit)}
                          </span>
                        </div>
                        <ProgressBar
                          value={fillRatio(item)}
                          tone={isLow(item) ? "warning" : "accent"}
                          height={4}
                        />
                        <span className="truncate text-[12px] text-ink-secondary">
                          {item.subtitle}
                        </span>
                      </div>
                    </div>
                  </BrandCard>
                </button>
              ))}
            </div>
          )}

          {store.movements.length > 0 ? (
            <BrandCard>
              <div className="flex flex-col gap-3">
                <SectionHeader title={L10n.t("Judėjimai", "Movements", "Движения")} trailing={`${store.movements.length}`} />
                <div className="flex flex-col divide-y divide-divider">
                  {store.movements.slice(0, 10).map((movement) => (
                    <div key={movement.id} className="flex items-center gap-2 py-2">
                      <span
                        className={`h-2 w-2 shrink-0 rounded-full ${
                          movement.kind === "issued" ? "bg-accent" : "bg-success"
                        }`}
                      />
                      <div className="flex min-w-0 flex-1 flex-col">
                        <span className="truncate text-[13px] font-medium">
                          {movement.itemName}
                        </span>
                        <span className="truncate text-[11px] text-ink-tertiary">
                          {movementKindTitle(movement.kind)} · {movement.reason}
                        </span>
                      </div>
                      <span className="tnum shrink-0 text-[12px] font-semibold">
                        {movement.kind === "issued" ? "−" : "+"}
                        {fmt.quantity(movement.quantity, movement.unit)}
                      </span>
                    </div>
                  ))}
                </div>
              </div>
            </BrandCard>
          ) : null}
        </div>
      </DetailScreen>

      {selected ? (
        <InventoryDetailSheet itemID={selected.id} onClose={() => setSelected(null)} />
      ) : null}
      {orders ? <SupplierOrdersSheet orders={orders} onClose={() => setOrders(null)} /> : null}
      {isAdding ? <NewInventorySheet onClose={() => setAdding(false)} /> : null}
    </>
  );
}

function InventoryDetailSheet({
  itemID,
  onClose,
}: {
  itemID: string;
  onClose: () => void;
}) {
  const store = useStore();
  const item = store.inventoryItem(itemID);
  const [amount, setAmount] = useState("1");

  if (!item) return null;
  const value = Number.parseFloat(amount.replace(",", ".")) || 0;
  const canManage = store.can("inventory.manage");

  return (
    <Sheet title={item.name} onClose={onClose}>
      <div className="flex flex-col gap-4">
        {item.photo ? (
          <img
            src={item.photo}
            alt=""
            className="h-44 w-full rounded-control border border-divider object-cover"
          />
        ) : null}

        <div className="flex flex-col gap-1">
          <InfoRow icon={Boxes} title={L10n.t("Kategorija", "Category", "Категория")} value={inventoryCategoryTitle[item.category]} />
          <InfoRow
            icon={Package}
            title={L10n.t("Likutis", "Balance", "Остаток")}
            value={fmt.quantity(item.quantity, item.unit)}
            tone={isLow(item) ? "warning" : "ink"}
          />
          <InfoRow
            icon={TriangleAlert}
            title={L10n.t("Minimumas", "Minimum", "Минимум")}
            value={fmt.quantity(item.lowThreshold, item.unit)}
          />
          <InfoRow
            icon={CreditCard}
            title={L10n.t("Vieneto kaina", "Unit price", "Цена за единицу")}
            value={fmt.money(item.pricePerUnit)}
          />
          <InfoRow
            icon={Truck}
            title={L10n.t("Tiekėjas", "Supplier", "Поставщик")}
            value={item.supplier?.trim() || "—"}
          />
        </div>

        <ProgressBar value={fillRatio(item)} tone={isLow(item) ? "warning" : "accent"} />

        {canManage ? (
          <>
            <Field label={L10n.t(`Kiekis, ${item.unit}`, `Quantity, ${item.unit}`, `Количество, ${item.unit}`)}>
              <input
                inputMode="decimal"
                className={inputClass}
                value={amount}
                onChange={(event) => setAmount(event.target.value)}
              />
            </Field>
            <div className="grid grid-cols-2 gap-2">
              <SecondaryButton
                onClick={() => store.restock(item.id, value, L10n.t("Gavimas", "Receipt", "Поступление"))}
                disabled={value <= 0}
              >
                {L10n.t("Gavimas", "Receipt", "Поступление")}
              </SecondaryButton>
              <SecondaryButton
                onClick={() => store.consumeStock(item.id, value, L10n.t("Rankinis nurašymas", "Manual write-off", "Ручное списание"))}
                disabled={value <= 0 || item.quantity < value}
              >
                {L10n.t("Nurašymas", "Write-off", "Списание")}
              </SecondaryButton>
            </div>

            <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
              <Field label={L10n.t("Tiekėjas", "Supplier", "Поставщик")}>
                <input
                  className={inputClass}
                  defaultValue={item.supplier ?? ""}
                  onBlur={(event) => {
                    if (event.target.value.trim() !== (item.supplier ?? "")) store.updateInventoryItem({ ...item, supplier: event.target.value.trim() });
                  }}
                />
              </Field>
              <Field label={L10n.t("Tiekėjo el. paštas", "Supplier e-mail", "Почта поставщика")}>
                <input
                  type="email"
                  className={inputClass}
                  defaultValue={item.supplierEmail ?? ""}
                  placeholder="uzsakymai@tiekejas.lt"
                  onBlur={(event) => {
                    if (event.target.value.trim() !== (item.supplierEmail ?? "")) store.updateInventoryItem({ ...item, supplierEmail: event.target.value.trim() });
                  }}
                />
              </Field>
            </div>

            <label className="brand-pressable flex h-11 cursor-pointer items-center justify-center gap-2 rounded-control border border-divider bg-surface text-[14px] font-semibold">
              {item.photo ? L10n.t("Pakeisti nuotrauką", "Replace photo", "Заменить фото") : L10n.t("Pridėti nuotrauką", "Add photo", "Добавить фото")}
              <input
                type="file"
                accept="image/*"
                className="hidden"
                onChange={(event) => {
                  const file = event.target.files?.[0];
                  if (!file) return;
                  const reader = new FileReader();
                  reader.onload = () => {
                    if (typeof reader.result === "string") {
                      store.updateInventoryItem({ ...item, photo: reader.result });
                    }
                  };
                  reader.readAsDataURL(file);
                  event.target.value = "";
                }}
              />
            </label>

            <button
              type="button"
              onClick={() => {
                store.deleteInventoryItem(item.id);
                onClose();
              }}
              className="brand-pressable flex min-h-[44px] items-center justify-center gap-2 rounded-control border border-accent/30 text-[14px] font-semibold text-accent"
            >
              <Trash2 size={15} />
              {L10n.t("Pašalinti poziciją", "Delete item", "Удалить позицию")}
            </button>
          </>
        ) : null}
      </div>
    </Sheet>
  );
}

function NewInventorySheet({ onClose }: { onClose: () => void }) {
  const store = useStore();
  const [name, setName] = useState("");
  const [subtitle, setSubtitle] = useState("");
  const [category, setCategory] = useState<InventoryCategory>("chemicals");
  const [unit, setUnit] = useState(L10n.t("vnt.", "pcs", "шт"));
  const [quantity, setQuantity] = useState("0");
  const [capacity, setCapacity] = useState("0");
  const [threshold, setThreshold] = useState("0");
  const [price, setPrice] = useState("");
  const [supplier, setSupplier] = useState("");
  const [supplierEmail, setSupplierEmail] = useState("");

  const numeric = (value: string) => Number.parseFloat(value.replace(",", ".")) || 0;

  return (
    <Sheet title={L10n.t("Nauja pozicija", "New item", "Новая позиция")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label={L10n.t("Pavadinimas", "Name", "Название")}>
          <input
            className={inputClass}
            value={name}
            onChange={(event) => setName(event.target.value)}
            placeholder={L10n.t("Vaškas Carbon Wax", "Carbon Wax", "Воск Carbon Wax")}
          />
        </Field>
        <Field label={L10n.t("Aprašymas", "Description", "Описание")}>
          <input
            className={inputClass}
            value={subtitle}
            onChange={(event) => setSubtitle(event.target.value)}
            placeholder={L10n.t("Apsauginis vaškas, premium", "Protective wax, premium", "Защитный воск, премиум")}
          />
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label={L10n.t("Kategorija", "Category", "Категория")}>
            <select
              className={inputClass}
              value={category}
              onChange={(event) => setCategory(event.target.value as InventoryCategory)}
            >
              {inventoryCategories.map((entry) => (
                <option key={entry} value={entry}>
                  {inventoryCategoryTitle[entry]}
                </option>
              ))}
            </select>
          </Field>
          <Field label={L10n.t("Vienetas", "Unit", "Единица")}>
            <input
              className={inputClass}
              value={unit}
              onChange={(event) => setUnit(event.target.value)}
              placeholder={L10n.t("l / ml / vnt.", "l / ml / pcs", "л / мл / шт")}
            />
          </Field>
        </div>
        <div className="grid grid-cols-3 gap-3">
          <Field label={L10n.t("Likutis", "Balance", "Остаток")}>
            <input
              inputMode="decimal"
              className={inputClass}
              value={quantity}
              onChange={(event) => setQuantity(event.target.value)}
            />
          </Field>
          <Field label={L10n.t("Talpa", "Capacity", "Ёмкость")}>
            <input
              inputMode="decimal"
              className={inputClass}
              value={capacity}
              onChange={(event) => setCapacity(event.target.value)}
            />
          </Field>
          <Field label={L10n.t("Minimumas", "Minimum", "Минимум")}>
            <input
              inputMode="decimal"
              className={inputClass}
              value={threshold}
              onChange={(event) => setThreshold(event.target.value)}
            />
          </Field>
        </div>
        <Field label={L10n.t("Vieneto kaina, €", "Unit price, €", "Цена за единицу, €")}>
          <input
            inputMode="decimal"
            placeholder="12,50"
            className={inputClass}
            value={price}
            onChange={(event) => setPrice(event.target.value)}
          />
        </Field>
        <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
          <Field label={L10n.t("Tiekėjas", "Supplier", "Поставщик")}>
            <input
              className={inputClass}
              value={supplier}
              onChange={(event) => setSupplier(event.target.value)}
              placeholder={L10n.t("UAB „…“", "Company", "Компания")}
            />
          </Field>
          <Field label={L10n.t("Tiekėjo el. paštas", "Supplier e-mail", "Почта поставщика")}>
            <input
              type="email"
              className={inputClass}
              value={supplierEmail}
              onChange={(event) => setSupplierEmail(event.target.value)}
              placeholder="uzsakymai@tiekejas.lt"
            />
          </Field>
        </div>

        <PrimaryButton
          disabled={!name.trim()}
          onClick={() => {
            store.addInventoryItem({
              id: crypto.randomUUID(),
              name: name.trim(),
              subtitle: subtitle.trim(),
              category,
              unit: unit.trim() || L10n.t("vnt.", "pcs", "шт"),
              quantity: numeric(quantity),
              capacity: Math.max(numeric(capacity), numeric(quantity)),
              lowThreshold: numeric(threshold),
              pricePerUnit: Math.max(fmt.parseMoney(price) ?? 0, 0),
              photo: null,
              supplier: supplier.trim(),
              supplierEmail: supplierEmail.trim(),
            });
            onClose();
          }}
        >
          {L10n.t("Pridėti", "Add", "Добавить")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* Price list                                                                 */
/* -------------------------------------------------------------------------- */

function Prices({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [editing, setEditing] = useState<string | null>(null);
  const [adding, setAdding] = useState(false);
  const canEdit = store.can("prices.edit");
  // Price list grouped by physical zone (zone → its services); services of no
  // zone (or of a removed zone) last.
  const groups = activeZones(store.zones)
    .map((zone) => ({ id: zone.id, title: zoneTitle(zone.name), services: store.services.filter((service) => serviceZoneID(service, store.zones) === zone.id) }))
    .concat([{ id: "_all", title: L10n.t("Visos zonos", "All zones", "Все зоны"), services: store.services.filter((service) => serviceZoneID(service, store.zones) === null) }])
    .filter((group) => group.services.length > 0);

  return (
    <>
      <DetailScreen
        title={L10n.t("Paslaugų kainoraštis", "Service prices", "Прайс услуг")}
        subtitle={L10n.t(`Paslaugų: ${store.services.length}`, `${store.services.length} services`, `${store.services.length} услуг`)}
        onBack={onBack}
        toolbar={
          canEdit ? (
            <IconButton icon={Plus} label={L10n.t("Nauja paslauga", "New service", "Новая услуга")} onClick={() => setAdding(true)} />
          ) : undefined
        }
      >
        <div className="flex flex-col gap-2">
          {groups.map((group) => (
            <div key={group.id} className="flex flex-col gap-2" data-testid={`services-zone-${group.id}`}>
              <h3 className="mt-2 px-1 text-[13px] font-semibold uppercase tracking-wide text-ink-secondary">{group.title}</h3>
              {group.services.map((service) => (
                <BrandCard key={service.id}>
                  <button
                    type="button"
                    onClick={canEdit ? () => setEditing(service.id) : undefined}
                    className={`flex w-full flex-col gap-2 text-left ${canEdit ? "brand-pressable" : ""}`}
                  >
                    <div className="flex items-start gap-3">
                      <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-control bg-elevated text-ink-tertiary">
                        <Tags size={17} />
                      </span>
                      <div className="flex min-w-0 flex-1 flex-col">
                        <span className="line-clamp-2 text-[15px] font-semibold leading-snug">{service.name}</span>
                        <span className="text-[12px] text-ink-secondary">
                          {service.steps.length} {L10n.t("etapų ·", "steps ·", "этапов ·")}{" "}{fmt.duration(service.hours * 3600)}
                          {service.repeatMonths
                            ? L10n.t(` · pakartoti po ${service.repeatMonths} mėn.`, ` · repeat in ${service.repeatMonths} mo`, ` · повтор через ${service.repeatMonths} мес.`)
                            : ""}
                        </span>
                      </div>
                      <span className="flex shrink-0 flex-col items-end">
                        <span className="tnum text-[15px] font-bold">{fmt.servicePrice(service.price)}</span>
                        {service.price > 0 ? (
                          <span className="tnum text-[11px] text-ink-tertiary">{fmt.netPriceLabel(service.price)}</span>
                        ) : null}
                      </span>
                    </div>
                  </button>
                </BrandCard>
              ))}
            </div>
          ))}
        </div>
      </DetailScreen>

      {editing ? <EditServiceSheet serviceID={editing} onClose={() => setEditing(null)} /> : null}
      {adding ? <EditServiceSheet serviceID={null} onClose={() => setAdding(false)} /> : null}
    </>
  );
}

function EditServiceSheet({
  serviceID,
  onClose,
}: {
  /** null = a new service. */
  serviceID: string | null;
  onClose: () => void;
}) {
  const store = useStore();
  const existing = serviceID ? store.services.find((entry) => entry.id === serviceID) : undefined;
  const zones = activeZones(store.zones);
  const [name, setName] = useState(existing?.name ?? "");
  const [price, setPrice] = useState(fmt.moneyInput(existing?.price ?? 0));
  const [hours, setHours] = useState(`${existing?.hours ?? 2}`);
  const [zoneID, setZoneID] = useState(
    (existing ? serviceZoneID(existing, store.zones) : null) ?? zones[0]?.id ?? "",
  );

  const [confirmDelete, setConfirmDelete] = useState(false);

  if (serviceID && !existing) return null;
  const cleanName = name.trim();
  // Offers and leads find a service by name, so names must be unique.
  const nameTaken = store.services.some(
    (entry) => entry.id !== existing?.id && entry.name.trim().toLowerCase() === cleanName.toLowerCase(),
  );
  const range = durationRange(zoneID);
  const parsedHoursValue = Number.parseFloat(hours.replace(",", "."));
  const hoursOk = parsedHoursValue >= range.min && parsedHoursValue <= range.max;
  const valid = cleanName.length > 0 && cleanName.length <= 80 && !nameTaken && zoneID !== "" && hoursOk;

  return (
    <Sheet title={existing ? existing.name : L10n.t("Nauja paslauga", "New service", "Новая услуга")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        {/* 1. The physical zone where the service is done. */}
        <Field label={L10n.t("Zona", "Zone", "Зона")}>
          <Segmented
            options={zones.map((zone) => ({ id: zone.id, label: zoneTitle(zone.name) }))}
            value={zoneID}
            onChange={setZoneID}
            label={L10n.t("Zona", "Zone", "Зона")}
          />
        </Field>
        <Field label={L10n.t("Pavadinimas", "Name", "Название")}>
          <input className={inputClass} value={name} maxLength={80} onChange={(event) => setName(event.target.value)} data-testid="service-name" />
        </Field>
        {nameTaken ? (
          <p className="-mt-2 text-[12px] text-accent">{L10n.t("Tokia paslauga jau yra", "A service with this name already exists", "Такая услуга уже есть")}</p>
        ) : null}
        {existing ? (
          <p className="-mt-2 text-[11px] text-ink-tertiary">
            {L10n.t(
              "Pervadinus, pakeitimas pritaikomas akcijoms ir atviroms užklausoms. Jau sukurti užsakymai išlaiko seną pavadinimą.",
              "A rename carries over to offers and open leads. Existing orders keep the old name.",
              "Переименование применяется к акциям и открытым заявкам. Уже созданные заказы сохраняют старое название.",
            )}
          </p>
        ) : null}
        <Field label={L10n.t("Kaina, €", "Price, €", "Цена, €")}>
          <input
            inputMode="decimal"
            className={inputClass}
            value={price}
            onChange={(event) => setPrice(event.target.value)}
          />
        </Field>
        <Field
          label={L10n.t(
            `Trukmė, valandomis (${durationRange(zoneID).min}–${durationRange(zoneID).max})`,
            `Duration, hours (${durationRange(zoneID).min}–${durationRange(zoneID).max})`,
            `Длительность, часов (${durationRange(zoneID).min}–${durationRange(zoneID).max})`,
          )}
        >
          <input
            inputMode="decimal"
            className={inputClass}
            value={hours}
            onChange={(event) => setHours(event.target.value)}
          />
        </Field>

        {existing && existing.steps.length ? (
          <div className="flex flex-col gap-1.5">
            <span className="text-[12px] font-semibold uppercase tracking-wide text-ink-secondary">
              {L10n.t("Darbų etapai", "Work steps", "Этапы работ")}
            </span>
            <div className="flex flex-col gap-1">
              {existing.steps.map((step, index) => (
                <div key={step} className="flex items-center gap-2 text-[13px] text-ink-secondary">
                  <span className="tnum w-4 shrink-0 text-ink-tertiary">{index + 1}</span>
                  {step}
                </div>
              ))}
            </div>
          </div>
        ) : null}

        <PrimaryButton
          disabled={!valid}
          onClick={() => {
            const parsedHours = Number.parseFloat(hours.replace(",", "."));
            const next = {
              name: cleanName,
              price: price.trim() === "" ? 0 : Math.max(fmt.parseMoney(price) ?? existing?.price ?? 0, 0),
              hours:
                parsedHours >= durationRange(zoneID).min && parsedHours <= durationRange(zoneID).max
                  ? parsedHours
                  : existing?.hours ?? Math.max(2, durationRange(zoneID).min),
              zoneId: zoneID,
            };
            if (existing) store.updateService({ ...existing, ...next });
            else store.addService({ id: uuid(), steps: [], assetName: "", repeatMonths: null, ...next });
            onClose();
          }}
        >
          {L10n.t("Išsaugoti", "Save", "Сохранить")}
        </PrimaryButton>
        {existing ? (
          confirmDelete ? (
            <SecondaryButton
              data-testid="service-delete-confirm"
              onClick={() => {
                store.deleteService(existing.id);
                onClose();
              }}
            >
              {L10n.t("Patvirtinti pašalinimą — užsakymai nepasikeis", "Confirm delete — orders stay as they are", "Подтвердить удаление — заказы не изменятся")}
            </SecondaryButton>
          ) : (
            <SecondaryButton data-testid="service-delete" onClick={() => setConfirmDelete(true)}>
              {L10n.t("Pašalinti paslaugą", "Delete service", "Удалить услугу")}
            </SecondaryButton>
          )
        ) : null}
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* Cash-up and closing the drawer (Reports and Payments)                      */
/* -------------------------------------------------------------------------- */

function CashUpCard() {
  const store = useStore();
  // Cash-up: what came in per payment method on the chosen day (refunds included).
  const [cashDay, setCashDay] = useState(() => fmt.startOfDay(new Date()));
  // Next local midnight (calendar arithmetic, so DST days are 23 or 25 hours).
  const cash = cashUp(store.payments, cashDay, new Date(cashDay.getFullYear(), cashDay.getMonth(), cashDay.getDate() + 1));
  const isToday = cashDay.getTime() === fmt.startOfDay(new Date()).getTime();
  const cashKey = dayKey(cashDay);
  const closing = closingFor(store.cashClosings, cashKey);
  const expectedCash = cash.byMethod.cash ?? 0;
  const [closingOpen, setClosingOpen] = useState(false);
  const [countedText, setCountedText] = useState("");
  const [closingNote, setClosingNote] = useState("");
  const [closingError, setClosingError] = useState<string | null>(null);
  const counted = fmt.parseMoney(countedText);
  const closingDiff = counted === null ? null : counted - expectedCash;
  const explainClosing = (block: ClosingBlock): string =>
    block === "alreadyClosed"
      ? L10n.t("Ši diena jau uždaryta.", "This day is already closed.", "Этот день уже закрыт.")
      : block === "future"
        ? L10n.t("Būsimos dienos uždaryti negalima.", "A future day cannot be closed.", "Нельзя закрыть будущий день.")
        : block === "note"
          ? L10n.t("Suma nesutampa — parašykite priežastį.", "The amounts differ — write the reason.", "Суммы не совпадают — укажите причину.")
          : L10n.t("Įveskite suskaičiuotą sumą.", "Enter the counted amount.", "Введите посчитанную сумму.");
  const submitClosing = () => {
    if (counted === null) return setClosingError(explainClosing("negative"));
    const block = store.closeCash(cashKey, counted, closingNote);
    if (block) return setClosingError(explainClosing(block));
    setClosingOpen(false);
    setCountedText("");
    setClosingNote("");
    setClosingError(null);
  };
  const shiftDay = (days: number) => {
    setClosingOpen(false);
    setClosingError(null);
    setCashDay((current) => new Date(current.getFullYear(), current.getMonth(), current.getDate() + days));
  };

  return (
    <BrandCard>
      <div className="flex flex-col gap-3" data-testid="cash-up">
        <div className="flex items-start gap-2">
          <span className="min-w-0 flex-1">
            <SectionHeader title={L10n.t("Kasos suvestinė", "Cash-up", "Кассовая сводка")} />
          </span>
          {/* The day as a compact stepper: ‹ today › — fits a 320 pt screen without wrapping the title. */}
          <div className="flex shrink-0 items-center">
            <button type="button" className="brand-pressable min-h-[36px] rounded-control px-2 text-[15px] text-ink-secondary" onClick={() => shiftDay(-1)} aria-label={L10n.t("Ankstesnė diena", "Previous day", "Предыдущий день")}>‹</button>
            <span className="whitespace-nowrap text-[13px] font-medium text-ink-secondary">{isToday ? L10n.t("šiandien", "today", "сегодня") : fmt.invoiceDate(cashDay.toISOString())}</span>
            <button type="button" disabled={isToday} className="brand-pressable min-h-[36px] rounded-control px-2 text-[15px] text-ink-secondary disabled:opacity-30" onClick={() => shiftDay(1)} aria-label={L10n.t("Kita diena", "Next day", "Следующий день")}>›</button>
          </div>
        </div>
        <div className="flex gap-3">
          <StatBlock caption={L10n.t("Gauta", "Received", "Получено")} value={fmt.money(cash.received)} />
          <StatBlock caption={L10n.t("Grąžinta", "Refunded", "Возвращено")} value={cash.refunded > 0 ? `−${fmt.money(cash.refunded)}` : fmt.money(0)} />
          <StatBlock caption={L10n.t("Grynoji", "Net", "Итого")} value={fmt.money(cash.net)} />
        </div>
        {cash.count === 0 ? (
          <span className="text-[13px] text-ink-tertiary">{L10n.t("Šią dieną mokėjimų nebuvo.", "No payments that day.", "В этот день оплат не было.")}</span>
        ) : (
          <div className="flex flex-col divide-y divide-divider">
            {(Object.keys(paymentMethodTitle) as PaymentMethod[])
              .filter((method) => cash.byMethod[method] !== undefined)
              .map((method) => (
                <div key={method} className="flex items-center justify-between py-2 text-[14px]">
                  <span>{paymentMethodTitle[method]}</span>
                  <span className="tnum font-semibold">{fmt.money(cash.byMethod[method] ?? 0)}</span>
                </div>
              ))}
          </div>
        )}
        {closing ? (
          <div className="flex flex-col gap-1 rounded-control border border-divider p-3 text-[13px]" data-testid="cash-closed">
            <span className="font-semibold">
              {L10n.t("Kasa uždaryta", "Drawer closed", "Касса закрыта")} · {closing.closedBy} · {fmt.time(closing.closedAt)}
            </span>
            <span className="text-ink-secondary">
              {L10n.t("Suskaičiuota", "Counted", "Посчитано")} {fmt.money(closing.counted)} · {L10n.t("sistemoje", "system", "в системе")} {fmt.money(closing.expected)} ·{" "}
              <span className={closing.difference === 0 ? "text-success" : "font-semibold text-accent"}>
                {closing.difference === 0 ? L10n.t("sutampa", "matches", "совпадает") : `${closing.difference > 0 ? "+" : "−"}${fmt.money(Math.abs(closing.difference))}`}
              </span>
            </span>
            {closing.note ? <span className="text-ink-secondary">{closing.note}</span> : null}
          </div>
        ) : closingOpen ? (
          <div className="flex flex-col gap-2 rounded-control border border-divider p-3" data-testid="cash-closing-form">
            <span className="text-[13px] text-ink-secondary">
              {L10n.t("Grynųjų pagal sistemą", "Cash per the system", "Наличные по системе")}: <span className="tnum font-semibold text-ink">{fmt.money(expectedCash)}</span>
            </span>
            <Field label={L10n.t("Suskaičiuota kasoje, €", "Counted in the drawer, €", "Посчитано в кассе, €")}>
              <input className={inputClass} inputMode="decimal" value={countedText} onChange={(e) => setCountedText(e.target.value)} data-testid="cash-counted" />
            </Field>
            {closingDiff !== null && closingDiff !== 0 ? (
              <span className="text-[13px] font-semibold text-accent">
                {closingDiff > 0 ? L10n.t("Perteklius", "Surplus", "Излишек") : L10n.t("Trūkumas", "Shortfall", "Недостача")} {fmt.money(Math.abs(closingDiff))}
              </span>
            ) : null}
            <Field label={L10n.t("Pastaba (privaloma, jei nesutampa)", "Note (required if different)", "Комментарий (обязателен при расхождении)")}>
              <input className={inputClass} value={closingNote} onChange={(e) => setClosingNote(e.target.value)} data-testid="cash-note" />
            </Field>
            {closingError ? <ErrorBanner message={closingError} /> : null}
            <div className="flex gap-2">
              <PrimaryButton onClick={submitClosing} disabled={counted === null}>{L10n.t("Uždaryti kasą", "Close the drawer", "Закрыть кассу")}</PrimaryButton>
              <SecondaryButton onClick={() => setClosingOpen(false)}>{L10n.t("Atšaukti", "Cancel", "Отмена")}</SecondaryButton>
            </div>
          </div>
        ) : store.can("payments.create") ? (
          <SecondaryButton onClick={() => { setClosingOpen(true); setClosingError(null); }}>
            {L10n.t("Uždaryti kasą", "Close the drawer", "Закрыть кассу")}
          </SecondaryButton>
        ) : null}
        <span className="text-[12px] text-ink-tertiary">
          {L10n.t("Dienos pabaigoje suskaičiuokite grynuosius ir uždarykite kasą: neatitikimas įrašomas į žurnalą ir praneša vadovui.", "At closing, count the cash and close the drawer: a difference goes to the journal and notifies the manager.", "В конце дня посчитайте наличные и закройте кассу: расхождение попадает в журнал и уведомляет руководителя.")}
        </span>
      </div>
    </BrandCard>
  );
}

/* -------------------------------------------------------------------------- */
/* Reports                                                                    */
/* -------------------------------------------------------------------------- */

function Reports({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const week = store.weeklyCompletion();
  const peak = Math.max(...week.map((entry) => entry.count), 1);
  const services = store.topServices();
  const monthJobs = store.jobsCompleted(fmt.startOfMonth(), new Date());
  const monthStart = fmt.startOfMonth();
  const byZone = zoneStats(store.zones, store.bays, store.jobs, monthStart, new Date(monthStart.getFullYear(), monthStart.getMonth() + 1, 1));
  // Discounts given this month: how much revenue offers and manual discounts cost.
  const monthEnd = new Date(monthStart.getFullYear(), monthStart.getMonth() + 1, 1);
  const discounted = store.jobs.filter((job) => job.discount > 0 && Date.parse(job.start) >= monthStart.getTime() && Date.parse(job.start) < monthEnd.getTime());
  const discountTotal = discounted.reduce((sum, job) => sum + job.discount, 0);
  const byOffer = Object.entries(
    discounted.reduce<Record<string, { count: number; amount: number }>>((acc, job) => {
      const key = job.offerName ?? L10n.t("Rankinė nuolaida", "Manual discount", "Ручная скидка");
      acc[key] = { count: (acc[key]?.count ?? 0) + 1, amount: (acc[key]?.amount ?? 0) + job.discount };
      return acc;
    }, {}),
  ).sort((a, b) => b[1].amount - a[1].amount);
  const average =
    monthJobs.length > 0
      ? Math.round(
          monthJobs.reduce((total, job) => total + jobTotal(job), 0) / monthJobs.length,
        )
      : 0;

  /** Excel-compatible CSV: semicolon separator + UTF-8 BOM, which Excel with a Lithuanian locale needs. */
  const exportCSV = () => {
    const rows = [
      [L10n.t("Data", "Date", "Дата"), L10n.t("Automobilis", "Car", "Автомобиль"), L10n.t("Valst. numeris", "Plate", "Госномер"), L10n.t("Klientas", "Client", "Клиент"), L10n.t("Paslauga", "Service", "Услуга"), L10n.t("Zona · boksas", "Zone · bay", "Зона · бокс"), L10n.t("Meistras", "Technician", "Мастер"), L10n.t("Kaina", "Price", "Цена"), L10n.t("Nuolaida", "Discount", "Скидка"), L10n.t("Akcija / priežastis", "Offer / reason", "Акция / причина"), L10n.t("Iš viso", "Total", "Итого"), L10n.t("Apmokėta", "Paid", "Оплачено"), L10n.t("Likutis", "Balance", "Остаток")],
      ...store.jobs.map((job) => [
        fmt.invoiceDate(job.start),
        job.vehicle,
        job.plate,
        job.customerName,
        job.service,
        placeLabel(store.zones, store.bays, job),
        job.assignedTo,
        fmt.moneyExport(job.price),
        fmt.moneyExport(job.discount),
        job.offerName ?? job.discountReason ?? "",
        fmt.moneyExport(jobTotal(job)),
        fmt.moneyExport(store.paidAmount(job)),
        fmt.moneyExport(store.dueAmount(job)),
      ]),
    ];
    const csv = rows.map((row) => row.map((cell) => `"${cell}"`).join(";")).join("\r\n");
    const blob = new Blob(["\uFEFF" + csv], { type: "text/csv;charset=utf-8;" });
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = `unique-motorworks-uzsakymai-${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    URL.revokeObjectURL(url);
    store.logAudit("dataExported", { object: L10n.t("Užsakymų ataskaita", "Orders report", "Отчёт по заказам"), details: "CSV" });
  };

  return (
    <DetailScreen title={L10n.t("Ataskaitos", "Reports", "Отчёты")} onBack={onBack}>
      <OwnerPulse />
      <PayrollCard />
      <div className="flex flex-col gap-3">
        <BrandCard>
          <div className="flex flex-col gap-3">
            <SectionHeader title={L10n.t("Gauti mokėjimai", "Payments received", "Полученные оплаты")} />
            <div className="flex gap-3">
              <StatBlock caption={L10n.t("Per dieną", "Today", "За день")} value={fmt.money(store.todayRevenue)} />
              <StatBlock caption={L10n.t("Per savaitę", "This week", "За неделю")} value={fmt.money(store.revenueThisWeek)} />
              <StatBlock caption={L10n.t("Per mėnesį", "This month", "За месяц")} value={fmt.money(store.revenueThisMonth)} />
            </div>
          </div>
        </BrandCard>

        <CashUpCard />

        <BrandCard>
          <div className="flex flex-col gap-3" data-testid="discount-report">
            <SectionHeader title={L10n.t("Nuolaidos (šį mėnesį)", "Discounts (this month)", "Скидки (этот месяц)")} trailing={discountTotal > 0 ? `−${fmt.money(discountTotal)}` : undefined} />
            {byOffer.length === 0 ? (
              <span className="text-[13px] text-ink-tertiary">{L10n.t("Nuolaidų nesuteikta.", "No discounts given.", "Скидок не было.")}</span>
            ) : (
              byOffer.map(([name, stat]) => (
                <div key={name} className="flex items-center justify-between text-[14px]">
                  <span className="min-w-0 flex-1 truncate">{name} · {stat.count}</span>
                  <span className="tnum font-semibold text-accent">−{fmt.money(stat.amount)}</span>
                </div>
              ))
            )}
          </div>
        </BrandCard>

        <BrandCard>
          <div className="flex flex-col gap-3">
            <SectionHeader title={L10n.t("Užsakymai", "Orders", "Заказы")} />
            <div className="flex gap-3">
              <StatBlock caption={L10n.t("Baigta per mėnesį", "Completed this month", "Завершено за месяц")} value={`${monthJobs.length}`} />
              <StatBlock
                caption={L10n.t("Vidutinis čekis", "Average ticket", "Средний чек")}
                value={average > 0 ? fmt.money(average) : "—"}
              />
              <StatBlock
                caption={L10n.t("Vidutinis darbas", "Average job", "Средняя работа")}
                value={
                  store.averageJobSeconds > 0 ? fmt.duration(store.averageJobSeconds) : "—"
                }
              />
            </div>
          </div>
        </BrandCard>

        <BrandCard>
          <div className="flex flex-col gap-3" data-testid="zone-report">
            <SectionHeader title={L10n.t("Pagal zonas (šį mėnesį)", "By zone (this month)", "По зонам (этот месяц)")} />
            {byZone.length === 0 ? (
              <span className="text-[13px] text-ink-tertiary">{L10n.t("Zonų nėra.", "No zones.", "Зон нет.")}</span>
            ) : (
              <div className="flex flex-col divide-y divide-divider">
                {byZone.map((zone) => (
                  <div key={zone.zoneId} className="flex items-center gap-3 py-2">
                    <span className="min-w-0 flex-1 truncate text-[14px] font-semibold">{zoneTitle(zone.name)}</span>
                    <span className="tnum text-[12px] text-ink-secondary">
                      {L10n.t(`${zone.bookings} rez. · ${zone.hours.toFixed(1)} val. · baigta ${zone.completed}`, `${zone.bookings} bookings · ${zone.hours.toFixed(1)} h · done ${zone.completed}`, `${zone.bookings} зап. · ${zone.hours.toFixed(1)} ч · готово ${zone.completed}`)}
                    </span>
                    <span className="tnum w-[96px] text-right text-[14px] font-bold">{fmt.money(zone.revenue)}</span>
                  </div>
                ))}
              </div>
            )}
          </div>
        </BrandCard>

        <BrandCard>
          <div className="flex flex-col gap-3">
            <SectionHeader title={L10n.t("Savaitė", "Week", "Неделя")} trailing={L10n.t("baigta automobilių", "cars completed", "завершено машин")} />
            <div className="flex h-28 items-end gap-2">
              {week.map((day) => (
                <div key={day.label} className="flex min-w-0 flex-1 flex-col items-center gap-1.5">
                  <span className="tnum text-[11px] font-semibold text-ink-secondary">
                    {day.count > 0 ? day.count : ""}
                  </span>
                  <div
                    className="w-full rounded-t-[5px] bg-accent transition-all duration-500"
                    style={{ height: `${Math.max((day.count / peak) * 72, 3)}px` }}
                  />
                  <span className="truncate text-[10px] text-ink-tertiary">{day.label}</span>
                </div>
              ))}
            </div>
          </div>
        </BrandCard>

        {store.debtJobs.length > 0 ? (
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Skolos", "Debts", "Долги")} trailing={fmt.money(store.totalDebt)} />
              <div className="flex flex-col divide-y divide-divider">
                {store.debtJobs.map((job) => (
                  <div key={job.id} className="flex items-center gap-2 py-2">
                    <div className="flex min-w-0 flex-1 flex-col">
                      <span className="truncate text-[14px] font-medium">
                        {job.customerName}
                      </span>
                      <span className="truncate text-[12px] text-ink-secondary">
                        {job.vehicle} · {job.service}
                      </span>
                    </div>
                    <span className="tnum shrink-0 text-[13px] font-semibold text-accent">
                      {fmt.money(store.dueAmount(job))}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          </BrandCard>
        ) : null}

        {services.length > 0 ? (
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Populiariausios paslaugos", "Top services", "Топ услуг")} />
              <div className="flex flex-col divide-y divide-divider">
                {services.map((service) => (
                  <div key={service.name} className="flex items-center gap-2 py-2">
                    <span className="min-w-0 flex-1 truncate text-[14px]">{service.name}</span>
                    <span className="tnum shrink-0 text-[12px] text-ink-secondary">
                      {service.count} {L10n.t("vnt.", "pcs", "шт")}
                    </span>
                    <span className="tnum w-24 shrink-0 text-right text-[13px] font-semibold">
                      {fmt.money(service.revenue)}
                    </span>
                  </div>
                ))}
              </div>
            </div>
          </BrandCard>
        ) : null}

        {store.can("data.export") ? (
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Eksportas", "Export", "Выгрузка")} />
              <p className="text-[13px] text-ink-secondary">
                {L10n.t("Užsakymų lentelė Excel formatu: skirtukas „kabliataškis“, koduotė UTF-8. Kiekvienas eksportas įrašomas į veiksmų žurnalą.", "Orders table in a format Excel opens: semicolon separator, UTF-8 encoding. Every export is written to the audit journal.", "Таблица заказов в формате, который открывает Excel: разделитель «точка с запятой», кодировка UTF-8. Каждая выгрузка записывается в журнал действий.")}
              </p>
              <SecondaryButton icon={ScrollText} onClick={exportCSV}>
                {L10n.t("Eksportuoti užsakymus (CSV)", "Export orders (CSV)", "Выгрузить заказы (CSV)")}
              </SecondaryButton>
            </div>
          </BrandCard>
        ) : null}
      </div>
    </DetailScreen>
  );
}

/* -------------------------------------------------------------------------- */
/* Security                                                                   */
/* -------------------------------------------------------------------------- */

function Security({
  onBack,
  onOpen,
}: {
  onBack: () => void;
  onOpen: (route: StudioRoute) => void;
}) {
  const store = useStore();

  return (
    <DetailScreen title={L10n.t("Saugumo centras", "Security centre", "Центр безопасности")} onBack={onBack}>
      <div className="flex flex-col gap-4">
        <BrandCard>
          <div className="flex flex-col gap-2">
            <SectionHeader title={L10n.t("Kur saugomi duomenys", "Where the data lives", "Где живут данные")} />
            <p className="text-[13px] leading-relaxed text-ink-secondary">
              {L10n.t(
                "Visi įrašai saugomi šiame įrenginyje, naršyklės saugykloje. Įjungus „Sinchronizavimą“ jie šifruotu ryšiu siunčiami tik į studijos serverį, kad visi studijos įrenginiai matytų tuos pačius duomenis. Programėlė nenaudoja analitikos ir neperduoda duomenų tretiesiems asmenims.",
                "All records are stored on this device, in the browser storage. With “Sync between devices” on, they travel over an encrypted connection only to the studio's own server, so every studio device sees the same data. The app uses no analytics and shares no data with third parties.",
                "Все записи хранятся на этом устройстве, в хранилище браузера. При включённой «Синхронизации» они по зашифрованному соединению передаются только на сервер студии, чтобы все устройства студии видели одни и те же данные. Приложение не использует аналитику и не передаёт данные третьим лицам.",
              )}
            </p>
          </div>
        </BrandCard>

        <GroupedList title={L10n.t("Prieiga", "Access", "Доступ")}>
          <NavRow
            icon={Lock}
            title={L10n.t("Programėlės užraktas", "App lock", "Блокировка приложения")}
            detail={L10n.t("Prašyti atrakinti grįžus", "Require unlock on return", "Запрашивать разблокировку при возврате")}
            trailing={
              <Toggle
                checked={store.settings.isAppLockEnabled}
                onChange={store.setAppLock}
                label={L10n.t("Programėlės užraktas", "App lock", "Блокировка приложения")}
              />
            }
          />
          <NavRow
            icon={MonitorCog}
            title={L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии")}
            value={`${store.accountSessions.filter(isSessionActive).length}`}
            onClick={() => onOpen("sessions")}
          />
          <NavRow icon={ShieldCheck} title={L10n.t("Rolių teisės", "Role permissions", "Права ролей")} onClick={() => onOpen("permissions")} />
        </GroupedList>

        <GroupedList title={L10n.t("Sutikimai", "Consents", "Согласия")}>
          {consentTypes.map((type) => (
            <NavRow
              key={type}
              icon={ListChecks}
              tint="neutral"
              title={consentTitle[type]}
              trailing={
                <Toggle
                  checked={store.hasConsent(type)}
                  onChange={(value) =>
                    value ? store.grantConsent(type, "settings") : store.revokeConsent(type)
                  }
                  label={consentTitle[type]}
                  disabled={type === "dataProcessing"}
                />
              }
            />
          ))}
        </GroupedList>

        <GroupedList title={L10n.t("Pranešimai", "Notifications", "Уведомления")}>
          <NavRow
            icon={Activity}
            title={L10n.t("Pranešimų kategorijos", "Notification categories", "Категории оповещений")}
            onClick={() => onOpen("notifications")}
          />
        </GroupedList>

        <GroupedList title={L10n.t("Ataskaitos", "Reporting", "Отчётность")}>
          {store.can("audit.read") ? (
            <NavRow
              icon={ScrollText}
              tint="warning"
              title={L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий")}
              value={`${store.auditEvents.length}`}
              onClick={() => onOpen("audit")}
            />
          ) : null}
          {store.can("compliance.read") ? (
            <NavRow icon={ListChecks} tint="info" title={L10n.t("Atitiktis", "Compliance", "Соответствие")} onClick={() => onOpen("compliance")} />
          ) : null}
          {store.can("datarequests.manage") ? (
            <NavRow icon={Inbox} tint="warning" title={L10n.t("Duomenų prašymai", "Data requests", "Обращения по данным")} onClick={() => onOpen("requests")} />
          ) : null}
        </GroupedList>

        <GroupedList footer={L10n.t("Ištrina jūsų paskyrą ir slaptažodį: šiuo adresu nebebus galima prisijungti. Užsakymai, mokėjimai ir žurnalas lieka — studija privalo juos saugoti.", "Deletes your account and password: this address will no longer sign in. Orders, payments and the journal remain — the studio is required to keep them.", "Удаляет вашу учётную запись и пароль: этим адресом больше нельзя войти. Заказы, оплаты и журнал остаются — студия обязана их хранить.")}>
          <NavRow
            icon={Trash2}
            tint="accent"
            title={L10n.t("Ištrinti paskyrą", "Delete account", "Удалить аккаунт")}
            onClick={() => {
              if (
                window.confirm(
                  L10n.t("Ištrinti paskyrą? Prisijungti šiuo adresu nebebus galima. Užsakymai ir žurnalas išliks.", "Delete the account? This address will no longer sign in. Orders and the journal will remain.", "Удалить учётную запись? Войти этим адресом станет невозможно. Заказы и журнал сохранятся."),
                )
              ) {
                store.deleteAccount();
              }
            }}
          />
        </GroupedList>
      </div>
    </DetailScreen>
  );
}

function Toggle({
  checked,
  onChange,
  label,
  disabled = false,
}: {
  checked: boolean;
  onChange: (value: boolean) => void;
  label: string;
  disabled?: boolean;
}) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={label}
      disabled={disabled}
      onClick={() => onChange(!checked)}
      className={`relative h-[30px] w-[50px] shrink-0 rounded-full transition-colors disabled:opacity-45 ${
        checked ? "bg-success" : "bg-elevated"
      }`}
    >
      <span
        className={`absolute top-[3px] h-6 w-6 rounded-full bg-white transition-all ${
          checked ? "left-[23px]" : "left-[3px]"
        }`}
      />
    </button>
  );
}

/* -------------------------------------------------------------------------- */
/* Audit journal                                                              */
/* -------------------------------------------------------------------------- */

function AuditJournal({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [group, setGroup] = useState<AuditGroup>("all");
  const events = store.auditEventsIn(group);

  return (
    <DetailScreen
      title={L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий")}
      subtitle={L10n.t(`Įrašų: ${store.auditEvents.length}`, `${store.auditEvents.length} records`, `${store.auditEvents.length} записей`)}
      onBack={onBack}
    >
      <div className="flex flex-col gap-3">
        <FilterPills<AuditGroup>
          value={group}
          onChange={setGroup}
          options={[
            { id: "all" as const, label: L10n.t("Visi", "All", "Все"), count: store.auditEvents.length },
            { id: "operations" as const, label: L10n.t("Operacijos", "Operations", "Операции"), count: store.auditEventsIn("operations").length },
            { id: "money" as const, label: L10n.t("Pinigai", "Money", "Деньги"), count: store.auditEventsIn("money").length },
            { id: "access" as const, label: L10n.t("Prieiga", "Access", "Доступ"), count: store.auditEventsIn("access").length },
          ]}
        />

        {events.length === 0 ? (
          <BrandCard>
            <EmptyState
              icon={ScrollText}
              title={L10n.t("Įrašų nėra", "No records", "Записей нет")}
              message={L10n.t("Čia atsiras viskas, kas keičia pinigus, sandėlį ar asmens duomenis.", "Everything that changes money, stock or personal data appears here.", "Здесь появится всё, что меняет деньги, склад или персональные данные.")}
            />
          </BrandCard>
        ) : (
          <BrandCard>
            <div className="flex flex-col divide-y divide-divider">
              {events.slice(0, 200).map((event) => (
                <div key={event.id} className="flex items-start gap-3 py-2.5">
                  <span
                    className={`mt-1 h-2 w-2 shrink-0 rounded-full ${
                      isSecurityAction(event.action) ? "bg-accent" : "bg-ink-tertiary"
                    }`}
                  />
                  <div className="flex min-w-0 flex-1 flex-col">
                    <span className="text-[14px] font-semibold">
                      {auditActionTitle[event.action]}
                    </span>
                    {event.object || event.details ? (
                      <span className="truncate text-[12px] text-ink-secondary">
                        {[event.object, event.details].filter(Boolean).join(" · ")}
                      </span>
                    ) : null}
                    <span className="tnum text-[11px] text-ink-tertiary">
                      {fmt.historyDate(event.date)} · {event.actor}
                    </span>
                  </div>
                </div>
              ))}
            </div>
          </BrandCard>
        )}

        <p className="px-1 text-[12px] text-ink-tertiary">
          {L10n.t("Įrašai saugomi", "Records are kept for", "Записи хранятся")}{" "}{store.settings.auditRetentionDays} {L10n.t("d., po to šalinami automatiškai.", "days, then deleted automatically.", "дней, затем удаляются автоматически.")}
        </p>
      </div>
    </DetailScreen>
  );
}

/* -------------------------------------------------------------------------- */
/* Compliance                                                                 */
/* -------------------------------------------------------------------------- */

/** A read-only report: nothing here mutates data. */
function Compliance({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const open = store.dataRequests.filter((request) => request.closedAt == null);
  const overdue = open.filter((request) => Date.parse(request.dueAt) < Date.now());

  const checklist = [
    { done: true, title: L10n.t("Duomenys saugomi vietoje", "Data stored locally", "Данные хранятся локально"), detail: L10n.t("Sinchronizavimas — tik į studijos serverį", "Sync only to the studio's own server", "Синхронизация — только на сервер студии") },
    { done: true, title: L10n.t("Sutikimai renkami aiškiai", "Consents collected explicitly", "Согласия собираются явно"), detail: L10n.t("Niekas nepažymėta iš anksto", "Nothing pre-ticked", "Ничего не отмечено заранее") },
    { done: true, title: L10n.t("Veiksmų žurnalas pildomas", "Audit journal is recording", "Журнал действий ведётся"), detail: L10n.t(`Įrašų: ${store.auditEvents.length}`, `${store.auditEvents.length} records`, `${store.auditEvents.length} записей`) },
    { done: true, title: L10n.t("Slaptažodžiai nesaugomi atviru tekstu", "Passwords not stored in plain text", "Пароли не хранятся в открытом виде"), detail: L10n.t("PBKDF2, 150 000 iteracijų", "PBKDF2, 150,000 rounds", "PBKDF2, 150 000 раундов") },
    { done: true, title: L10n.t("Prieiga ribojama pagal roles", "Role-based access", "Доступ разграничен по ролям"), detail: L10n.t("Tikrinama atidarant skiltį", "Checked when a section opens", "Проверка при открытии раздела") },
    { done: false, title: L10n.t("Duomenų tvarkymo veiklos įrašų registras", "Record of processing activities", "Реестр операций обработки данных"), detail: L10n.t("Studijos organizacinė užduotis", "Studio's organisational task", "Организационная задача студии") },
    { done: false, title: L10n.t("Įsakymas dėl duomenų apsaugos", "Data protection order", "Приказ о защите данных"), detail: L10n.t("Studijos organizacinė užduotis", "Studio's organisational task", "Организационная задача студии") },
    { done: false, title: L10n.t("Konfidencialumo sutartis su darbuotojais", "Non-disclosure agreement with staff", "Договор с сотрудниками о неразглашении"), detail: L10n.t("Studijos organizacinė užduotis", "Studio's organisational task", "Организационная задача студии") },
  ];

  return (
    <DetailScreen title={L10n.t("Atitiktis", "Compliance", "Соответствие")} onBack={onBack}>
      <div className="flex flex-col gap-3">
        <BrandCard>
          <div className="flex gap-3">
            <StatBlock caption={L10n.t("Atvirų prašymų", "Open requests", "Открытых обращений")} value={`${open.length}`} />
            <StatBlock
              caption={L10n.t("Pavėluota", "Overdue", "Просрочено")}
              value={`${overdue.length}`}
              tone={overdue.length > 0 ? "accent" : "success"}
            />
            <StatBlock caption={L10n.t("Sutikimų", "Consents", "Согласий")} value={`${store.consents.length}`} />
          </div>
        </BrandCard>

        <BrandCard>
          <div className="flex flex-col gap-3">
            <SectionHeader title={L10n.t("Saugojimo terminai", "Retention", "Сроки хранения")} />
            <div className="flex flex-col gap-1">
              <InfoRow icon={ScrollText} title={L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий")} value={L10n.t(`${store.settings.auditRetentionDays} d.`, `${store.settings.auditRetentionDays} d`, `${store.settings.auditRetentionDays} дн.`)} />
              <InfoRow icon={CreditCard} title={L10n.t("Finansiniai įrašai", "Financial records", "Финансовые записи")} value={L10n.t("10 metų", "10 years", "10 лет")} />
              <InfoRow icon={Inbox} title={L10n.t("Duomenų subjektų prašymai", "Data subject requests", "Обращения субъектов")} value={L10n.t("3 metai", "3 years", "3 года")} />
              <InfoRow icon={ListChecks} title={L10n.t("Sutikimai", "Consents", "Согласия")} value={L10n.t("Neterminuotai", "Indefinite", "Бессрочно")} />
            </div>
          </div>
        </BrandCard>

        <BrandCard>
          <div className="flex flex-col gap-3">
            <SectionHeader title={L10n.t("Valdytojo kontrolinis sąrašas", "Controller checklist", "Чек-лист контролёра")} />
            <div className="flex flex-col gap-2">
              {checklist.map((item) => (
                <div key={item.title} className="flex items-start gap-2.5">
                  {item.done ? (
                    <CheckCircle2 size={17} className="mt-px shrink-0 text-success" />
                  ) : (
                    <Circle
                      size={17}
                      strokeDasharray="3 3"
                      className="mt-px shrink-0 text-warning"
                    />
                  )}
                  <div className="flex min-w-0 flex-1 flex-col">
                    <span className="text-[14px] font-medium">{item.title}</span>
                    <span className="text-[12px] text-ink-secondary">{item.detail}</span>
                  </div>
                </div>
              ))}
            </div>
            <p className="border-t border-divider pt-2.5 text-[12px] text-ink-tertiary">
              {L10n.t("Žalios žymos — tai, ką atlieka programėlė. Punktyrinės — pačios studijos organizacinis darbas; programėlė negali jo atlikti už jus.", "Green ticks are what the app does. Dotted ones are the studio's own organisational work; the app cannot do it for you.", "Зелёные отметки — то, что делает приложение. Пунктирные — организационная работа самой студии; приложение не может выполнить её за вас.")}
            </p>
          </div>
        </BrandCard>
      </div>
    </DetailScreen>
  );
}

/* -------------------------------------------------------------------------- */
/* Data subject requests                                                      */
/* -------------------------------------------------------------------------- */

function DataRequests({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [isAdding, setAdding] = useState(false);

  return (
    <>
      <DetailScreen
        title={L10n.t("Duomenų prašymai", "Data requests", "Обращения по данным")}
        subtitle={L10n.t(`Iš viso: ${store.dataRequests.length}`, `${store.dataRequests.length} total`, `${store.dataRequests.length} всего`)}
        onBack={onBack}
        actionBar={
          <PrimaryButton icon={Plus} onClick={() => setAdding(true)}>
            {L10n.t("Užregistruoti prašymą", "Log a request", "Принять обращение")}
          </PrimaryButton>
        }
      >
        <div className="flex flex-col gap-2">
          {store.dataRequests.length === 0 ? (
            <BrandCard>
              <EmptyState
                icon={Inbox}
                title={L10n.t("Prašymų nėra", "No requests", "Обращений нет")}
                message={L10n.t("Čia atsiras klientų prašymai pateikti, ištaisyti ar ištrinti jų duomenis.", "Client requests to provide, correct or delete their data will appear here.", "Здесь появятся просьбы клиентов выдать, исправить или удалить их данные.")}
              />
            </BrandCard>
          ) : (
            store.dataRequests.map((request) => {
              const daysLeft = Math.ceil(
                (Date.parse(request.dueAt) - Date.now()) / 86_400_000,
              );
              const isOverdue = request.closedAt == null && daysLeft < 0;
              return (
                <BrandCard
                  key={request.id}
                  className={isOverdue ? "border-accent/45" : undefined}
                >
                  <div className="flex flex-col gap-2">
                    <div className="flex items-start gap-2">
                      <div className="min-w-0 flex-1">
                        <p className="truncate text-[15px] font-semibold">
                          {request.subjectName}
                        </p>
                        <p className="truncate text-[12px] text-ink-secondary">
                          {dataRequestKindTitle[request.kind]} · {request.contact}
                        </p>
                      </div>
                      <span
                        className={`shrink-0 rounded-full px-2 py-1 text-[11px] font-semibold ${
                          request.closedAt
                            ? "bg-success/15 text-success"
                            : isOverdue
                              ? "bg-fill-accent text-white"
                              : "bg-elevated text-ink-secondary"
                        }`}
                      >
                        {dataRequestStatusTitle[request.status]}
                      </span>
                    </div>

                    {request.details ? (
                      <p className="text-[13px] text-ink-secondary">{request.details}</p>
                    ) : null}

                    <p
                      className={`tnum text-[12px] font-semibold ${
                        isOverdue ? "text-accent" : "text-ink-tertiary"
                      }`}
                    >
                      {request.closedAt
                        ? L10n.t(`Uždaryta ${fmt.historyDate(request.closedAt)}`, `Closed ${fmt.historyDate(request.closedAt)}`, `Закрыто ${fmt.historyDate(request.closedAt)}`)
                        : isOverdue
                          ? L10n.t(`Pavėluota ${Math.abs(daysLeft)} d.`, `${Math.abs(daysLeft)} days overdue`, `Просрочено на ${Math.abs(daysLeft)} дн.`)
                          : L10n.t(`Liko ${daysLeft} d.`, `${daysLeft} days left`, `Осталось ${daysLeft} дн.`)}
                    </p>

                    {request.closedAt == null ? (
                      <div className="flex flex-wrap gap-2">
                        {request.status === "new" ? (
                          <SecondaryButton
                            onClick={() =>
                              store.advanceDataRequest(request.id, "inProgress", "")
                            }
                          >
                            {L10n.t("Imti vykdyti", "Start handling", "Взять в работу")}
                          </SecondaryButton>
                        ) : null}
                        {/* Reception logs and advances; only a manager closes. */}
                        {store.role === "manager" ? (
                          <>
                            <SecondaryButton
                              onClick={() =>
                                store.advanceDataRequest(
                                  request.id,
                                  "completed",
                                  L10n.t("Įvykdyta", "Completed", "Выполнено"),
                                )
                              }
                            >
                              {L10n.t("Įvykdyta", "Completed", "Выполнено")}
                            </SecondaryButton>
                            <SecondaryButton
                              onClick={() =>
                                store.advanceDataRequest(request.id, "rejected", L10n.t("Atmesta", "Rejected", "Отклонено"))
                              }
                            >
                              {L10n.t("Atmesti", "Reject", "Отклонить")}
                            </SecondaryButton>
                          </>
                        ) : null}
                      </div>
                    ) : null}
                  </div>
                </BrandCard>
              );
            })
          )}

          <p className="px-1 text-[12px] text-ink-tertiary">
            {L10n.t("Pagal BDAR atsakymui duomenų subjektui skiriamas 1 mėnuo (30 dienų) nuo prašymo gavimo.", "Under the GDPR the data subject must be answered within one month (30 days) of the request.", "По GDPR на ответ субъекту данных даётся 1 месяц (30 дней) с момента обращения.")}
          </p>
        </div>
      </DetailScreen>

      {isAdding ? <NewRequestSheet onClose={() => setAdding(false)} /> : null}
    </>
  );
}

function NewRequestSheet({ onClose }: { onClose: () => void }) {
  const store = useStore();
  const [kind, setKind] = useState<DataRequestKind>("access");
  const [name, setName] = useState("");
  const [contact, setContact] = useState("");
  const [details, setDetails] = useState("");

  return (
    <Sheet title={L10n.t("Naujas prašymas", "New request", "Новое обращение")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label={L10n.t("Prašymo tipas", "Request type", "Тип обращения")}>
          <select
            className={inputClass}
            value={kind}
            onChange={(event) => setKind(event.target.value as DataRequestKind)}
          >
            {dataRequestKinds.map((entry) => (
              <option key={entry} value={entry}>
                {dataRequestKindTitle[entry]}
              </option>
            ))}
          </select>
        </Field>
        <Field label={L10n.t("Kas kreipėsi", "Who asked", "Кто обратился")}>
          <input
            className={inputClass}
            value={name}
            onChange={(event) => setName(event.target.value)}
            placeholder={L10n.t("Jonas Petraitis", "Jonas Petraitis", "Иван Петров")}
          />
        </Field>
        <Field label={L10n.t("Kontaktas atsakymui", "Contact for the reply", "Контакт для ответа")}>
          <input
            className={inputClass}
            value={contact}
            onChange={(event) => setContact(event.target.value)}
            placeholder={L10n.t("Telefonas arba el. paštas", "Phone or e-mail", "Телефон или почта")}
          />
        </Field>
        <Field label={L10n.t("Prašymo esmė", "What is requested", "Суть обращения")}>
          <textarea
            className="min-h-[80px] w-full rounded-control border border-divider bg-canvas p-3 text-[15px] outline-none focus:border-accent"
            value={details}
            onChange={(event) => setDetails(event.target.value)}
          />
        </Field>

        <PrimaryButton
          disabled={!name.trim() || !contact.trim()}
          onClick={() => {
            store.addDataRequest(kind, name.trim(), contact.trim(), details.trim());
            onClose();
          }}
        >
          {L10n.t("Užregistruoti", "Register", "Зарегистрировать")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* Appearance, notifications, sessions, permissions                           */
/* -------------------------------------------------------------------------- */

function Appearance({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const icons: Record<AppAppearance, typeof Sun> = {
    system: SunMoon,
    light: Sun,
    hybrid: Contrast,
    dark: Moon,
  };

  return (
    <DetailScreen title={L10n.t("Išvaizda", "Appearance", "Оформление")} onBack={onBack}>
      <div className="flex flex-col gap-4">
        <GroupedList title={L10n.t("Tema", "Theme", "Тема")} footer={L10n.t("Programėlė atsidaro tamsi: tai pagrindinė studijos paletė, pritaikyta boksui.", "The app opens dark: it's the studio's main palette, designed for the bay.", "Приложение открывается тёмным: это основная палитра студии, рассчитанная на бокс.")}>
          {(["light", "hybrid", "dark", "system"] as AppAppearance[]).map((entry) => {
            const Icon = icons[entry];
            return (
              <NavRow
                key={entry}
                icon={Icon}
                tint="neutral"
                title={appearanceTitle(entry)}
                onClick={() => store.setAppearance(entry)}
                trailing={
                  store.settings.appearance === entry ? (
                    <CheckCircle2 size={18} className="shrink-0 text-accent" />
                  ) : (
                    <span className="w-[18px]" />
                  )
                }
              />
            );
          })}
        </GroupedList>

        <GroupedList title={L10n.t("Kalba", "Language", "Язык")}>
          {APP_LANGUAGES.map(({ id: entry, title }) => (
            <NavRow
              key={entry}
              icon={Languages}
              tint="neutral"
              title={title}
              onClick={() => store.setLanguage(entry)}
              trailing={
                store.settings.language === entry ? (
                  <CheckCircle2 size={18} className="shrink-0 text-accent" />
                ) : (
                  <span className="w-[18px]" />
                )
              }
            />
          ))}
        </GroupedList>
      </div>
    </DetailScreen>
  );
}

function Notifications({ onBack }: { onBack: () => void }) {
  const store = useStore();
  return (
    <DetailScreen title={L10n.t("Pranešimai", "Notifications", "Уведомления")} onBack={onBack}>
      <div className="flex flex-col gap-4">
        <GroupedList title={L10n.t("Kategorijos", "Categories", "Категории")}>
          {notificationKinds.map((kind) => (
            <NavRow
              key={kind}
              icon={Activity}
              tint="neutral"
              title={notificationKindTitle[kind]}
              detail={notificationKindDetail[kind]}
              trailing={
                kind === "security" ? (
                  // Security reads «always» and has no switch.
                  <span className="shrink-0 text-[13px] font-semibold text-ink-secondary">
                    {L10n.t("visada", "always", "всегда")}
                  </span>
                ) : (
                  <Toggle
                    checked={store.settings.enabledNotificationKinds.includes(kind)}
                    onChange={(value) => store.setNotificationKind(kind, value)}
                    label={notificationKindTitle[kind]}
                  />
                )
              }
            />
          ))}
        </GroupedList>

        {store.notifications.length > 0 ? (
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Naujausi", "Recent", "Последние")} trailing={`${store.notifications.length}`} />
              <div className="flex flex-col divide-y divide-divider">
                {store.notifications.slice(0, 12).map((entry) => (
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
              <div className="flex gap-2">
                <SecondaryButton onClick={store.markNotificationsRead}>
                  {L10n.t("Pažymėti kaip perskaitytus", "Mark as read", "Отметить прочитанными")}
                </SecondaryButton>
                <SecondaryButton onClick={store.clearNotifications}>{L10n.t("Išvalyti", "Clear", "Очистить")}</SecondaryButton>
              </div>
            </div>
          </BrandCard>
        ) : null}
      </div>
    </DetailScreen>
  );
}

function Sessions({ onBack }: { onBack: () => void }) {
  const store = useStore();
  return (
    <DetailScreen title={L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии")} onBack={onBack}>
      <div className="flex flex-col gap-2">
        {store.accountSessions.length === 0 ? (
          <BrandCard>
            <EmptyState
              icon={MonitorCog}
              title={L10n.t("Sesijų nėra", "No sessions", "Сессий нет")}
              message={L10n.t("Čia atsiras įrenginiai, iš kurių prisijungta.", "Devices that signed in will appear here.", "Здесь появятся устройства, с которых выполнен вход.")}
            />
          </BrandCard>
        ) : (
          store.accountSessions.map((session) => (
            <BrandCard key={session.id}>
              <div className="flex items-center gap-3">
                <MonitorCog size={18} className="shrink-0 text-ink-tertiary" />
                <div className="flex min-w-0 flex-1 flex-col">
                  <span className="truncate text-[14px] font-semibold">
                    {session.deviceName}
                  </span>
                  <span className="tnum truncate text-[12px] text-ink-secondary">
                    {fmt.historyDate(session.startedAt)}
                  </span>
                  <span className="text-[11px] text-ink-tertiary">
                    {sessionEndReasonTitle[session.endReason]}
                  </span>
                </div>
                {isSessionActive(session) ? (
                  <SecondaryButton onClick={() => store.revokeSession(session.id)}>
                    {L10n.t("Baigti", "End", "Завершить")}
                  </SecondaryButton>
                ) : null}
              </div>
            </BrandCard>
          ))
        )}
      </div>
    </DetailScreen>
  );
}

/** The matrix is rendered from the real Permission table, never a copy of it. */
function Permissions({ onBack }: { onBack: () => void }) {
  return (
    <DetailScreen title={L10n.t("Rolių teisės", "Role permissions", "Права ролей")} onBack={onBack}>
      <div className="flex flex-col gap-3">
        <BrandCard>
          <div className="flex flex-col gap-2">
            <div className="flex items-center gap-2 border-b border-divider pb-2">
              <span className="min-w-0 flex-1 text-[12px] font-semibold uppercase text-ink-secondary">
                {L10n.t("Teisė", "Permission", "Право")}
              </span>
              {(["master", "reception", "manager"] as const).map((role) => (
                <span
                  key={role}
                  className="w-16 shrink-0 text-center text-[11px] font-semibold text-ink-secondary"
                >
                  {roleTitle(role)}
                </span>
              ))}
            </div>
            {allPermissions.map((permission: Permission) => (
              <div key={permission} className="flex items-center gap-2 py-1">
                <span className="min-w-0 flex-1 truncate text-[13px]">
                  {permissionTitle[permission]}
                </span>
                {(["master", "reception", "manager"] as const).map((role) => (
                  <span key={role} className="flex w-16 shrink-0 justify-center">
                    {roleCan(role, permission) ? (
                      <CheckCircle2 size={15} className="text-success" />
                    ) : (
                      <Circle size={15} className="text-ink-tertiary/40" />
                    )}
                  </span>
                ))}
              </div>
            ))}
          </div>
        </BrandCard>
        <p className="px-1 text-[12px] text-ink-tertiary">
          {L10n.t("Lentelė sudaroma iš tų pačių taisyklių, kurias naudoja programėlė — ji negali skirtis nuo realios prieigos.", "The table is built from the same rules the app uses — it cannot drift from real access.", "Таблица строится из тех же правил, которыми пользуется приложение — она не может разойтись с реальным доступом.")}
        </p>
      </div>
    </DetailScreen>
  );
}

/* -------------------------------------------------------------------------- */
/* Payments                                                                   */
/* -------------------------------------------------------------------------- */

function Payments({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [refunding, setRefunding] = useState<string | null>(null);

  return (
    <>
      <DetailScreen
        title={L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты")}
        subtitle={L10n.t(`Operacijų: ${store.payments.length}`, `${store.payments.length} transactions`, `${store.payments.length} операций`)}
        onBack={onBack}
      >
        <div className="flex flex-col gap-2">
          {/* The front desk closes the drawer here (Reports are manager-only). */}
          <CashUpCard />
          {store.payments.length === 0 ? (
            <BrandCard>
              <EmptyState
                icon={CreditCard}
                title={L10n.t("Operacijų nėra", "No transactions", "Операций нет")}
                message={L10n.t("Čia atsiras visi studijos mokėjimai ir grąžinimai.", "All studio payments and refunds will appear here.", "Здесь появятся все оплаты и возвраты студии.")}
              />
            </BrandCard>
          ) : (
            store.payments.map((payment) => {
              const job = store.job(payment.jobID);
              return (
                <BrandCard key={payment.id}>
                  <div className="flex items-center gap-3">
                    <span
                      className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-control ${
                        payment.amount < 0
                          ? "bg-accent/12 text-accent"
                          : "bg-success/12 text-success"
                      }`}
                    >
                      <CreditCard size={17} />
                    </span>
                    <div className="flex min-w-0 flex-1 flex-col">
                      <span className="truncate text-[14px] font-semibold">
                        {job ? `${job.vehicle} · ${job.plate}` : L10n.t("Užsakymas pašalintas", "Order removed", "Заказ удалён")}
                      </span>
                      <span className="truncate text-[12px] text-ink-secondary">
                        {paymentMethodTitle[payment.method]} · {payment.note || "—"}
                      </span>
                      <span className="tnum text-[11px] text-ink-tertiary">
                        {fmt.historyDate(payment.date)} · {payment.receivedBy}
                      </span>
                    </div>
                    <div className="flex shrink-0 flex-col items-end gap-1">
                      <span
                        className={`tnum text-[15px] font-bold ${
                          payment.amount < 0 ? "text-accent" : "text-ink"
                        }`}
                      >
                        {fmt.money(payment.amount)}
                      </span>
                      {canRefund(payment, store.payments) && store.can("payments.refund") ? (
                        <button
                          type="button"
                          onClick={() => setRefunding(payment.id)}
                          className="min-h-[32px] text-[12px] font-semibold text-ink-secondary"
                        >
                          {L10n.t("Grąžinti", "Refund", "Вернуть")}
                        </button>
                      ) : null}
                    </div>
                  </div>
                </BrandCard>
              );
            })
          )}

          <p className="px-1 text-[12px] text-ink-tertiary">
            {L10n.t("Finansiniai įrašai nekeičiami: grąžinimas išsaugomas kaip susijusi operacija su neigiama suma, o ne kaip pataisymas ar ištrynimas.", "Financial records are immutable: a refund is stored as a linked transaction with a negative amount, never as an edit or deletion.", "Финансовые записи неизменяемы: возврат сохраняется как связанная операция с отрицательной суммой, а не как правка или удаление.")}
          </p>
        </div>
      </DetailScreen>

      {refunding ? (
        <RefundSheet paymentID={refunding} onClose={() => setRefunding(null)} />
      ) : null}
    </>
  );
}

export function RefundSheet({ paymentID, onClose }: { paymentID: string; onClose: () => void }) {
  const store = useStore();
  const payment = store.payments.find((entry) => entry.id === paymentID);
  const [reason, setReason] = useState("");

  if (!payment) return null;

  return (
    <Sheet title={L10n.t("Mokėjimo grąžinimas", "Payment refund", "Возврат оплаты")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <div className="flex flex-col gap-1 rounded-control border border-divider bg-canvas p-3">
          <span className="text-[12px] text-ink-secondary">{L10n.t("Grąžinimo suma", "Refund amount", "Сумма возврата")}</span>
          <span className="tnum text-[24px] font-bold leading-none text-accent">
            {fmt.money(payment.amount)}
          </span>
        </div>
        <Field label={L10n.t("Priežastis", "Reason", "Причина")} hint={L10n.t("Priežastis pateks į veiksmų žurnalą ir užsakymo istoriją.", "The reason goes into the audit journal and the order history.", "Причина попадёт в журнал действий и в историю заказа.")}>
          <input
            className={inputClass}
            value={reason}
            onChange={(event) => setReason(event.target.value)}
            placeholder={L10n.t("Klientas atsisakė paslaugos", "The client cancelled the service", "Клиент отказался от услуги")}
          />
        </Field>
        <PrimaryButton
          disabled={!reason.trim()}
          onClick={() => {
            store.refundPayment(paymentID, reason.trim());
            onClose();
          }}
        >
          {L10n.t("Įforminti grąžinimą", "Issue refund", "Оформить возврат")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* System, integrations, support, account                                     */
/* -------------------------------------------------------------------------- */

/**
 * Nothing here is decorative: a component with no backing service reads
 * «not configured» rather than showing a fake green tick.
 */
function SystemStatus({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const components = [
    { title: L10n.t("Vietinė saugykla", "Local storage", "Локальное хранилище"), state: "ok" as const, detail: L10n.t("Veikia", "Operational", "Работает") },
    { title: L10n.t("Slaptažodžių tikrinimas", "Password verification", "Проверка паролей"), state: "ok" as const, detail: L10n.t("PBKDF2, 150 000 iteracijų", "PBKDF2, 150,000 rounds", "PBKDF2, 150 000 раундов") },
    { title: L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"), state: "ok" as const, detail: L10n.t(`Įrašų: ${store.auditEvents.length}`, `${store.auditEvents.length} records`, `${store.auditEvents.length} записей`) },
    { title: L10n.t("Studijos serveris", "Studio server", "Сервер студии"), state: "off" as const, detail: L10n.t("Neprijungta", "Not configured", "Не подключено") },
    { title: L10n.t("Internetiniai mokėjimai", "Online payments", "Приём платежей онлайн"), state: "off" as const, detail: L10n.t("Neprijungta", "Not configured", "Не подключено") },
    { title: L10n.t("SMS siuntimas", "SMS sending", "Отправка SMS"), state: "off" as const, detail: L10n.t("Neprijungta", "Not configured", "Не подключено") },
  ];
  const healthy = components.filter((entry) => entry.state === "ok").length;

  return (
    <DetailScreen title={L10n.t("Sistemos būklė", "System health", "Состояние системы")} onBack={onBack}>
      <div className="flex flex-col gap-3">
        <BrandCard>
          <div className="flex flex-col gap-3">
            <SectionHeader title={L10n.t("Komponentai", "Components", "Компоненты")} trailing={L10n.t(`${healthy} iš ${components.length}`, `${healthy} of ${components.length}`, `${healthy} из ${components.length}`)} />
            <div className="flex flex-col divide-y divide-divider">
              {components.map((entry) => (
                <div key={entry.title} className="flex items-center gap-3 py-2.5">
                  <span
                    className={`h-2.5 w-2.5 shrink-0 rounded-full ${
                      entry.state === "ok" ? "bg-success" : "bg-ink-tertiary"
                    }`}
                  />
                  <span className="min-w-0 flex-1 truncate text-[14px]">{entry.title}</span>
                  <span className="shrink-0 text-[12px] text-ink-secondary">
                    {entry.detail}
                  </span>
                </div>
              ))}
            </div>
          </div>
        </BrandCard>

        <BrandCard>
          <p className="text-[13px] leading-relaxed text-ink-secondary">
            {L10n.t("Programėlė veikia ir be ryšio; vienintelė išorinė paslauga — studijos sinchronizavimo serveris, jei jis įjungtas. Punktai „neprijungta“ — ne klaida: studija kol kas nenaudoja šių galimybių.", "The app works offline too; its only external service is the studio sync server, when turned on. Items marked “not connected” are not errors: the studio simply doesn't use them yet.", "Приложение работает и без связи; единственный внешний сервис — сервер синхронизации студии, если он включён. Пункты «не подключено» — это не ошибка: студия пока не использует эти возможности.")}
          </p>
        </BrandCard>
      </div>
    </DetailScreen>
  );
}

function Integrations({ onBack }: { onBack: () => void }) {
  return (
    <DetailScreen title={L10n.t("Integracijos", "Integrations", "Интеграции")} onBack={onBack}>
      <div className="flex flex-col gap-3">
        <BrandCard>
          <p className="text-[13px] leading-relaxed text-ink-secondary">
            {L10n.t(
              "Kitos išorinės paslaugos neprijungtos. Duomenys keliauja tik į studijos sinchronizavimo serverį (jei įjungtas); programėlė nenaudoja analitikos ir reklamos sekiklių.",
              "No other external services are connected. Data travels only to the studio's own sync server (when turned on); the app uses no analytics and no ad trackers.",
              "Другие внешние сервисы не подключены. Данные передаются только на сервер синхронизации студии (если он включён); приложение не использует аналитику и рекламные трекеры.",
            )}
          </p>
        </BrandCard>
        <GroupedList title={L10n.t("Bus vėliau", "Coming later", "Доступно позже")}>
          <NavRow icon={CreditCard} tint="neutral" title={L10n.t("Internetiniai mokėjimai", "Online payments", "Онлайн-эквайринг")} value={L10n.t("neprijungta", "not connected", "не подключено")} />
          <NavRow icon={Activity} tint="neutral" title={L10n.t("SMS priminimai", "SMS reminders", "SMS-напоминания")} value={L10n.t("neprijungta", "not connected", "не подключено")} />
          <NavRow icon={Boxes} tint="neutral" title={L10n.t("Tiekėjai ir pirkimai", "Suppliers and purchasing", "Поставщики и закупки")} value={L10n.t("neprijungta", "not connected", "не подключено")} />
        </GroupedList>
      </div>
    </DetailScreen>
  );
}

function Support({ onBack }: { onBack: () => void }) {
  const store = useStore();
  return (
    <DetailScreen title={L10n.t("Pagalba", "Support", "Поддержка")} onBack={onBack}>
      <div className="flex flex-col gap-4">
        <BrandCard>
          <div className="flex flex-col gap-3">
            <SectionHeader title={L10n.t("Studija", "Studio", "Студия")} />
            <div className="flex flex-col gap-1">
              <InfoRow icon={Boxes} title={L10n.t("Pavadinimas", "Name", "Название")} value={store.studioProfile.name} />
              <InfoRow icon={Activity} title={L10n.t("Adresas", "Address", "Адрес")} value={store.studioProfile.address} />
              <InfoRow icon={ScrollText} title={L10n.t("Programėlės versija", "App version", "Версия приложения")} value="1.0.0" />
            </div>
          </div>
        </BrandCard>

        <BrandCard>
          <div className="flex flex-col gap-2">
            <SectionHeader title={L10n.t("Kaip veikia programėlė", "How the app works", "Как работает приложение")} />
            <p className="text-[13px] leading-relaxed text-ink-secondary">
              {L10n.t("Visa studija valdoma per vieną užsakymo kortelę: rezervacija → priėmimas su nuotraukomis ir parašu → darbas su laikmačiais ir medžiagų nurašymu → atidavimas → mokėjimas ir sąskaita. Klientai, automobiliai ir užklausos gyvena šiame cikle, ataskaitos tiesiog sudeda tai, kas įvesta.", "The whole studio runs through one order card: booking → check-in with photos and signature → work with timers and material write-offs → handover → payment and invoice. Clients, cars and leads live inside this cycle; reports simply add up what was entered.", "Вся студия ведётся через одну карточку заказа: запись → приёмка с фото и подписью → работа с таймерами и списанием материалов → выдача → оплата и счёт. Клиенты, машины и заявки живут внутри этого цикла, отчёты просто складывают введённое.")}
            </p>
          </div>
        </BrandCard>
      </div>
    </DetailScreen>
  );
}

/** Studio → Studio details: the seller requisites printed on every invoice (same as iOS). */
function StudioDetails({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [profile, setProfile] = useState(store.studioProfile);
  const [saved, setSaved] = useState(false);
  return (
    <DetailScreen title={L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии")} onBack={onBack}>
      <div className="flex flex-col gap-4">
        <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии")} />
              {saved ? <SuccessBanner message={L10n.t("Rekvizitai išsaugoti", "Details saved", "Реквизиты сохранены")} /> : null}
              <Field label={L10n.t("Pavadinimas", "Name", "Название")}>
                <input
                  className={inputClass}
                  value={profile.name}
                  onChange={(event) => { setSaved(false); setProfile({ ...profile, name: event.target.value }); }}
                />
              </Field>
              <Field label={L10n.t("Juridinis asmuo", "Legal entity or sole trader", "Юридическое лицо")}>
                <input
                  className={inputClass}
                  value={profile.legalName}
                  onChange={(event) => { setSaved(false); setProfile({ ...profile, legalName: event.target.value }); }}
                  placeholder={L10n.t("UAB „Unique Motorworks“", "Unique Motorworks UAB", "ЗАО «Unique Motorworks»")}
                />
              </Field>
              <div className="grid grid-cols-2 gap-3">
                <Field label={L10n.t("Įmonės kodas", "Company code", "Код предприятия")}>
                  <input
                    className={inputClass}
                    value={profile.inn}
                    placeholder="305123456"
                    onChange={(event) => { setSaved(false); setProfile({ ...profile, inn: event.target.value }); }}
                  />
                </Field>
                <Field label={L10n.t("PVM mokėtojo kodas", "VAT number", "Код плательщика НДС")}>
                  <input
                    className={inputClass}
                    value={profile.vatCode ?? ""}
                    placeholder="LT100012345678"
                    onChange={(event) => { setSaved(false); setProfile({ ...profile, vatCode: event.target.value.trim().toUpperCase() }); }}
                  />
                </Field>
                <Field label={L10n.t("Telefonas", "Phone", "Телефон")}>
                  <input
                    className={inputClass}
                    value={profile.phone}
                    placeholder="+370 600 00000"
                    onChange={(event) => { setSaved(false); setProfile({ ...profile, phone: event.target.value }); }}
                  />
                </Field>
                <Field label={L10n.t("El. paštas", "Email", "Почта")}>
                  <input
                    className={inputClass}
                    value={profile.email}
                    placeholder="labas@uniquemotorworks.lt"
                    onChange={(event) => { setSaved(false); setProfile({ ...profile, email: event.target.value.trim() }); }}
                  />
                </Field>
              </div>
              <Field label={L10n.t("Svetainė", "Website", "Сайт")}>
                <input
                  className={inputClass}
                  value={profile.website ?? ""}
                  placeholder="uniquemotorworks.lt"
                  onChange={(event) => { setSaved(false); setProfile({ ...profile, website: event.target.value.trim() }); }}
                />
              </Field>
              <Field label={L10n.t("Adresas", "Address", "Адрес")}>
                <input
                  className={inputClass}
                  value={profile.address}
                  placeholder={"Priestočio g. 9, Klaipėda"}
                  onChange={(event) => { setSaved(false); setProfile({ ...profile, address: event.target.value }); }}
                />
              </Field>
              <SecondaryButton onClick={() => { store.updateStudioProfile(profile); setSaved(true); }}>
                {L10n.t("Išsaugoti rekvizitus", "Save details", "Сохранить реквизиты")}
              </SecondaryButton>
            </div>
          </BrandCard>
      </div>
    </DetailScreen>
  );
}

function Account({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const account = store.account;
  const [isChangingPassword, setChangingPassword] = useState(false);
  const [passkeyNotice, setPasskeyNotice] = useState<{ ok: boolean; text: string } | null>(null);

  if (!account) return null;
  const mine = store.passkeys.filter((entry) => entry.email === account.email.toLowerCase());

  return (
    <DetailScreen title={L10n.t("Paskyra", "Account", "Аккаунт")} onBack={onBack}>
      <div className="flex flex-col gap-4">
        <BrandCard>
          <div className="flex items-center gap-3">
            <span className="flex h-14 w-14 shrink-0 items-center justify-center rounded-full bg-elevated text-[18px] font-bold">
              {account.initials}
            </span>
            <div className="flex min-w-0 flex-1 flex-col">
              <span className="truncate text-[17px] font-bold">{account.fullName}</span>
              <span className="truncate text-[13px] text-ink-secondary">{account.email}</span>
              <span className="text-[12px] text-ink-tertiary">{roleTitle(account.role)}</span>
            </div>
          </div>
        </BrandCard>

        <GroupedList>
          <NavRow icon={KeyRound} title={L10n.t("Keisti slaptažodį", "Change password", "Сменить пароль")} onClick={() => setChangingPassword(true)} />
        </GroupedList>

        <BrandCard>
          <div className="flex flex-col gap-3" data-testid="passkeys">
            <SectionHeader title="Passkeys" />
            <p className="text-[13px] text-ink-secondary">
              {L10n.t(
                "Prisijungimas su Face ID, Touch ID ar Windows Hello — be slaptažodžio. Slaptažodis lieka atsarginiu būdu.",
                "Sign in with Face ID, Touch ID or Windows Hello — no password. The password stays as the fallback.",
                "Вход по Face ID, Touch ID или Windows Hello — без пароля. Пароль остаётся запасным способом.",
              )}
            </p>
            {mine.map((entry) => (
              <div key={entry.id} className="flex items-center gap-3 border-t border-divider pt-2">
                <Fingerprint size={16} className="shrink-0 text-ink-secondary" />
                <span className="min-w-0 flex-1 truncate text-[14px]">
                  {entry.deviceName} · {fmt.historyDate(entry.createdAt)}
                  {entry.lastUsedAt ? L10n.t(` · naudotas ${fmt.historyDate(entry.lastUsedAt)}`, ` · used ${fmt.historyDate(entry.lastUsedAt)}`, ` · использован ${fmt.historyDate(entry.lastUsedAt)}`) : ""}
                </span>
                <button type="button" className="text-[12px] font-semibold text-accent" onClick={() => store.removePasskey(entry.id)}>
                  {L10n.t("Pašalinti", "Remove", "Удалить")}
                </button>
              </div>
            ))}
            {passkeysSupported() ? (
              <SecondaryButton
                icon={Fingerprint}
                onClick={async () => {
                  setPasskeyNotice(null);
                  try {
                    await store.addPasskey();
                    setPasskeyNotice({ ok: true, text: L10n.t("Passkey pridėtas. Kitą kartą prisijunkite su juo.", "Passkey added. Use it next time you sign in.", "Passkey добавлен. В следующий раз входите с ним.") });
                  } catch {
                    setPasskeyNotice({ ok: false, text: L10n.t("Passkey nesukurtas.", "The passkey was not created.", "Passkey не создан.") });
                  }
                }}
              >
                {L10n.t("Pridėti passkey šiame įrenginyje", "Add a passkey on this device", "Добавить passkey на этом устройстве")}
              </SecondaryButton>
            ) : (
              <span className="text-[12px] text-ink-tertiary">
                {L10n.t("Passkey kuriamas naršyklėje umw-web.vercel.app arba iPhone programėlėje.", "Passkeys are created in the browser at umw-web.vercel.app or in the iPhone app.", "Passkey создаётся в браузере на umw-web.vercel.app или в приложении для iPhone.")}
              </span>
            )}
            {passkeyNotice ? (
              <span className={`text-[13px] ${passkeyNotice.ok ? "text-success" : "text-accent"}`}>{passkeyNotice.text}</span>
            ) : null}
          </div>
        </BrandCard>


        <GroupedList>
          <NavRow icon={LogOut} tint="accent" title={L10n.t("Atsijungti nuo paskyros", "Sign out of the account", "Выйти из аккаунта")} onClick={store.signOut} />
        </GroupedList>
      </div>
      {isChangingPassword ? <ChangePasswordSheet onClose={() => setChangingPassword(false)} /> : null}
    </DetailScreen>
  );
}

/**
 * The prepared supplier orders: one e-mail per supplier, opened in the user's
 * own mail app. Nothing is sent without the manager pressing Send there.
 */
export function SupplierOrdersSheet({ orders, onClose }: { orders: SupplierOrder[]; onClose: () => void }) {
  const [copied, setCopied] = useState<string | null>(null);
  return (
    <Sheet title={L10n.t("Užsakymai tiekėjams", "Supplier orders", "Заказы поставщикам")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <p className="text-[13px] text-ink-secondary">
          {L10n.t(
            "Laiškai paruošti pagal trūkstamas pozicijas. Peržiūrėkite ir išsiųskite iš savo pašto.",
            "E-mails are prepared from the items running low. Review and send them from your mail app.",
            "Письма подготовлены по заканчивающимся позициям. Проверьте и отправьте из своей почты.",
          )}
        </p>
        {orders.map((order) => (
          <div key={order.supplier + order.email} className="brand-card flex flex-col gap-3 p-4">
            <div className="min-w-0">
              <p className="truncate text-[15px] font-semibold text-ink">{order.supplier}</p>
              <p className="truncate text-[12px] text-ink-secondary">
                {order.email || L10n.t("El. paštas nenurodytas", "No e-mail set", "Почта не указана")}
              </p>
            </div>
            <ul className="flex flex-col gap-1 text-[13px] text-ink-secondary">
              {order.lines.map((line) => (
                <li key={line.name} className="flex justify-between gap-3">
                  <span className="min-w-0 truncate">{line.name}</span>
                  <span className="tnum shrink-0 font-semibold text-ink">{fmt.quantity(line.amount, line.unit)}</span>
                </li>
              ))}
            </ul>
            <div className="grid grid-cols-1 gap-2 sm:grid-cols-2">
              {order.mailto ? (
                <a
                  href={order.mailto}
                  className="brand-pressable flex min-h-[44px] items-center justify-center gap-2 rounded-control bg-fill-accent text-[14px] font-semibold text-white"
                >
                  <Mail size={15} />
                  {L10n.t("Atidaryti laišką", "Open e-mail", "Открыть письмо")}
                </a>
              ) : null}
              <SecondaryButton
                onClick={() => {
                  void navigator.clipboard?.writeText(order.body).then(() => setCopied(order.supplier));
                }}
              >
                {copied === order.supplier ? L10n.t("Nukopijuota", "Copied", "Скопировано") : L10n.t("Kopijuoti tekstą", "Copy text", "Копировать текст")}
              </SecondaryButton>
            </div>
          </div>
        ))}
      </div>
    </Sheet>
  );
}
