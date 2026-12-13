import { TriangleAlert } from "lucide-react";
import { type ReactNode, useState } from "react";

import { BrandMark, ErrorBanner, Field, LanguageSwitcher, PrimaryButton, inputClass } from "@/components/brand";
import { Fingerprint } from "lucide-react";
import { passkeysSupported } from "@/lib/passkeys";
import { cn } from "@/lib/utils";
import { L10n } from "@/lib/domain";
import { useStore } from "@/lib/store";
import { JoinWithCode } from "@/screens/SyncPage";

/**
 * Two-step staff sign-in: e-mail, then password. A wrong password and an
 * address that does not exist give the *same* answer — the form never reveals
 * who works here.
 */
export function SignIn() {
  const store = useStore();
  const [step, setStep] = useState<"email" | "password">("email");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [isBusy, setBusy] = useState(false);
  const [linking, setLinking] = useState(false);

  const isLockedOut = store.lockoutRemaining > 0;
  const emailLooksValid = /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim());

  const submit = async (event: React.FormEvent) => {
    event.preventDefault();
    setError(null);
    if (step === "email") {
      if (emailLooksValid) setStep("password");
      return;
    }
    setBusy(true);
    try {
      await store.signIn(email.trim(), password);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : L10n.t("Nepavyko prisijungti.", "Could not sign in.", "Не удалось войти."));
      setPassword("");
    } finally {
      setBusy(false);
    }
  };

  // A device that is not yet linked to the studio has no accounts to check
  // against: one quiet link pairs it with the code the manager provides.
  if (linking) {
    return (
      <AuthCard subtitle={L10n.t("Susieti įrenginį su studija", "Link this device to the studio", "Подключить устройство к студии")}>
        <JoinWithCode onDone={() => setLinking(false)} />
        <button type="button" className="text-left text-[14px] text-ink-secondary hover:text-ink" onClick={() => setLinking(false)}>
          {L10n.t("Atgal", "Back", "Назад")}
        </button>
      </AuthCard>
    );
  }

  return <AuthCard>
    <form onSubmit={submit} className="flex flex-col gap-4">
      {error ? <ErrorBanner message={error} /> : null}
      {isLockedOut ? (
        <div className="flex items-start gap-2.5 rounded-control border border-warning/35 bg-warning/10 p-3 text-warning">
          <TriangleAlert size={15} className="mt-px shrink-0" />
          <p className="text-[13px] font-medium">
            {L10n.t("Per daug bandymų. Pakartokite po", "Too many attempts. Try again in", "Слишком много попыток. Повторите через")}{" "}{store.lockoutRemaining} {L10n.t("s.", "s.", "с.")}
          </p>
        </div>
      ) : null}

      {step === "email" ? (
        <Field label={L10n.t("El. paštas", "E-mail", "Почта")}>
          <input
            type="email"
            autoComplete="username"
            autoFocus
            className={authInput}
            placeholder="vardas@uniquemotorworks.lt"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
          />
        </Field>
      ) : (
        <>
          <div className="flex min-h-[52px] items-center gap-3 rounded-[14px] border border-divider bg-canvas/60 px-4">
            <span className="min-w-0 flex-1 truncate text-[15px]">{email.trim()}</span>
            <button
              type="button"
              className="shrink-0 text-[14px] font-medium text-ink-secondary hover:text-ink"
              onClick={() => {
                setStep("email");
                setPassword("");
                setError(null);
              }}
            >
              {L10n.t("Keisti", "Change", "Изменить")}
            </button>
          </div>
          <Field label={L10n.t("Slaptažodis", "Password", "Пароль")}>
            <div className="relative">
              <input
                type={showPassword ? "text" : "password"}
                autoComplete="current-password"
                autoFocus
                className={cn(authInput, "pr-24")}
                placeholder={L10n.t("Įveskite slaptažodį", "Enter password", "Введите пароль")}
                value={password}
                onChange={(event) => setPassword(event.target.value)}
              />
              <button
                type="button"
                className="absolute inset-y-0 right-0 px-4 text-[14px] font-medium text-ink-secondary hover:text-ink"
                onClick={() => setShowPassword((value) => !value)}
              >
                {showPassword ? L10n.t("Slėpti", "Hide", "Скрыть") : L10n.t("Rodyti", "Show", "Показать")}
              </button>
            </div>
          </Field>
        </>
      )}

      <PrimaryButton
        type="submit"
        className="min-h-[52px]"
        disabled={isBusy || isLockedOut || (step === "email" ? !emailLooksValid : !password)}
      >
        {step === "email"
          ? L10n.t("Toliau", "Next", "Далее")
          : isBusy
            ? L10n.t("Tikrinama…", "Checking…", "Проверяем…")
            : L10n.t("Prisijungti", "Sign in", "Войти")}
      </PrimaryButton>

      {passkeysSupported() && store.passkeys.length > 0 ? (
        <button
          type="button"
          data-testid="passkey-sign-in"
          disabled={isBusy || isLockedOut}
          onClick={async () => {
            setError(null);
            setBusy(true);
            try {
              await store.signInWithPasskey();
            } catch (cause) {
              setError(cause instanceof Error ? cause.message : L10n.t("Nepavyko prisijungti.", "Could not sign in.", "Не удалось войти."));
            } finally {
              setBusy(false);
            }
          }}
          className="brand-pressable flex min-h-[52px] items-center justify-center gap-2 rounded-control border border-divider text-[15px] font-semibold"
        >
          <Fingerprint size={18} />
          {L10n.t("Prisijungti su passkey", "Sign in with a passkey", "Войти с passkey")}
        </button>
      ) : null}

      <p className="text-center text-[13px] text-ink-tertiary">
        {L10n.t("Prieiga tik vadovo pakvietimu", "Access by manager invitation only", "Доступ только по приглашению руководителя")}
      </p>

      {!store.syncConfig ? (
        <button
          type="button"
          className="-mt-2 text-center text-[13px] font-medium text-ink-secondary underline-offset-4 hover:text-ink hover:underline"
          onClick={() => setLinking(true)}
        >
          {L10n.t("Susieti įrenginį", "Link this device", "Подключить устройство")}
        </button>
      ) : null}

    </form>
  </AuthCard>;
}

