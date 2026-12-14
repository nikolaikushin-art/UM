/**
 * Studio → Zones and bays: the administrator's editor for the operational
 * structure (Zona → Boksas). Everything else in the app (booking forms,
 * calendar, filters, labels, Senis) reads from what is configured here.
 *
 * Safe-guards: names are validated (unique zones; bay names unique within a
 * zone); a zone or bay with unfinished jobs cannot be deleted; one used by
 * finished jobs is archived so history keeps its label; destructive actions
 * ask for confirmation first.
 */
import { ArrowDown, ArrowUp, ChevronDown, ChevronRight, Pencil, Plus, Trash2 } from "lucide-react";
import { useState } from "react";

import { DetailScreen } from "@/components/Shell";
import { BrandCard, ErrorBanner, PrimaryButton, SecondaryButton, SuccessBanner, inputClass } from "@/components/brand";
import { L10n } from "@/lib/domain";
import { useStore } from "@/lib/store";
import { cn } from "@/lib/utils";
import { activeJobsInBay, visibleZones, zoneBays, type Bay, type DeleteCheck, type StructureError, type Zone } from "@/lib/zones";
import { bayTitle, zoneTitle } from "@/lib/zoneTitles";

const errorText = (error: StructureError): string =>
  error === "empty"
    ? L10n.t("Įveskite pavadinimą.", "Enter a name.", "Введите название.")
    : error === "tooLong"
      ? L10n.t("Pavadinimas per ilgas (iki 40 simbolių).", "Name is too long (40 characters max).", "Слишком длинное название (до 40 символов).")
      : L10n.t("Toks pavadinimas jau yra.", "That name already exists.", "Такое название уже есть.");

const blockedText = (check: DeleteCheck, what: string): string => {
  const count = "activeJobs" in check ? check.activeJobs : 0;
  return L10n.t(
    `${what}: yra nebaigtų užsakymų (${count}). Pirmiausia juos perkelkite į kitą boksą arba užbaikite.`,
    `${what}: ${count} unfinished order(s). Move them to another bay or finish them first.`,
    `${what}: есть незавершённые заказы (${count}). Сначала перенесите их в другой бокс или завершите.`,
  );
};

function SmallButton({
  label,
  onClick,
  children,
  danger = false,
  disabled = false,
}: {
  label: string;
  onClick: () => void;
  children: React.ReactNode;
  danger?: boolean;
  disabled?: boolean;
}) {
  return (
    <button
      type="button"
      aria-label={label}
      title={label}
      disabled={disabled}
      onClick={onClick}
      className={cn(
        "brand-pressable flex h-9 min-w-9 items-center justify-center gap-1 rounded-control border border-divider px-2 text-[12px] font-semibold",
        danger ? "text-accent" : "text-ink-secondary",
        disabled && "opacity-40",
      )}
    >
      {children}
    </button>
  );
}

function ActiveToggle({ active, onChange, label, bay = false }: { active: boolean; onChange: (active: boolean) => void; label: string; bay?: boolean }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={active}
      aria-label={label}
      onClick={() => onChange(!active)}
      className={cn(
        "brand-pressable h-9 rounded-control px-3 text-[12px] font-semibold",
        active ? "bg-success/15 text-success" : "bg-elevated text-ink-tertiary",
      )}
    >
      {bay
        ? active ? L10n.t("Aktyvus", "Active", "Активен") : L10n.t("Išjungtas", "Inactive", "Отключён")
        : active ? L10n.t("Aktyvi", "Active", "Активна") : L10n.t("Išjungta", "Inactive", "Отключена")}
    </button>
  );
}

