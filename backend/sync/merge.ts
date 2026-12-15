/**
 * Merging two versions of the same order instead of letting the newer one
 * overwrite the other.
 *
 * An order travels as one record. Without this, a technician ticking off work
 * steps on a phone and the front desk handing the car over on a tablet at the
 * same minute meant one of the two edits silently vanished. The server now
 * combines the stored version with the incoming one, field by field, and every
 * device receives the combined order on its next pull.
 *
 * Rules (incoming = the edit arriving now, stored = what the server holds):
 *  - work steps: matched by id; a step done on either side stays done, the
 *    larger logged time is kept; steps only one side has are kept;
 *  - photos and the order history: both sides' entries, matched by id
 *    (photos are only added during work; history is append-only);
 *  - check-in, handover and invoice are written once: a side that has one is
 *    never overwritten by a side that has none, and the status/completion
 *    that belong to them travel with them;
 *  - everything else (notes, price, time, bay, technician, materials): the
 *    incoming edit, as before.
 */

type Json = Record<string, unknown>;

const STATUS_RANK: Record<string, number> = {
  scheduled: 0,
  checkedIn: 1,
  pending: 2,
  inProgress: 3,
  ready: 4,
  done: 5,
};

const list = (value: unknown): Json[] => (Array.isArray(value) ? (value.filter((item) => item && typeof item === "object") as Json[]) : []);
const idOf = (item: Json): string => String(item.id ?? "").toLowerCase();
const present = (value: unknown): boolean => value !== null && value !== undefined;

/** Union of two id-keyed lists: incoming order first, then stored-only entries. */
const unionById = (incoming: Json[], stored: Json[]): Json[] => {
  const seen = new Set(incoming.map(idOf));
  return [...incoming, ...stored.filter((item) => !seen.has(idOf(item)))];
};

const mergeSteps = (incoming: Json[], stored: Json[]): Json[] => {
  const storedById = new Map(stored.map((step) => [idOf(step), step]));
  const merged = incoming.map((step) => {
    const other = storedById.get(idOf(step));
    if (!other) return step;
    const done = step.isDone === true || other.isDone === true;
    const elapsed = Math.max(Number(step.elapsedSeconds ?? 0) || 0, Number(other.elapsedSeconds ?? 0) || 0);
    return {
      ...step,
      isDone: done,
      elapsedSeconds: elapsed,
      // A finished step is no longer running.
      startedAt: done ? null : (step.startedAt ?? other.startedAt ?? null),
    };
  });
  const seen = new Set(incoming.map(idOf));
  return [...merged, ...stored.filter((step) => !seen.has(idOf(step)))];
};

const byDate = (a: Json, b: Json): number => String(a.date ?? "").localeCompare(String(b.date ?? ""));

export function mergeJob(stored: Json | null | undefined, incoming: Json): Json {
  if (!stored || typeof stored !== "object") return incoming;
  const result: Json = { ...incoming };

  result.steps = mergeSteps(list(incoming.steps), list(stored.steps));
  result.photos = unionById(list(incoming.photos), list(stored.photos));
  result.history = unionById(list(incoming.history), list(stored.history)).sort(byDate);

  // Records that are written once: never lost to a side that lacks them.
  let keptStoredStage = false;
  for (const key of ["checkIn", "handover", "invoice"]) {
    if (!present(incoming[key]) && present(stored[key])) {
      result[key] = stored[key];
      keptStoredStage = true;
    }
  }
  if (keptStoredStage) {
    const storedRank = STATUS_RANK[String(stored.status)] ?? -1;
    const incomingRank = STATUS_RANK[String(incoming.status)] ?? -1;
    if (storedRank > incomingRank) result.status = stored.status;
    if (!present(incoming.completedAt) && present(stored.completedAt)) result.completedAt = stored.completedAt;
  }
  return result;
}