/** Inputs on the sign-in card: a little taller and rounder, like the card. */
export const authInput = cn(inputClass, "min-h-[52px] rounded-[14px] px-4");

/**
 * The calm card every pre-sign-in screen uses: logo, one line, the form, and a
 * quiet footer (language, terms, privacy). Same look on iPhone, Android and desktop.
 */
export function AuthCard({ children, subtitle }: { children: ReactNode; subtitle?: string }) {
  return (
    <div className="auth-glow thin-scroll flex min-h-full items-center justify-center overflow-y-auto bg-canvas px-4 py-10">
      <div className="w-full max-w-[440px] rounded-[28px] border border-divider bg-surface/80 p-7 shadow-[0_30px_80px_-40px_rgba(0,0,0,0.8)] sm:p-9">
        <div className="mb-6 flex justify-center">
          <BrandMark size="lg" />
        </div>
        <p className="mb-6 text-center text-[15px] leading-snug text-ink-secondary">
          {subtitle ?? L10n.t("Vidinė studijos sistema · tik darbuotojams", "Internal studio system · staff only", "Внутренняя система студии · только для сотрудников")}
        </p>
        {children}
        <LegalFooter />
      </div>
    </div>
  );
}

/**
 * Links to the two legal documents. They must be reachable *before* an account
 * exists — a person has a right to read what they are agreeing to before they
 * type a password.
 */
export function LegalFooter() {
  const [open, setOpen] = useState<"terms" | "privacy" | null>(null);
  return (
    <>
      <div className="mt-6 flex flex-wrap items-center justify-between gap-3 border-t border-divider pt-4">
        <LanguageSwitcher compact />
        <div className="flex gap-3 text-[12px] text-ink-tertiary">
          <button type="button" onClick={() => setOpen("terms")} className="hover:text-ink-secondary">
            {L10n.t("Sąlygos", "Terms", "Условия")}
          </button>
          <button type="button" onClick={() => setOpen("privacy")} className="hover:text-ink-secondary">
            {L10n.t("Privatumas", "Privacy", "Конфиденциальность")}
          </button>
        </div>
      </div>
      {open ? (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4 backdrop-blur-sm"
          onClick={() => setOpen(null)}
        >
          <div
            className="animate-rise flex max-h-[82vh] w-full max-w-[560px] flex-col overflow-hidden rounded-[20px] border border-divider bg-surface"
            onClick={(event) => event.stopPropagation()}
          >
            <div className="flex shrink-0 items-center border-b border-divider px-4 py-3">
              <h2 className="flex-1 text-[17px] font-bold">
                {open === "terms" ? L10n.t("Naudojimo sąlygos", "Terms of use", "Условия использования") : L10n.t("Privatumo politika", "Privacy policy", "Политика обработки данных")}
              </h2>
              <button
                type="button"
                onClick={() => setOpen(null)}
                className="brand-pressable h-11 px-3 text-[14px] font-semibold text-accent"
              >
                {L10n.t("Atlikta", "Done", "Готово")}
              </button>
            </div>
            <div className="thin-scroll min-h-0 flex-1 space-y-3 overflow-y-auto px-4 py-4 text-[13px] leading-relaxed text-ink-secondary">
              {open === "terms" ? <TermsCopy /> : <PrivacyCopy />}
            </div>
          </div>
        </div>
      ) : null}
    </>
  );
}

