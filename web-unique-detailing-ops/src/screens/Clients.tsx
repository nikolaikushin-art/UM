import {
  CarFront,
  ContactRound,
  Inbox,
  Phone,
  Plus,
  Search,
  Trash2,
  Wallet,
} from "lucide-react";
import { ContactActions } from "@/components/ContactActions";
import { useMemo, useState } from "react";

import { ClientValueCard } from "@/components/ClientValueCard";
import { WinBackCard } from "@/components/WinBackCard";

import { NewOrderSheet } from "./JobSheets";
import {
  BrandCard,
  EmptyState,
  Field,
  InfoRow,
  PrimaryButton,
  SecondaryButton,
  SectionHeader,
  Segmented,
  StatusBadge,
  inputClass,
} from "@/components/brand";
import {
  CellStack,
  DataTable,
  Toolbar,
  ToolbarSearch,
  type Column,
} from "@/components/DataTable";
import { DetailScreen, Screen, Sheet } from "@/components/Shell";
import {
  customerInitials,
  leadSourceTitle,
  leadSources,
  vehicleTitle,
  type Customer,
  type Lead,
  type LeadSource,
} from "@/lib/domain";
import * as fmt from "@/lib/format";
import { useStore } from "@/lib/store";

import { isErasedClient, jobTotal, L10n } from "@/lib/domain";
type Segment = "clients" | "leads";

/**
 * Clients — a segment toggle over clients and incoming requests. A lead is
 * deliberately flat: one tap on «Book» turns it into a client plus an order.
 */
