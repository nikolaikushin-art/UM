// Unit tests for merging two versions of one order (sync/merge.ts).
import { mergeJob } from "./sync/merge.ts";
const base = { id: "j1", status: "inProgress", notes: "a", steps: [{ id: "s1", isDone: false, elapsedSeconds: 10, startedAt: null }, { id: "s2", isDone: false, elapsedSeconds: 0, startedAt: null }], photos: [], history: [{ id: "h1", date: "2026-12-15T09:00:00Z" }], checkIn: { mileage: 1 }, handover: null, invoice: null, completedAt: null };
// Desk handed over (stored), technician ticks step 2 on an older copy (incoming).
const stored = { ...base, status: "done", handover: { handedAt: "x" }, completedAt: "2026-12-15T12:00:00Z", history: [...base.history, { id: "h2", date: "2026-12-15T12:00:00Z" }], steps: [{ ...base.steps[0], isDone: true, elapsedSeconds: 50 }, base.steps[1]] };
const incoming = { ...base, notes: "b", steps: [base.steps[0], { ...base.steps[1], isDone: true }], photos: [{ id: "p1", date: "z" }] };
const m = mergeJob(stored, incoming) as any;
const ok = (c: boolean, msg: string) => { if (!c) { console.error("FAIL", msg); process.exitCode = 1; } else console.log("ok", msg); };
ok(m.status === "done", "status kept from handover");
ok(m.handover?.handedAt === "x", "handover kept");
ok(m.completedAt === "2026-12-15T12:00:00Z", "completedAt kept");
ok(m.steps.every((s: any) => s.isDone), "both steps done");
ok(m.steps[0].elapsedSeconds === 50, "max time");
ok(m.history.length === 2, "history union");
ok(m.photos.length === 1, "photos kept");
ok(m.notes === "b", "incoming notes");
ok(mergeJob(null, incoming) === incoming, "no stored -> incoming");
