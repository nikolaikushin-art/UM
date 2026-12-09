/**
 * Assistant language understanding — pure functions, no data access, no network.
 *
 * The same algorithm exists in Kotlin (AssistantNlu.kt) and Swift
 * (AssistantNlu.swift) and reads the same generated vocabulary, so a sentence
 * is understood identically on every platform. shared/assistant/cases.json is
 * run against both the web and the Android version.
 */
import * as LEX from "./assistantLexicon";

export type PeriodKind = "day" | "yesterday" | "week" | "lastWeek" | "month" | "lastMonth" | "year" | "lastYear";

export interface NluData {
  services: string[];
  staff: string[];
  customers: string[];
  items: string[];
}

export interface Parsed {
  raw: string;
  tokens: string[];
  intent: string | null;
  intentScore: number;
  ranking: string[];
  plate: string | null;
  phone: string | null;
  amount: number | null;
  hour: number | null;
  minute: number | null;
  dayOffset: number | null;
  period: PeriodKind | null;
  method: string | null;
  status: string | null;
  verb: string | null;
  section: string | null;
  language: string | null;
  theme: string | null;
  question: boolean;
  pronoun: boolean;
  service: number;
  staff: number;
  customers: number[];
  item: number;
  /** "urgent" | "serious" | "casual" — null is ordinary work talk. */
  tone: string | null;
  /** The person called Senis by name (seni, senuk, senukai). */
  wake: boolean;
  /** "po 2 val." / "in 30 min" / "через час" in minutes. */
  inMinutes: number | null;
}

/* ---------------------------------------------------------------- matching */

export const fold = (text: string): string => text.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "");

export const tokenize = (text: string): string[] =>
  fold(text)
    .replace(/[^\p{L}\p{N}+]+/gu, " ")
    .trim()
    .split(" ")
    .filter((token) => token.length > 0);

/** Optimal string alignment distance (Levenshtein + adjacent swaps). */
export const osa = (a: string, b: string): number => {
  const d: number[][] = [];
  for (let i = 0; i <= a.length; i++) {
    d.push([]);
    for (let j = 0; j <= b.length; j++) d[i].push(i === 0 ? j : j === 0 ? i : 0);
  }
  for (let i = 1; i <= a.length; i++) {
    for (let j = 1; j <= b.length; j++) {
      const cost = a[i - 1] === b[j - 1] ? 0 : 1;
      let value = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost);
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) value = Math.min(value, d[i - 2][j - 2] + 1);
      d[i][j] = value;
    }
  }
  return d[a.length][b.length];
};

export const wordMatches = (token: string, word: string): boolean => {
  if (word.endsWith("$")) return token === word.slice(0, -1);
  if (token.startsWith(word)) return true;
  if (word.length >= 5 && token.length >= word.length - 1) {
    for (let length = word.length - 1; length <= word.length + 1; length++) {
      if (length <= token.length && osa(token.slice(0, length), word) <= 1) return true;
    }
  }
  return false;
};

/** Weight of an entry when it matches the tokens, 0 when it doesn't. */
export const entryWeight = (tokens: string[], entry: string): number => {
  const strong = entry.startsWith("!");
  const words = (strong ? entry.slice(1) : entry).split(" ");
  for (let start = 0; start + words.length <= tokens.length; start++) {
    let all = true;
    for (let k = 0; k < words.length; k++) {
      if (!wordMatches(tokens[start + k], words[k])) {
        all = false;
        break;
      }
    }
    if (all) return (strong ? 2 : 1) + (words.length - 1);
  }
  return 0;
};

export const anyMatch = (tokens: string[], entries: readonly string[]): boolean =>
  entries.some((entry) => entryWeight(tokens, entry) > 0);

/** Keys of a group ranked by score (ties keep the vocabulary's order). */
export const rank = (tokens: string[], group: LEX.LexGroup): { key: string; score: number }[] => {
  const scored = group
    .map(([key, entries], order) => ({ key, order, score: entries.reduce((sum, entry) => sum + entryWeight(tokens, entry), 0) }))
    .filter((row) => row.score > 0);
  scored.sort((a, b) => b.score - a.score || a.order - b.order);
  return scored.map(({ key, score }) => ({ key, score }));
};

export const firstKey = (tokens: string[], group: LEX.LexGroup): string | null => {
  for (const [key, entries] of group) if (anyMatch(tokens, entries)) return key;
  return null;
};

/* ---------------------------------------------------------------- names */

export const nameStem = (word: string): string =>
  word.length <= 3 ? word : word.length <= 5 ? word.slice(0, 3) : word.slice(0, Math.max(4, word.length - 2));