export function Clients({
  onOpenClient,
  onOpenJob,
}: {
  onOpenClient: (id: string) => void;
  onOpenJob: (id: string) => void;
}) {
  const store = useStore();
  const [segment, setSegment] = useState<Segment>("clients");
  const [query, setQuery] = useState("");
  const [isAddingLead, setAddingLead] = useState(false);
  const [isAddingClient, setAddingClient] = useState(false);
  const [convertingLead, setConvertingLead] = useState<Lead | null>(null);

  const clientCount = store.customers.filter((customer) => !isErasedClient(customer)).length;
  const filteredClients = useMemo(() => {
    const needle = query.trim().toLowerCase();
    const list = store.customers.filter((customer) => !isErasedClient(customer)).sort((a, b) => a.fullName.localeCompare(b.fullName));
    if (!needle) return list;
    return list.filter(
      (entry) =>
        entry.fullName.toLowerCase().includes(needle) ||
        entry.phone.toLowerCase().includes(needle),
    );
  }, [query, store.customers]);

  const filteredLeads = useMemo(() => {
    const needle = query.trim().toLowerCase();
    if (!needle) return store.openLeads;
    return store.openLeads.filter(
      (entry) =>
        entry.fullName.toLowerCase().includes(needle) ||
        entry.phone.toLowerCase().includes(needle),
    );
  }, [query, store.openLeads]);

  /** Desktop columns: the client list read as a ledger, debt in its own column. */
  const clientColumns = useMemo<Column<Customer>[]>(
    () => [
      {
        id: "name",
        header: L10n.t("Klientas", "Client", "Клиент"),
        sortValue: (entry) => entry.fullName,
        cell: (entry) => (
          <CellStack
            title={entry.fullName}
            subtitle={entry.phone}
            leading={
              <span className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-elevated text-[11px] font-bold">
                {customerInitials(entry)}
              </span>
            }
          />
        ),
      },
      {
        id: "cars",
        header: L10n.t("Automobiliai", "Cars", "Машины"),
        hideBelow: "xl",
        cell: (entry) => {
          const cars = store.vehiclesFor(entry.id);
          return (
            <span className="block max-w-[260px] truncate text-ink-secondary">
              {cars.length > 0 ? cars.map((car) => car.model).join(", ") : "—"}
            </span>
          );
        },
      },
      {
        id: "visits",
        header: L10n.t("Užsakymų", "Orders", "Заказов"),
        align: "right",
        width: "w-[92px]",
        sortValue: (entry) => store.jobsForCustomer(entry.id).length,
        cell: (entry) => (
          <span className="tnum text-ink-secondary">{store.jobsForCustomer(entry.id).length}</span>
        ),
      },
      {
        id: "balance",
        header: L10n.t("Skola", "Debt", "Долг"),
        align: "right",
        width: "w-[118px]",
        sortValue: (entry) => store.clientBalance(entry.id),
        cell: (entry) => {
          const balance = store.clientBalance(entry.id);
          // A settled client reads «—», never a green tick: nothing is owed, and
          // that is not an achievement to celebrate.
          if (balance <= 0) return <span className="text-ink-tertiary">—</span>;
          return <span className="tnum font-semibold text-accent">{fmt.money(balance)}</span>;
        },
      },
    ],
    [store],
  );

  return (
    <>
      <Screen
        title={L10n.t("Klientai", "Clients", "Клиенты")}
        wide
        actionBar={
          // The action bar belongs to the segment that can actually use it —
          // a button that responds to touch and goes nowhere is the worst
          // failure in the app.
          !store.can("clients.create") ? undefined : segment === "leads" ? (
            <PrimaryButton icon={Plus} onClick={() => setAddingLead(true)}>
              {L10n.t("Nauja užklausa", "New lead", "Новая заявка")}
            </PrimaryButton>
          ) : (
            <PrimaryButton icon={Plus} onClick={() => setAddingClient(true)}>
              {L10n.t("Naujas klientas", "New client", "Новый клиент")}
            </PrimaryButton>
          )
        }
      >
        <div className="flex flex-col gap-3">
          <Segmented<Segment>
            value={segment}
            onChange={setSegment}
            options={[
              { id: "clients", label: L10n.t(`Klientai · ${clientCount}`, `Clients · ${clientCount}`, `Клиенты · ${clientCount}`) },
              { id: "leads", label: L10n.t(`Užklausos · ${store.openLeads.length}`, `Leads · ${store.openLeads.length}`, `Заявки · ${store.openLeads.length}`) },
            ]}
          />

          <Toolbar>
            <ToolbarSearch
              value={query}
              onChange={setQuery}
              placeholder={segment === "clients" ? L10n.t("Vardas arba telefonas", "Name or phone", "Имя или телефон") : L10n.t("Vardas, telefonas", "Name, phone", "Имя, телефон")}
              icon={Search}
            />
          </Toolbar>

          {segment === "clients" && !query.trim() ? <WinBackCard /> : null}

          {/* Desktop: the client list as a ledger. */}
          {segment === "clients" ? (
            <div className="hidden xl:block">
              <DataTable<Customer>
                rows={filteredClients}
                columns={clientColumns}
                onRowClick={(entry) => onOpenClient(entry.id)}
                rowTone={(entry) => (store.clientBalance(entry.id) > 0 ? "accent" : null)}
                emptyState={
                  <EmptyState
                    icon={ContactRound}
                    title={L10n.t("Klientų nėra", "No clients", "Клиентов нет")}
                    message={L10n.t("Klientas atsiranda čia, kai tik sukuriate jam rezervaciją.", "A client appears here as soon as you create a booking for them.", "Клиент появляется здесь, как только вы создадите для него запись.")}
                  />
                }
              />
            </div>
          ) : null}

          <div className={segment === "clients" ? "xl:hidden" : undefined}>
          {segment === "clients" ? (
            filteredClients.length === 0 ? (
              <BrandCard>
                <EmptyState
                  icon={ContactRound}
                  title={L10n.t("Klientų nėra", "No clients", "Клиентов нет")}
                  message={L10n.t("Klientas atsiranda čia, kai tik sukuriate jam rezervaciją.", "A client appears here as soon as you create a booking for them.", "Клиент появляется здесь, как только вы создадите для него запись.")}
                />
              </BrandCard>
            ) : (
              <div className="grid grid-cols-1 gap-2 lg:grid-cols-2">
                {filteredClients.map((entry) => {
                  const balance = store.clientBalance(entry.id);
                  const cars = store.vehiclesFor(entry.id);
                  return (
                    <button
                      key={entry.id}
                      type="button"
                      onClick={() => onOpenClient(entry.id)}
                      className="brand-pressable w-full min-w-0 text-left"
                    >
                      <BrandCard className="card-hover h-full">
                        <div className="flex items-center gap-3">
                          <span className="flex h-11 w-11 shrink-0 items-center justify-center rounded-full bg-elevated text-[14px] font-bold">
                            {customerInitials(entry)}
                          </span>
                          <div className="flex min-w-0 flex-1 flex-col">
                            <span className="truncate text-[15px] font-semibold">
                              {entry.fullName}
                            </span>
                            <span className="truncate text-[12px] text-ink-secondary">
                              {entry.phone}
                              {cars.length > 0
                                ? ` · ${cars.map((car) => car.model).join(", ")}`
                                : ""}
                            </span>
                          </div>
                          {balance > 0 ? (
                            <span className="tnum shrink-0 rounded-full bg-accent/12 px-2 py-1 text-[12px] font-semibold text-accent">
                              {fmt.money(balance)}
                            </span>
                          ) : null}
                        </div>
                      </BrandCard>
                    </button>
                  );
                })}
              </div>
            )
          ) : filteredLeads.length === 0 ? (
            <BrandCard>
              <EmptyState
                icon={Inbox}
                title={L10n.t("Užklausų nėra", "No leads", "Заявок нет")}
                message={L10n.t("Naujos užklausos atsiras čia. Vienu mygtuku užklausa tampa rezervacija.", "New enquiries appear here. One button turns a lead into a booking.", "Новые обращения появятся здесь. Одна кнопка превращает заявку в запись.")}
              />
            </BrandCard>
          ) : (
            <div className="grid grid-cols-1 gap-2 lg:grid-cols-2">
              {filteredLeads.map((lead) => (
                <BrandCard key={lead.id}>
                  <div className="flex flex-col gap-2.5">
                    <div className="flex items-start gap-2">
                      <div className="min-w-0 flex-1">
                        <p className="truncate text-[15px] font-semibold">{lead.fullName}</p>
                        <p className="truncate text-[12px] text-ink-secondary">
                          {lead.phone}
                          {lead.vehicleModel ? ` · ${lead.vehicleModel}` : ""}
                        </p>
                      </div>
                      <span className="shrink-0 rounded-full bg-elevated px-2 py-1 text-[11px] font-semibold text-ink-secondary">
                        {leadSourceTitle(lead.source)}
                      </span>
                    </div>

                    {lead.serviceName ? (
                      <p className="text-[13px] text-ink-secondary">{lead.serviceName}</p>
                    ) : null}
                    {lead.note ? (
                      <p className="text-[12px] text-ink-tertiary">{lead.note}</p>
                    ) : null}
                    {lead.callbackAt ? (
                      <p className="tnum text-[12px] font-semibold text-accent">
                        {L10n.t("Perskambinti", "Call back", "Перезвонить")}{" "}{fmt.historyDate(lead.callbackAt)}
                      </p>
                    ) : null}

                    <div className="flex gap-2">
                      {store.can("orders.create") ? (
                        <SecondaryButton
                          icon={Plus}
                          onClick={() => setConvertingLead(lead)}
                          className="flex-1"
                        >
                          {L10n.t("Registruoti", "Book", "Записать")}
                        </SecondaryButton>
                      ) : null}
                      <a
                        href={`tel:${lead.phone.replace(/\s/g, "")}`}
                        className="brand-pressable flex h-11 w-11 shrink-0 items-center justify-center rounded-control border border-divider bg-surface text-ink"
                        aria-label={L10n.t("Skambinti", "Call", "Позвонить")}
                      >
                        <Phone size={16} />
                      </a>
                      <button
                        type="button"
                        onClick={() => store.deleteLead(lead.id)}
                        aria-label={L10n.t("Pašalinti užklausą", "Delete lead", "Удалить заявку")}
                        className="brand-pressable flex h-11 w-11 shrink-0 items-center justify-center rounded-control border border-divider bg-surface text-ink-tertiary"
                      >
                        <Trash2 size={16} />
                      </button>
                    </div>
                  </div>
                </BrandCard>
              ))}
            </div>
          )}
          </div>
        </div>
      </Screen>

      {isAddingLead ? <AddLeadSheet onClose={() => setAddingLead(false)} /> : null}
      {isAddingClient ? <EditClientSheet onClose={() => setAddingClient(false)} onCreated={onOpenClient} /> : null}
      {convertingLead ? (
        <NewOrderSheet
          lead={convertingLead}
          onClose={() => setConvertingLead(null)}
          onCreated={onOpenJob}
        />
      ) : null}
    </>
  );
}

