import {
  CircleUserRound,
  Clock,
  KeyRound,
  LogOut,
  Plus,
  ShieldCheck,
  UserMinus,
  Users,
} from "lucide-react";
import { useMemo, useState } from "react";

import {
  BrandCard,
  EmptyState,
  Field,
  GroupedList,
  InfoRow,
  NavRow,
  PrimaryButton,
  RingGauge,
  SecondaryButton,
  SectionHeader,
  StatBlock,
  inputClass,
} from "@/components/brand";
import { DetailScreen, Screen, Sheet } from "@/components/Shell";
import { roleSortOrder, roleSubtitle, roleTitle, type StaffRole } from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

import { L10n } from "@/lib/domain";
/**
 * Team — today's attendance and each person's hours. The signed-in person
 * also gets the shift clock and the account block; managers get one more row
 * at the bottom: «Staff and access».
 */
export function Team({
  onOpenStaff,
  onOpenStaffManagement,
}: {
  onOpenStaff: (id: string) => void;
  onOpenStaffManagement: () => void;
}) {
  const store = useStore();
  const active = useMemo(
    () =>
      store.staff
        .filter((member) => member.isActive)
        .sort((a, b) => roleSortOrder(a.role) - roleSortOrder(b.role)),
    [store.staff],
  );

  const onShift = active.filter(
    // Counted from the moment someone clocks in, not after their first minute.
    (member) => store.shiftSecondsFor(member.id, "day") > 0 || store.shifts.some((shift) => shift.staffID === member.id && !shift.end),
  ).length;

  return (
    <Screen title={L10n.t("Komanda", "Team", "Команда")} wide>
      <div className="flex flex-col gap-3">
        <BrandCard>
          <div className="flex gap-3">
            <StatBlock caption={L10n.t("Iš viso studijoje", "Total in studio", "Всего в студии")} value={`${active.length}`} />
            <StatBlock caption={L10n.t("Pažymėjo šiandien", "Clocked in today", "Отметились сегодня")} value={`${onShift}`} tone="success" />
            <StatBlock
              caption={L10n.t("Baigta automobilių", "Cars completed", "Завершено машин")}
              value={`${store.completedToday.length}`}
            />
          </div>
        </BrandCard>

        <SectionHeader title={L10n.t("Darbuotojai", "Staff", "Сотрудники")} trailing={`${active.length}`} />

        {active.length === 0 ? (
          <BrandCard>
            <EmptyState
              icon={Users}
              title={L10n.t("Darbuotojų nėra", "No staff", "Сотрудников нет")}
              message={L10n.t("Pridėkite žmones skiltyje „Darbuotojai ir prieiga“.", "Add people under “Staff and access”.", "Добавьте людей в разделе «Сотрудники и доступ».")}
            />
          </BrandCard>
        ) : (
          <div className="grid grid-cols-1 gap-2 lg:grid-cols-2">
            {active.map((member) => {
              const seconds = store.shiftSecondsFor(member.id, "day");
              const isWorking = store.shifts.some(
                (shift) => shift.staffID === member.id && shift.end == null,
              );
              return (
                <button
                  key={member.id}
                  type="button"
                  onClick={() => onOpenStaff(member.id)}
                  className="brand-pressable w-full min-w-0 text-left"
                >
                  <BrandCard>
                    <div className="flex items-center gap-3">
                      <span className="relative flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-elevated text-[14px] font-bold">
                        {member.initials}
                        {isWorking ? (
                          <span className="absolute -bottom-0.5 -right-0.5 h-3 w-3 rounded-full border-2 border-surface bg-success" />
                        ) : null}
                      </span>
                      <div className="flex min-w-0 flex-1 flex-col">
                        <span className="truncate text-[15px] font-semibold">
                          {member.fullName}
                        </span>
                        <span className="truncate text-[12px] text-ink-secondary">
                          {roleTitle(member.role)}
                          {member.id === store.account?.id ? L10n.t(" · jūs", " · you", " · вы") : ""}
                        </span>
                      </div>
                      <div className="flex shrink-0 flex-col items-end">
                        <span className="tnum text-[14px] font-semibold">
                          {seconds >= 60 ? fmt.duration(seconds) : isWorking ? L10n.t("ką tik pradėjo", "just started", "только начал(а)") : "—"}
                        </span>
                        <span className="text-[11px] text-ink-tertiary">
                          {isWorking ? L10n.t("pamainoje", "on shift", "на смене") : L10n.t("ne pamainoje", "off shift", "не на смене")}
                        </span>
                      </div>
                    </div>
                  </BrandCard>
                </button>
              );
            })}
          </div>
        )}

        {store.can("staff.manage") ? (
          <GroupedList>
            <NavRow
              icon={ShieldCheck}
              title={L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ")}
              detail={L10n.t("Rolės, pradiniai slaptažodžiai, prieigos uždarymas", "Roles, starting passwords, closing access", "Роли, стартовые пароли, закрытие доступа")}
              onClick={onOpenStaffManagement}
            />
          </GroupedList>
        ) : null}
      </div>
    </Screen>
  );
}

/* -------------------------------------------------------------------------- */
/* Staff detail                                                               */
/* -------------------------------------------------------------------------- */

export function StaffDetail({
  staffID,
  onBack,
}: {
  staffID: string;
  onBack: () => void;
}) {
  const store = useStore();
  const member = store.staff.find((entry) => entry.id === staffID);
  const [isChangingPassword, setChangingPassword] = useState(false);

  if (!member) {
    return (
      <DetailScreen title={L10n.t("Darbuotojas", "Staff member", "Сотрудник")} onBack={onBack}>
        <BrandCard>
          <EmptyState
            icon={CircleUserRound}
            title={L10n.t("Darbuotojas nerastas", "Staff member not found", "Сотрудник не найден")}
            message={L10n.t("Galbūt prieiga buvo uždaryta.", "Access may have been closed.", "Возможно, доступ был закрыт.")}
          />
        </BrandCard>
      </DetailScreen>
    );
  }

  const isSelf = member.id === store.account?.id;
  const completed = store.completedTodayFor(member.fullName);
  const target = Math.max(member.dailyTarget, 1);

  return (
    <>
      <DetailScreen
        title={member.fullName}
        subtitle={roleTitle(member.role)}
        onBack={onBack}
      >
        <div className="flex flex-col gap-3">
          <BrandCard>
            <div className="flex items-center gap-4">
              <RingGauge
                progress={completed.length / target}
                value={`${completed.length}`}
                caption={L10n.t(`iš ${target}`, `of ${target}`, `из ${target}`)}
              />
              <div className="flex min-w-0 flex-1 flex-col gap-1">
                <span className="text-[17px] font-bold">{member.fullName}</span>
                <span className="text-[13px] text-ink-secondary">
                  {roleSubtitle(member.role)}
                </span>
                <span className="truncate text-[12px] text-ink-tertiary">
                  {member.email}
                </span>
              </div>
            </div>
          </BrandCard>

          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Valandos", "Hours", "Часы")} />
              <div className="flex gap-3">
                <StatBlock
                  caption={L10n.t("Per dieną", "Today", "За день")}
                  value={fmt.duration(store.shiftSecondsFor(member.id, "day"))}
                />
                <StatBlock
                  caption={L10n.t("Per savaitę", "This week", "За неделю")}
                  value={fmt.duration(store.shiftSecondsFor(member.id, "week"))}
                />
                <StatBlock
                  caption={L10n.t("Per mėnesį", "This month", "За месяц")}
                  value={fmt.duration(store.shiftSecondsFor(member.id, "month"))}
                />
              </div>
            </div>
          </BrandCard>

          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Našumas", "Output", "Выработка")} trailing={L10n.t(`Šiandien: ${completed.length}`, `${completed.length} today`, `${completed.length} сегодня`)} />
              {completed.length === 0 ? (
                <p className="text-[13px] text-ink-secondary">
                  {L10n.t("Šiandien baigtų automobilių nėra.", "No cars completed today.", "Сегодня завершённых машин нет.")}
                </p>
              ) : (
                <div className="flex flex-col divide-y divide-divider">
                  {completed.map((job) => (
                    <div key={job.id} className="flex items-center gap-3 py-2">
                      <span className="min-w-0 flex-1 truncate text-[14px]">
                        {job.vehicle} · {job.service}
                      </span>
                      <span className="tnum shrink-0 text-[12px] text-ink-secondary">
                        {job.completedAt ? fmt.time(job.completedAt) : "—"}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </BrandCard>

          {isSelf ? (
            <>
              <BrandCard>
                <div className="flex flex-col gap-3">
                  <SectionHeader title={L10n.t("Pamaina", "Shift", "Смена")} />
                  <div className="flex items-center gap-3">
                    <div className="flex min-w-0 flex-1 flex-col">
                      <span className="text-[12px] text-ink-secondary">
                        {store.isOnShift ? L10n.t("Pamaina vyksta", "Shift in progress", "Смена идёт") : L10n.t("Pamaina nepradėta", "Shift not started", "Смена не начата")}
                      </span>
                      <span className="tnum text-[24px] font-bold leading-none">
                        {fmt.clock(store.shiftSeconds)}
                      </span>
                    </div>
                    <SecondaryButton
                      icon={Clock}
                      onClick={store.isOnShift ? store.endShift : store.startShift}
                    >
                      {store.isOnShift ? L10n.t("Baigti", "End", "Завершить") : L10n.t("Pradėti", "Start", "Начать")}
                    </SecondaryButton>
                  </div>
                </div>
              </BrandCard>

              <GroupedList title={L10n.t("Paskyra", "Account", "Аккаунт")}>
                <NavRow icon={CircleUserRound} title={L10n.t("El. paštas", "Email", "Почта")} value={member.email} />
                <NavRow icon={ShieldCheck} title={L10n.t("Rolė", "Role", "Роль")} value={roleTitle(member.role)} />
                <NavRow
                  icon={KeyRound}
                  title={L10n.t("Keisti slaptažodį", "Change password", "Сменить пароль")}
                  onClick={() => setChangingPassword(true)}
                />
                <NavRow
                  icon={LogOut}
                  title={L10n.t("Atsijungti nuo paskyros", "Sign out of the account", "Выйти из аккаунта")}
                  tint="accent"
                  onClick={store.signOut}
                />
              </GroupedList>
            </>
          ) : null}
        </div>
      </DetailScreen>

      {isChangingPassword ? (
        <ChangePasswordSheet onClose={() => setChangingPassword(false)} />
      ) : null}
    </>
  );
}

export function ChangePasswordSheet({ onClose }: { onClose: () => void }) {
  const store = useStore();
  const [current, setCurrent] = useState("");
  const [next, setNext] = useState("");
  const [repeat, setRepeat] = useState("");
  const [error, setError] = useState<string | null>(null);

  return (
    <Sheet title={L10n.t("Slaptažodžio keitimas", "Change password", "Смена пароля")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        {error ? (
          <p className="rounded-control border border-accent/35 bg-accent/10 p-3 text-[13px] font-medium text-accent">
            {error}
          </p>
        ) : null}
        <Field label={L10n.t("Dabartinis slaptažodis", "Current password", "Текущий пароль")}>
          <input
            type="password"
            className={inputClass}
            value={current}
            onChange={(event) => setCurrent(event.target.value)}
          />
        </Field>
        <Field label={L10n.t("Naujas slaptažodis", "New password", "Новый пароль")} hint={L10n.t("Mažiausiai 8 simboliai.", "At least 8 characters.", "Минимум 8 символов.")}>
          <input
            type="password"
            className={inputClass}
            value={next}
            onChange={(event) => setNext(event.target.value)}
          />
        </Field>
        <Field label={L10n.t("Pakartokite slaptažodį", "Repeat password", "Повторите пароль")}>
          <input
            type="password"
            className={inputClass}
            value={repeat}
            onChange={(event) => setRepeat(event.target.value)}
          />
        </Field>
        <PrimaryButton
          disabled={next.length < 8 || next !== repeat || !current}
          onClick={async () => {
            try {
              await store.changePassword(current, next);
              onClose();
            } catch (cause) {
              setError(cause instanceof Error ? cause.message : L10n.t("Nepavyko.", "Failed.", "Не удалось."));
            }
          }}
        >
          {L10n.t("Išsaugoti", "Save", "Сохранить")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/* -------------------------------------------------------------------------- */
/* Staff management (manager only)                                            */
/* -------------------------------------------------------------------------- */

/**
 * Who works here. A manager sets only a starting password and never learns the
 * one the person ends up using; people who left keep a dimmed section of
 * their own.
 */
export function StaffManagement({ onBack }: { onBack: () => void }) {
  const store = useStore();
  const [isAdding, setAdding] = useState(false);
  const [reissueFor, setReissueFor] = useState<string | null>(null);
  const [closing, setClosing] = useState<string | null>(null);

  const active = store.staff
    .filter((member) => member.isActive)
    .sort((a, b) => roleSortOrder(a.role) - roleSortOrder(b.role));
  const former = store.staff.filter((member) => !member.isActive);

  return (
    <>
      <DetailScreen
        title={L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ")}
        onBack={onBack}
        actionBar={
          <PrimaryButton icon={Plus} onClick={() => setAdding(true)}>
            {L10n.t("Pridėti darbuotoją", "Add staff member", "Добавить сотрудника")}
          </PrimaryButton>
        }
      >
        <div className="flex flex-col gap-4">
          <GroupedList title={L10n.t("Dirba dabar", "Working now", "Работают сейчас")}>
            {active.map((member) => (
              <div key={member.id} className="flex flex-col">
                <div className="flex min-h-[44px] items-center gap-3 px-4 py-2.5">
                  <span className="flex h-[30px] w-[30px] shrink-0 items-center justify-center rounded-full bg-elevated text-[11px] font-bold">
                    {member.initials}
                  </span>
                  <div className="flex min-w-0 flex-1 flex-col">
                    <span className="truncate text-[15px] font-medium">
                      {member.fullName}
                    </span>
                    <span className="truncate text-[12px] text-ink-secondary">
                      {member.email}
                    </span>
                  </div>
                  <select
                    value={member.role}
                    onChange={(event) =>
                      store.updateStaffRole(member.id, event.target.value as StaffRole)
                    }
                    disabled={member.id === store.account?.id}
                    className="min-h-[36px] shrink-0 rounded-[9px] border border-divider bg-canvas px-2 text-[12px] font-semibold disabled:opacity-50"
                  >
                    <option value="master">{L10n.t("Meistras", "Technician", "Мастер")}</option>
                    <option value="reception">{L10n.t("Administratorius", "Front desk", "Приёмка")}</option>
                    <option value="manager">{L10n.t("Vadovas", "Manager", "Руководитель")}</option>
                  </select>
                </div>
                <div className="flex gap-2 px-4 pb-2.5">
                  <button
                    type="button"
                    onClick={() => setReissueFor(member.id)}
                    className="brand-pressable flex min-h-[36px] items-center gap-1.5 rounded-[9px] border border-divider px-2.5 text-[12px] font-semibold text-ink-secondary"
                  >
                    <KeyRound size={13} />
                    {L10n.t("Naujas slaptažodis", "New password", "Новый пароль")}
                  </button>
                  {member.id !== store.account?.id ? (
                    closing === member.id ? (
                      <>
                        <button
                          type="button"
                          onClick={() => {
                            store.deactivateStaff(member.id);
                            setClosing(null);
                          }}
                          className="brand-pressable flex min-h-[36px] items-center gap-1.5 rounded-[9px] bg-fill-accent px-2.5 text-[12px] font-semibold text-white"
                        >
                          <UserMinus size={13} />
                          {L10n.t(`Uždaryti ${member.fullName.split(" ")[0]} prieigą`, `Close ${member.fullName.split(" ")[0]}'s access`, `Закрыть доступ: ${member.fullName.split(" ")[0]}`)}
                        </button>
                        <button
                          type="button"
                          onClick={() => setClosing(null)}
                          className="brand-pressable min-h-[36px] rounded-[9px] border border-divider px-2.5 text-[12px] font-semibold text-ink-secondary"
                        >
                          {L10n.t("Atšaukti", "Cancel", "Отмена")}
                        </button>
                      </>
                    ) : (
                      <button
                        type="button"
                        onClick={() => setClosing(member.id)}
                        className="brand-pressable flex min-h-[36px] items-center gap-1.5 rounded-[9px] border border-accent/30 px-2.5 text-[12px] font-semibold text-accent"
                      >
                        <UserMinus size={13} />
                        {L10n.t("Uždaryti prieigą", "Close access", "Закрыть доступ")}
                      </button>
                    )
                  ) : null}
                </div>
              </div>
            ))}
          </GroupedList>

          {former.length > 0 ? (
            <div className="opacity-55">
              <GroupedList title={L10n.t("Nebedirba", "No longer working", "Больше не работают")}>
                {former.map((member) => (
                  <NavRow
                    key={member.id}
                    icon={UserMinus}
                    tint="neutral"
                    title={member.fullName}
                    detail={member.email}
                  />
                ))}
              </GroupedList>
            </div>
          ) : null}

          <BrandCard>
            <p className="text-[13px] leading-relaxed text-ink-secondary">
              {L10n.t("Vadovas nustato tik pradinį slaptažodį. Pirmą kartą prisijungęs darbuotojas privalo pakeisti jį savuoju — šio slaptažodžio nežino ir negali sužinoti niekas, įskaitant vadovą. Pamiršto slaptažodžio neatkuriame — išduodame naują.", "The manager only sets a starting password. At first sign-in the staff member must replace it with their own — nobody knows or can learn it, including the manager. A forgotten password is not recovered — a new one is issued.", "Руководитель задаёт только стартовый пароль. При первом входе сотрудник обязан заменить его на свой — этот пароль не знает и не может узнать никто, включая руководителя. Забытый пароль не восстанавливают, а выдают заново.")}
            </p>
          </BrandCard>
        </div>
      </DetailScreen>

      {isAdding ? <AddStaffSheet onClose={() => setAdding(false)} /> : null}
      {reissueFor ? (
        <ReissuePasswordSheet staffID={reissueFor} onClose={() => setReissueFor(null)} />
      ) : null}
    </>
  );
}

function AddStaffSheet({ onClose }: { onClose: () => void }) {
  const store = useStore();
  const [fullName, setName] = useState("");
  const [email, setEmail] = useState("");
  const [role, setRole] = useState<StaffRole>("master");
  const [password, setPassword] = useState("");

  const submit = async () => {
    const initials = fullName
      .split(" ")
      .slice(0, 2)
      .map((part) => part.charAt(0))
      .join("")
      .toUpperCase();
    await store.addStaff(
      {
        id: crypto.randomUUID(),
        fullName: fullName.trim(),
        email: email.trim().toLowerCase(),
        role,
        initials,
        dailyTarget: 6,
        isActive: true,
        createdAt: new Date().toISOString(),
      },
      password,
    );
    onClose();
  };

  return (
    <Sheet title={L10n.t("Naujas darbuotojas", "New staff member", "Новый сотрудник")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label={L10n.t("Vardas ir pavardė", "Full name", "Имя и фамилия")}>
          <input
            className={inputClass}
            value={fullName}
            onChange={(event) => setName(event.target.value)}
            placeholder={"Tomas Kazlauskas"}
          />
        </Field>
        <Field label={L10n.t("Darbo el. paštas", "Work e-mail", "Рабочая почта")}>
          <input
            type="email"
            className={inputClass}
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            placeholder="name@uniquemotorworks.lt"
          />
        </Field>
        <Field label={L10n.t("Rolė", "Role", "Роль")} hint={roleSubtitle(role)}>
          <select
            className={inputClass}
            value={role}
            onChange={(event) => setRole(event.target.value as StaffRole)}
          >
            <option value="master">{L10n.t("Meistras", "Technician", "Мастер")}</option>
            <option value="reception">{L10n.t("Administratorius", "Front desk", "Приёмка")}</option>
            <option value="manager">{L10n.t("Vadovas", "Manager", "Руководитель")}</option>
          </select>
        </Field>
        <Field
          label={L10n.t("Pradinis slaptažodis", "Starting password", "Стартовый пароль")}
          hint={L10n.t("Bent 8 simboliai. Darbuotojas privalo jį pakeisti pirmą kartą prisijungdamas.", "At least 8 characters. The staff member must change it at first sign-in.", "Не короче 8 символов. Сотрудник обязан сменить его при первом входе.")}
        >
          <input
            className={inputClass}
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            placeholder={L10n.t("Mažiausiai 8 simboliai", "At least 8 characters", "Минимум 8 символов")}
          />
        </Field>

        <PrimaryButton
          onClick={submit}
          disabled={!fullName.trim() || !/.+@.+\..+/.test(email) || password.length < 8}
        >
          {L10n.t("Pridėti", "Add", "Добавить")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

function ReissuePasswordSheet({
  staffID,
  onClose,
}: {
  staffID: string;
  onClose: () => void;
}) {
  const store = useStore();
  const member = store.staff.find((entry) => entry.id === staffID);
  const [password, setPassword] = useState("");
  const [isDone, setDone] = useState(false);

  if (!member) return null;

  return (
    <Sheet title={L10n.t("Naujas pradinis slaptažodis", "New starting password", "Новый стартовый пароль")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <p className="text-[13px] leading-relaxed text-ink-secondary">
          {L10n.t("Išduokite", "Issue", "Выдайте")}{" "}{member.fullName} {L10n.t("naują pradinį slaptažodį. Kitą kartą prisijungdamas darbuotojas privalo jį pakeisti — jūs šio slaptažodžio nematysite.", "a new starting password. At the next sign-in they must replace it — you will not see that password.", "новый стартовый пароль. При следующем входе сотрудник обязан заменить его — вы этот пароль не увидите.")}
        </p>
        <Field label={L10n.t("Pradinis slaptažodis", "Starting password", "Стартовый пароль")}>
          <input
            className={inputClass}
            value={password}
            onChange={(event) => setPassword(event.target.value)}
            placeholder={L10n.t("Mažiausiai 8 simboliai", "At least 8 characters", "Минимум 8 символов")}
          />
        </Field>
        {isDone ? (
          <p className="rounded-control border border-success/35 bg-success/10 p-3 text-[13px] font-medium text-success">
            {L10n.t("Slaptažodis išduotas. Perduokite jį darbuotojui asmeniškai.", "Password issued. Hand it to the staff member in person.", "Пароль выдан. Передайте его сотруднику лично.")}
          </p>
        ) : null}
        <PrimaryButton
          disabled={password.length < 8 || isDone}
          onClick={async () => {
            await store.reissuePassword(staffID, password);
            setDone(true);
          }}
        >
          {L10n.t("Išduoti slaptažodį", "Issue password", "Выдать пароль")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

export { InfoRow };
