/**
 * Senis' big brain: when the on-device engine doesn't understand, ask the
 * studio's sync server (POST /assistant), which answers from the studio's
 * synced data with a language model. Read-only; returns null when offline,
 * not linked, rate-limited or the server has no AI — the device reply stays.
 */
import { L10n } from "./domain";
import { loadSyncConfig, userHeaders } from "./sync";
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
      headers: { apikey: config.anonKey.trim(), "x-studio-key": config.studioKey.trim(), "Content-Type": "application/json", ...userHeaders() },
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

/** Splits the AI answer into the text to show and the "DO: …" commands for the device engine. */
export const splitCommands = (answer: string): { text: string; commands: string[] } => {
  const commands: string[] = [];
  const lines = answer.split(/\r?\n/).filter((line) => {
    const match = /^\s*[-•]?\s*DO:\s*(.+?)\s*$/i.exec(line);
    if (match) {
      if (commands.length < 3) commands.push(match[1].replace(/^["„“]|["“”]$/g, ""));
      return false;
    }
    return true;
  });
  return { text: lines.join("\n").trim(), commands };
};
