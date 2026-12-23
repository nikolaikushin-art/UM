import { CheckCircle2, Cloud, CloudOff, Copy, KeyRound, Link2, QrCode, RefreshCw, Server, Unplug } from "lucide-react";
import { useState } from "react";

import {
  BrandCard,
  ErrorBanner,
  Field,
  InfoRow,
  PrimaryButton,
  SecondaryButton,
  SectionHeader,
  SuccessBanner,
  inputClass,
} from "@/components/brand";
import { PairingQR } from "@/components/PairingQR";
import { DetailScreen } from "@/components/Shell";
import { L10n, roleCan } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";
import {
  type SyncConfig,
  type SyncStatus,
  builtInBackend,
  decodePairingCode,
  encodePairingCode,
  generateStudioKey,
  isValidConfig,
} from "@/lib/sync";

export const syncPhaseTitle = (status: SyncStatus): string => {
  switch (status.phase) {
    case "off":
      return L10n.t("Neprijungta", "Not connected", "Не подключено");
    case "syncing":
      return L10n.t("Sinchronizuojama…", "Syncing…", "Синхронизация…");
    case "idle":
      return L10n.t("Sinchronizuota", "Up to date", "Синхронизировано");
    case "offline":
      return L10n.t("Nėra ryšio — pakeitimai išsaugoti įrenginyje", "Offline — changes are kept on this device", "Нет связи — изменения сохранены на устройстве");
    case "error":
      return L10n.t("Sinchronizavimo klaida", "Sync error", "Ошибка синхронизации");
  }
};