/* -------------------------------------------------------------------------- */
/* Client detail                                                              */
/* -------------------------------------------------------------------------- */

export function ClientDetail({
  customerID,
  onBack,
  onOpenJob,
}: {
  customerID: string;
  onBack: () => void;
  onOpenJob: (id: string) => void;
}) {
  const store = useStore();
  const customer = store.customer(customerID);
  const [isAddingVehicle, setAddingVehicle] = useState(false);
  const [isEditing, setEditing] = useState(false);

  if (!customer) {
    return (
      <DetailScreen title={L10n.t("Klientas", "Client", "Клиент")} onBack={onBack}>
        <BrandCard>
          <EmptyState
            icon={ContactRound}
            title={L10n.t("Klientas nerastas", "Client not found", "Клиент не найден")}
            message={L10n.t("Galbūt jis buvo pašalintas.", "It may have been deleted.", "Возможно, он был удалён.")}
          />
        </BrandCard>
      </DetailScreen>
    );
  }

  const cars = store.vehiclesFor(customer.id);
  const jobs = store.jobsForCustomer(customer.id);
  const balance = store.clientBalance(customer.id);

  return (
    <>
      <DetailScreen title={customer.fullName} subtitle={customer.phone} onBack={onBack}>
        <div className="flex flex-col gap-3">
          <BrandCard>
            <div className="flex flex-col gap-3">
              <div className="flex items-center gap-3">
                <span className="flex h-14 w-14 shrink-0 items-center justify-center rounded-full bg-elevated text-[18px] font-bold">
                  {customerInitials(customer)}
                </span>
                <div className="flex min-w-0 flex-1 flex-col">
                  <span className="truncate text-[19px] font-bold leading-tight">
                    {customer.fullName}
                  </span>
                  <span className="truncate text-[13px] text-ink-secondary">
                    {L10n.t("Klientas nuo", "Client since", "Клиент с")}{" "}{fmt.longDate(customer.createdAt)}
                  </span>
                </div>
              </div>

              <div className="flex flex-col gap-1 border-t border-divider pt-3">
                <InfoRow icon={Phone} title={L10n.t("Telefonas", "Phone", "Телефон")} value={customer.phone} />
                {customer.email ? (
                  <InfoRow icon={Inbox} title={L10n.t("El. paštas", "Email", "Почта")} value={customer.email} />
                ) : null}
                <InfoRow
                  icon={Wallet}
                  title={L10n.t("Skola", "Debt", "Долг")}
                  value={fmt.money(balance)}
                  tone={balance > 0 ? "accent" : "success"}
                />
              </div>
              <ContactActions
                name={customer.fullName}
                phone={customer.phone}
                vehicle={store.vehicles.find((vehicle) => vehicle.customerID === customer.id)?.model ?? ""}
                suggested={["blank", "reminder", "carReady"]}
              />

              {customer.note ? (
                <p className="border-t border-divider pt-3 text-[13px] text-ink-secondary">
                  {customer.note}
                </p>
              ) : null}

              {store.can("clients.update") ? (
                <SecondaryButton onClick={() => setEditing(true)}>
                  {L10n.t("Redaguoti duomenis", "Edit details", "Изменить данные")}
                </SecondaryButton>
              ) : null}
            </div>
          </BrandCard>

          <ClientValueCard jobs={jobs} />

          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Automobiliai", "Cars", "Автомобили")} trailing={`${cars.length}`} />
              {cars.length === 0 ? (
                <p className="text-[13px] text-ink-secondary">
                  {L10n.t("Automobiliai atsiras čia po pirmos rezervacijos.", "Cars appear here after the first booking.", "Машины появятся здесь после первой записи.")}
                </p>
              ) : (
                <div className="flex flex-col divide-y divide-divider">
                  {cars.map((car) => {
                    const carJobs = store.jobsForVehicle(car.id);
                    return (
                      <div key={car.id} className="flex items-center gap-3 py-2.5">
                        <CarFront size={17} className="shrink-0 text-ink-tertiary" />
                        <div className="flex min-w-0 flex-1 flex-col">
                          <span className="truncate text-[14px] font-semibold">
                            {vehicleTitle(car)}
                          </span>
                          <span className="tnum truncate text-[12px] text-ink-secondary">
                            {car.plate}
                            {car.color ? ` · ${car.color}` : ""}
                          </span>
                        </div>
                        <span className="tnum shrink-0 text-[12px] text-ink-secondary">
                          {carJobs.length} {L10n.t("užsak.", "orders", "заказ.")}
                        </span>
                      </div>
                    );
                  })}
                </div>
              )}
              {store.can("clients.update") ? (
                <SecondaryButton icon={Plus} onClick={() => setAddingVehicle(true)}>
                  {L10n.t("Pridėti automobilį", "Add car", "Добавить автомобиль")}
                </SecondaryButton>
              ) : null}
            </div>
          </BrandCard>

          <BrandCard>
            <div className="flex flex-col gap-3">
              <SectionHeader title={L10n.t("Užsakymų istorija", "Order history", "История заказов")} trailing={`${jobs.length}`} />
              {jobs.length === 0 ? (
                <p className="text-[13px] text-ink-secondary">{L10n.t("Užsakymų dar nebuvo.", "No orders yet.", "Заказов пока не было.")}</p>
              ) : (
                <div className="flex flex-col divide-y divide-divider">
                  {jobs.map((job) => (
                    <button
                      key={job.id}
                      type="button"
                      onClick={() => onOpenJob(job.id)}
                      className="brand-pressable flex min-h-[44px] items-center gap-3 py-2.5 text-left"
                    >
                      <div className="flex min-w-0 flex-1 flex-col">
                        <span className="truncate text-[14px] font-semibold">
                          {job.service}
                        </span>
                        <span className="truncate text-[12px] text-ink-secondary">
                          {job.vehicle} · {fmt.longDate(job.start)}
                        </span>
                      </div>
                      <StatusBadge status={job.status} compact />
                      <span className="tnum shrink-0 text-[13px] font-semibold">
                        {fmt.money(jobTotal(job))}
                      </span>
                    </button>
                  ))}
                </div>
              )}
            </div>
          </BrandCard>
        </div>
      </DetailScreen>

      {isAddingVehicle ? (
        <AddVehicleSheet customerID={customer.id} onClose={() => setAddingVehicle(false)} />
      ) : null}
      {isEditing ? (
        <EditClientSheet customerID={customer.id} onClose={() => setEditing(false)} />
      ) : null}
    </>
  );
}

