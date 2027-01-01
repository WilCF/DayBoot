/** Read-only task history. Returns task titles and check-offs only, never reflections. */
import fs from "node:fs";
import { getPaths } from "./bridge.mjs";
import { normalizeTitle } from "./reconcile.mjs";

const DAY = /^\d{4}-\d{2}-\d{2}$/;
const shift = (day, n) => new Date(Date.parse(`${day}T00:00:00Z`) + n * 864e5).toISOString().slice(0, 10);

export function taskHistory(dataDir, { task, from, to, days = 7 } = {}) {
  const file = getPaths(dataDir).stateFile;
  if (!fs.existsSync(file)) throw new Error("No DayBoot history found yet.");
  const plans = JSON.parse(fs.readFileSync(file, "utf8")).plans || {};
  const recorded = Object.keys(plans).filter((d) => DAY.test(d)).sort();
  const end = to ?? recorded.at(-1);
  const span = Math.round(Number(days));
  if (!end) throw new Error("No DayBoot history found yet.");
  if (!DAY.test(end) || (from && !DAY.test(from))) throw new Error("from and to must be YYYY-MM-DD.");
  if (!(span >= 1 && span <= 3660)) throw new Error("days must be between 1 and 3660.");
  const start = from ?? shift(end, 1 - span);
  const inRange = recorded.filter((d) => d >= start && d <= end);
  const query = normalizeTitle(task);

  const byTask = new Map();
  for (const day of inRange) {
    for (const t of plans[day].tasks || []) {
      const key = normalizeTitle(t.title);
      if (query && !` ${key} `.includes(` ${query} `)) continue;
      const row = byTask.get(key) || { title: t.title, planned: new Set(), completed: new Set() };
      row.planned.add(day);
      if (t.isCompleted) row.completed.add(day);
      byTask.set(key, row);
    }
  }
  const rows = [...byTask.values()];
  return {
    from: start, to: end, earliestRecord: recorded[0],
    daysWithPlan: inRange.length,
    daysCompleted: query ? new Set(rows.flatMap((r) => [...r.completed])).size : undefined,
    tasks: rows.map((r) => ({
      title: r.title, daysPlanned: r.planned.size, daysCompleted: r.completed.size, completedOn: [...r.completed]
    })).sort((a, b) => b.daysCompleted - a.daysCompleted),
    note: "Counts days checked off in DayBoot. Days without a plan are unknown, not missed."
  };
}
