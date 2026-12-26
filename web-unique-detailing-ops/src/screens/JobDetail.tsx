import {
  Camera,
  CheckCircle2,
  Circle,
  ClipboardCheck,
  CreditCard,
  FileText,
  Gauge,
  Handshake,
  PackagePlus,
  Pause,
  Phone,
  Play,
  Receipt,
  RotateCcw,
  Trash2,
  Wrench,
  X,
  Percent,
} from "lucide-react";
import { ClientLinksCard } from "@/components/ClientLinks";
import { ContactActions } from "@/components/ContactActions";
import { useState } from "react";
import { canRefund, deleteJobBlock } from "@/lib/rules";
import { RefundSheet } from "./StudioPages";

import { AddMaterialSheet, CheckInSheet, DiscountSheet, InvoiceSheet, PaymentSheet } from "./JobSheets";
import { canChangeDiscount, discountPercent } from "@/lib/pricing";
import {
  BrandCard,
  EmptyState,
  InfoRow,
  PrimaryButton,
  ProgressBar,
  SectionHeader,
  SecondaryButton,
  StatusBadge,
  VehicleThumb,
} from "@/components/brand";
import { DetailScreen } from "@/components/Shell";
import {
  canSeeMoney,
  completedStepCount,
  jobProgress,
  jobTotal,
  runsFrontDesk,
  stepLiveSeconds,
} from "@/lib/domain";
import * as fmt from "@/lib/format";
import { placeLabel } from "@/lib/zones";
import { useStore } from "@/lib/store";

import { L10n } from "@/lib/domain";
type ActiveSheet = "checkIn" | "payment" | "invoice" | "material" | null | "discount";

/**
 * The order card: photo header, lifecycle prompt, checklist with per-step
 * timers, materials, photos, money, client and the history timeline. The bottom
 * action follows the lifecycle: Check in → Finish work → Hand over.
 */
