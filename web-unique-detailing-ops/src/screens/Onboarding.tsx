import { Lock } from "lucide-react";
import { useMemo, useState } from "react";

import { AuthCard, authInput } from "./SignIn";
import {
  ErrorBanner,
  Field,
  PrimaryButton,
  inputClass,
} from "@/components/brand";
import { Sheet } from "@/components/Shell";
import {
  consentDetail,
  consentTitle,
  consentTypes,
  isConsentRequired,
  type ConsentType,
} from "@/lib/domain";
import { useStore } from "@/lib/store";

import { L10n } from "@/lib/domain";
/** Live password strength, mirroring the iOS validator. */
const strength = (password: string): { score: number; label: string; tone: string } => {
  let score = 0;
  if (password.length >= 8) score += 1;
  if (password.length >= 12) score += 1;
  if (/[A-ZĄČĘĖĮŠŲŪŽА-ЯЁ]/.test(password) && /[a-ząčęėįšųūžа-яё]/.test(password)) score += 1;
  if (/\d/.test(password)) score += 1;
  if (/[^\w\s]/.test(password)) score += 1;
  const label = [L10n.t("Labai silpnas", "Very weak", "Очень слабый"), L10n.t("Silpnas", "Weak", "Слабый"), L10n.t("Vidutinis", "Fair", "Средний"), L10n.t("Geras", "Good", "Хороший"), L10n.t("Patikimas", "Strong", "Надёжный"), L10n.t("Patikimas", "Strong", "Надёжный")][score];
  const tone = score <= 1 ? "bg-accent" : score <= 3 ? "bg-warning" : "bg-success";
  return { score, label, tone };
};

/**
 * A clean install has no accounts, so instead of a sign-in form the owner gets
 * one card: name, work address, password — and a plain explanation that this
 * account is the manager and the password cannot be recovered.
 */
/**
 * Consent, asked once, with nothing pre-ticked and exactly one required item.
 * Cannot be dismissed — it is a gate, not a notice.
 */
