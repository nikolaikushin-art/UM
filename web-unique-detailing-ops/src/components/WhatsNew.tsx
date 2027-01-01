/**
 * "What's new" — shown once after an update, so features don't stay hidden,
 * and again from Studio. Same list as iPhone WhatsNewSheet and Android
 * WhatsNewSheet; each person sees only what their role can use.
 */
import { BarChart3, CalendarCheck, Camera, Gift, HeartHandshake, MousePointerClick, ShieldCheck, Wallet } from "lucide-react";
import type { ComponentType } from "react";

import { PrimaryButton } from "@/components/brand";
import { Sheet } from "@/components/Shell";
import { L10n } from "@/lib/domain";
import { useStore } from "@/lib/store";

export const WHATS_NEW_VERSION = "1.0.1";
/** Raised when the list gains something, so people who saw an older list see it again. */
const REVISION = `${WHATS_NEW_VERSION}#2`;
const KEY = "umw.whatsNewSeen";

export const whatsNewDue = (): boolean => {
  try {
    return localStorage.getItem(KEY) !== REVISION;
  } catch {
    return false;
  }
};

const markSeen = () => {
  try {
    localStorage.setItem(KEY, REVISION);
  } catch {
    /* private mode: show again next time, harmless */
  }
};

interface Row {
  icon: ComponentType<{ size?: number; className?: string }>;
  title: string;
  detail: string;
}

export function WhatsNewSheet({ onClose }: { onClose: () => void }) {
  const store = useStore();
  const frontDesk = store.can("orders.create");
  const rows: Row[] = [
    ...(frontDesk
      ? [
          {
            icon: CalendarCheck,
            title: L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"),
            detail: L10n.t("Klientai registruojasi patys — registracija iškart kalendoriuje. Studija → Registracija internetu.", "Clients book themselves — straight into the calendar. Studio → Online booking.", "Клиенты записываются сами — сразу в календарь. Студия → Онлайн-запись."),
          },
        ]
      : []),
    {
      icon: Camera,
      title: L10n.t("Foto ataskaita klientui", "Photo report for the client", "Фотоотчёт клиенту"),
      detail: L10n.t("Užsakyme → „Klientui“: nuotraukos prieš ir po, sertifikatas, siuntimas per WhatsApp.", "In an order → “For the client”: before/after photos, certificate, send via WhatsApp.", "В заказе → «Клиенту»: фото до и после, сертификат, отправка в WhatsApp."),
    },
    ...(frontDesk
      ? [
          {
            icon: Gift,
            title: L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"),
            detail: L10n.t("Dovanų kuponai ir vizitų abonementai su QR kodu.", "Gift cards and visit packages with a QR code.", "Подарочные сертификаты и абонементы с QR-кодом."),
          },
        ]
      : []),
    ...(store.can("clients.create")
      ? [
          {
            icon: HeartHandshake,
            title: L10n.t("Laikas sugrįžti", "Time to come back", "Пора вернуться"),
            detail: L10n.t("Klientai → kam laikas pakartoti paslaugą ar kas seniai lankėsi; kvietimas vienu paspaudimu.", "Clients → who is due for a repeat or hasn't visited for a while; invite in one tap.", "Клиенты → кому пора повторить услугу или кто давно не был; приглашение в одно касание."),
          },
        ]
      : []),
    {
      icon: ShieldCheck,
      title: L10n.t("Kliento vertė ir priežiūros planas", "Client value and care plan", "Ценность клиента и план ухода"),
      detail: L10n.t("Kliento puslapyje: vizitai, išleista suma ir kada kartoti keramiką ar PPF.", "On the client page: visits, amount spent and when ceramic or PPF is due.", "На странице клиента: визиты, потраченная сумма и когда повторить керамику или PPF."),
    },
    {
      icon: MousePointerClick,
      title: L10n.t("Greiti veiksmai", "Quick actions", "Быстрые действия"),
      detail: L10n.t("Įdiegtos programėlės ikona, „Dock“ arba užduočių juosta: šiandien, naujas užsakymas, paieška. ⌘K — paieška.", "The installed app's icon, the Dock or the taskbar: today, new order, search. ⌘K — search.", "Иконка установленного приложения, Dock или панель задач: сегодня, новый заказ, поиск. ⌘K — поиск."),
    },
    ...(store.role === "manager"
      ? [
          {
            icon: BarChart3,
            title: L10n.t("Savininko pulsas", "Owner's pulse", "Пульс владельца"),
            detail: L10n.t("Ataskaitose: pajamos, palyginimas, meistrai, grįžtantys klientai.", "In Reports: revenue, comparison, masters, returning clients.", "В отчётах: выручка, сравнение, мастера, постоянные клиенты."),
          },
          {
            icon: Wallet,
            title: L10n.t("Atlyginimai", "Pay", "Зарплаты"),
            detail: L10n.t("Ataskaitose: meistrų procentai ir bazė, suma už mėnesį, CSV buhalterei.", "In Reports: masters' percent and fixed pay, the month's total, CSV for the accountant.", "В отчётах: проценты и оклад мастеров, сумма за месяц, CSV для бухгалтера."),
          },
        ]
      : []),
  ];

  const close = () => {
    markSeen();
    onClose();
  };

  return (
    <Sheet
      title={L10n.t("Kas naujo", "What's new", "Что нового")}
      onClose={close}
      footer={
        <PrimaryButton onClick={close} className="w-full">
          {L10n.t("Tęsti", "Continue", "Продолжить")}
        </PrimaryButton>
      }
    >
      <div className="flex flex-col gap-5 py-1">
        <p className="text-[14px] text-ink-secondary">Unique Motorworks {WHATS_NEW_VERSION}</p>
        {rows.map((row) => (
          <div key={row.title} className="flex gap-4">
            <row.icon size={24} className="mt-0.5 shrink-0 text-accent" aria-hidden />
            <div className="flex min-w-0 flex-col gap-0.5">
              <span className="text-[16px] font-semibold">{row.title}</span>
              <span className="text-[14px] leading-snug text-ink-secondary">{row.detail}</span>
            </div>
          </div>
        ))}
      </div>
    </Sheet>
  );
}
