/**
 * Zona → Boksas picker: choose the zone first, then one of its bays. The bay
 * list always depends on the chosen zone, so a bay from another zone cannot be
 * picked. Options come from Studio → Zones and bays (see lib/zones.ts).
 */
import { useMemo } from "react";
import { Field } from "@/components/brand";
import { L10n } from "@/lib/domain";
import type { BayOption } from "@/lib/calendar";

export function ZoneBayPicker({
  options,
  value,
  onChange,
  selectClass,
  showZone = true,
}: {
  /** Bookable bays (plus the record's current bay, even if deactivated). */
  options: BayOption[];
  /** Selected bay id. */
  value: string;
  onChange: (bayID: string) => void;
  selectClass: string;
  /** false when the form already asked for the zone (New booking: zone → service → bay). */
  showZone?: boolean;
}) {
  const zones = useMemo(() => {
    const seen = new Map<string, string>();
    for (const option of options) if (!seen.has(option.zoneId)) seen.set(option.zoneId, option.zoneName);
    return Array.from(seen, ([id, name]) => ({ id, name }));
  }, [options]);
  const current = options.find((option) => option.id === value);
  const zoneID = current?.zoneId ?? zones[0]?.id ?? "";
  const zoneBays = options.filter((option) => option.zoneId === zoneID);

  return (
    <>
      {showZone ? <Field label={L10n.t("Zona", "Zone", "Зона")}>
        <select
          className={selectClass}
          value={zoneID}
          aria-label={L10n.t("Zona", "Zone", "Зона")}
          data-testid="zone-select"
          onChange={(event) => {
            // A new zone selects its first bay: never a bay of another zone.
            const first = options.find((option) => option.zoneId === event.target.value);
            if (first) onChange(first.id);
          }}
        >
          {zones.map((zone) => (
            <option key={zone.id || "none"} value={zone.id}>
              {zone.name || L10n.t("Be zonos", "No zone", "Без зоны")}
            </option>
          ))}
        </select>
      </Field> : null}
      <Field label={L10n.t("Boksas", "Bay", "Бокс")}>
        <select
          className={selectClass}
          value={value}
          aria-label={L10n.t("Boksas", "Bay", "Бокс")}
          data-testid="bay-select"
          onChange={(event) => onChange(event.target.value)}
        >
          {zoneBays.map((bay) => (
            <option key={bay.id} value={bay.id}>
              {bay.bayName}
              {bay.bookable ? "" : ` (${L10n.t("išjungtas", "inactive", "отключён")})`}
            </option>
          ))}
        </select>
      </Field>
    </>
  );
}