/** Lithuanian names change their ending (Tomas → Tomui, Tomo): compare stems. */
const nameWordHit = (tokens: string[], word: string): boolean =>
  tokens.some(
    (token) =>
      token.length >= 3 &&
      (token === word ||
        (token.length <= word.length + 3 && (token.startsWith(nameStem(word)) || (word.length >= 4 && token.length >= 4 && nameStem(token) === nameStem(word))))),
  );

/** Indices of the names with the most matching words (empty when none match). */
export const matchNames = (tokens: string[], names: string[], minWord = 3): number[] => {
  let best = 0;
  let hits: number[] = [];
  names.forEach((name, index) => {
    const words = tokenize(name).filter((word) => word.length >= minWord);
    const count = words.filter((word) => nameWordHit(tokens, word)).length;
    if (count === 0) return;
    if (count > best) {
      best = count;
      hits = [index];
    } else if (count === best) hits.push(index);
  });
  return hits;
};

export const matchService = (tokens: string[], services: string[]): number => {
  const targets = LEX.serviceAliases.filter(([alias]) => entryWeight(tokens, alias) > 0).map(([, target]) => target);
  let best = -1;
  let bestScore = 0;
  let bestRatio = 0;
  services.forEach((name, index) => {
    const folded = fold(name);
    const words = tokenize(name).filter((word) => word.length >= 4);
    let score = words.filter((word) => nameWordHit(tokens.filter((token) => token.length >= 4), word)).length;
    for (const target of targets) if (folded.includes(target)) score += 1;
    if (tokens.includes("top") && folded.includes("top")) score += 1;
    if (score === 0) return;
    const ratio = score / Math.max(1, words.length);
    if (score > bestScore || (score === bestScore && ratio > bestRatio)) {
      best = index;
      bestScore = score;
      bestRatio = ratio;
    }
  });
  return best;
};

/* ---------------------------------------------------------------- entities */

const PLATE = /(?<![A-Za-z])([A-Za-z]{3})([\s-]?)(\d{3})(?!\d)/g;
const PHONE = /\+?\d[\d\s-]{6,}\d/;
const CLOCK = /(?<!\d)([01]?\d|2[0-3])[:.](\d{2})(?!\d)/;
const HOURS = /(?<!\d)([01]?\d|2[0-3])\s?(?:val|valand|h|час)(?![\p{L}])/iu;
const AT_HOUR = /(?:^|\s)(?:at|nuo|в|к)\s+([01]?\d|2[0-3])(?![\d:.])/iu;
const ISO_DATE = /(?<!\d)(20\d{2})-(\d{1,2})-(\d{1,2})(?!\d)/;
const SHORT_DATE = /(?<!\d)(\d{1,2})-(\d{1,2})(?!\d)/;
const NUMBER = /(?<![\d.,])(\d+(?:[.,]\d{1,2})?)(?![\d])/;
const IN_TIME = /(?:^|\s)(?:po|in|через)\s+(\d{1,3})\s*(min\p{L}*|val\p{L}*|h|hours?|час\p{L}*|мин\p{L}*)(?![\p{L}])/iu;

export const findPlate = (raw: string): { plate: string; text: string } | null => {
  for (const match of raw.matchAll(PLATE)) {
    const letters = match[1];
    if (match[2] === " " && letters !== letters.toUpperCase()) continue;
    return { plate: `${letters}${match[3]}`.toUpperCase(), text: match[0] };
  }
  return null;
};

export const findPhone = (raw: string): { phone: string; text: string } | null => {
  const match = raw.match(PHONE);
  if (!match) return null;
  const digits = match[0].replace(/[^\d]/g, "");
  if (digits.length < 8) return null;
  return { phone: (match[0].trim().startsWith("+") ? "+" : "") + digits, text: match[0] };
};

const daysBetween = (from: Date, to: Date): number => {
  const a = new Date(from.getFullYear(), from.getMonth(), from.getDate()).getTime();
  const b = new Date(to.getFullYear(), to.getMonth(), to.getDate()).getTime();
  return Math.round((b - a) / 86_400_000);
};

/* ---------------------------------------------------------------- parse */

