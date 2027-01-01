import {
  UMAccount, UMAppearance, UMAudit, UMCompliance, UMIntegrations, UMInventory, UMNotifications, UMPayments,
  UMPermissions, UMPrices, UMReports, UMRequests, UMRequisites, UMSecurity, UMSessions, UMStaff, UMSupport,
  UMSync, UMSystem,
} from "@/components/icons";
import {
  ChevronRight,
  Pin,
  ClipboardList,
  Languages,
  Package,
  Search,
  Sparkles,
  Trash2,
} from "lucide-react";
import { useMemo, useState } from "react";

import {
  BrandCard,
  EmptyState,
  GroupedList,
  NavRow,
  SectionHeader,
  StatBlock,
  inputClass,
} from "@/components/brand";
import { Screen } from "@/components/Shell";
import { WhatsNewSheet } from "@/components/WhatsNew";
import { type Permission, roleTitle } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

import { isErasedClient, L10n, live } from "@/lib/domain";
/** Every Studio destination the app can open. */
export type StudioRoute =
  | "inventory"
  | "zones"
  | "offers"
  | "online"
  | "gifts"
  | "requisites"
  | "prices"
  | "reports"
  | "security"
  | "audit"
  | "compliance"
  | "requests"
  | "staff"
  | "appearance"
  | "notifications"
  | "sessions"
  | "permissions"
  | "payments"
  | "integrations"
  | "system"
  | "support"
  | "account"
  | "sync";

interface StudioSection {
  id: StudioRoute;
  title: string;
  detail: string;
  icon: typeof Package;
  tint: "accent" | "success" | "warning" | "info" | "neutral";
  group: "workspace" | "people" | "finance" | "privacy" | "security" | "system";
  permission?: Permission;
}

/**
 * One catalogue feeds the home screen, the search and the pinned list, filtered
 * once by permission — a section can never appear in one place and be missing
 * from another.
 */