/** Inline rename: a text field with Save / Cancel. */
function RenameField({
  initial,
  onSave,
  onCancel,
  testID,
}: {
  initial: string;
  onSave: (name: string) => StructureError | null;
  onCancel: () => void;
  testID: string;
}) {
  const [name, setName] = useState(initial);
  const [error, setError] = useState<StructureError | null>(null);
  const save = () => {
    const result = onSave(name);
    if (result) setError(result);
    else onCancel();
  };
  return (
    <div className="flex w-full flex-col gap-2">
      <div className="flex flex-col gap-2 sm:flex-row">
        <input
          autoFocus
          data-testid={testID}
          className={cn(inputClass, "min-w-0 flex-1")}
          value={name}
          maxLength={60}
          onChange={(event) => {
            setName(event.target.value);
            setError(null);
          }}
          onKeyDown={(event) => {
            if (event.key === "Enter") save();
            if (event.key === "Escape") onCancel();
          }}
        />
        <PrimaryButton onClick={save}>{L10n.t("Išsaugoti", "Save", "Сохранить")}</PrimaryButton>
        <SecondaryButton onClick={onCancel}>{L10n.t("Atšaukti", "Cancel", "Отмена")}</SecondaryButton>
      </div>
      {error ? <span className="text-[12px] text-accent">{errorText(error)}</span> : null}
    </div>
  );
}