export const understand = (raw: string, data: NluData, now: Date = new Date()): Parsed => {
  const tokens = tokenize(raw);
  const ranking = rank(tokens, LEX.intents);

  let rest = raw;
  const plate = findPlate(raw);
  if (plate) rest = rest.replace(plate.text, " ");
  const phone = findPhone(rest);
  if (phone) rest = rest.replace(phone.text, " ");

  let dayOffset: number | null = null;
  const iso = rest.match(ISO_DATE);
  const short = iso ? null : rest.match(SHORT_DATE);
  if (iso) {
    dayOffset = daysBetween(now, new Date(Number(iso[1]), Number(iso[2]) - 1, Number(iso[3])));
    rest = rest.replace(iso[0], " ");
  } else if (short && Number(short[1]) >= 1 && Number(short[1]) <= 12 && Number(short[2]) >= 1 && Number(short[2]) <= 31) {
    let target = new Date(now.getFullYear(), Number(short[1]) - 1, Number(short[2]));
    if (daysBetween(now, target) < -60) target = new Date(now.getFullYear() + 1, Number(short[1]) - 1, Number(short[2]));
    dayOffset = daysBetween(now, target);
    rest = rest.replace(short[0], " ");
  }

  let inMinutes: number | null = null;
  const inTime = rest.match(IN_TIME);
  if (inTime) {
    const unit = fold(inTime[2]);
    inMinutes = Number(inTime[1]) * (unit.startsWith("min") || unit.startsWith("мин") ? 1 : 60);
    rest = rest.replace(inTime[0], " ");
  }

  let hour: number | null = null;
  let minute: number | null = null;
  const clock = rest.match(CLOCK);
  const hours = clock ? null : rest.match(HOURS);
  const atHour = clock || hours ? null : rest.match(AT_HOUR);
  if (clock) {
    hour = Number(clock[1]);
    minute = Number(clock[2]);
    rest = rest.replace(clock[0], " ");
  } else if (hours) {
    hour = Number(hours[1]);
    minute = 0;
    rest = rest.replace(hours[0], " ");
  } else if (atHour) {
    hour = Number(atHour[1]);
    minute = 0;
    rest = rest.replace(atHour[0], " ");
  }

  const number = rest.match(NUMBER);
  const amount = number ? Number.parseFloat(number[1].replace(",", ".")) : null;

  if (dayOffset === null) {
    const relative = firstKey(tokens, LEX.relativeDays);
    if (relative !== null) dayOffset = Number(relative);
    else {
      const weekday = firstKey(tokens, LEX.weekdays);
      if (weekday !== null) dayOffset = (Number(weekday) - ((now.getDay() + 6) % 7) + 7) % 7;
    }
  }

  const unit = firstKey(tokens, LEX.periodUnits);
  const last = anyMatch(tokens, LEX.last);
  let period: PeriodKind | null = null;
  if (unit === "week") period = last ? "lastWeek" : "week";
  else if (unit === "month") period = last ? "lastMonth" : "month";
  else if (unit === "year") period = last ? "lastYear" : "year";
  else if (dayOffset === -1) period = "yesterday";
  else if (dayOffset === 0) period = "day";

  const sections = rank(tokens, LEX.sections);
  const staff = matchNames(tokens, data.staff);
  const items = matchNames(tokens, data.items, 4);

  return {
    raw,
    tokens,
    intent: ranking[0]?.key ?? null,
    intentScore: ranking[0]?.score ?? 0,
    ranking: ranking.map((row) => row.key),
    plate: plate?.plate ?? null,
    phone: phone?.phone ?? null,
    amount,
    hour,
    minute,
    dayOffset,
    period,
    method: firstKey(tokens, LEX.methods),
    status: firstKey(tokens, LEX.statuses),
    verb: firstKey(tokens, LEX.orderVerbs),
    section: sections[0]?.key ?? null,
    language: firstKey(tokens, LEX.languages),
    theme: firstKey(tokens, LEX.themes),
    question: anyMatch(tokens, LEX.questions) || raw.trim().endsWith("?"),
    pronoun: anyMatch(tokens, LEX.pronouns),
    service: matchService(tokens, data.services),
    staff: staff.length === 1 ? staff[0] : -1,
    customers: matchNames(tokens, data.customers),
    item: items.length >= 1 ? items[0] : -1,
    tone: firstKey(tokens, LEX.tones),
    wake: anyMatch(tokens, LEX.wake),
    inMinutes,
  };
};

/* ---------------------------------------------------------------- details */