/** Paste-a-code form, used on the first-run screen and on the sync page. */
export function JoinWithCode({ onDone }: { onDone?: () => void }) {
  const store = useStore();
  const [code, setCode] = useState("");
  const [error, setError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  const join = async () => {
    const config = decodePairingCode(code);
    if (!config) {
      setError(L10n.t("Neteisingas susiejimo kodas.", "Invalid pairing code.", "Неверный код подключения."));
      return;
    }
    setBusy(true);
    setError(null);
    try {
      await store.joinStudio(config);
      onDone?.();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : String(cause));
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="flex flex-col gap-3">
      {error ? <ErrorBanner message={error} /> : null}
      <Field label={L10n.t("Susiejimo kodas", "Pairing code", "Код подключения")}>
        <textarea
          className={`${inputClass} min-h-[84px] py-2 font-mono text-[12px]`}
          value={code}
          placeholder="UMW1.…"
          onChange={(event) => setCode(event.target.value)}
        />
      </Field>
      <p className="text-[12px] leading-relaxed text-ink-tertiary">
        {L10n.t(
          "Šio įrenginio įrašai bus pakeisti studijos duomenimis; po to prisijunkite savo paskyra.",
          "This device's records are replaced by the studio's data; then sign in with your own account.",
          "Записи этого устройства будут заменены данными студии; затем войдите своей учётной записью.",
        )}
      </p>
      <PrimaryButton icon={Link2} disabled={busy || !code.trim()} onClick={join}>
        {busy ? L10n.t("Jungiamasi…", "Connecting…", "Подключение…") : L10n.t("Prisijungti prie studijos", "Join the studio", "Подключиться к студии")}
      </PrimaryButton>
    </div>
  );
}

/** Studio → Sync between devices. */
export function SyncPage({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const isManager = roleCan(store.role, "staff.manage");
  const status = store.syncStatus;
  const config = store.syncConfig;
  const [url, setUrl] = useState(builtInBackend.url);
  const [anonKey, setAnonKey] = useState(builtInBackend.anonKey);
  const [studioKey, setStudioKey] = useState("");
  const [copied, setCopied] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const connect = async () => {
    const next: SyncConfig = { url: url.trim(), anonKey: anonKey.trim(), studioKey: studioKey.trim() };
    if (!isValidConfig(next)) {
      setError(L10n.t(
        "Patikrinkite adresą (https://…), programėlės raktą ir studijos raktą (bent 32 simboliai).",
        "Check the address (https://…), the app key and the studio key (32+ characters).",
        "Проверьте адрес (https://…), ключ приложения и ключ студии (не короче 32 символов).",
      ));
      return;
    }
    setError(null);
    await store.connectSync(next);
  };

  const [showsQR, setShowsQR] = useState(false);

  const copyCode = async () => {
    if (!config) return;
    try {
      await navigator.clipboard.writeText(encodePairingCode(config));
      setCopied(true);
      window.setTimeout(() => setCopied(false), 2500);
    } catch {
      setCopied(false);
    }
  };

  return (
    <DetailScreen
      title={L10n.t("Sinchronizavimas", "Sync between devices", "Синхронизация")}
      subtitle={syncPhaseTitle(status)}
      onBack={onBack}
    >
      <div className="flex flex-col gap-4">
        <BrandCard>
          <div className="flex flex-col gap-2">
            <SectionHeader title={L10n.t("Būsena", "Status", "Состояние")} />
            <InfoRow
              icon={config ? Cloud : CloudOff}
              title={L10n.t("Ryšys", "Connection", "Связь")}
              value={syncPhaseTitle(status)}
              tone={status.phase === "idle" ? "success" : status.phase === "error" ? "accent" : status.phase === "offline" ? "warning" : "ink"}
            />
            <InfoRow
              icon={RefreshCw}
              title={L10n.t("Paskutinis sinchronizavimas", "Last sync", "Последняя синхронизация")}
              value={status.lastSyncAt ? fmt.historyDate(status.lastSyncAt) : "—"}
            />
            {config ? (
              <InfoRow icon={Server} title={L10n.t("Serveris", "Server", "Сервер")} value={new URL(config.url).host} />
            ) : null}
            {status.lastError && status.phase === "error" ? <ErrorBanner message={status.lastError} /> : null}
            <p className="pt-1 text-[12px] text-ink-tertiary">
              {L10n.t(
                "Visi studijos įrenginiai — iPhone, iPad, Android ir kompiuteriai — mato tuos pačius užsakymus, klientus, sandėlį, kainas ir darbuotojus. Pakeitimai persiunčiami per kelias sekundes; be ryšio programa dirba toliau ir išsiunčia pakeitimus vėliau.",
                "Every studio device — iPhone, iPad, Android and computers — sees the same orders, clients, stock, prices and staff. Changes travel within seconds; offline, the app keeps working and sends changes later.",
                "Все устройства студии — iPhone, iPad, Android и компьютеры — видят одни и те же заказы, клиентов, склад, цены и сотрудников. Изменения доходят за несколько секунд; без связи приложение работает дальше и отправит изменения позже.",
              )}
            </p>
          </div>
        </BrandCard>

        {config ? (
          <>
            <BrandCard>
              <div className="flex flex-col gap-3">
                <SecondaryButton onClick={() => void store.syncNow()}>
                  {L10n.t("Sinchronizuoti dabar", "Sync now", "Синхронизировать сейчас")}
                </SecondaryButton>
              </div>
            </BrandCard>
            {isManager ? (
              <BrandCard>
                <div className="flex flex-col gap-3">
                  <SectionHeader title={L10n.t("Prijungti kitą įrenginį", "Connect another device", "Подключить другое устройство")} />
                  <p className="text-[13px] text-ink-secondary">
                    {L10n.t(
                      "Naujame telefone nuskenuokite QR kodą (pirmame ekrane — „Prisijungti prie esamos studijos“ → „Nuskenuoti QR kodą“) arba nukopijuokite ir įklijuokite kodą. Laikykite jį paslaptyje — jis atveria studijos duomenis.",
                      "On the new phone scan the QR code (first screen → “Join an existing studio” → “Scan QR code”), or copy and paste the code. Keep it secret — it unlocks the studio's data.",
                      "На новом телефоне отсканируйте QR-код (первый экран → «Подключиться к существующей студии» → «Сканировать QR-код») или скопируйте и вставьте код. Храните его в секрете — он открывает данные студии.",
                    )}
                  </p>
                  {showsQR ? <PairingQR text={encodePairingCode(config)} /> : null}
                  <SecondaryButton onClick={() => setShowsQR((v) => !v)}>
                    <span className="flex items-center gap-2">
                      <QrCode size={16} />
                      {showsQR
                        ? L10n.t("Slėpti QR kodą", "Hide QR code", "Скрыть QR-код")
                        : L10n.t("Rodyti QR kodą", "Show QR code", "Показать QR-код")}
                    </span>
                  </SecondaryButton>
                  {copied ? <SuccessBanner message={L10n.t("Nukopijuota", "Copied", "Скопировано")} /> : null}
                  <PrimaryButton icon={Copy} onClick={copyCode}>
                    {L10n.t("Kopijuoti susiejimo kodą", "Copy pairing code", "Скопировать код подключения")}
                  </PrimaryButton>
                  <SecondaryButton onClick={store.disconnectSync}>
                    <span className="flex items-center gap-2">
                      <Unplug size={16} />
                      {L10n.t("Atjungti šį įrenginį", "Disconnect this device", "Отключить это устройство")}
                    </span>
                  </SecondaryButton>
                </div>
              </BrandCard>
            ) : null}
          </>
        ) : isManager ? (
          <>
            <BrandCard>
              <div className="flex flex-col gap-3">
                <SectionHeader title={L10n.t("Prisijungti su kodu", "Join with a code", "Подключиться по коду")} />
                <JoinWithCode />
              </div>
            </BrandCard>
            <BrandCard>
              <div className="flex flex-col gap-3">
                <SectionHeader title={L10n.t("Sukurti studijos sinchronizavimą", "Set up studio sync", "Настроить синхронизацию студии")} />
                <p className="text-[13px] text-ink-secondary">
                  {L10n.t(
                    "Paprastai nereikia: įrenginys susiejamas kodu. Rankiniu būdu — sinchronizavimo API adresas ir programėlės raktas (docs/DEPLOY.md).",
                    "Usually not needed: devices are linked with a code. Manually: the sync API address and the app key (docs/DEPLOY.md).",
                    "Обычно не нужно: устройство подключается кодом. Вручную — адрес API синхронизации и ключ приложения (docs/DEPLOY.md).",
                  )}
                </p>
                {error ? <ErrorBanner message={error} /> : null}
                <Field label={L10n.t("Serverio adresas", "Server URL", "Адрес сервера")}>
                  <input className={inputClass} value={url} placeholder="https://…neon.tech" onChange={(event) => setUrl(event.target.value)} />
                </Field>
                <Field label={L10n.t("Programėlės raktas", "App key", "Ключ приложения")}>
                  <input className={inputClass} value={anonKey} placeholder="eyJhbGciOi…" onChange={(event) => setAnonKey(event.target.value)} />
                </Field>
                <Field label={L10n.t("Studijos raktas", "Studio key", "Ключ студии")}>
                  <div className="flex gap-2">
                    <input className={`${inputClass} font-mono`} value={studioKey} onChange={(event) => setStudioKey(event.target.value)} />
                    <button
                      type="button"
                      className="brand-focus flex shrink-0 items-center gap-1.5 rounded-control bg-elevated px-3 text-[13px] font-semibold text-ink"
                      onClick={() => setStudioKey(generateStudioKey())}
                    >
                      <KeyRound size={14} />
                      {L10n.t("Sugeneruoti", "Generate", "Создать")}
                    </button>
                  </div>
                </Field>
                <PrimaryButton icon={CheckCircle2} onClick={() => void connect()}>
                  {L10n.t("Įjungti sinchronizavimą", "Turn on sync", "Включить синхронизацию")}
                </PrimaryButton>
              </div>
            </BrandCard>
          </>
        ) : (
          <BrandCard>
            <p className="text-[13px] text-ink-secondary">
              {L10n.t("Sinchronizavimą įjungia studijos vadovas.", "Sync is set up by the studio manager.", "Синхронизацию настраивает руководитель студии.")}
            </p>
          </BrandCard>
        )}
      </div>
    </DetailScreen>
  );
}