export function ZonesPage({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const canEdit = store.can("structure.manage");
  const zones = visibleZones(store.zones);
  const [expanded, setExpanded] = useState<Record<string, boolean>>({});
  const [renaming, setRenaming] = useState<string | null>(null);
  const [newZone, setNewZone] = useState("");
  const [newZoneError, setNewZoneError] = useState<StructureError | null>(null);
  const [counts, setCounts] = useState<Record<string, string>>({});
  const [confirm, setConfirm] = useState<{ kind: "zone" | "bay"; id: string } | null>(null);
  const [notice, setNotice] = useState<{ ok: boolean; text: string } | null>(null);

  const isOpen = (zone: Zone) => expanded[zone.id] ?? true;
  const totalBays = zones.reduce((sum, zone) => sum + zoneBays(store.bays, zone.id, true).length, 0);

  const addZone = () => {
    const error = store.addZone(newZone);
    if (error) {
      setNewZoneError(error);
      return;
    }
    setNotice({ ok: true, text: L10n.t(`Zona „${newZone.trim()}“ pridėta.`, `Zone “${newZone.trim()}” added.`, `Зона «${newZone.trim()}» добавлена.`) });
    setNewZone("");
  };

  const addBays = (zone: Zone) => {
    const count = Number.parseInt(counts[zone.id] ?? "1", 10);
    if (!Number.isFinite(count) || count < 1) {
      setNotice({ ok: false, text: L10n.t("Įveskite boksų skaičių (1 ar daugiau).", "Enter how many bays (1 or more).", "Укажите число боксов (1 и больше).") });
      return;
    }
    const added = store.addBays(zone.id, count);
    setExpanded((current) => ({ ...current, [zone.id]: true }));
    setNotice({ ok: true, text: L10n.t(`${zone.name}: pridėta boksų ${added}.`, `${zone.name}: ${added} bay(s) added.`, `${zone.name}: добавлено боксов ${added}.`) });
  };

  const runDelete = () => {
    if (!confirm) return;
    if (confirm.kind === "zone") {
      const zone = store.zones.find((entry) => entry.id === confirm.id);
      const check = store.deleteZone(confirm.id);
      setNotice(
        check.ok
          ? { ok: true, text: "archive" in check && check.archive
              ? L10n.t(`Zona „${zone?.name}“ archyvuota: senų užsakymų istorija išsaugota.`, `Zone “${zone?.name}” archived: past orders keep their history.`, `Зона «${zone?.name}» в архиве: история прошлых заказов сохранена.`)
              : L10n.t(`Zona „${zone?.name}“ pašalinta.`, `Zone “${zone?.name}” deleted.`, `Зона «${zone?.name}» удалена.`) }
          : { ok: false, text: blockedText(check, zone?.name ?? "") },
      );
    } else {
      const bay = store.bays.find((entry) => entry.id === confirm.id);
      const check = store.deleteBay(confirm.id);
      setNotice(
        check.ok
          ? { ok: true, text: "archive" in check && check.archive
              ? L10n.t(`${bay?.name} archyvuotas: senų užsakymų istorija išsaugota.`, `${bay?.name} archived: past orders keep their history.`, `${bay?.name} в архиве: история прошлых заказов сохранена.`)
              : L10n.t(`${bay?.name} pašalintas.`, `${bay?.name} deleted.`, `${bay?.name} удалён.`) }
          : { ok: false, text: blockedText(check, bay?.name ?? "") },
      );
    }
    setConfirm(null);
  };

  const confirmBox = (kind: "zone" | "bay", id: string, name: string) =>
    confirm && confirm.kind === kind && confirm.id === id ? (
      <div className="flex w-full flex-col gap-2 rounded-control border border-accent/40 bg-accent/5 p-3" data-testid={`confirm-${id}`}>
        <span className="text-[13px]">
          {kind === "zone"
            ? L10n.t(`Pašalinti zoną „${name}“ ir visus jos boksus?`, `Delete zone “${name}” and all its bays?`, `Удалить зону «${name}» и все её боксы?`)
            : L10n.t(`Pašalinti „${name}“?`, `Delete “${name}”?`, `Удалить «${name}»?`)}
        </span>
        <div className="flex gap-2">
          <PrimaryButton onClick={runDelete}>{L10n.t("Pašalinti", "Delete", "Удалить")}</PrimaryButton>
          <SecondaryButton onClick={() => setConfirm(null)}>{L10n.t("Atšaukti", "Cancel", "Отмена")}</SecondaryButton>
        </div>
      </div>
    ) : null;

  const bayRow = (zone: Zone, bay: Bay, index: number, siblings: Bay[]) => {
    const active = activeJobsInBay(store.jobs, bay.id).length;
    return (
      <div key={bay.id} className="flex flex-col gap-2 border-t border-divider py-3 first:border-t-0" data-testid={`bay-${bay.id}`}>
        {renaming === bay.id ? (
          <RenameField
            initial={bay.name}
            testID={`rename-bay-${bay.id}`}
            onSave={(name) => store.renameBay(bay.id, name)}
            onCancel={() => setRenaming(null)}
          />
        ) : (
          <div className="flex flex-wrap items-center gap-2">
            <div className="flex min-w-0 flex-1 basis-full flex-col sm:basis-auto">
              <span className={cn("truncate text-[14px] font-semibold", !bay.active && "text-ink-tertiary")}>{bayTitle(bay.name)}</span>
              <span className="text-[11px] text-ink-tertiary">
                {active
                  ? L10n.t(`Nebaigtų užsakymų: ${active}`, `Unfinished orders: ${active}`, `Незавершённых заказов: ${active}`)
                  : L10n.t("Laisvas", "Free", "Свободен")}
              </span>
            </div>
            {canEdit ? (
              <div className="flex flex-wrap items-center gap-1.5">
                <ActiveToggle bay active={bay.active} label={L10n.t("Boksas aktyvus", "Bay active", "Бокс активен")} onChange={(value) => store.setBayActive(bay.id, value)} />
                <SmallButton label={L10n.t("Aukštyn", "Up", "Вверх")} disabled={index === 0} onClick={() => store.moveBay(bay.id, -1)}>
                  <ArrowUp size={14} />
                </SmallButton>
                <SmallButton label={L10n.t("Žemyn", "Down", "Вниз")} disabled={index === siblings.length - 1} onClick={() => store.moveBay(bay.id, 1)}>
                  <ArrowDown size={14} />
                </SmallButton>
                <SmallButton label={L10n.t("Pervadinti", "Rename", "Переименовать")} onClick={() => setRenaming(bay.id)}>
                  <Pencil size={14} />
                </SmallButton>
                <select
                  aria-label={L10n.t("Perkelti į zoną", "Move to zone", "Перенести в зону")}
                  data-testid={`move-bay-${bay.id}`}
                  className={cn(inputClass, "h-9 min-h-0 w-auto py-0 text-[12px]")}
                  value={zone.id}
                  onChange={(event) => {
                    const target = zones.find((entry) => entry.id === event.target.value);
                    const error = store.moveBayToZone(bay.id, event.target.value);
                    setNotice(
                      error
                        ? { ok: false, text: L10n.t(`${target?.name ?? ""}: jau yra „${bay.name}“. Pirmiausia pervadinkite.`, `${target?.name ?? ""} already has “${bay.name}”. Rename it first.`, `В зоне «${target?.name ?? ""}» уже есть «${bay.name}». Сначала переименуйте.`) }
                        : { ok: true, text: L10n.t(`${bay.name} perkeltas į „${target?.name}“ kartu su rezervacijomis.`, `${bay.name} moved to “${target?.name}” with its bookings.`, `${bay.name} перенесён в «${target?.name}» вместе с записями.`) },
                    );
                  }}
                >
                  {zones.map((entry) => (
                    <option key={entry.id} value={entry.id}>
                      {entry.id === zone.id ? L10n.t(`Zona: ${entry.name}`, `Zone: ${entry.name}`, `Зона: ${entry.name}`) : `→ ${entry.name}`}
                    </option>
                  ))}
                </select>
                <SmallButton danger label={L10n.t("Pašalinti boksą", "Delete bay", "Удалить бокс")} onClick={() => setConfirm({ kind: "bay", id: bay.id })}>
                  <Trash2 size={14} />
                </SmallButton>
              </div>
            ) : (
              <span className="text-[12px] text-ink-tertiary">{bay.active ? L10n.t("Aktyvus", "Active", "Активен") : L10n.t("Išjungtas", "Inactive", "Отключён")}</span>
            )}
          </div>
        )}
        {confirmBox("bay", bay.id, bay.name)}
      </div>
    );
  };

  return (
    <DetailScreen
      title={L10n.t("Zonos ir boksai", "Zones and bays", "Зоны и боксы")}
      subtitle={L10n.t(`Zonų: ${zones.length} · boksų: ${totalBays}`, `${zones.length} zones · ${totalBays} bays`, `Зон: ${zones.length} · боксов: ${totalBays}`)}
      onBack={onBack}
    >
      <div className="flex flex-col gap-3" data-testid="zones-page">
        <p className="text-[13px] text-ink-secondary">
          {L10n.t(
            "Zona → Boksas. Pakeitimai iš karto matomi rezervacijose, kalendoriuje, filtruose ir visuose įrenginiuose.",
            "Zone → Bay. Changes appear at once in bookings, the calendar, filters and on every device.",
            "Зона → Бокс. Изменения сразу видны в записях, календаре, фильтрах и на всех устройствах.",
          )}
        </p>
        {!canEdit ? (
          <ErrorBanner message={L10n.t("Keisti gali tik vadovas.", "Only a manager can change this.", "Изменять может только руководитель.")} />
        ) : null}
        {notice ? (
          <div role="status" onClick={() => setNotice(null)}>
            {notice.ok ? <SuccessBanner message={notice.text} /> : <ErrorBanner message={notice.text} />}
          </div>
        ) : null}

        {canEdit ? (
          <BrandCard>
            <div className="flex flex-col gap-2">
              <span className="text-[13px] font-semibold">{L10n.t("Nauja zona", "New zone", "Новая зона")}</span>
              <div className="flex flex-col gap-2 sm:flex-row">
                <input
                  data-testid="new-zone-name"
                  className={cn(inputClass, "min-w-0 flex-1")}
                  placeholder={L10n.t("pvz. Poliravimas", "e.g. Polishing", "напр. Полировка")}
                  value={newZone}
                  maxLength={60}
                  onChange={(event) => {
                    setNewZone(event.target.value);
                    setNewZoneError(null);
                  }}
                  onKeyDown={(event) => event.key === "Enter" && addZone()}
                />
                <PrimaryButton icon={Plus} onClick={addZone}>
                  {L10n.t("Pridėti zoną", "Add zone", "Добавить зону")}
                </PrimaryButton>
              </div>
              {newZoneError ? <span className="text-[12px] text-accent">{errorText(newZoneError)}</span> : null}
            </div>
          </BrandCard>
        ) : null}

        {zones.length === 0 ? (
          <BrandCard>
            <p className="text-[13px] text-ink-secondary">{L10n.t("Zonų dar nėra.", "No zones yet.", "Зон пока нет.")}</p>
          </BrandCard>
        ) : null}

        {zones.map((zone, zoneIndex) => {
          const bays = zoneBays(store.bays, zone.id, true);
          const activeCount = bays.filter((bay) => bay.active).length;
          return (
            <BrandCard key={zone.id}>
              <div className="flex flex-col gap-2" data-testid={`zone-${zone.id}`}>
                {renaming === zone.id ? (
                  <RenameField
                    initial={zone.name}
                    testID={`rename-zone-${zone.id}`}
                    onSave={(name) => store.renameZone(zone.id, name)}
                    onCancel={() => setRenaming(null)}
                  />
                ) : (
                  <div className="flex flex-wrap items-center gap-2">
                    <button
                      type="button"
                      className="brand-pressable flex min-w-0 flex-1 basis-full items-center gap-2 text-left sm:basis-auto"
                      aria-expanded={isOpen(zone)}
                      onClick={() => setExpanded((current) => ({ ...current, [zone.id]: !isOpen(zone) }))}
                    >
                      {isOpen(zone) ? <ChevronDown size={18} /> : <ChevronRight size={18} />}
                      <span className="flex min-w-0 flex-col">
                        <span className={cn("truncate text-[16px] font-bold", !zone.active && "text-ink-tertiary")}>{zoneTitle(zone.name)}</span>
                        <span className="text-[12px] text-ink-secondary">
                          {L10n.t(`Boksų: ${bays.length} (aktyvių ${activeCount})`, `${bays.length} bays (${activeCount} active)`, `Боксов: ${bays.length} (активных ${activeCount})`)}
                        </span>
                      </span>
                    </button>
                    {canEdit ? (
                      <div className="flex flex-wrap items-center gap-1.5">
                        <ActiveToggle active={zone.active} label={L10n.t("Zona aktyvi", "Zone active", "Зона активна")} onChange={(value) => store.setZoneActive(zone.id, value)} />
                        <SmallButton label={L10n.t("Aukštyn", "Up", "Вверх")} disabled={zoneIndex === 0} onClick={() => store.moveZone(zone.id, -1)}>
                          <ArrowUp size={14} />
                        </SmallButton>
                        <SmallButton label={L10n.t("Žemyn", "Down", "Вниз")} disabled={zoneIndex === zones.length - 1} onClick={() => store.moveZone(zone.id, 1)}>
                          <ArrowDown size={14} />
                        </SmallButton>
                        <SmallButton label={L10n.t("Pervadinti zoną", "Rename zone", "Переименовать зону")} onClick={() => setRenaming(zone.id)}>
                          <Pencil size={14} />
                        </SmallButton>
                        <SmallButton danger label={L10n.t("Pašalinti zoną", "Delete zone", "Удалить зону")} onClick={() => setConfirm({ kind: "zone", id: zone.id })}>
                          <Trash2 size={14} />
                        </SmallButton>
                      </div>
                    ) : null}
                  </div>
                )}
                {confirmBox("zone", zone.id, zone.name)}

                {isOpen(zone) ? (
                  <div className="flex flex-col pl-1">
                    {bays.length === 0 ? (
                      <span className="py-2 text-[13px] text-ink-tertiary">{L10n.t("Boksų nėra.", "No bays.", "Боксов нет.")}</span>
                    ) : (
                      bays.map((bay, index) => bayRow(zone, bay, index, bays))
                    )}
                    {canEdit ? (
                      <div className="flex items-center gap-2 border-t border-divider pt-3">
                        <input
                          type="number"
                          min={1}
                          max={200}
                          inputMode="numeric"
                          aria-label={L10n.t("Kiek boksų pridėti", "How many bays to add", "Сколько боксов добавить")}
                          data-testid={`bay-count-${zone.id}`}
                          className={cn(inputClass, "w-20")}
                          value={counts[zone.id] ?? "1"}
                          onChange={(event) => setCounts((current) => ({ ...current, [zone.id]: event.target.value }))}
                        />
                        <SecondaryButton icon={Plus} onClick={() => addBays(zone)}>
                          {L10n.t("Pridėti boksų", "Add bays", "Добавить боксы")}
                        </SecondaryButton>
                      </div>
                    ) : null}
                  </div>
                ) : null}
              </div>
            </BrandCard>
          );
        })}
      </div>
    </DetailScreen>
  );
}
