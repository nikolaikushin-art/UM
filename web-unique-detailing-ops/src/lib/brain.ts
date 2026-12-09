/**
 * Senis' big brain: when the on-device engine doesn't understand, ask the
 * studio's sync server (POST /assistant), which answers from the studio's
 * synced data with a language model. Read-only; returns null when offline,
 * not linked, rate-limited or the server has no AI — the device reply stays.
 */
import { L10n } from "./domain";
import { loadSyncConfig } from "./sync";
import { replyLanguage } from "./assistant";

export interface BrainTurn {
  from: "me" | "senis";
  text: string;
}

export const askBrain = async (question: string, history: BrainTurn[], role: string, name: string): Promise<string | null> => {
  const config = loadSyncConfig();
  if (!config || typeof fetch !== "function") return null;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 30_000);
  try {
    const now = new Date();
    const response = await fetch(`${config.url.replace(/\/+$/, "")}/assistant`, {
      method: "POST",
      signal: controller.signal,
      headers: { apikey: config.anonKey.trim(), "x-studio-key": config.studioKey.trim(), "Content-Type": "application/json" },
      body: JSON.stringify({
        question,
        lang: replyLanguage(question, L10n.language),
        now: `${now.toLocaleString("lt-LT")} (${Intl.DateTimeFormat().resolvedOptions().timeZone})`,
        role,
        name,
        history: history.slice(-6),
      }),
    });
    if (!response.ok) return null;
    const data = (await response.json()) as { text?: unknown };
    return typeof data.text === "string" && data.text.trim() ? data.text.trim() : null;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
};
