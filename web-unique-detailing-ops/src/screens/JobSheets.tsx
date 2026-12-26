import { Eraser, PenLine } from "lucide-react";
import { applicableOffers, clientVisits, FRONT_DESK_MANUAL_LIMIT_PERCENT, manualDiscountBlock, type DiscountBlock, type Offer } from "@/lib/pricing";
import { useEffect, useMemo, useRef, useState } from "react";

import {
  ErrorBanner,
  Field,
  PrimaryButton,
  SecondaryButton,
  inputClass,
  Segmented,
} from "@/components/brand";
import { Sheet } from "@/components/Shell";
import {
  jobTotal,
  paymentMethodTitle,
  paymentMethods,
  type PaymentMethod,
  studioRequisites,
  vehicleAsset,
} from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

import { L10n, canSeeMoney } from "@/lib/domain";
import { bayConflicts, calendarBays, fromDateInput, staffConflicts, toDateInput, toTimeInput } from "@/lib/calendar";
import { servicesInZone } from "@/lib/zones";
import { ZoneBayPicker } from "@/components/ZoneBayPicker";
/* -------------------------------------------------------------------------- */
/* Check-in                                                                   */
/* -------------------------------------------------------------------------- */

/**
 * Check-in: mileage, damages, confirmation and the client's finger signature.
 * After it the car is automatically «in the studio».
 */