/* -------------------------------------------------------------------------- */
/* Sheets                                                                     */
/* -------------------------------------------------------------------------- */

function AddLeadSheet({ onClose }: { onClose: () => void }) {
  const store = useStore();
  const [fullName, setName] = useState("");
  const [phone, setPhone] = useState("");
  const [vehicleModel, setVehicle] = useState("");
  const [serviceName, setService] = useState("");
  const [source, setSource] = useState<LeadSource>("phone");
  const [note, setNote] = useState("");
  const [callback, setCallback] = useState("");

  const submit = () => {
    store.addLead({
      id: crypto.randomUUID(),
      fullName: fullName.trim(),
      phone: phone.trim(),
      vehicleModel: vehicleModel.trim(),
      serviceName,
      source,
      callbackAt: callback ? new Date(callback).toISOString() : null,
      note: note.trim(),
      createdAt: new Date().toISOString(),
      isConverted: false,
      convertedJobID: null,
    });
    onClose();
  };

  return (
    <Sheet title={L10n.t("Nauja užklausa", "New lead", "Новая заявка")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label={L10n.t("Vardas", "Name", "Имя")}>
          <input
            className={inputClass}
            value={fullName}
            onChange={(event) => setName(event.target.value)}
            placeholder={L10n.t("Jonas Petraitis", "Jonas Petraitis", "Виктор Селезнёв")}
          />
        </Field>
        <Field label={L10n.t("Telefonas", "Phone", "Телефон")}>
          <input
            className={inputClass}
            value={phone}
            onChange={(event) => setPhone(event.target.value)}
            placeholder="+370 600 00000"
          />
        </Field>
        <Field label={L10n.t("Automobilis", "Car", "Автомобиль")}>
          <input
            className={inputClass}
            value={vehicleModel}
            onChange={(event) => setVehicle(event.target.value)}
            placeholder="Range Rover Sport"
          />
        </Field>
        <Field label={L10n.t("Domina paslauga", "Interested in", "Интересует услуга")}>
          <select
            className={inputClass}
            value={serviceName}
            onChange={(event) => setService(event.target.value)}
          >
            <option value="">{L10n.t("Nenustatyta", "Not set", "Не определено")}</option>
            {store.services.map((entry) => (
              <option key={entry.id} value={entry.name}>
                {entry.name}
              </option>
            ))}
          </select>
        </Field>
        <Field label={L10n.t("Iš kur sužinojo", "Source", "Откуда узнал")}>
          <select
            className={inputClass}
            value={source}
            onChange={(event) => setSource(event.target.value as LeadSource)}
          >
            {leadSources.map((entry) => (
              <option key={entry} value={entry}>
                {leadSourceTitle(entry)}
              </option>
            ))}
          </select>
        </Field>
        <Field label={L10n.t("Perskambinti", "Call back", "Перезвонить")}>
          <input
            type="datetime-local"
            className={inputClass}
            value={callback}
            onChange={(event) => setCallback(event.target.value)}
          />
        </Field>
        <Field label={L10n.t("Komentaras", "Note", "Комментарий")}>
          <input
            className={inputClass}
            value={note}
            onChange={(event) => setNote(event.target.value)}
          />
        </Field>

        <PrimaryButton onClick={submit} disabled={!fullName.trim() || !phone.trim()}>
          {L10n.t("Išsaugoti užklausą", "Save lead", "Сохранить заявку")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

function AddVehicleSheet({
  customerID,
  onClose,
}: {
  customerID: string;
  onClose: () => void;
}) {
  const store = useStore();
  const [model, setModel] = useState("");
  const [plate, setPlate] = useState("");
  const [year, setYear] = useState("");
  const [color, setColor] = useState("");

  return (
    <Sheet title={L10n.t("Naujas automobilis", "New car", "Новый автомобиль")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label={L10n.t("Markė ir modelis", "Make and model", "Марка и модель")}>
          <input
            className={inputClass}
            value={model}
            onChange={(event) => setModel(event.target.value)}
            placeholder="BMW X5"
          />
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label={L10n.t("Valst. numeris", "Plate", "Госномер")}>
            <input
              className={inputClass}
              value={plate}
              onChange={(event) => setPlate(event.target.value)}
              placeholder={L10n.t("ABC 123", "ABC 123", "А123ВС78")}
            />
          </Field>
          <Field label={L10n.t("Metai", "Year", "Год")}>
            <input
              inputMode="numeric"
              className={inputClass}
              value={year}
              onChange={(event) => setYear(event.target.value)}
              placeholder="2021"
            />
          </Field>
        </div>
        <Field label={L10n.t("Spalva", "Colour", "Цвет")}>
          <input
            className={inputClass}
            value={color}
            onChange={(event) => setColor(event.target.value)}
            placeholder={L10n.t("Juoda", "Black", "Чёрный")}
          />
        </Field>

        <PrimaryButton
          disabled={!model.trim()}
          onClick={() => {
            store.addVehicle({
              id: crypto.randomUUID(),
              customerID,
              model: model.trim(),
              plate: plate.trim().toUpperCase(),
              year: year.trim(),
              color: color.trim(),
              assetName: "",
            });
            onClose();
          }}
        >
          {L10n.t("Pridėti", "Add", "Добавить")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}

/** Create (no customerID) or edit a client, with validation and duplicate checks. */
function EditClientSheet({
  customerID,
  onClose,
  onCreated,
}: {
  customerID?: string;
  onClose: () => void;
  onCreated?: (id: string) => void;
}) {
  const store = useStore();
  const customer = customerID ? store.customer(customerID) : undefined;
  const [fullName, setName] = useState(customer?.fullName ?? "");
  const [phone, setPhone] = useState(customer?.phone ?? "");
  const [email, setEmail] = useState(customer?.email ?? "");
  const [note, setNote] = useState(customer?.note ?? "");
  const [tried, setTried] = useState(false);

  if (customerID && !customer) return null;

  const normalized = fmt.normalizePhone(phone.trim());
  const duplicate = normalized
    ? store.customers.find((entry) => entry.id !== customer?.id && entry.phone === normalized)
    : undefined;
  const nameError = fullName.trim().length < 2 ? L10n.t("Įveskite vardą ir pavardę.", "Enter the full name.", "Введите имя и фамилию.") : "";
  const phoneError = normalized.replace(/\D/g, "").length < 8
    ? L10n.t("Įveskite telefono numerį.", "Enter a phone number.", "Введите номер телефона.")
    : duplicate
      ? L10n.t(`Šis numeris jau priklauso klientui ${duplicate.fullName}.`, `This number already belongs to ${duplicate.fullName}.`, `Этот номер уже у клиента ${duplicate.fullName}.`)
      : "";
  const emailError = email.trim() && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email.trim())
    ? L10n.t("Neteisingas el. pašto adresas.", "Invalid email address.", "Неверный адрес почты.")
    : "";
  const valid = !nameError && !phoneError && !emailError;

  const save = () => {
    setTried(true);
    if (!valid) return;
    const fields = { fullName: fullName.trim(), phone: normalized, email: email.trim(), note: note.trim() };
    if (customer) {
      store.updateCustomer({ ...customer, ...fields });
      onClose();
    } else {
      const created = store.addCustomer({ id: crypto.randomUUID(), createdAt: new Date().toISOString(), ...fields });
      onClose();
      onCreated?.(created.id);
    }
  };

  const error = (message: string) => (tried && message ? <p className="pt-1 text-[12px] text-accent">{message}</p> : null);

  return (
    <Sheet title={customer ? L10n.t("Kliento duomenys", "Client data", "Данные клиента") : L10n.t("Naujas klientas", "New client", "Новый клиент")} onClose={onClose}>
      <div className="flex flex-col gap-4">
        <Field label={L10n.t("Vardas, pavardė *", "Full name *", "Имя, фамилия *")}>
          <input className={inputClass} value={fullName} onChange={(event) => setName(event.target.value)} autoFocus={!customer} />
          {error(nameError)}
        </Field>
        <Field label={L10n.t("Telefonas *", "Phone *", "Телефон *")}>
          <input className={inputClass} type="tel" inputMode="tel" value={phone} placeholder="+370 600 00000" onChange={(event) => setPhone(event.target.value)} />
          {error(phoneError)}
          {!tried && duplicate ? <p className="pt-1 text-[12px] text-warning">{phoneError}</p> : null}
        </Field>
        <Field label={L10n.t("El. paštas", "Email", "Почта")}>
          <input type="email" className={inputClass} value={email} onChange={(event) => setEmail(event.target.value)} />
          {error(emailError)}
        </Field>
        <Field label={L10n.t("Pastaba", "Note", "Заметка")}>
          <textarea
            className="min-h-[80px] w-full rounded-control border border-divider bg-canvas p-3 text-[15px] outline-none focus:border-accent"
            value={note}
            onChange={(event) => setNote(event.target.value)}
          />
        </Field>
        <PrimaryButton onClick={save}>
          {customer ? L10n.t("Išsaugoti", "Save", "Сохранить") : L10n.t("Sukurti klientą", "Create client", "Создать клиента")}
        </PrimaryButton>
      </div>
    </Sheet>
  );
}