function TermsCopy() {
  return (
    <>
      <p>
        {L10n.t("Programėlė skirta automobilių estetikos centro „Unique Motorworks“ darbuotojams ir naudojama užsakymams, klientams, sandėliui ir pamainoms tvarkyti.", "The app is intended for staff of the Unique Motorworks car aesthetics centre and is used to manage orders, clients, stock and shifts.", "Приложение предназначено для сотрудников центра эстетики автомобилей Unique Motorworks и используется для ведения заказов, клиентов, склада и смен.")}
      </p>
      <p>
        {L10n.t("Prieigą suteikia studijos vadovas. Paskyra asmeninė: perduoti slaptažodį kitiems asmenims draudžiama. Visi veiksmai su užsakymais, mokėjimais ir asmens duomenimis įrašomi į veiksmų žurnalą.", "Access is granted by the studio manager. The account is personal: sharing the password is prohibited. Every action with orders, payments and personal data is written to the audit journal.", "Доступ выдаётся руководителем студии. Учётная запись персональна: передавать пароль другим лицам запрещено. Все действия с заказами, оплатами и персональными данными записываются в журнал действий.")}
      </p>
      <p>
        {L10n.t("Studija atsako už darbuotojų įvedamų duomenų teisingumą ir už savalaikį prieigos uždarymą išėjusiems darbuotojams.", "The studio is responsible for the accuracy of data entered by staff and for closing access promptly when people leave.", "Студия отвечает за достоверность данных, которые вносят сотрудники, и за своевременное закрытие доступа уволившимся работникам.")}
      </p>
      <p className="text-ink-tertiary">{L10n.t("Dokumento versija 1.0", "Document version 1.0", "Версия документа 1.0")}</p>
    </>
  );
}

function PrivacyCopy() {
  return (
    <>
      <p>
        {L10n.t("Programėlėje tvarkomi studijos klientų duomenys: vardas, telefonas, el. pašto adresas, automobilis ir aptarnavimo istorija. Tvarkymo pagrindas — duomenų subjekto sutikimas ir paslaugų sutarties vykdymas (BDAR 6 str.).", "The app processes studio client data: name, phone, e-mail, car and service history. The legal basis is the data subject's consent and performance of the service contract (GDPR Art. 6).", "В приложении обрабатываются данные клиентов студии: имя, телефон, адрес электронной почты, автомобиль и история обслуживания. Основание обработки — согласие субъекта и исполнение договора оказания услуг (ст. 6 GDPR).")}
      </p>
      <p>
        {L10n.t("Duomenys saugomi studijos įrenginiuose; įjungus sinchronizavimą — ir studijos serveryje (šifruotu ryšiu). Programėlė neperduoda jų tretiesiems asmenims ir nenaudoja išorinės analitikos.", "Data is stored on the studio's devices; with sync turned on, also on the studio's own server (encrypted connection). The app does not pass it to third parties and uses no external analytics.", "Данные хранятся на устройствах студии; при включённой синхронизации — также на сервере студии (по зашифрованному соединению). Приложение не передаёт их третьим лицам и не использует внешнюю аналитику.")}
      </p>
      <p>
        {L10n.t("Klientas turi teisę prašyti pateikti, ištaisyti ar ištrinti savo duomenis. Prašymas registruojamas skiltyje „Prašymai“ ir turi būti išnagrinėtas per 30 dienų.", "The client may request access to, correction or deletion of their data. The request is logged under “Requests” and must be handled within 30 days.", "Клиент вправе запросить выдачу, исправление или удаление своих данных. Обращение регистрируется в разделе «Обращения» и должно быть рассмотрено в течение 30 дней.")}
      </p>
      <p>
        {L10n.t("Finansiniai įrašai (užsakymai, mokėjimai, veiksmų žurnalas) išsaugomi net ištrynus darbuotojo paskyrą — studija privalo juos saugoti.", "Financial records (orders, payments, audit journal) are kept even after a staff account is deleted — the studio is required to keep them.", "Финансовые записи (заказы, оплаты, журнал действий) сохраняются даже после удаления учётной записи сотрудника — студия обязана их хранить.")}
      </p>
      <p className="text-ink-tertiary">{L10n.t("Dokumento versija 1.0", "Document version 1.0", "Версия документа 1.0")}</p>
    </>
  );
}