const catalog: StudioSection[] = live(() => ([
  { id: "inventory", title: L10n.t("Sandėlis", "Stock", "Склад"), detail: L10n.t("Medžiagos, nurašymai, judėjimas", "Materials, write-offs, movement", "Материалы, списания, движение"), icon: UMInventory, tint: "info", group: "workspace", permission: "inventory.read" },
  { id: "zones", title: L10n.t("Zonos ir boksai", "Zones and bays", "Зоны и боксы"), detail: L10n.t("Plovykla, Detailingas, Klijavimas ir jų boksai", "Wash, detailing, wrapping and their bays", "Мойка, детейлинг, оклейка и их боксы"), icon: UMRequisites, tint: "warning", group: "workspace", permission: "orders.read" },
  { id: "offers", title: L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"), detail: L10n.t("Akcijos, kodai, nuolaidos nuolatiniams klientams", "Promotions, codes, loyalty discounts", "Акции, коды, скидки постоянным клиентам"), icon: UMPrices, tint: "success", group: "workspace", permission: "prices.read" },
  { id: "online", title: L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"), detail: L10n.t("Nuoroda, QR, studijos puslapis, užklausos", "Link, QR, studio page, requests", "Ссылка, QR, страница студии, заявки"), icon: UMSync, tint: "success", group: "workspace", permission: "orders.read" },
  { id: "gifts", title: L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"), detail: L10n.t("Dovanų kuponai, vizitų abonementai", "Gift cards, prepaid visit packages", "Подарочные сертификаты, абонементы на визиты"), icon: UMPayments, tint: "accent", group: "finance", permission: "payments.create" },
  { id: "prices", title: L10n.t("Paslaugų kainoraštis", "Service prices", "Прайс услуг"), detail: L10n.t("Kainos, trukmė, kontroliniai sąrašai", "Prices, duration, checklists", "Цены, длительность, чек-листы"), icon: UMPrices, tint: "accent", group: "workspace", permission: "prices.read" },
  { id: "requisites", title: L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии"), detail: L10n.t("Pavadinimas, juridinis asmuo, kontaktai dokumentuose", "Name, legal entity, document contacts", "Название, юрлицо, контакты в документах"), icon: UMRequisites, tint: "neutral", group: "workspace", permission: "staff.manage" },
  { id: "sync", title: L10n.t("Sinchronizavimas", "Sync between devices", "Синхронизация"), detail: L10n.t("iPhone, Android ir kompiuteriai kartu", "iPhone, Android and computers together", "iPhone, Android и компьютеры вместе"), icon: UMSync, tint: "info", group: "workspace" },
  { id: "appearance", title: L10n.t("Išvaizda", "Appearance", "Оформление"), detail: L10n.t("Tema, kalba, prieinamumas", "Theme, language, accessibility", "Тема, язык, доступность"), icon: UMAppearance, tint: "neutral", group: "workspace" },
  { id: "staff", title: L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"), detail: L10n.t("Paskyros, rolės, slaptažodžiai", "Accounts, roles, passwords", "Учётные записи, роли, пароли"), icon: UMStaff, tint: "accent", group: "people", permission: "staff.manage" },
  { id: "permissions", title: L10n.t("Rolių teisės", "Role permissions", "Права ролей"), detail: L10n.t("Matrica: kas ką gali", "Matrix: who may do what", "Матрица: кто что может"), icon: UMPermissions, tint: "neutral", group: "people", permission: "staff.manage" },
  { id: "account", title: L10n.t("Paskyra", "Account", "Аккаунт"), detail: L10n.t("Profilis, slaptažodžio keitimas, atsijungimas", "Profile, password, sign out", "Профиль, смена пароля, выход"), icon: UMAccount, tint: "neutral", group: "people" },
  { id: "reports", title: L10n.t("Ataskaitos", "Reports", "Отчёты"), detail: L10n.t("Pajamos, skolos, našumas", "Revenue, debts, output", "Выручка, долги, выработка"), icon: UMReports, tint: "success", group: "finance", permission: "reports.read" },
  { id: "payments", title: L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты"), detail: L10n.t("Pajamos, grąžinimai, sąskaitos", "Income, refunds, invoices", "Приход, возвраты, счета"), icon: UMPayments, tint: "success", group: "finance", permission: "payments.read" },
  { id: "compliance", title: L10n.t("Atitiktis", "Compliance", "Соответствие"), detail: L10n.t("Pasirengimas pagal BDAR", "GDPR readiness", "Готовность по GDPR"), icon: UMCompliance, tint: "info", group: "privacy", permission: "compliance.read" },
  { id: "requests", title: L10n.t("Duomenų prašymai", "Data requests", "Обращения по данным"), detail: L10n.t("Eksportas, taisymas, ištrynimas", "Export, correction, deletion", "Выгрузка, исправление, удаление"), icon: UMRequests, tint: "warning", group: "privacy", permission: "datarequests.manage" },
  { id: "security", title: L10n.t("Saugumo centras", "Security centre", "Центр безопасности"), detail: L10n.t("Užraktas, sutikimai, duomenys", "Lock, consents, data", "Блокировка, согласия, данные"), icon: UMSecurity, tint: "accent", group: "security" },
  { id: "sessions", title: L10n.t("Aktyvios sesijos", "Active sessions", "Активные сессии"), detail: L10n.t("Įrenginiai ir prisijungimai", "Devices and sign-ins", "Устройства и входы"), icon: UMSessions, tint: "neutral", group: "security" },
  { id: "notifications", title: L10n.t("Pranešimai", "Notifications", "Уведомления"), detail: L10n.t("Kategorijos ir pristatymo būdas", "Categories and delivery", "Категории и способ доставки"), icon: UMNotifications, tint: "neutral", group: "security" },
  { id: "audit", title: L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"), detail: L10n.t("Kas, ką ir kada padarė", "Who did what, and when", "Кто, что и когда сделал"), icon: UMAudit, tint: "warning", group: "security", permission: "audit.read" },
  { id: "integrations", title: L10n.t("Integracijos", "Integrations", "Интеграции"), detail: L10n.t("Mokėjimai, SMS, paštas, pranešimai", "Payments, SMS, mail, alerts", "Оплаты, SMS, почта, уведомления"), icon: UMIntegrations, tint: "neutral", group: "system" },
  { id: "system", title: L10n.t("Sistemos būklė", "System health", "Состояние системы"), detail: L10n.t("Komponentai, diagnostika, versija", "Components, diagnostics, version", "Компоненты, диагностика, версия"), icon: UMSystem, tint: "neutral", group: "system" },
  { id: "support", title: L10n.t("Pagalba", "Support", "Поддержка"), detail: L10n.t("Dokumentai, pagalba, apie programėlę", "Documents, help, about", "Документы, помощь, о приложении"), icon: UMSupport, tint: "neutral", group: "system" },
]));

const groupTitle: Record<StudioSection["group"], string> = live(() => ({
  workspace: L10n.t("Studija", "Workspace", "Студия"),
  people: L10n.t("Komanda ir prieiga", "Team & access", "Команда и доступ"),
  finance: L10n.t("Finansai", "Finance", "Финансы"),
  privacy: L10n.t("Privatumas", "Privacy", "Приватность"),
  security: L10n.t("Saugumas", "Security", "Безопасность"),
  system: L10n.t("Sistema", "System", "Система"),
}));

/**
 * Studio — a control centre, not a list of settings. Answers three questions in
 * order: what is happening, what needs attention, what can safely be changed.
 * Drawn in the iPhone Settings idiom so nobody has to learn the screen.
 */
/** The first section the signed-in role may open — what the desktop Studio shows by default. */
export const firstStudioRoute = (can: (permission: Permission) => boolean): StudioRoute =>
  catalog.find((section) => !section.permission || can(section.permission))?.id ?? "account";

export function Studio({ onOpen, selected }: { onOpen: (route: StudioRoute) => void; selected?: StudioRoute | null }) {
  const store = useStore();
  const [query, setQuery] = useState("");
  const [showsWhatsNew, setShowsWhatsNew] = useState(false);

  const available = useMemo(
    () => catalog.filter((section) => !section.permission || store.can(section.permission)),
    [store],
  );

  const results = useMemo(() => {
    const needle = query.trim().toLowerCase();
    if (needle.length < 2) return null;
    return available.filter(
      (section) =>
        section.title.toLowerCase().includes(needle) ||
        section.detail.toLowerCase().includes(needle),
    );
  }, [available, query]);

  // Attention is derived from real data. A section that has nothing to report
  // is absent, not empty — which is how Settings itself behaves.
  const attention = useMemo(() => {
    const items: { id: string; title: string; detail: string; route: StudioRoute }[] = [];
    if (store.lowStockItems.length > 0 && store.can("inventory.read")) {
      items.push({
        id: "stock",
        title: L10n.t("Medžiagos baigiasi", "Materials running out", "Материалы заканчиваются"),
        detail: L10n.t(`Pozicijų žemiau minimumo: ${store.lowStockItems.length}`, `${store.lowStockItems.length} items below minimum`, `${store.lowStockItems.length} позиц. ниже минимума`),
        route: "inventory",
      });
    }
    if (store.debtJobs.length > 0 && store.can("payments.read")) {
      items.push({
        id: "debt",
        title: L10n.t("Neapmokėti užsakymai", "Unpaid orders", "Неоплаченные заказы"),
        detail: L10n.t(`${store.debtJobs.length} už ${fmt.money(store.totalDebt)}`, `${store.debtJobs.length} worth ${fmt.money(store.totalDebt)}`, `${store.debtJobs.length} на ${fmt.money(store.totalDebt)}`),
        route: "reports",
      });
    }
    const overdue = store.dataRequests.filter(
      (request) => request.closedAt == null && Date.parse(request.dueAt) < Date.now(),
    );
    if (overdue.length > 0 && store.can("datarequests.manage")) {
      items.push({
        id: "requests",
        title: L10n.t("Pavėluoti prašymai", "Overdue requests", "Просроченные обращения"),
        detail: L10n.t(`Laukia atsakymo: ${overdue.length}`, `${overdue.length} need an answer`, `${overdue.length} требуют ответа`),
        route: "requests",
      });
    }
    return items;
  }, [store]);

  const pinned = available.filter((section) => store.isStudioPinned(section.id));

  return (
    <Screen title={L10n.t("Studija", "Studio", "Студия")} measure="max-w-[820px]">
      <div className="flex flex-col gap-4">
        <div className="relative">
          <Search
            size={16}
            className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-ink-tertiary"
          />
          <input
            className={`${inputClass} pl-9`}
            placeholder={L10n.t("Paieška skiltyse", "Search sections", "Поиск по разделам")}
            value={query}
            onChange={(event) => setQuery(event.target.value)}
          />
        </div>

        {results ? (
          results.length === 0 ? (
            <BrandCard>
              <EmptyState
                icon={Search}
                title={L10n.t("Nieko nerasta", "Nothing found", "Ничего не найдено")}
                message={L10n.t("Pabandykite kitą žodį — pavyzdžiui, „sandėlis“ arba „žurnalas“.", "Try another word — for example “inventory” or “journal”.", "Попробуйте другое слово — например «склад» или «журнал».")}
              />
            </BrandCard>
          ) : (
            <GroupedList title={L10n.t("Rezultatai", "Results", "Результаты")}>
              {results.map((section) => (
                <NavRow
                  key={section.id}
                  icon={section.icon}
                  tint={section.tint}
                  title={section.title}
                  detail={section.detail}
                  onClick={() => onOpen(section.id)}
                />
              ))}
            </GroupedList>
          )
        ) : (
          <>
            {/* Command header */}
            <BrandCard>
              <div className="flex items-center gap-3">
                <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-full bg-elevated text-[15px] font-bold">
                  {store.account?.initials ?? "—"}
                </span>
                <div className="flex min-w-0 flex-1 flex-col">
                  <span className="truncate text-[17px] font-bold leading-tight">
                    {store.account?.fullName ?? L10n.t("Studija", "Studio", "Студия")}
                  </span>
                  <span className="truncate text-[13px] text-ink-secondary">
                    {roleTitle(store.role)} · {store.studioProfile.name}
                  </span>
                </div>
                <button
                  type="button"
                  onClick={() => setShowsWhatsNew(true)}
                  className="brand-pressable brand-focus flex min-h-[36px] shrink-0 items-center gap-1.5 rounded-full bg-elevated px-3 text-[13px] font-semibold"
                >
                  <Sparkles size={14} className="text-accent" aria-hidden />
                  {L10n.t("Kas naujo", "What's new", "Что нового")}
                </button>
              </div>
            </BrandCard>
            {showsWhatsNew ? <WhatsNewSheet onClose={() => setShowsWhatsNew(false)} /> : null}

            {attention.length > 0 ? (
              <div className="flex flex-col gap-2">
                <SectionHeader title={L10n.t("Reikia dėmesio", "Attention required", "Требует внимания")} />
                <div className="flex flex-col gap-2">
                  {attention.map((item) => (
                    <button
                      key={item.id}
                      type="button"
                      onClick={() => onOpen(item.route)}
                      className="brand-pressable w-full min-w-0 text-left"
                    >
                      <BrandCard className="border-warning/35">
                        <div className="flex items-center gap-3">
                          <span className="h-2 w-2 shrink-0 rounded-full bg-warning" />
                          <div className="flex min-w-0 flex-1 flex-col">
                            <span className="truncate text-[14px] font-semibold">
                              {item.title}
                            </span>
                            <span className="truncate text-[12px] text-ink-secondary">
                              {item.detail}
                            </span>
                          </div>
                        </div>
                      </BrandCard>
                    </button>
                  ))}
                </div>
              </div>
            ) : null}

            {pinned.length > 0 ? (
              <GroupedList title={L10n.t("Prisegta", "Pinned", "Закреплено")}>
                {pinned.map((section) => (
                  <NavRow
                    key={section.id}
                    icon={section.icon}
                    tint={section.tint}
                    title={section.title}
                    detail={section.detail}
                    onClick={() => onOpen(section.id)}
                    active={selected === section.id}
                    accessory={<PinToggle id={section.id} />}
                  />
                ))}
              </GroupedList>
            ) : null}

            {(["workspace", "people", "finance", "privacy", "security", "system"] as const).map((group) => {
              const sections = available.filter((section) => section.group === group);
              if (sections.length === 0) return null;
              return (
                <GroupedList key={group} title={groupTitle[group]}>
                  {sections.map((section) => (
                    <NavRow
                      key={section.id}
                      icon={section.icon}
                      tint={section.tint}
                      title={section.title}
                      detail={section.detail}
                      onClick={() => onOpen(section.id)}
                      active={selected === section.id}
                      accessory={<PinToggle id={section.id} />}
                    />
                  ))}
                </GroupedList>
              );
            })}

            {/* Studio in numbers — a missing value reads «—», never a fabricated
                number. */}
            <BrandCard>
              <div className="flex flex-col gap-3">
                <SectionHeader title={L10n.t("Studija skaičiais", "Studio in numbers", "Студия в цифрах")} />
                <div className="flex gap-3">
                  <StatBlock caption={L10n.t("Iš viso užsakymų", "Orders total", "Заказов всего")} value={`${store.jobs.length}`} />
                  <StatBlock caption={L10n.t("Klientų", "Clients", "Клиентов")} value={`${store.customers.filter((customer) => !isErasedClient(customer)).length}`} />
                  <StatBlock
                    caption={L10n.t("Pozicijų sandėlyje", "Stock positions", "Позиций на складе")}
                    value={`${store.inventory.length}`}
                  />
                </div>
                <div className="flex gap-3 border-t border-divider pt-3">
                  <StatBlock
                    caption={L10n.t("Vidutinis darbas", "Average job", "Средняя работа")}
                    value={
                      store.averageJobSeconds > 0
                        ? fmt.duration(store.averageJobSeconds)
                        : "—"
                    }
                  />
                  <StatBlock
                    caption={L10n.t("Įrašų žurnale", "Journal records", "Записей в журнале")}
                    value={store.auditEvents.length > 0 ? `${store.auditEvents.length}` : "—"}
                  />
                </div>
              </div>
            </BrandCard>

            {store.can("data.purge") ? (
              <GroupedList footer={L10n.t("Ištrina užsakymus, klientus ir sandėlį. Veiksmų žurnalas išsaugomas — studija privalo jį saugoti.", "Deletes orders, clients and stock. The audit journal is kept — the studio is required to keep it.", "Удаляет заказы, клиентов и склад. Журнал действий сохраняется — студия обязана его хранить.")}>
                <NavRow
                  icon={Trash2}
                  tint="accent"
                  title={L10n.t("Išvalyti studijos duomenis", "Clear studio data", "Очистить данные студии")}
                  onClick={() => {
                    if (
                      window.confirm(
                        L10n.t("Ištrinti visus užsakymus, klientus ir sandėlio judėjimus? Veiksmas negrįžtamas.", "Delete all orders, clients and stock movements? This cannot be undone.", "Удалить все заказы, клиентов и движения склада? Действие необратимо."),
                      )
                    ) {
                      store.purgeAllData();
                    }
                  }}
                />
              </GroupedList>
            ) : null}
          </>
        )}
      </div>
    </Screen>
  );
}

export { ClipboardList, Languages };

/** Pin a section to the top of Studio (same as the iPhone long-press and Android pin). */
function PinToggle({ id }: { id: string }) {
  const store = useStore();
  const isPinned = store.isStudioPinned(id);
  const label = isPinned ? L10n.t("Atsegti", "Unpin", "Открепить") : L10n.t("Prisegti viršuje", "Pin to top", "Закрепить наверху");
  return (
    <button
      type="button"
      aria-label={label}
      aria-pressed={isPinned}
      title={label}
      onClick={() => store.toggleStudioPin(id)}
      className={`brand-focus flex h-8 w-8 items-center justify-center rounded-full hover:bg-elevated ${isPinned ? "text-accent" : "text-ink-tertiary opacity-50 hover:opacity-100"}`}
    >
      <Pin size={14} fill={isPinned ? "currentColor" : "none"} />
    </button>
  );
}