export function CheckInSheet({ jobID, onClose }: { jobID: string; onClose: () => void }) {
  const store = useStore();
  const job = store.job(jobID);
  const [mileage, setMileage] = useState("");
  const [damages, setDamages] = useState("");
  const [confirmed, setConfirmed] = useState(false);
  const signatureRef = useRef<SignaturePadHandle>(null);

  if (!job) return null;

  const submit = () => {
    store.checkInVehicle(
      jobID,
      Number.parseInt(mileage.replace(/\D/g, ""), 10) || 0,
      damages.trim(),
      signatureRef.current?.toDataURL() ?? null,
    );
    onClose();
  };

  return (
    <Sheet title={L10n.t("Automobilio priėmimas", "Car check-in", "Приёмка авто")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <p className="text-[13px] text-ink-secondary">
          {job.vehicle} · {job.plate} — {job.service}
        </p>

        <Field label={L10n.t("Rida, km", "Mileage, km", "Пробег, км")}>
          <input
            inputMode="numeric"
            className={inputClass}
            value={mileage}
            onChange={(event) => setMileage(event.target.value)}
            placeholder="45 900"
          />
        </Field>

        <Field
          label={L10n.t("Pažeidimai priėmimo metu", "Damage at check-in", "Повреждения при приёмке")}
          hint={L10n.t("Skilimai, įbrėžimai, įlenkimai — viskas, kas buvo prieš darbus.", "Chips, scratches, dents — everything present before the work.", "Сколы, царапины, вмятины — всё, что было до работ.")}
        >
          <textarea
            className="min-h-[80px] w-full rounded-control border border-divider bg-canvas p-3 text-[15px] outline-none focus:border-accent"
            value={damages}
            onChange={(event) => setDamages(event.target.value)}
            placeholder={L10n.t("Skilimas ant vairuotojo durelių", "Chip on the driver's door", "Скол на водительской двери")}
          />
        </Field>

        <div className="flex flex-col gap-2">
          <span className="text-[12px] font-semibold uppercase tracking-wide text-ink-secondary">
            {L10n.t("Kliento parašas", "Client signature", "Подпись клиента")}
          </span>
          <SignaturePad ref={signatureRef} />
        </div>

        <button
          type="button"
          onClick={() => setConfirmed((value) => !value)}
          className="brand-pressable flex min-h-[44px] items-start gap-3 rounded-control border border-divider bg-canvas p-3 text-left"
        >
          <span
            className={`mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-[6px] border ${
              confirmed ? "border-accent bg-fill-accent text-white" : "border-divider"
            }`}
          >
            {confirmed ? (
              <svg width="11" height="9" viewBox="0 0 11 9" fill="none" aria-hidden="true">
                <path
                  d="M1 4.5 4 7.5 10 1.5"
                  stroke="currentColor"
                  strokeWidth="2"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                />
              </svg>
            ) : null}
          </span>
          <span className="text-[13px] leading-relaxed text-ink-secondary">
            {L10n.t("Klientas patvirtino darbų apimtį už", "The client confirmed the scope of work for", "Клиент подтвердил состав работ на сумму")}{" "}
            <span className="font-semibold text-ink">{fmt.money(jobTotal(job))}</span> {L10n.t("ir sutinka su užfiksuota automobilio būkle.", "and agrees with the recorded condition of the car.", "и согласен с зафиксированным состоянием автомобиля.")}
          </span>
        </button>

        <PrimaryButton onClick={submit} disabled={!confirmed}>
          {L10n.t("Priimti automobilį", "Check in car", "Принять автомобиль")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

interface SignaturePadHandle {
  toDataURL: () => string | null;
}

/**
 * The signature pad stays literal white paper with black ink in both themes:
 * it is a document the client signs, not a surface.
 */
function SignaturePad({ ref }: { ref: React.RefObject<SignaturePadHandle | null> }) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const [hasInk, setHasInk] = useState(false);
  const drawing = useRef(false);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ratio = window.devicePixelRatio || 1;
    const rect = canvas.getBoundingClientRect();
    canvas.width = rect.width * ratio;
    canvas.height = rect.height * ratio;
    const context = canvas.getContext("2d");
    if (!context) return;
    context.scale(ratio, ratio);
    context.fillStyle = "#FFFFFF";
    context.fillRect(0, 0, rect.width, rect.height);
    context.lineWidth = 2.2;
    context.lineCap = "round";
    context.lineJoin = "round";
    context.strokeStyle = "#101014";
  }, []);

  useEffect(() => {
    ref.current = {
      toDataURL: () => (hasInk ? (canvasRef.current?.toDataURL("image/png") ?? null) : null),
    };
  }, [hasInk, ref]);

  const position = (event: React.PointerEvent<HTMLCanvasElement>) => {
    const rect = event.currentTarget.getBoundingClientRect();
    return { x: event.clientX - rect.left, y: event.clientY - rect.top };
  };

  const clear = () => {
    const canvas = canvasRef.current;
    const context = canvas?.getContext("2d");
    if (!canvas || !context) return;
    const rect = canvas.getBoundingClientRect();
    context.fillStyle = "#FFFFFF";
    context.fillRect(0, 0, rect.width, rect.height);
    setHasInk(false);
  };

  return (
    <div className="flex flex-col gap-2">
      <div className="relative overflow-hidden rounded-control border border-divider bg-white">
        <canvas
          ref={canvasRef}
          className="block h-[120px] w-full touch-none"
          onPointerDown={(event) => {
            event.currentTarget.setPointerCapture(event.pointerId);
            const context = canvasRef.current?.getContext("2d");
            if (!context) return;
            const { x, y } = position(event);
            context.beginPath();
            context.moveTo(x, y);
            drawing.current = true;
            setHasInk(true);
          }}
          onPointerMove={(event) => {
            if (!drawing.current) return;
            const context = canvasRef.current?.getContext("2d");
            if (!context) return;
            const { x, y } = position(event);
            context.lineTo(x, y);
            context.stroke();
          }}
          onPointerUp={() => {
            drawing.current = false;
          }}
          onPointerLeave={() => {
            drawing.current = false;
          }}
        />
        {!hasInk ? (
          <span className="pointer-events-none absolute inset-0 flex items-center justify-center gap-2 text-[13px] text-black/35">
            <PenLine size={15} />
            {L10n.t("Pasirašykite pirštu", "Sign with your finger", "Распишитесь пальцем")}
          </span>
        ) : null}
      </div>
      <button
        type="button"
        onClick={clear}
        className="flex min-h-[36px] items-center gap-1.5 self-start text-[12px] font-semibold text-ink-secondary"
      >
        <Eraser size={13} />
        {L10n.t("Išvalyti", "Clear", "Очистить")}
      </button>
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Payment                                                                    */
/* -------------------------------------------------------------------------- */

export function PaymentSheet({ jobID, onClose }: { jobID: string; onClose: () => void }) {
  const store = useStore();
  const job = store.job(jobID);
  const due = job ? store.dueAmount(job) : 0;
  const [amount, setAmount] = useState(fmt.moneyInput(due));
  const [method, setMethod] = useState<PaymentMethod>("card");
  const [note, setNote] = useState("");
  const [error, setError] = useState<string | null>(null);

  if (!job) return null;

  const value = fmt.parseMoney(amount) ?? 0;

  const submit = () => {
    if (value <= 0) {
      setError(L10n.t("Įveskite sumą, didesnę už nulį.", "Enter an amount greater than zero.", "Введите сумму больше нуля."));
      return;
    }
    if (value > due) {
      setError(L10n.t(`Suma didesnė už likutį — daugiausia ${fmt.money(due)}.`, `The amount exceeds the balance — ${fmt.money(due)} at most.`, `Сумма больше остатка — максимум ${fmt.money(due)}.`));
      return;
    }
    store.addPayment(jobID, value, method, note.trim());
    onClose();
  };

  return (
    <Sheet title={L10n.t("Priimti mokėjimą", "Take payment", "Принять оплату")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <div className="flex flex-col gap-1 rounded-control border border-divider bg-canvas p-3">
          <span className="text-[12px] text-ink-secondary">{L10n.t("Liko mokėti", "Balance due", "Остаток к оплате")}</span>
          <span className="tnum text-[24px] font-bold leading-none">{fmt.money(due)}</span>
        </div>

        {error ? <ErrorBanner message={error} /> : null}

        <Field label={L10n.t("Suma, €", "Amount, €", "Сумма, €")}>
          <input
            inputMode="decimal"
            className={inputClass}
            value={amount}
            onChange={(event) => setAmount(event.target.value)}
          />
        </Field>

        <div className="flex flex-col gap-1.5">
          <span className="text-[12px] font-semibold uppercase tracking-wide text-ink-secondary">
            {L10n.t("Mokėjimo būdas", "Payment method", "Способ оплаты")}
          </span>
          <div className="grid grid-cols-2 gap-2">
            {paymentMethods.map((entry) => (
              <button
                key={entry}
                type="button"
                onClick={() => setMethod(entry)}
                className={`brand-pressable min-h-[44px] rounded-control border text-[14px] font-semibold ${
                  method === entry
                    ? "border-accent bg-fill-accent text-white"
                    : "border-divider bg-canvas text-ink-secondary"
                }`}
              >
                {paymentMethodTitle[entry]}
              </button>
            ))}
          </div>
        </div>

        <Field label={L10n.t("Komentaras", "Note", "Комментарий")}>
          <input
            className={inputClass}
            value={note}
            onChange={(event) => setNote(event.target.value)}
            placeholder={L10n.t("Avansas, primoka atidavimo metu…", "Deposit, balance at handover…", "Предоплата, доплата при выдаче…")}
          />
        </Field>

        <PrimaryButton onClick={submit} disabled={value <= 0}>
          {L10n.t("Priimti", "Accept", "Принять")}{" "}{fmt.money(value)}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* Invoice                                                                    */
/* -------------------------------------------------------------------------- */

/**
 * The invoice is built from the order — number, date, client, car, service,
 * discount, total, paid, outstanding. After full payment the same document
 * reads as a receipt.
 */
export function InvoiceSheet({ jobID, onClose }: { jobID: string; onClose: () => void }) {
  const store = useStore();
  const job = store.job(jobID);
  const [sentTo, setSentTo] = useState("");

  if (!job) return null;

  const paid = store.paidAmount(job);
  const due = store.dueAmount(job);
  const number = job.invoice?.number ?? store.invoiceCounter + 1;

  return (
    <Sheet title={due > 0 ? L10n.t("Sąskaita", "Invoice", "Счёт") : L10n.t("Kvitas", "Receipt", "Чек")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <div className="flex flex-col gap-3 rounded-control border border-divider bg-canvas p-4">
          <div className="flex items-start justify-between gap-3">
            <div className="flex flex-col">
              <span className="text-[15px] font-bold">
                {due > 0 ? L10n.t("Sąskaita", "Invoice", "Счёт") : L10n.t("Kvitas", "Receipt", "Чек")} {L10n.t("Nr.", "No.", "№")} {number}
              </span>
              <span className="text-[12px] text-ink-secondary">
                {fmt.invoiceDate(job.invoice?.issuedAt ?? new Date())}
              </span>
            </div>
            <div className="flex flex-col items-end">
              <span className="text-[13px] font-semibold">
                {store.studioProfile.name}
              </span>
              <span className="text-[11px] text-ink-tertiary">
                {store.studioProfile.address}
              </span>
              {studioRequisites(store.studioProfile) ? (
                <span className="max-w-[260px] text-right text-[11px] text-ink-tertiary">
                  {studioRequisites(store.studioProfile)}
                </span>
              ) : null}
            </div>
          </div>

          <div className="flex flex-col gap-1 border-t border-divider pt-3 text-[13px]">
            <Line label={L10n.t("Klientas", "Client", "Клиент")} value={job.customerName} />
            <Line label={L10n.t("Telefonas", "Phone", "Телефон")} value={job.customerPhone} />
            <Line label={L10n.t("Automobilis", "Car", "Автомобиль")} value={`${job.vehicle} · ${job.plate}`} />
          </div>

          <div className="flex flex-col gap-1 border-t border-divider pt-3 text-[13px]">
            <Line label={job.service} value={fmt.money(job.price)} />
            {job.discount > 0 ? (
              <Line label={`${L10n.t("Nuolaida", "Discount", "Скидка")}${job.offerName ? ` (${job.offerName})` : ""}`} value={`− ${fmt.money(job.discount)}`} />
            ) : null}
            {job.materials.length > 0 ? (
              <Line
                label={L10n.t("Medžiagos", "Materials", "Материалы")}
                value={L10n.t(`${job.materials.length} poz.`, `${job.materials.length} items`, `${job.materials.length} поз.`)}
              />
            ) : null}
          </div>

          <div className="flex flex-col gap-1 border-t border-divider pt-3 text-[13px]">
            <Line label={L10n.t("Iš viso", "Total", "Итого")} value={fmt.money(jobTotal(job))} strong />
            {store.studioProfile.vatCode ? (
              <Line
                label={L10n.t(`Iš jų PVM ${fmt.VAT_RATE_PERCENT} %`, `Incl. VAT ${fmt.VAT_RATE_PERCENT}%`, `В т. ч. НДС ${fmt.VAT_RATE_PERCENT} %`)}
                value={fmt.money(fmt.vatIncluded(jobTotal(job)))}
              />
            ) : null}
            <Line label={L10n.t("Apmokėta", "Paid", "Оплачено")} value={fmt.money(paid)} />
            <Line label={L10n.t("Likutis", "Balance", "Остаток")} value={fmt.money(due)} strong={due > 0} />
          </div>
        </div>

        <Field
          label={L10n.t("Siųsti el. paštu", "Send by e-mail", "Отправить на почту")}
          hint={L10n.t("Dokumentas formuojamas iš užsakymo. Programėlė pati nieko nesiunčia — jūs perduodate jį klientui.", "The document is built from the order. The app sends nothing by itself — you hand it to the client.", "Документ формируется из заказа. Приложение ничего не отправляет само — вы передаёте его клиенту.")}
        >
          <input
            type="email"
            className={inputClass}
            value={sentTo}
            onChange={(event) => setSentTo(event.target.value)}
            placeholder="klientas@gmail.com"
          />
        </Field>

        <div className="flex flex-col gap-2">
          <PrimaryButton
            onClick={() => {
              store.issueInvoice(jobID, sentTo.trim());
              onClose();
            }}
          >
            {job.invoice ? L10n.t("Išrašyti iš naujo", "Reissue", "Перевыставить") : L10n.t("Išrašyti sąskaitą", "Issue invoice", "Выставить счёт")}
          </PrimaryButton>
          <SecondaryButton onClick={() => window.print()}>{L10n.t("Spausdinti", "Print", "Печать")}</SecondaryButton>
        </div>
      </div>
    </Sheet>
  );
}

function Line({
  label,
  value,
  strong = false,
}: {
  label: string;
  value: string;
  strong?: boolean;
}) {
  return (
    <div className="flex items-center gap-3">
      <span className="min-w-0 flex-1 truncate text-ink-secondary">{label}</span>
      <span className={`tnum shrink-0 ${strong ? "font-bold text-ink" : "text-ink"}`}>
        {value}
      </span>
    </div>
  );
}

/* -------------------------------------------------------------------------- */
/* Materials                                                                  */
/* -------------------------------------------------------------------------- */

export function AddMaterialSheet({
  jobID,
  onClose,
}: {
  jobID: string;
  onClose: () => void;
}) {
  const store = useStore();
  const [itemID, setItemID] = useState(store.inventory[0]?.id ?? "");
  const [quantity, setQuantity] = useState("1");
  const item = store.inventoryItem(itemID);
  const value = Number.parseFloat(quantity.replace(",", ".")) || 0;

  return (
    <Sheet title={L10n.t("Nurašyti medžiagą", "Write off material", "Списать материал")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        {store.inventory.length === 0 ? (
          <p className="text-[13px] text-ink-secondary">
            {L10n.t("Sandėlyje nėra pozicijų. Pridėkite jas skiltyje Studija → Sandėlis.", "No stock items. Add them under Studio → Inventory.", "На складе нет позиций. Добавьте их в разделе Студия → Склад.")}
          </p>
        ) : (
          <>
            <Field label={L10n.t("Pozicija", "Item", "Позиция")}>
              <select
                className={inputClass}
                value={itemID}
                onChange={(event) => setItemID(event.target.value)}
              >
                {store.inventory.map((entry) => (
                  <option key={entry.id} value={entry.id}>
                    {entry.name} — {fmt.quantity(entry.quantity, entry.unit)}
                  </option>
                ))}
              </select>
            </Field>

            <Field
              label={L10n.t(`Kiekis${item ? `, ${item.unit}` : ""}`, `Quantity${item ? `, ${item.unit}` : ""}`, `Количество${item ? `, ${item.unit}` : ""}`)}
              hint={
                item
                  ? L10n.t(`Likutis sandėlyje: ${fmt.quantity(item.quantity, item.unit)}`, `In stock: ${fmt.quantity(item.quantity, item.unit)}`, `Остаток на складе: ${fmt.quantity(item.quantity, item.unit)}`)
                  : undefined
              }
            >
              <input
                inputMode="decimal"
                className={inputClass}
                value={quantity}
                onChange={(event) => setQuantity(event.target.value)}
              />
            </Field>

            <PrimaryButton
              onClick={() => {
                if (item && value > 0) {
                  store.addMaterial(jobID, item, value);
                  onClose();
                }
              }}
              disabled={!item || value <= 0 || (item?.quantity ?? 0) < value}
            >
              {L10n.t("Nurašyti", "Write off", "Списать")}
            </PrimaryButton>
            {item && item.quantity < value ? (
              <ErrorBanner message={L10n.t("Sandėlyje nepakanka medžiagos.", "Not enough material in stock.", "На складе недостаточно материала.")} />
            ) : null}
          </>
        )}
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* New order                                                                  */
/* -------------------------------------------------------------------------- */

/** New order: client + car + service from the price list. */
export function NewOrderSheet({
  onClose,
  onCreated,
  lead,
  initialStart,
  initialBay,
}: {
  onClose: () => void;
  onCreated: (jobID: string) => void;
  lead?: { id: string; fullName: string; phone: string; vehicleModel: string; serviceName: string };
  /** Prefill from the calendar: the slot that was clicked. */
  initialStart?: Date;
  /** Bay id (from a calendar slot). */
  initialBay?: string;
}) {
  const store = useStore();
  const [name, setName] = useState(lead?.fullName ?? "");
  const [phone, setPhone] = useState(lead?.phone ?? "");
  const [vehicle, setVehicle] = useState(lead?.vehicleModel ?? "");
  const [plate, setPlate] = useState("");
  const [serviceID, setServiceID] = useState(
    store.services.find((entry) => entry.name === lead?.serviceName)?.id ??
      store.services[0]?.id ??
      "",
  );
  // Only bookable bays (active bay in an active zone) from Studio → Zones and bays.
  const bayOptions = useMemo(() => calendarBays(store.zones, store.bays).filter((option) => option.bookable), [store.zones, store.bays]);
  const [bay, setBay] = useState(initialBay ?? "");
  // Pick the first bay once the structure is known (or if the chosen one disappears).
  useEffect(() => {
    if (bayOptions.length && !bayOptions.some((option) => option.id === bay)) setBay(bayOptions[0].id);
  }, [bayOptions, bay]);
  const bayOption = bayOptions.find((option) => option.id === bay);
  // The booking goes zone → service → bay: the zone is the chosen bay's zone.
  const bookingZoneID = bayOption?.zoneId ?? bayOptions[0]?.zoneId ?? "";
  const bookingZones = useMemo(() => {
    const seen: { id: string; name: string }[] = [];
    for (const option of bayOptions) if (!seen.some((zone) => zone.id === option.zoneId)) seen.push({ id: option.zoneId, name: option.zoneName });
    return seen;
  }, [bayOptions]);
  const zoneServices = useMemo(() => servicesInZone(store.services, bookingZoneID, store.zones), [store.services, store.zones, bookingZoneID]);
  const chooseZone = (zoneID: string) => {
    const first = bayOptions.find((option) => option.zoneId === zoneID);
    if (first) setBay(first.id);
  };
  // A bay of another zone keeps the service within that zone.
  useEffect(() => {
    if (zoneServices.length && !zoneServices.some((entry) => entry.id === serviceID)) setServiceID(zoneServices[0].id);
  }, [zoneServices, serviceID]);
  const [date, setDate] = useState(toDateInput(initialStart ?? new Date()));
  const [master, setMaster] = useState(
    store.staff.find((member) => member.role === "master" && member.isActive)?.fullName ??
      store.staff.find((member) => member.isActive)?.fullName ??
      "",
  );
  const [startHour, setStartHour] = useState(initialStart ? toTimeInput(initialStart) : "10:00");
  const [notes, setNotes] = useState("");

  const service = store.services.find((entry) => entry.id === serviceID);
  // The booking's real slot: a date (not always today) plus the start time.
  const slotStart = (() => {
    const day = fromDateInput(date);
    if (!day) return null;
    const [hour, minute] = startHour.split(":").map((part) => Number.parseInt(part, 10));
    day.setHours(Number.isFinite(hour) ? hour : 10, Number.isFinite(minute) ? minute : 0, 0, 0);
    return day;
  })();
  const slotEnd = slotStart && service ? new Date(slotStart.getTime() + service.hours * 3_600_000) : null;
  const bayClash = slotStart && slotEnd && bay ? bayConflicts(store.jobs, bay, slotStart, slotEnd) : [];
  const masterClash = slotStart && slotEnd ? staffConflicts(store.jobs, master, slotStart, slotEnd) : [];
  const canSubmit = name.trim() && phone.trim() && vehicle.trim() && service && slotStart && bayOption && bayClash.length === 0;
  // Best offer for this client, service and day: suggested, never forced.
  const [promoCode, setPromoCode] = useState("");
  const [skipOffer, setSkipOffer] = useState(false);
  const visits = phone.trim() ? clientVisits(store.jobs, { id: null, phone: phone.trim() }) : 0;
  const suggested = service
    ? applicableOffers(store.offers, { service: service.name, date: slotStart ?? new Date(), clientVisits: visits, code: promoCode }, service.price)[0] ?? null
    : null;
  // Manual discount in percent with a reason (same rules as the order card); it replaces the offer.
  const [percentText, setPercentText] = useState("");
  const [discountReason, setDiscountReason] = useState("");
  const percent = Math.min(Math.max(Number.parseInt(percentText, 10) || 0, 0), 100);
  const manualAmount = service ? Math.round((service.price * percent) / 100) : 0;
  const manualBlock = percent > 0 && service ? manualDiscountBlock({ price: service.price, status: "scheduled" }, manualAmount, discountReason, store.role) : null;
  const offer = skipOffer || percent > 0 ? null : suggested;
  const canBook = !!canSubmit && !manualBlock;

  const submit = () => {
    if (manualBlock) return;
    if (!service) return;
    if (!slotStart || !slotEnd || !bayOption || bayClash.length) return;
    const customer = store.findOrCreateCustomer(name.trim(), phone.trim());
    const start = slotStart;
    const end = slotEnd;

    const created = {
      id: crypto.randomUUID(),
      vehicle: vehicle.trim(),
      plate: plate.trim().toUpperCase(),
      customerName: customer.fullName,
      customerPhone: customer.phone,
      service: service.name,
      bay: bayOption.number,
      bayId: bayOption.id,
      start: start.toISOString(),
      end: end.toISOString(),
      price: service.price,
      status: "scheduled" as const,
      assetName: vehicleAsset(vehicle),
      assignedTo: master,
      steps: service.steps.map((title) => ({
        id: crypto.randomUUID(),
        title,
        isDone: false,
        elapsedSeconds: 0,
        startedAt: null,
      })),
      materials: [],
      photos: [],
      notes: notes.trim().slice(0, 2000),
      completedAt: null,
      clientID: customer.id,
      vehicleID: null,
      discount: percent > 0 ? manualAmount : offer?.discount ?? 0,
      offerId: offer?.offer.id ?? null,
      offerName: offer?.offer.name ?? null,
      discountReason: percent > 0 ? discountReason.trim().slice(0, 200) : null,
      checkIn: null,
      handover: null,
      invoice: null,
      history: [
        {
          id: crypto.randomUUID(),
          date: new Date().toISOString(),
          title: L10n.t("Užsakymas sukurtas", "Order created", "Заказ создан"),
          detail: `${service.name}, ${bayOption.label}${offer ? ` · ${offer.offer.name} −${fmt.money(offer.discount)}` : ""}`,
          actor: store.account?.fullName ?? "",
        },
      ],
    };

    if (lead) store.convertLead(lead.id, created);
    else store.addJob(created);
    onCreated(created.id);
    onClose();
  };

  return (
    <Sheet title={lead ? L10n.t("Registruoti klientą", "Book client", "Записать клиента") : L10n.t("Nauja rezervacija", "New booking", "Новая запись")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label={L10n.t("Klientas", "Client", "Клиент")}>
          <input
            className={inputClass}
            value={name}
            onChange={(event) => setName(event.target.value)}
            placeholder={L10n.t("Jonas Petraitis", "Jonas Petraitis", "Иван Петров")}
          />
        </Field>

        <Field label={L10n.t("Telefonas", "Phone", "Телефон")}>
          <input
            className={inputClass}
            value={phone}
            onChange={(event) => setPhone(event.target.value)}
            placeholder="+370 600 00000"
          />
        </Field>

        <div className="grid grid-cols-2 gap-3">
          <Field label={L10n.t("Automobilis", "Car", "Автомобиль")}>
            <input
              className={inputClass}
              value={vehicle}
              onChange={(event) => setVehicle(event.target.value)}
              placeholder="BMW X5"
            />
          </Field>
          <Field label={L10n.t("Valst. numeris", "Plate", "Госномер")}>
            <input
              className={inputClass}
              value={plate}
              onChange={(event) => setPlate(event.target.value)}
              placeholder={L10n.t("ABC 123", "ABC 123", "А123ВС78")}
            />
          </Field>
        </div>

        {/* 1. Zone, 2. a service of that zone, 3. the bay (in the schedule below). */}
        {bookingZones.length > 1 ? (
          <Field label={L10n.t("Zona", "Zone", "Зона")}>
            <Segmented
              options={bookingZones.map((zone) => ({ id: zone.id, label: zone.name }))}
              value={bookingZoneID}
              onChange={chooseZone}
              label={L10n.t("Zona", "Zone", "Зона")}
            />
          </Field>
        ) : null}

        <Field label={L10n.t("Paslauga", "Service", "Услуга")}>
          <select
            className={inputClass}
            value={serviceID}
            onChange={(event) => setServiceID(event.target.value)}
            data-testid="booking-service"
          >
            {zoneServices.map((entry) => (
              <option key={entry.id} value={entry.id}>
                {entry.name} — {fmt.servicePrice(entry.price)}
              </option>
            ))}
          </select>
        </Field>

        {store.offers.some((entry) => entry.active) ? (
          <div className="flex flex-col gap-2 rounded-control border border-divider p-3" data-testid="booking-offer">
            {suggested ? (
              <label className="flex items-center gap-2 text-[14px]">
                <input type="checkbox" checked={!skipOffer} onChange={(e) => setSkipOffer(!e.target.checked)} />
                <span className="min-w-0 flex-1 truncate">
                  {L10n.t("Akcija", "Offer", "Акция")}: <span className="font-semibold">{suggested.offer.name}</span>
                </span>
                <span className="tnum font-bold text-accent">−{fmt.money(suggested.discount)}</span>
              </label>
            ) : (
              <span className="text-[13px] text-ink-tertiary">{L10n.t("Akcijų šiam užsakymui nėra.", "No offers for this booking.", "Для этой записи акций нет.")}</span>
            )}
            <input
              className={inputClass}
              value={promoCode}
              onChange={(e) => setPromoCode(e.target.value.toUpperCase().replace(/\s/g, ""))}
              placeholder={L10n.t("Akcijos kodas (jei yra)", "Offer code (if any)", "Код акции (если есть)")}
              data-testid="booking-promo"
            />
            {visits > 0 ? (
              <span className="text-[12px] text-ink-secondary">
                {L10n.t(`Nuolatinis klientas: ${visits} vizitai`, `Returning client: ${visits} visits`, `Постоянный клиент: визитов ${visits}`)}
              </span>
            ) : null}
          </div>
        ) : canSeeMoney(store.role) ? (
          <p className="rounded-control border border-divider p-3 text-[13px] text-ink-secondary" data-testid="booking-no-offers">
            {L10n.t(
              "Aktyvių akcijų nėra. Jas sukuria vadovas: Studija → Akcijos ir nuolaidos. Rankinę nuolaidą galima pritaikyti užsakymo kortelėje.",
              "No active offers. A manager creates them in Studio → Offers and discounts. A manual discount can be applied on the order card.",
              "Активных акций нет. Их создаёт руководитель: Студия → Акции и скидки. Ручную скидку можно дать в карточке заказа.",
            )}
          </p>
        ) : null}

        {canSeeMoney(store.role) && store.can("payments.create") ? (
          <div className="flex flex-col gap-2 rounded-control border border-divider p-3" data-testid="booking-discount">
            <span className="text-[13px] font-semibold">{L10n.t("Nuolaida", "Discount", "Скидка")}</span>
            <div className="flex items-center gap-2">
              <input
                className={`${inputClass} w-24`}
                inputMode="numeric"
                value={percentText}
                onChange={(event) => setPercentText(event.target.value.replace(/\D/g, "").slice(0, 3))}
                placeholder="0"
                data-testid="booking-discount-percent"
              />
              <span className="text-[15px] font-semibold text-ink-secondary">%</span>
              <span className="flex-1" />
              {percent > 0 ? <span className="tnum font-bold text-accent">−{fmt.money(manualAmount)}</span> : null}
            </div>
            {percent > 0 ? (
              <>
                <input
                  className={inputClass}
                  value={discountReason}
                  onChange={(event) => setDiscountReason(event.target.value)}
                  placeholder={L10n.t("Priežastis (privaloma)", "Reason (required)", "Причина (обязательно)")}
                  data-testid="booking-discount-reason"
                />
                <span className={`text-[12px] ${manualBlock ? "text-accent" : "text-ink-tertiary"}`}>
                  {manualBlock === "reason"
                    ? L10n.t("Nurodykite nuolaidos priežastį.", "Give a reason for the discount.", "Укажите причину скидки.")
                    : manualBlock === "needsManager"
                      ? L10n.t(`Administratorius gali suteikti iki ${FRONT_DESK_MANUAL_LIMIT_PERCENT} % — didesnei nuolaidai reikia vadovo.`, `The front desk may give up to ${FRONT_DESK_MANUAL_LIMIT_PERCENT}% — a bigger discount needs a manager.`, `Администратор может дать до ${FRONT_DESK_MANUAL_LIMIT_PERCENT} % — для большей скидки нужен руководитель.`)
                      : manualBlock
                        ? L10n.t("Nuolaida negali viršyti kainos.", "The discount cannot exceed the price.", "Скидка не может превышать цену.")
                        : L10n.t("Rankinė nuolaida pakeičia akciją.", "A manual discount replaces the offer.", "Ручная скидка заменяет акцию.")}
                </span>
              </>
            ) : null}
          </div>
        ) : null}

        <Field label={L10n.t("Data", "Date", "Дата")}>
          <input type="date" className={inputClass} value={date} onChange={(event) => setDate(event.target.value)} />
        </Field>

        <div className="grid grid-cols-2 gap-3">
          {bayOptions.length ? (
            <ZoneBayPicker options={bayOptions} value={bay} onChange={setBay} selectClass={inputClass} showZone={bookingZones.length <= 1} />
          ) : (
            <p className="col-span-2 text-[13px] text-accent">
              {L10n.t(
                "Nėra aktyvių boksų — juos pridėkite: Studija → Zonos ir boksai.",
                "No active bays — add them in Studio → Zones and bays.",
                "Нет активных боксов — добавьте их: Студия → Зоны и боксы.",
              )}
            </p>
          )}
          <Field label={L10n.t("Pradžia", "Start", "Начало")}>
            <input
              type="time"
              className={inputClass}
              value={startHour}
              onChange={(event) => setStartHour(event.target.value)}
            />
          </Field>
        </div>

        <Field label={L10n.t("Meistras", "Technician", "Мастер")}>
          <select
            className={inputClass}
            value={master}
            onChange={(event) => setMaster(event.target.value)}
          >
            {store.staff
              .filter((member) => member.isActive)
              .map((member) => (
                <option key={member.id} value={member.fullName}>
                  {member.fullName}
                </option>
              ))}
          </select>
        </Field>

        {service ? (
          <div className="flex items-center gap-3 rounded-control border border-divider bg-canvas p-3 text-[13px]">
            <span className="text-ink-secondary">
              {service.steps.length} {L10n.t("etapų ·", "steps ·", "этапов ·")}{" "}{fmt.duration(service.hours * 3600)}
            </span>
            <span className="flex-1" />
            <span className="tnum font-bold">{fmt.servicePrice(service.price)}</span>
          </div>
        ) : null}

        {bayClash.length ? (
          <p className="rounded-control border border-accent/40 p-3 text-[13px] text-accent">
            {L10n.t(
              `${bayOption?.label ?? ""} tuo metu užimtas: ${bayClash.map((j) => `${j.vehicle} ${fmt.timeRange(j.start, j.end)}`).join(", ")}. Pasirinkite kitą laiką ar boksą.`,
              `${bayOption?.label ?? ""} is taken then: ${bayClash.map((j) => `${j.vehicle} ${fmt.timeRange(j.start, j.end)}`).join(", ")}. Pick another time or bay.`,
              `${bayOption?.label ?? ""} в это время занят: ${bayClash.map((j) => `${j.vehicle} ${fmt.timeRange(j.start, j.end)}`).join(", ")}. Выберите другое время или бокс.`,
            )}
          </p>
        ) : null}
        {masterClash.length ? (
          <p className="text-[12px] text-warning">
            {L10n.t(
              `${master} tuo metu dirba su ${masterClash[0].vehicle}.`,
              `${master} is busy with ${masterClash[0].vehicle} then.`,
              `${master} в это время занят ${masterClash[0].vehicle}.`,
            )}
          </p>
        ) : null}

        <Field label={L10n.t("Pastabos", "Notes", "Заметки")}>
          <textarea
            className={`${inputClass} min-h-[72px] py-2`}
            value={notes}
            maxLength={2000}
            onChange={(event) => setNotes(event.target.value)}
            placeholder={L10n.t("Pvz. klientas atveš 9:00, svarbūs ratlankiai", "E.g. client drops off at 9:00, wheels matter", "Напр. клиент привезёт в 9:00, важны диски")}
            data-testid="booking-notes"
          />
        </Field>

        <PrimaryButton onClick={submit} disabled={!canBook}>
          {lead ? L10n.t("Registruoti", "Book", "Записать") : L10n.t("Sukurti rezervaciją", "Create booking", "Создать запись")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* Discount: an offer from Studio → Offers, a manual discount, or none         */
/* -------------------------------------------------------------------------- */

export function DiscountSheet({ jobID, onClose }: { jobID: string; onClose: () => void }) {
  const store = useStore();
  const job = store.job(jobID);
  const [code, setCode] = useState("");
  const [mode, setMode] = useState<"offer" | "manual">("offer");
  const [kind, setKind] = useState<"percent" | "amount">("percent");
  const [valueText, setValueText] = useState("");
  const [reason, setReason] = useState(job?.discountReason ?? "");
  const [error, setError] = useState<string | null>(null);
  if (!job) return null;

  const visits = clientVisits(store.jobs, { id: job.clientID, phone: job.customerPhone }, job.id);
  const context = { service: job.service, date: new Date(job.start), clientVisits: visits, code };
  const offers = applicableOffers(store.offers, context, job.price);
  const raw = kind === "percent" ? Number.parseFloat(valueText.replace(",", ".")) || 0 : fmt.parseMoney(valueText) ?? 0;
  const manualAmount = kind === "percent" ? Math.round((job.price * Math.min(Math.max(raw, 0), 100)) / 100) : Math.round(raw);
  const isManager = store.role === "manager";

  const explain = (block: DiscountBlock): string =>
    block === "needsManager"
      ? L10n.t(`Administratorius gali suteikti iki ${FRONT_DESK_MANUAL_LIMIT_PERCENT} % — didesnei nuolaidai reikia vadovo.`, `The front desk may give up to ${FRONT_DESK_MANUAL_LIMIT_PERCENT}% — a bigger discount needs a manager.`, `Администратор может дать до ${FRONT_DESK_MANUAL_LIMIT_PERCENT} % — для большей скидки нужен руководитель.`)
      : block === "reason"
        ? L10n.t("Nurodykite nuolaidos priežastį.", "Give a reason for the discount.", "Укажите причину скидки.")
        : block === "overPrice"
          ? L10n.t("Nuolaida negali viršyti kainos.", "The discount cannot exceed the price.", "Скидка не может превышать цену.")
          : block === "handedOver"
            ? L10n.t("Atiduoto užsakymo nuolaidą keičia tik vadovas.", "Only a manager changes the discount of a handed-over order.", "Скидку выданного заказа меняет только руководитель.")
            : L10n.t("Neteisinga suma.", "Invalid amount.", "Неверная сумма.");

  const apply = (change: { amount: number; reason: string; offer?: Offer | null }) => {
    const block = store.setDiscount(job.id, change);
    if (block) setError(explain(block));
    else onClose();
  };

  return (
    <Sheet title={L10n.t("Nuolaida", "Discount", "Скидка")} onClose={onClose}>
      <div className="flex flex-col gap-4" data-testid="discount-sheet">
        <p className="text-[13px] text-ink-secondary">
          {job.service} · {fmt.money(job.price)}
          {job.discount > 0 ? ` · ${L10n.t("dabar", "now", "сейчас")} −${fmt.money(job.discount)}${job.offerName ? ` (${job.offerName})` : ""}` : ""}
          {visits > 0 ? ` · ${L10n.t(`${visits}-as vizitas`, `visit ${visits + 1}`, `${visits + 1}-й визит`)}` : ""}
        </p>
        <Segmented
          options={[
            { id: "offer" as const, label: L10n.t("Akcija", "Offer", "Акция") },
            { id: "manual" as const, label: L10n.t("Rankinė", "Manual", "Ручная") },
          ]}
          value={mode}
          onChange={(value) => {
            setMode(value);
            setError(null);
          }}
        />
        {mode === "offer" ? (
          <>
            <Field label={L10n.t("Akcijos kodas (jei klientas nurodė)", "Offer code (if the client named one)", "Код акции (если клиент назвал)")}>
              <input className={inputClass} value={code} onChange={(e) => setCode(e.target.value.toUpperCase())} placeholder="ZIEMA" />
            </Field>
            {offers.length === 0 ? (
              <p className="text-[13px] text-ink-tertiary">{L10n.t("Šiam užsakymui akcijų nėra.", "No offers apply to this order.", "Для этого заказа акций нет.")}</p>
            ) : (
              offers.map(({ offer, discount }, index) => (
                <button
                  key={offer.id}
                  type="button"
                  data-testid={`apply-offer-${offer.id}`}
                  onClick={() => apply({ amount: 0, reason: "", offer })}
                  className="brand-pressable flex items-center gap-3 rounded-control border border-divider p-3 text-left"
                >
                  <span className="flex min-w-0 flex-1 flex-col">
                    <span className="truncate text-[14px] font-semibold">
                      {offer.name}
                      {index === 0 ? <span className="ml-2 text-[11px] font-semibold text-success">{L10n.t("Geriausia", "Best", "Лучшая")}</span> : null}
                    </span>
                    <span className="text-[12px] text-ink-secondary">
                      {offer.kind === "percent" ? `${offer.value} %` : fmt.money(offer.value)}
                    </span>
                  </span>
                  <span className="tnum text-[15px] font-bold text-accent">−{fmt.money(discount)}</span>
                </button>
              ))
            )}
          </>
        ) : (
          <>
            <div className="grid grid-cols-2 gap-3">
              <Field label={L10n.t("Tipas", "Type", "Тип")}>
                <select className={inputClass} value={kind} onChange={(e) => setKind(e.target.value as "percent" | "amount")}>
                  <option value="percent">%</option>
                  <option value="amount">€</option>
                </select>
              </Field>
              <Field label={kind === "percent" ? "%" : "€"} hint={manualAmount > 0 ? `−${fmt.money(manualAmount)}` : undefined}>
                <input className={inputClass} inputMode="decimal" value={valueText} onChange={(e) => setValueText(e.target.value)} data-testid="manual-discount-value" />
              </Field>
            </div>
            <Field
              label={L10n.t("Priežastis", "Reason", "Причина")}
              hint={isManager ? undefined : L10n.t(`Administratorius — iki ${FRONT_DESK_MANUAL_LIMIT_PERCENT} %`, `Front desk — up to ${FRONT_DESK_MANUAL_LIMIT_PERCENT}%`, `Администратор — до ${FRONT_DESK_MANUAL_LIMIT_PERCENT} %`)}
            >
              <input className={inputClass} value={reason} onChange={(e) => setReason(e.target.value)} placeholder={L10n.t("pvz. kompensacija už vėlavimą", "e.g. compensation for a delay", "напр. компенсация за задержку")} data-testid="manual-discount-reason" />
            </Field>
            <PrimaryButton onClick={() => apply({ amount: manualAmount, reason })} disabled={manualAmount <= 0}>
              {L10n.t("Taikyti nuolaidą", "Apply discount", "Применить скидку")}
            </PrimaryButton>
          </>
        )}
        {job.discount > 0 ? (
          <SecondaryButton onClick={() => apply({ amount: 0, reason: "" })}>{L10n.t("Panaikinti nuolaidą", "Remove discount", "Снять скидку")}</SecondaryButton>
        ) : null}
        {error ? <ErrorBanner message={error} /> : null}
      </div>
    </Sheet>
  );
}
