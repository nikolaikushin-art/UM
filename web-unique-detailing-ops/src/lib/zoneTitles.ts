/**
 * Display names. Records keep the names the studio gave them (the defaults are
 * Lithuanian); the three default zone names and "Boksas N" are shown in the
 * interface language. A name the manager typed is shown exactly as typed.
 * (Separate from zones.ts, which the server imports without the UI strings.)
 */
import { L10n } from "./domain";
import { titles } from "./zones";

const DEFAULT_ZONE_TITLES: Record<string, () => string> = {
  plovykla: () => L10n.t("Plovykla", "Wash", "Мойка"),
  detailingas: () => L10n.t("Detailingas", "Detailing", "Детейлинг"),
  klijavimas: () => L10n.t("Klijavimas", "Wrapping", "Оклейка"),
};

export const zoneTitle = (name: string): string => DEFAULT_ZONE_TITLES[name.trim().toLocaleLowerCase("lt")]?.() ?? name;

export const bayTitle = (name: string): string => {
  const match = /^boksas\s+(\d+)$/i.exec(name.trim());
  return match ? L10n.t(`Boksas ${match[1]}`, `Bay ${match[1]}`, `Бокс ${match[1]}`) : name;
};

titles.zone = zoneTitle;
titles.bay = bayTitle;