export function ConsentGate() {
  const store = useStore();
  const [granted, setGranted] = useState<Set<ConsentType>>(new Set());

  const toggle = (type: ConsentType) => {
    setGranted((current) => {
      const next = new Set(current);
      if (next.has(type)) next.delete(type);
      else next.add(type);
      return next;
    });
  };

  const canContinue = granted.has("dataProcessing");

  const confirm = () => {
    for (const type of consentTypes) {
      if (granted.has(type)) store.grantConsent(type);
    }
  };

  return (
    <Sheet title={L10n.t("Sutikimai", "Consents", "Согласия")} onClose={() => undefined} dismissible={false}>
      <div className="flex flex-col gap-4">
        <p className="text-[13px] leading-relaxed text-ink-secondary">
          {L10n.t("Prieš pradėdami darbą patvirtinkite, kam studija gauna sutikimą. Būtina pažymėti bent asmens duomenų tvarkymą — be jo klientų tvarkyti negalima.", "Before you start, confirm what the studio has consent for. At least personal data processing must be ticked — clients cannot be managed without it.", "Прежде чем начать работу, подтвердите, на что студия получает согласие. Отметить нужно как минимум обработку персональных данных — без неё вести клиентов нельзя.")}
        </p>

        <div className="flex flex-col gap-2">
          {consentTypes.map((type) => {
            const isOn = granted.has(type);
            const required = isConsentRequired(type);
            return (
              <button
                key={type}
                type="button"
                onClick={() => toggle(type)}
                className="brand-pressable flex items-start gap-3 rounded-control border border-divider bg-canvas p-3 text-left"
              >
                <span
                  className={`mt-0.5 flex h-5 w-5 shrink-0 items-center justify-center rounded-[6px] border ${
                    isOn ? "border-accent bg-fill-accent text-white" : "border-divider"
                  }`}
                >
                  {isOn ? (
                    <svg width="11" height="9" viewBox="0 0 11 9" fill="none" aria-hidden="true">
                      <path
                        d="M1 4.5 4 7.5 10 1.5"
                        stroke="currentColor"
                        strokeWidth="2"
                        strokeLinecap="round"
                        strokeLinejoin="round"
                      />
                    </svg>
                  ) : null}
                </span>
                <span className="flex min-w-0 flex-1 flex-col gap-1">
                  <span className="flex flex-wrap items-center gap-2">
                    <span className="text-[14px] font-semibold">{consentTitle[type]}</span>
                    {required ? (
                      <span className="rounded-full bg-fill-accent px-2 py-0.5 text-[10px] font-bold uppercase text-white">
                        {L10n.t("privaloma", "required", "обязательно")}
                      </span>
                    ) : null}
                  </span>
                  <span className="text-[12px] leading-relaxed text-ink-secondary">
                    {consentDetail[type]}
                  </span>
                </span>
              </button>
            );
          })}
        </div>

        <PrimaryButton onClick={confirm} disabled={!canContinue}>
          {L10n.t("Tęsti", "Continue", "Продолжить")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/** Root cover: logo, lock glyph, one unlock button — no other chrome. */
export function AppLock() {
  const store = useStore();
  const [password, setPassword] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const unlock = async () => {
    setBusy(true);
    const ok = await store.unlock(password);
    setBusy(false);
    if (!ok) {
      setError(L10n.t("Neteisingas slaptažodis.", "Wrong password.", "Неверный пароль."));
      setPassword("");
    }
  };
  return (
    <AuthCard subtitle={L10n.t("Programėlė užrakinta", "App locked", "Приложение заблокировано") + (store.account ? ` · ${store.account.fullName}` : "")}>
      <form
        className="flex flex-col gap-4"
        onSubmit={(event) => {
          event.preventDefault();
          void unlock();
        }}
      >
        {error ? <ErrorBanner message={error} /> : null}
        <Field label={L10n.t("Slaptažodis", "Password", "Пароль")}>
          <input
            type="password"
            autoComplete="current-password"
            autoFocus
            className={authInput}
            placeholder={L10n.t("Įveskite slaptažodį", "Enter password", "Введите пароль")}
            value={password}
            onChange={(event) => {
              setPassword(event.target.value);
              setError(null);
            }}
          />
        </Field>
        <PrimaryButton icon={Lock} disabled={busy || !password} type="submit">
          {L10n.t("Atrakinti", "Unlock", "Разблокировать")}
        </PrimaryButton>
        <button type="button" className="text-left text-[14px] text-ink-secondary hover:text-ink" onClick={store.signOut}>
          {L10n.t("Atsijungti", "Sign out", "Выйти")}
        </button>
      </form>
    </AuthCard>
  );
}

/**
 * A manager-issued password must be replaced before any work happens: the sheet
 * cannot be dismissed, the only way past it is a new password or signing out.
 */
export function ForcedPasswordChange() {
  const store = useStore();
  const [current, setCurrent] = useState("");
  const [next, setNext] = useState("");
  const [repeat, setRepeat] = useState("");
  const [error, setError] = useState<string | null>(null);
  const meter = useMemo(() => strength(next), [next]);

  const submit = async () => {
    if (next !== repeat) {
      setError(L10n.t("Slaptažodžiai nesutampa.", "The passwords do not match.", "Пароли не совпадают."));
      return;
    }
    try {
      await store.changePassword(current, next);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : L10n.t("Nepavyko pakeisti slaptažodžio.", "Could not change the password.", "Не удалось сменить пароль."));
    }
  };

  return (
    <Sheet title={L10n.t("Slaptažodžio keitimas", "Change password", "Смена пароля")} onClose={() => undefined} dismissible={false}>
      <div className="flex flex-col gap-4">
        <p className="text-[13px] leading-relaxed text-ink-secondary">
          {L10n.t("Prisijungėte su vadovo išduotu slaptažodžiu. Nustatykite savąjį — vadovas jo nematys.", "You signed in with a password issued by the manager. Set your own — the manager will not see it.", "Вы вошли с паролем, который выдал руководитель. Задайте свой — руководитель его не увидит.")}
        </p>

        {error ? <ErrorBanner message={error} /> : null}

        <Field label={L10n.t("Dabartinis slaptažodis", "Current password", "Текущий пароль")}>
          <input
            type="password"
            className={inputClass}
            value={current}
            onChange={(event) => setCurrent(event.target.value)}
          />
        </Field>
        <Field label={L10n.t("Naujas slaptažodis", "New password", "Новый пароль")}>
          <input
            type="password"
            className={inputClass}
            value={next}
            onChange={(event) => setNext(event.target.value)}
          />
        </Field>
        {next ? (
          <div className="flex items-center gap-3">
            <div className="h-1.5 flex-1 overflow-hidden rounded-full bg-elevated">
              <div
                className={`h-full rounded-full transition-all duration-300 ${meter.tone}`}
                style={{ width: `${((meter.score + 1) / 6) * 100}%` }}
              />
            </div>
            <span className="shrink-0 text-[11px] font-semibold text-ink-secondary">
              {meter.label}
            </span>
          </div>
        ) : null}
        <Field label={L10n.t("Pakartokite naują slaptažodį", "Repeat the new password", "Повторите новый пароль")}>
          <input
            type="password"
            className={inputClass}
            value={repeat}
            onChange={(event) => setRepeat(event.target.value)}
          />
        </Field>

        <PrimaryButton
          onClick={submit}
          disabled={next.length < 8 || next !== repeat || !current}
        >
          {L10n.t("Keisti slaptažodį", "Change password", "Сменить пароль")}
        </PrimaryButton>
        <button
          type="button"
          onClick={store.signOut}
          className="min-h-[44px] text-[14px] font-semibold text-ink-secondary"
        >
          {L10n.t("Atsijungti nuo paskyros", "Sign out of the account", "Выйти из аккаунта")}
        </button>
      </div>
    </Sheet>
  );
}