const isNameCandidate = (word: string, data: NluData): boolean => {
  if (!/^\p{Lu}[\p{L}'-]+$/u.test(word)) return false;
  const folded = fold(word);
  if (LEX.stop.includes(folded) || LEX.makes.includes(folded)) return false;
  const tokens = [folded];
  for (const [, entries] of [...LEX.intents, ...LEX.weekdays, ...LEX.relativeDays, ...LEX.sections]) {
    for (const entry of entries) {
      const words = entry.replace(/^!/, "").split(" ");
      if (words.length === 1 && words[0].replace("$", "").length >= 4 && tokens[0].startsWith(words[0].replace("$", ""))) return false;
    }
  }
  if (data.services.some((name) => tokenize(name).some((part) => part.length >= 4 && folded.startsWith(nameStem(part))))) return false;
  return true;
};

const cleanWord = (word: string): string => word.replace(/^[^\p{L}\p{N}+]+|[^\p{L}\p{N}]+$/gu, "");

/** Vehicle like "BMW X5" or "Land Rover Defender", by a known make. */
export const findVehicle = (raw: string): string => {
  const words = raw.split(/\s+/).map(cleanWord).filter(Boolean);
  const index = words.findIndex((word) => LEX.makes.includes(fold(word)));
  if (index < 0) return "";
  const take = ["land", "range", "alfa", "rolls", "mercedes"].includes(fold(words[index])) ? 2 : 1;
  const parts = [words[index]];
  for (let k = 1; k <= take && index + k < words.length; k++) {
    const next = words[index + k];
    if (/^\+?\d{6,}$/.test(next) || next.length > 14 || LEX.stop.includes(fold(next))) break;
    if (/^[A-Za-z]{3}\d{3}$/.test(next)) break;
    parts.push(next);
  }
  return parts.join(" ");
};

/** A person's name: capitalised words that are not commands, cars or services. */
export const findPersonName = (raw: string, data: NluData): string => {
  const vehicle = findVehicle(raw).split(" ").map(fold);
  const words = raw.split(/\s+/).map(cleanWord).filter(Boolean);
  const picked = words.filter((word) => !vehicle.includes(fold(word)) && isNameCandidate(word, data));
  return picked.slice(0, 2).join(" ");
};

/** Text after "pastaba:" / "note:" / the note word. */
export const findNoteText = (raw: string): string => {
  const colon = raw.indexOf(":");
  if (colon >= 0 && !/^\d/.test(raw.slice(colon + 1).trim())) return raw.slice(colon + 1).trim();
  const words = raw.split(/\s+/);
  const noteEntries = LEX.orderVerbs.find(([key]) => key === "note")?.[1] ?? [];
  const index = words.findIndex((word) => anyMatch(tokenize(word), noteEntries));
  return index >= 0 ? words.slice(index + 1).join(" ").trim() : "";
};

const FILLER = new Set(["kad", "jog", "man", "sau", "prasau", "please", "pls", "nu", "that", "me", "мне", "что", "пожалуиста", "iki", "until", "до", "to"]);

/**
 * The free text of a task, reminder or note: the sentence without the command
 * word, the name Senis is called by, dates and times, and filler words.
 */
export const findContent = (raw: string, intent: string | null, staffNames: string[] = []): string => {
  let text = raw;
  const colon = text.indexOf(":");
  if (colon >= 0 && !/^\d/.test(text.slice(colon + 1).trim()) && !/\d$/.test(text.slice(0, colon).trim())) text = text.slice(colon + 1);
  for (const expression of [IN_TIME, ISO_DATE, SHORT_DATE, CLOCK, HOURS, AT_HOUR]) {
    const match = text.match(expression);
    if (match) text = text.replace(match[0], " ");
  }
  const triggers = (LEX.intents.find(([key]) => key === intent)?.[1] ?? [])
    .flatMap((entry) => entry.replace(/^!/, "").split(" "))
    .map((word) => word.replace("$", ""))
    .filter((word) => word.length >= 3)
    .map((word) => word.slice(0, Math.max(4, word.length - 2)));
  const dateWords = [...LEX.relativeDays, ...LEX.weekdays].flatMap(([, entries]) => entries.filter((entry) => !entry.includes(" ")));
  const staffWords = staffNames.flatMap((name) => tokenize(name)).filter((word) => word.length >= 3);
  const kept = text.split(/\s+/).filter((word) => {
    const token = tokenize(word)[0];
    if (!token) return false;
    if (FILLER.has(token) || anyMatch([token], LEX.wake)) return false;
    if (dateWords.some((entry) => wordMatches(token, entry))) return false;
    if (triggers.some((trigger) => token.startsWith(trigger))) return false;
    if (staffWords.some((name) => token === name || (token.length >= 4 && token.startsWith(nameStem(name))))) return false;
    return true;
  });
  const joined = kept.join(" ").replace(/^[\s,.;:!?-]+|[\s,;:-]+$/g, "").trim();
  return joined ? joined.charAt(0).toUpperCase() + joined.slice(1) : "";
};