export function JobDetail({ jobID, onBack }: { jobID: string; onBack: () => void }) {
  const store = useStore();
  const job = store.job(jobID);
  const [sheet, setSheet] = useState<ActiveSheet>(null);
  const [notes, setNotes] = useState(job?.notes ?? "");
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [refunding, setRefunding] = useState<string | null>(null);
  const [deleteError, setDeleteError] = useState<string | null>(null);
  const [isEditingNotes, setEditingNotes] = useState(false);

  if (!job) {
    return (
      <DetailScreen title={L10n.t("Užsakymas", "Order", "Заказ")} onBack={onBack}>
        <BrandCard>
          <EmptyState
            icon={FileText}
            title={L10n.t("Užsakymas nerastas", "Order not found", "Заказ не найден")}
            message={L10n.t("Galbūt jis buvo pašalintas.", "It may have been deleted.", "Возможно, он был удалён.")}
          />
        </BrandCard>
      </DetailScreen>
    );
  }

  const showsMoney = canSeeMoney(store.role);
  const isFrontDesk = runsFrontDesk(store.role);
  const paid = store.paidAmount(job);
  const due = store.dueAmount(job);
  // Paid more than the order now costs (price lowered or a discount after payment).
  const overpaid = Math.max(paid - jobTotal(job), 0);
  const progress = jobProgress(job);

  const primaryAction = (() => {
    if (job.status === "scheduled" && store.can("orders.checkin")) {
      return (
        <PrimaryButton icon={ClipboardCheck} onClick={() => setSheet("checkIn")}>
          {L10n.t("Priimti automobilį", "Check in car", "Принять авто")}
        </PrimaryButton>
      );
    }
    if (
      (job.status === "checkedIn" || job.status === "pending" || job.status === "inProgress")
    ) {
      return (
        <PrimaryButton
          icon={CheckCircle2}
          tone="success"
          onClick={() => store.completeWork(job.id)}
        >
          {L10n.t("Baigti darbą", "Finish work", "Завершить работу")}
        </PrimaryButton>
      );
    }
    if (job.status === "ready" && store.can("orders.handover")) {
      return (
        <PrimaryButton icon={Handshake} onClick={() => store.handOver(job.id)}>
          {L10n.t("Atiduoti automobilį", "Hand over car", "Выдать авто")}
        </PrimaryButton>
      );
    }
    if (job.status === "done" && due > 0 && store.can("payments.create")) {
      return (
        <PrimaryButton icon={CreditCard} onClick={() => setSheet("payment")}>
          {L10n.t("Priimti mokėjimą ·", "Take payment ·", "Принять оплату ·")}{" "}{fmt.money(due)}
        </PrimaryButton>
      );
    }
    return undefined;
  })();

  return (
    <>
      <DetailScreen
        title={job.vehicle}
        subtitle={`${job.plate ? `${job.plate} · ` : ""}${placeLabel(store.zones, store.bays, job)}`}
        onBack={onBack}
        actionBar={primaryAction}
      >
        <div className="flex flex-col gap-3">
          {/* Header */}
          <BrandCard>
            <div className="flex gap-3">
              <VehicleThumb assetName={job.assetName} plate={job.plate} />
              <div className="flex min-w-0 flex-1 flex-col gap-2">
                <div className="flex items-start gap-2">
                  <div className="min-w-0 flex-1">
                    <p className="truncate text-[19px] font-bold leading-tight">
                      {job.vehicle}
                    </p>
                    <p className="truncate text-[13px] text-ink-secondary">{job.service}</p>
                  </div>
                  <StatusBadge status={job.status} />
                </div>
                <div className="flex flex-col gap-1 text-[13px] text-ink-secondary">
                  <span className="tnum">{fmt.timeRange(job.start, job.end)}</span>
                  <span className="truncate">{L10n.t("Meistras:", "Technician:", "Мастер:")}{" "}{job.assignedTo}</span>
                </div>
                <div className="flex items-center gap-2 pt-0.5">
                  <ProgressBar value={progress} tone={job.status === "done" ? "success" : "accent"} />
                  <span className="tnum w-10 shrink-0 text-right text-[12px] font-semibold text-ink-secondary">
                    {Math.round(progress * 100)}%
                  </span>
                </div>
              </div>
            </div>
          </BrandCard>

          {/* Lifecycle prompts */}
          {job.status === "scheduled" && store.can("orders.checkin") ? (
            <BrandCard className="border-warning/35">
              <div className="flex items-center gap-3">
                <ClipboardCheck size={18} className="shrink-0 text-warning" />
                <p className="min-w-0 flex-1 text-[13px] text-ink-secondary">
                  {L10n.t("Automobilis dar nepriimtas. Priėmimas fiksuoja ridą, pažeidimus ir kliento parašą.", "The car hasn't been checked in. Check-in records mileage, damage and the client's signature.", "Машина ещё не принята. Приёмка фиксирует пробег, повреждения и подпись клиента.")}
                </p>
              </div>
            </BrandCard>
          ) : null}

          {job.status === "ready" && store.can("orders.handover") ? (
            <BrandCard className="border-success/35">
              <div className="flex items-center gap-3">
                <Handshake size={18} className="shrink-0 text-success" />
                <p className="min-w-0 flex-1 text-[13px] text-ink-secondary">
                  {L10n.t("Darbas baigtas. Atlikite galutinę apžiūrą ir atiduokite automobilį klientui.", "Work finished. Do the final inspection and hand the car to the client.", "Работа завершена. Проведите финальный осмотр и выдайте машину клиенту.")}
                </p>
              </div>
            </BrandCard>
          ) : null}

          {/* Checklist */}
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader
                title={L10n.t("Darbų etapai", "Work steps", "Этапы работ")}
                trailing={`${completedStepCount(job)}/${job.steps.length}`}
              />
              <div className="flex flex-col divide-y divide-divider">
                {job.steps.map((step) => {
                  const seconds = stepLiveSeconds(step, store.now);
                  return (
                    <div key={step.id} className="flex items-center gap-2 py-1.5">
                      <button
                        type="button"
                        onClick={() => store.toggleStep(job.id, step.id)}
                        aria-label={step.isDone ? L10n.t("Nuimti žymą", "Unmark", "Снять отметку") : L10n.t("Pažymėti kaip atliktą", "Mark as done", "Отметить выполненным")}
                        className="brand-pressable flex h-11 w-11 shrink-0 items-center justify-center"
                      >
                        {step.isDone ? (
                          <CheckCircle2 size={22} className="text-accent" />
                        ) : (
                          <Circle size={22} className="text-ink-tertiary" />
                        )}
                      </button>
                      <span
                        className={`min-w-0 flex-1 text-[14px] ${
                          step.isDone ? "text-ink-secondary line-through" : "text-ink"
                        }`}
                      >
                        {step.title}
                      </span>
                      {seconds > 0 || step.startedAt ? (
                        <span
                          className={`tnum shrink-0 text-[12px] font-semibold ${
                            step.startedAt ? "text-accent" : "text-ink-secondary"
                          }`}
                        >
                          {fmt.clock(seconds)}
                        </span>
                      ) : null}
                      {!step.isDone ? (
                        <button
                          type="button"
                          onClick={() => store.toggleStepTimer(job.id, step.id)}
                          aria-label={step.startedAt ? L10n.t("Pauzė", "Pause", "Пауза") : L10n.t("Paleisti laikmatį", "Start timer", "Запустить таймер")}
                          className="brand-pressable flex h-11 w-11 shrink-0 items-center justify-center"
                        >
                          <span
                            className={`flex h-[30px] w-[30px] items-center justify-center rounded-full ${
                              step.startedAt ? "bg-fill-accent text-white" : "bg-elevated text-ink"
                            }`}
                          >
                            {step.startedAt ? <Pause size={13} /> : <Play size={13} />}
                          </span>
                        </button>
                      ) : null}
                    </div>
                  );
                })}
              </div>
              <div className="flex items-center gap-2 border-t border-divider pt-2.5 text-[13px] text-ink-secondary">
                <Wrench size={14} className="text-ink-tertiary" />
                {L10n.t("Iš viso darbe", "Total working time", "Всего в работе")}
                <span className="flex-1" />
                <span className="tnum font-semibold text-ink">
                  {fmt.duration(
                    job.steps.reduce((total, step) => total + stepLiveSeconds(step, store.now), 0),
                  )}
                </span>
              </div>
            </div>
          </BrandCard>

          {/* Money — front desk and manager only */}
          {showsMoney ? (
            <BrandCard>
              <div className="flex flex-col gap-3">
                <SectionHeader title={L10n.t("Mokėjimas", "Payment", "Оплата")} />
                <div className="flex flex-col gap-1">
                  {job.discount > 0 ? (
                    <InfoRow
                      icon={Percent}
                      title={`${L10n.t("Nuolaida", "Discount", "Скидка")}${job.offerName ? ` · ${job.offerName}` : job.discountReason ? ` · ${job.discountReason}` : ""}`}
                      value={`−${fmt.money(job.discount)} (${discountPercent(job.price, job.discount)} %)`}
                    />
                  ) : null}
                  <InfoRow icon={Receipt} title={L10n.t("Iš viso", "Total", "Итого")} value={fmt.money(jobTotal(job))} />
                  <InfoRow icon={CreditCard} title={L10n.t("Apmokėta", "Paid", "Оплачено")} value={fmt.money(paid)} tone="success" />
                  <InfoRow
                    icon={Gauge}
                    title={L10n.t("Likutis", "Balance", "Остаток")}
                    value={fmt.money(due)}
                    tone={due > 0 ? "accent" : "success"}
                  />
                  {overpaid > 0 ? (
                    <InfoRow
                      icon={RotateCcw}
                      title={L10n.t("Permoka — grąžinkite klientui", "Overpaid — refund the client", "Переплата — верните клиенту")}
                      value={fmt.money(overpaid)}
                      tone="accent"
                    />
                  ) : null}
                </div>

                {store.paymentsFor(job.id).length > 0 ? (
                  <div className="flex flex-col divide-y divide-divider border-t border-divider pt-1">
                    {store.paymentsFor(job.id).map((payment) => (
                      <div key={payment.id} className="flex items-center gap-2 py-2">
                        <span className="min-w-0 flex-1 truncate text-[13px] text-ink-secondary">
                          {fmt.historyDate(payment.date)} · {payment.note || L10n.t("Mokėjimas", "Payment", "Оплата")}
                        </span>
                        <span
                          className={`tnum shrink-0 text-[13px] font-semibold ${
                            payment.amount < 0 ? "text-accent" : "text-ink"
                          }`}
                        >
                          {fmt.money(payment.amount)}
                        </span>
                        {canRefund(payment, store.payments) && store.can("payments.refund") ? (
                          <button
                            type="button"
                            onClick={() => setRefunding(payment.id)}
                            className="min-h-[32px] shrink-0 text-[12px] font-semibold text-ink-secondary"
                          >
                            {L10n.t("Grąžinti", "Refund", "Вернуть")}
                          </button>
                        ) : null}
                      </div>
                    ))}
                  </div>
                ) : null}

                <div className="flex flex-wrap gap-2">
                  {store.can("payments.create") && due > 0 ? (
                    <SecondaryButton icon={CreditCard} onClick={() => setSheet("payment")}>
                      {L10n.t("Priimti mokėjimą", "Take payment", "Принять оплату")}
                    </SecondaryButton>
                  ) : null}
                  {store.can("payments.create") && canChangeDiscount(job, store.role) ? (
                    <SecondaryButton icon={Percent} onClick={() => setSheet("discount")}>
                      {job.discount > 0 ? L10n.t("Keisti nuolaidą", "Change discount", "Изменить скидку") : L10n.t("Taikyti nuolaidą", "Apply discount", "Применить скидку")}
                    </SecondaryButton>
                  ) : null}
                  {store.can("invoices.issue") ? (
                    <SecondaryButton icon={FileText} onClick={() => setSheet("invoice")}>
                      {job.invoice ? L10n.t(`Sąskaita Nr. ${job.invoice.number}`, `Invoice No. ${job.invoice.number}`, `Счёт № ${job.invoice.number}`) : L10n.t("Išrašyti sąskaitą", "Issue invoice", "Выставить счёт")}
                    </SecondaryButton>
                  ) : null}
                </div>
              </div>
            </BrandCard>
          ) : null}

          {/* Materials */}
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Medžiagos", "Materials", "Материалы")} trailing={`${job.materials.length}`} />
              {job.materials.length === 0 ? (
                <p className="text-[13px] text-ink-secondary">
                  {L10n.t("Medžiagos nenurašytos. Nurašymas sumažina sandėlio likutį.", "No materials written off. A write-off reduces stock.", "Материалы не списывались. Списание уменьшает остаток на складе.")}
                </p>
              ) : (
                <div className="flex flex-col divide-y divide-divider">
                  {job.materials.map((material) => (
                    <div key={material.id} className="flex items-center gap-2 py-2">
                      <span className="min-w-0 flex-1 truncate text-[14px]">
                        {material.name}
                      </span>
                      <span className="tnum shrink-0 text-[13px] font-semibold text-ink-secondary">
                        {fmt.quantity(material.quantity, material.unit)}
                      </span>
                      {store.can("inventory.manage") ? (
                        <button
                          type="button"
                          onClick={() => store.removeMaterial(job.id, material.id)}
                          aria-label={L10n.t("Pašalinti medžiagą", "Remove material", "Убрать материал")}
                          className="brand-pressable flex h-11 w-11 shrink-0 items-center justify-center text-ink-tertiary"
                        >
                          <X size={15} />
                        </button>
                      ) : null}
                    </div>
                  ))}
                </div>
              )}
              {store.can("inventory.read") ? (
                <SecondaryButton icon={PackagePlus} onClick={() => setSheet("material")}>
                  {L10n.t("Nurašyti medžiagą", "Write off material", "Списать материал")}
                </SecondaryButton>
              ) : null}
            </div>
          </BrandCard>

          {/* Photos */}
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Nuotraukos", "Photos", "Фото")} trailing={`${job.photos.length}`} />
              {job.photos.length > 0 ? (
                <div className="grid grid-cols-3 gap-2 sm:grid-cols-4">
                  {job.photos.map((photo) => (
                    <div
                      key={photo.id}
                      className="group relative aspect-square overflow-hidden rounded-control border border-divider"
                    >
                      <img
                        src={photo.data}
                        alt={photo.stage === "before" ? L10n.t("Prieš darbus", "Before work", "До работ") : L10n.t("Po darbų", "After work", "После работ")}
                        className="h-full w-full object-cover"
                      />
                      <span className="absolute left-1 top-1 rounded bg-black/60 px-1.5 py-0.5 text-[9px] font-semibold uppercase text-white">
                        {photo.stage === "before" ? L10n.t("Prieš", "Before", "До") : L10n.t("Po", "After", "После")}
                      </span>
                      <button
                        type="button"
                        onClick={() => store.removePhoto(job.id, photo.id)}
                        aria-label={L10n.t("Pašalinti nuotrauką", "Delete photo", "Удалить фото")}
                        className="absolute right-1 top-1 flex h-7 w-7 items-center justify-center rounded-full bg-black/60 text-white opacity-0 transition-opacity group-hover:opacity-100"
                      >
                        <X size={13} />
                      </button>
                    </div>
                  ))}
                </div>
              ) : (
                <p className="text-[13px] text-ink-secondary">
                  {L10n.t("Nuotraukos prieš ir po darbų fiksuoja automobilio būklę.", "Before and after photos record the condition of the car.", "Фото до и после работ фиксируют состояние машины.")}
                </p>
              )}
              <div className="flex flex-wrap gap-2">
                <PhotoPicker jobID={job.id} stage="before" label={L10n.t("Nuotraukos prieš", "Before photos", "Фото до")} />
                <PhotoPicker jobID={job.id} stage="after" label={L10n.t("Nuotraukos po", "After photos", "Фото после")} />
              </div>
            </div>
          </BrandCard>

          {/* For the client: photo report and warranty certificate pages */}
          {job.status === "ready" || job.status === "done" || job.photos.length > 0 ? <ClientLinksCard job={job} /> : null}

          {/* Client */}
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Klientas", "Client", "Клиент")} />
              <div className="flex flex-col gap-1">
                <InfoRow icon={Phone} title={job.customerName} value={job.customerPhone} />
                <ContactActions
                  name={job.customerName}
                  phone={job.customerPhone}
                  vehicle={job.vehicle}
                  start={job.start}
                  suggested={job.status === "ready" || job.status === "done" ? ["carReady", "blank", "reminder"] : ["bookingConfirmed", "blank"]}
                />
                {job.checkIn ? (
                  <>
                    <InfoRow
                      icon={Gauge}
                      title={L10n.t("Rida priėmimo metu", "Mileage at check-in", "Пробег при приёмке")}
                      value={fmt.mileage(job.checkIn.mileage)}
                    />
                    {job.checkIn.damageNotes ? (
                      <InfoRow
                        icon={Wrench}
                        title={L10n.t("Pažeidimai", "Damage", "Повреждения")}
                        value={job.checkIn.damageNotes}
                        tone="warning"
                      />
                    ) : null}
                  </>
                ) : null}
              </div>
              {job.checkIn?.signature ? (
                <div className="flex items-center gap-3 border-t border-divider pt-3">
                  <span className="text-[12px] text-ink-secondary">{L10n.t("Kliento parašas", "Client signature", "Подпись клиента")}</span>
                  <span className="flex-1" />
                  {/* The signature stays literal white paper with black ink in
                      both themes: it is a document, not a surface. */}
                  <img
                    src={job.checkIn.signature}
                    alt={L10n.t("Kliento parašas", "Client signature", "Подпись клиента")}
                    className="h-12 rounded border border-divider bg-white"
                  />
                </div>
              ) : null}
            </div>
          </BrandCard>

          {/* Notes */}
          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Pastabos", "Notes", "Заметки")} />
              {isEditingNotes ? (
                <div className="flex flex-col gap-2">
                  <textarea
                    className="min-h-[96px] w-full rounded-control border border-divider bg-canvas p-3 text-[14px] outline-none focus:border-accent"
                    value={notes}
                    onChange={(event) => setNotes(event.target.value)}
                    placeholder={L10n.t("Kliento pageidavimai, automobilio ypatumai…", "Client wishes, car specifics…", "Пожелания клиента, особенности машины…")}
                  />
                  <div className="flex gap-2">
                    <SecondaryButton
                      onClick={() => {
                        store.updateNotes(job.id, notes);
                        setEditingNotes(false);
                      }}
                    >
                      {L10n.t("Išsaugoti", "Save", "Сохранить")}
                    </SecondaryButton>
                    <SecondaryButton
                      onClick={() => {
                        setNotes(job.notes);
                        setEditingNotes(false);
                      }}
                    >
                      {L10n.t("Atšaukti", "Cancel", "Отмена")}
                    </SecondaryButton>
                  </div>
                </div>
              ) : (
                <button
                  type="button"
                  onClick={() => setEditingNotes(true)}
                  className="brand-pressable min-h-[44px] text-left text-[14px] text-ink-secondary"
                >
                  {job.notes || L10n.t("Paspauskite, kad pridėtumėte pastabą.", "Tap to add a note.", "Нажмите, чтобы добавить заметку.")}
                </button>
              )}
            </div>
          </BrandCard>

          {/* History */}
          {job.history.length > 0 ? (
            <BrandCard>
              <div className="flex flex-col gap-3">
                <SectionHeader title={L10n.t("Istorija", "History", "История")} />
                <div className="flex flex-col gap-3">
                  {job.history.map((entry) => (
                    <div key={entry.id} className="flex gap-3">
                      <span className="mt-1.5 h-2 w-2 shrink-0 rounded-full bg-accent" />
                      <div className="flex min-w-0 flex-1 flex-col">
                        <span className="text-[14px] font-semibold">{showsMoney ? entry.title : fmt.hideMoney(entry.title)}</span>
                        {entry.detail ? (
                          <span className="text-[12px] text-ink-secondary">{showsMoney ? entry.detail : fmt.hideMoney(entry.detail)}</span>
                        ) : null}
                        <span className="tnum text-[11px] text-ink-tertiary">
                          {fmt.historyDate(entry.date)}
                          {entry.actor ? ` · ${entry.actor}` : ""}
                        </span>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            </BrandCard>
          ) : null}

          {/* Secondary lifecycle actions */}
          {isFrontDesk && job.status === "done" && store.can("orders.reopen") ? (
            <SecondaryButton icon={RotateCcw} onClick={() => store.reopenJob(job.id)}>
              {L10n.t("Grąžinti į darbą", "Reopen", "Вернуть в работу")}
            </SecondaryButton>
          ) : null}

          {/* Orders with money or an invoice are bookkeeping and are never deleted. */}
          {store.can("orders.delete") && !deleteJobBlock(job, store.payments) ? (
            confirmDelete ? (
              <div className="flex flex-col gap-2 rounded-control border border-accent/40 bg-accent/5 p-3" data-testid="confirm-delete-order">
                <span className="text-[13px]">
                  {L10n.t(`Pašalinti užsakymą ${job.vehicle} ${job.plate}? To atšaukti nebus galima.`, `Delete order ${job.vehicle} ${job.plate}? This cannot be undone.`, `Удалить заказ ${job.vehicle} ${job.plate}? Отменить будет нельзя.`)}
                </span>
                <div className="flex gap-2">
                  <PrimaryButton
                    onClick={() => {
                      const block = store.deleteJob(job.id);
                      if (block) {
                        setDeleteError(L10n.t("Užsakymas turi mokėjimų arba sąskaitą — jo pašalinti negalima.", "The order has payments or an invoice — it cannot be deleted.", "У заказа есть оплаты или счёт — удалить нельзя."));
                        setConfirmDelete(false);
                      } else onBack();
                    }}
                  >
                    {L10n.t("Pašalinti", "Delete", "Удалить")}
                  </PrimaryButton>
                  <SecondaryButton onClick={() => setConfirmDelete(false)}>{L10n.t("Atšaukti", "Cancel", "Отмена")}</SecondaryButton>
                </div>
              </div>
            ) : (
              <button
                type="button"
                onClick={() => setConfirmDelete(true)}
                className="brand-pressable flex min-h-[44px] items-center justify-center gap-2 rounded-control border border-accent/30 text-[14px] font-semibold text-accent"
              >
                <Trash2 size={15} />
                {L10n.t("Pašalinti užsakymą", "Delete order", "Удалить заказ")}
              </button>
            )
          ) : null}
          {deleteError ? <p className="text-[13px] text-accent">{deleteError}</p> : null}
        </div>
      </DetailScreen>

      {refunding ? <RefundSheet paymentID={refunding} onClose={() => setRefunding(null)} /> : null}

      {sheet === "checkIn" ? (
        <CheckInSheet jobID={job.id} onClose={() => setSheet(null)} />
      ) : null}
      {sheet === "discount" ? <DiscountSheet jobID={job.id} onClose={() => setSheet(null)} /> : null}
      {sheet === "payment" ? (
        <PaymentSheet jobID={job.id} onClose={() => setSheet(null)} />
      ) : null}
      {sheet === "invoice" ? (
        <InvoiceSheet jobID={job.id} onClose={() => setSheet(null)} />
      ) : null}
      {sheet === "material" ? (
        <AddMaterialSheet jobID={job.id} onClose={() => setSheet(null)} />
      ) : null}
    </>
  );
}

/** Reads a picked file as a data URL — the browser's protected photo store. */
function PhotoPicker({
  jobID,
  stage,
  label,
}: {
  jobID: string;
  stage: "before" | "after";
  label: string;
}) {
  const store = useStore();
  return (
    <label className="brand-pressable flex h-11 cursor-pointer items-center justify-center gap-2 rounded-control border border-divider bg-surface px-4 text-[14px] font-semibold">
      <Camera size={16} />
      {label}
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
              store.addPhoto(jobID, stage, reader.result);
            }
          };
          reader.readAsDataURL(file);
          event.target.value = "";
        }}
      />
    </label>
  );
}
