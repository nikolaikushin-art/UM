import { useEffect, useMemo, useRef, useState, type FormEvent } from "react";
import { ArrowUp, X, ChevronRight } from "lucide-react";
import { L10n, type SupplierOrder } from "@/lib/domain";
import { useStore } from "@/lib/store";
import { answer, newSession, welcome, type AssistantAction, type AssistantContext, type AssistantReply } from "@/lib/assistant";
import { attentionCount, dueReminders, logChat } from "@/lib/senis";
import { askBrain, splitCommands } from "@/lib/brain";
import { UMAssistant } from "@/components/icons";
import { SupplierOrdersSheet } from "@/screens/StudioPages";
import { cn } from "@/lib/utils";

interface Message {
  id: number;
  from: "me" | "assistant";
  text: string;
  reply?: AssistantReply;
  /** Actions are spent once used, so a payment can't be recorded twice. */
  spent?: boolean;
}

/**
 * Studio assistant — bottom-right, on every screen once signed in.
 * Everything runs on this device (see lib/assistant.ts): no outside AI, no keys.
 */
export function Assistant({
  onOpenJob,
  onNavigate,
  hideLauncher = false,
}: {
  onOpenJob: (id: string) => void;
  onNavigate: (target: string) => boolean;
  /** On a phone's inner pages the floating button would cover their own buttons. */
  hideLauncher?: boolean;
}) {
  const store = useStore();
  const [isOpen, setOpen] = useState(false);
  const [draft, setDraft] = useState("");
  const [messages, setMessages] = useState<Message[]>([]);
  const [orders, setOrders] = useState<SupplierOrder[] | null>(null);
  const nextID = useRef(1);
  const session = useRef(newSession());
  const [tick, setTick] = useState(0);

  const baseContext = (): AssistantContext => ({
    store,
    session: session.current,
    openJob: (id: string) => {
      setOpen(false);
      onOpenJob(id);
    },
    navigate: (target: string) => {
      const ok = onNavigate(target);
      if (ok) setOpen(false);
      return ok;
    },
  });

  // The guard: how many things need attention right now (shown on the button).
  const attention = useMemo(
    () => attentionCount(baseContext(), new Date()),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [store.jobs, store.leads, store.inventory, store.senis, store.syncStatus.phase, store.payments, tick],
  );

  // Reminders: announced once per device when due, even with the panel closed.
  useEffect(() => {
    const key = `umw.senis.announced.${store.account?.id ?? ""}`;
    const check = () => {
      let announced: Set<string>;
      try {
        announced = new Set<string>(JSON.parse(localStorage.getItem(key) ?? "[]"));
      } catch {
        announced = new Set();
      }
      const due = dueReminders(baseContext(), new Date(), announced);
      if (!due.length) return;
      for (const record of due) {
        announced.add(record.id);
        store.notify("orders", L10n.t("Senis primena", "Senis reminds you", "Сенис напоминает"), record.text);
        setMessages((list) => [...list, { id: nextID.current++, from: "assistant", text: L10n.t(`Primenu: ${record.text}`, `Reminder: ${record.text}`, `Напоминаю: ${record.text}`), reply: { text: "", suggestions: [L10n.t("Atlikta", "Done", "Готово")] } }]);
        session.current.lastTaskID = record.id;
      }
      try {
        localStorage.setItem(key, JSON.stringify(Array.from(announced).slice(-300)));
      } catch {
        /* storage may be unavailable; reminders still show in the list */
      }
    };
    check();
    const timer = window.setInterval(() => {
      check();
      setTick((value) => value + 1);
    }, 30_000);
    return () => window.clearInterval(timer);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [store.senis, store.account?.id]);
  const scroller = useRef<HTMLDivElement>(null);
  const input = useRef<HTMLInputElement>(null);

  useEffect(() => {
    if (!isOpen) return;
    if (messages.length === 0) {
      const reply = welcome(store, baseContext());
      setMessages([{ id: nextID.current++, from: "assistant", text: reply.text, reply }]);
    }
    input.current?.focus();
    const onKey = (event: KeyboardEvent) => event.key === "Escape" && setOpen(false);
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [isOpen]);

  useEffect(() => {
    scroller.current?.scrollTo({ top: scroller.current.scrollHeight, behavior: "smooth" });
  }, [messages]);

  const push = (reply: AssistantReply) => {
    setMessages((list) => [...list, { id: nextID.current++, from: "assistant", text: reply.text, reply }]);
    if (reply.supplierOrders?.length) setOrders(reply.supplierOrders);
  };

  const ask = (text: string) => {
    const clean = text.trim();
    if (!clean) return;
    setMessages((list) => [...list, { id: nextID.current++, from: "me", text: clean }]);
    setDraft("");
    const reply = answer(baseContext(), clean);
    if (reply.unknown) {
      // Not understood on the device: ask Senis' big brain on the studio server.
      const id = nextID.current++;
      const history = messages.slice(-6).map((m) => ({ from: m.from === "me" ? ("me" as const) : ("senis" as const), text: m.text }));
      setMessages((list) => [...list, { id, from: "assistant", text: L10n.t("Galvoju…", "Thinking…", "Думаю…"), reply: { text: "" } }]);
      void askBrain(clean, history, store.role ?? "", store.account?.fullName ?? "").then((text) => {
        let final: AssistantReply = reply;
        if (text) {
          // The AI may prepare actions as "DO: <command>"; the device engine turns
          // each into its usual reply with a confirm button — nothing runs unconfirmed.
          const { text: said, commands } = splitCommands(text);
          const done = commands.map((command) => answer(baseContext(), command)).filter((r) => !r.unknown);
          final = {
            text: [said, ...done.map((r) => r.text)].filter(Boolean).join("\n\n"),
            plain: true,
            items: done.flatMap((r) => r.items ?? []),
            actions: done.flatMap((r) => r.actions ?? []),
            suggestions: done.length ? done[done.length - 1].suggestions : undefined,
            supplierOrders: done.flatMap((r) => r.supplierOrders ?? []),
          };
          if (final.supplierOrders?.length) setOrders(final.supplierOrders);
        }
        setMessages((list) => list.map((m) => (m.id === id ? { ...m, text: final.text, reply: final } : m)));
        logChat(baseContext(), [{ from: "me", text: clean }, { from: "senis", text: final.text }]);
      });
      return;
    }
    logChat(baseContext(), [{ from: "me", text: clean }, { from: "senis", text: reply.text }]);
    push(reply);
  };

  const runAction = (messageID: number, action: AssistantAction) => {
    if (action.kind === "open" && !action.label) return;
    if (action.kind === "confirm") setMessages((list) => list.map((m) => (m.id === messageID ? { ...m, spent: true } : m)));
    const result = action.run();
    if (result) push(result);
  };

  const submit = (event: FormEvent) => {
    event.preventDefault();
    ask(draft);
  };

  const title = "Senis";

  return (
    <>
      {!isOpen && !hideLauncher ? (
        <button
          type="button"
          onClick={() => setOpen(true)}
          aria-label={title}
          data-testid="assistant-button"
          className="brand-pressable brand-focus fixed right-4 z-40 flex h-[52px] w-[52px] items-center justify-center rounded-full bg-gradient-to-b from-accent to-accent/80 text-white shadow-[0_8px_22px_-6px_rgb(var(--accent)/0.55)] ring-1 ring-white/20 transition-transform hover:scale-[1.04] lg:right-6"
          style={{ bottom: "calc(var(--assistant-offset, 88px) + env(safe-area-inset-bottom))" }}
        >
          <UMAssistant size={22} strokeWidth={1.75} className="relative" />
          {attention > 0 ? (
            <span data-testid="senis-badge" className="absolute -right-0.5 -top-0.5 flex h-5 min-w-5 items-center justify-center rounded-full bg-white px-1 text-[11px] font-bold leading-none text-fill-accent ring-2 ring-canvas">
              {attention > 9 ? "9+" : attention}
            </span>
          ) : null}
        </button>
      ) : null}

      {isOpen ? (
        <section
          role="dialog"
          aria-label={title}
          title={L10n.t("Paprastos komandos — šiame įrenginyje; sudėtingi klausimai — studijos serveryje", "Simple commands run on this device; harder questions go to the studio server", "Простые команды — на устройстве; сложные вопросы — на сервере студии")}
          data-testid="assistant-panel"
          className="animate-fade fixed inset-x-2 z-50 flex max-h-[min(640px,calc(100dvh-110px))] flex-col overflow-hidden rounded-[22px] border border-divider bg-surface shadow-[0_24px_60px_-12px_rgba(0,0,0,0.45)] sm:inset-x-auto sm:right-4 sm:w-[400px] lg:right-6"
          style={{ bottom: "calc(var(--assistant-offset, 88px) + env(safe-area-inset-bottom))" }}
        >
          <header className="flex items-center gap-3 border-b border-divider px-4 py-3">
            <span className="relative flex h-9 w-9 shrink-0 items-center justify-center overflow-hidden rounded-full bg-gradient-to-b from-accent to-accent/80 text-white">
              <UMAssistant size={18} strokeWidth={1.75} className="relative" />
            </span>
            <div className="min-w-0 flex-1">
              <p className="text-[15px] font-semibold leading-tight text-ink">{title}</p>
              <p className="truncate text-[12px] text-ink-tertiary">
                {L10n.t("Studijos skaitmeninis kolega", "The studio's digital colleague", "Цифровой коллега студии")}
              </p>
            </div>
            <button
              type="button"
              onClick={() => setOpen(false)}
              aria-label={L10n.t("Uždaryti", "Close", "Закрыть")}
              className="brand-focus flex h-8 w-8 items-center justify-center rounded-full text-ink-tertiary hover:bg-elevated hover:text-ink"
            >
              <X size={17} />
            </button>
          </header>

          <div ref={scroller} className="flex-1 space-y-3 overflow-y-auto px-4 py-4" data-testid="assistant-log">
            {messages.map((message) =>
              message.from === "me" ? (
                <div key={message.id} className="flex justify-end">
                  <p className="max-w-[85%] rounded-[18px] rounded-br-[6px] bg-fill-accent px-3.5 py-2 text-[14px] text-white">{message.text}</p>
                </div>
              ) : (
                <div key={message.id} className="max-w-[94%] space-y-2" data-testid="assistant-reply">
                  <p className="text-[14px] leading-relaxed text-ink">{message.text}</p>
                  {message.reply?.items?.length ? (
                    <ul className="overflow-hidden rounded-[14px] border border-divider bg-elevated/60">
                      {message.reply.items.map((item, index) => {
                        const content = (
                          <>
                            <span
                              className={cn(
                                "mt-[7px] h-1.5 w-1.5 shrink-0 rounded-full",
                                item.tone === "warn" ? "bg-amber-500" : item.tone === "ok" ? "bg-emerald-500" : item.tone === "accent" ? "bg-accent" : "bg-ink-tertiary/50",
                              )}
                            />
                            <span className="min-w-0 flex-1">
                              <span className="block truncate text-[13px] font-medium text-ink">{item.title}</span>
                              {item.detail ? <span className="block text-[12px] leading-snug text-ink-secondary">{item.detail}</span> : null}
                            </span>
                            {item.jobID ? <ChevronRight size={15} className="mt-1 shrink-0 text-ink-tertiary" /> : null}
                          </>
                        );
                        return (
                          <li key={index} className="border-t border-divider first:border-t-0">
                            {item.jobID ? (
                              <button
                                type="button"
                                className="flex w-full gap-2.5 px-3 py-2 text-left hover:bg-elevated"
                                onClick={() => {
                                  setOpen(false);
                                  onOpenJob(item.jobID as string);
                                }}
                              >
                                {content}
                              </button>
                            ) : (
                              <div className="flex gap-2.5 px-3 py-2">{content}</div>
                            )}
                          </li>
                        );
                      })}
                    </ul>
                  ) : null}
                  {message.reply?.actions?.length ? (
                    <div className="flex flex-wrap gap-2">
                      {message.reply.actions.map((action) => (
                        <button
                          key={action.label}
                          type="button"
                          disabled={message.spent && action.kind === "confirm"}
                          onClick={() => runAction(message.id, action)}
                          className={cn(
                            "brand-pressable rounded-full px-3.5 py-1.5 text-[13px] font-semibold transition-colors disabled:opacity-40",
                            action.kind === "confirm" ? "bg-fill-accent text-white" : "border border-divider text-ink hover:bg-elevated",
                          )}
                        >
                          {message.spent && action.kind === "confirm" ? L10n.t("Atlikta", "Done", "Готово") : action.label}
                        </button>
                      ))}
                    </div>
                  ) : null}
                </div>
              ),
            )}
          </div>

          {/* Quick commands sit right above the input, where the thumb is. */}
          {(() => {
            const last = [...messages].reverse().find((entry) => entry.from === "assistant");
            const suggestions = last?.reply?.suggestions ?? [];
            return suggestions.length ? (
              <div className="flex gap-2 overflow-x-auto border-t border-divider px-3 py-2" data-testid="assistant-suggestions">
                {suggestions.map((suggestion) => (
                  <button
                    key={suggestion}
                    type="button"
                    onClick={() => ask(suggestion)}
                    className="brand-pressable shrink-0 rounded-full border border-divider bg-elevated px-3.5 py-1.5 text-[13px] font-medium text-ink hover:text-ink"
                  >
                    {suggestion}
                  </button>
                ))}
              </div>
            ) : null;
          })()}
          <form onSubmit={submit} className="flex items-center gap-2 border-t border-divider px-3 py-2.5">
            <input
              ref={input}
              value={draft}
              onChange={(event) => setDraft(event.target.value)}
              placeholder={L10n.t("Seni, …", "Ask Senis…", "Сенис, …")}
              aria-label={L10n.t("Žinutė Seniui", "Message to Senis", "Сообщение Сенису")}
              className="h-10 min-w-0 flex-1 rounded-full bg-elevated px-4 text-[14px] text-ink outline-none placeholder:text-ink-tertiary focus:ring-2 focus:ring-accent/40"
            />
            <button
              type="submit"
              disabled={!draft.trim()}
              aria-label={L10n.t("Siųsti", "Send", "Отправить")}
              className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full bg-fill-accent text-white transition-opacity disabled:opacity-30"
            >
              <ArrowUp size={18} strokeWidth={2.4} />
            </button>
          </form>
        </section>
      ) : null}

      {orders ? <SupplierOrdersSheet orders={orders} onClose={() => setOrders(null)} /> : null}
    </>
  );
}
