import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
} from "react";

import {
  supplierOrders,
  type SupplierOrder,
  type SenisRecord,
  type AppNotification,
  type AppSettings,
  type AuditAction,
  type AuditEvent,
  type AuditGroup,
  type ConsentRecord,
  type ConsentType,
  type Customer,
  type DataRequest,
  type DataRequestKind,
  type InventoryItem,
  type Job,
  type JobStatus,
  type Lead,
  type NotificationKind,
  type Payment,
  type PaymentMethod,
  type Permission,
  type SearchHit,
  type ServiceItem,
  type SessionRecord,
  type ShiftRecord,
  type StaffMember,
  type StaffRole,
  type StockMovement,
  type StudioProfile,
  type UUID,
  type Vehicle,
  DATA_REQUEST_DEADLINE_DAYS,
  L10n,
  auditActionGroup,
  defaultSettings,
  defaultStudioProfile,
  isInStudio,
  isLow,
  jobTotal,
  roleCan,
  shiftDurationSeconds,
  uuid,
} from "./domain";
import * as fmt from "./format";
import {
  type SyncAdapter,
  type SyncChange,
  type SyncConfig,
  type SyncStatus,
  SyncEngine,
  keyById,
  loadSyncConfig,
  mergeById,
  clearUserSession,
  requestUserSession,
  saveSyncConfig,
} from "./sync";
import { seedServices } from "./priceList";
// Installs translated zone and bay names for every screen and Senis reply.
import "./zoneTitles";
import { manualDiscountBlock, canChangeDiscount, offerDiscount, cashUp, closingBlock, dayKey, type CashClosing, type ClosingBlock, type DiscountBlock, type Offer } from "./pricing";
import { createPasskey, signInWithPasskey as verifyPasskey, type PasskeyRecord } from "./passkeys";
import { canCheckIn, canCompleteWork, canHandOver, canRefund, deleteJobBlock, directStatuses, fitsStock, type DeleteJobBlock } from "./rules";
import {
  checkDeleteBay, checkDeleteZone, placeLabel, bayNameError, missingStructure, nextBayNames, nextOrder, reorder,
  visibleZones, zoneBays, zoneNameError, type Bay, type DeleteCheck, type StructureError, type Zone,
} from "./zones";
import { credentials, loadValue, removeValue, saveValue } from "./storage";

/** Session life, mirroring the iOS Keychain session. */
const SESSION_HOURS = 12;
const MAX_FAILED_ATTEMPTS = 5;
const LOCKOUT_SECONDS = 60;
export const POLICY_VERSION = "1.0";

/**
 * Which build this is. Demonstration data and the visible test accounts exist
 * outside production only — a production deployment can never show them.
 */
export const usesDemoData = false;
export const showsTestAccounts = false;

interface StoreValue {
  // Data
  jobs: Job[];
  customers: Customer[];
  vehicles: Vehicle[];
  leads: Lead[];
  services: ServiceItem[];
  /** Operational structure (Zona → Boksas), edited in Studio → Zones and bays. */
  zones: Zone[];
  bays: Bay[];
  payments: Payment[];
  inventory: InventoryItem[];
  movements: StockMovement[];
  shifts: ShiftRecord[];
  staff: StaffMember[];
  notifications: AppNotification[];
  auditEvents: AuditEvent[];
  consents: ConsentRecord[];
  sessions: SessionRecord[];
  dataRequests: DataRequest[];
  senis: SenisRecord[];
  settings: AppSettings;
  studioProfile: StudioProfile;
  account: StaffMember | null;
  invoiceCounter: number;

  // Session state
  isSignedIn: boolean;
  needsOwnerSetup: boolean;
  isLocked: boolean;
  setLocked: (locked: boolean) => void;
  /** Unlocks the app only with the signed-in account's password. */
  unlock: (password: string) => Promise<boolean>;
  requiresPasswordChange: boolean;
  role: StaffRole;
  can: (permission: Permission) => boolean;
  lockoutRemaining: number;
  /** Ticks every second so shift and step timers stay live. */
  now: number;

  // Auth
  signIn: (email: string, password: string) => Promise<void>;
  signOut: () => void;
  /** Studio offers (Studio → Offers and discounts). */
  offers: Offer[];
  /** End-of-day cash closings (append-only). */
  cashClosings: CashClosing[];
  /** Closes the drawer for `day` (yyyy-mm-dd): counted cash against the system. */
  closeCash: (day: string, counted: number, note: string) => ClosingBlock;
  saveOffer: (offer: Offer) => void;
  deleteOffer: (id: string) => void;
  /**
   * Sets an order's discount: an offer (snapshotted) or a manual amount with a
   * reason, or 0 to remove it. Returns why it was refused, or null.
   */
  setDiscount: (jobID: UUID, change: { amount: number; reason: string; offer?: Offer | null }) => DiscountBlock;
  /** Passkeys of the studio (public keys only). */
  passkeys: PasskeyRecord[];
  /** Adds a passkey for the signed-in person on this device. */
  addPasskey: () => Promise<void>;
  removePasskey: (id: string) => void;
  /** Face ID / Touch ID sign-in; throws a readable message on failure. */
  signInWithPasskey: () => Promise<void>;
  createOwnerAccount: (
    fullName: string,
    email: string,
    password: string,
    address: string,
  ) => Promise<void>;
  changePassword: (current: string, next: string) => Promise<void>;

  // Derived
  jobsOn: (date: Date) => Job[];
  todayJobs: Job[];
  job: (id: UUID) => Job | undefined;
  jobsInStudio: Job[];
  readyJobs: Job[];
  debtJobs: Job[];
  paymentsFor: (jobID: UUID) => Payment[];
  paidAmount: (job: Job) => number;
  dueAmount: (job: Job) => number;
  totalDebt: number;
  clientBalance: (customerID: UUID) => number;
  revenue: (from: Date, to: Date) => number;
  todayRevenue: number;
  revenueThisWeek: number;
  revenueThisMonth: number;
  jobsCompleted: (from: Date, to: Date) => Job[];
  search: (query: string) => SearchHit[];
  lowStockItems: InventoryItem[];
  openLeads: Lead[];
  leadsAwaitingCallback: Lead[];
  customer: (id: UUID) => Customer | undefined;
  vehicle: (id: UUID) => Vehicle | undefined;
  vehiclesFor: (customerID: UUID) => Vehicle[];
  jobsForCustomer: (customerID: UUID) => Job[];
  jobsForVehicle: (vehicleID: UUID) => Job[];
  inventoryItem: (id: UUID) => InventoryItem | undefined;
  unreadNotificationCount: number;
  activeShift: ShiftRecord | null;
  isOnShift: boolean;
  shiftSeconds: number;
  shiftSecondsFor: (staffID: UUID, period: "day" | "week" | "month") => number;
  completedToday: Job[];
  completedTodayFor: (masterName: string) => Job[];
  weeklyCompletion: () => { label: string; count: number }[];
  topServices: (limit?: number) => { name: string; count: number; revenue: number }[];
  averageJobSeconds: number;
  accountSessions: SessionRecord[];

  // Order mutations
  addJob: (job: Job) => void;
  updateJob: (job: Job) => void;
  /** Refuses (and returns why) when payments or an invoice exist. */
  deleteJob: (id: UUID) => DeleteJobBlock;
  toggleStep: (jobID: UUID, stepID: UUID) => void;
  toggleStepTimer: (jobID: UUID, stepID: UUID) => void;
  setStatus: (jobID: UUID, status: JobStatus) => void;
  updateNotes: (jobID: UUID, notes: string) => void;
  checkInVehicle: (
    jobID: UUID,
    mileage: number,
    damageNotes: string,
    signature: string | null,
  ) => void;
  completeWork: (jobID: UUID) => void;
  /** Hands over a finished car; `finishFirst` also closes the work in one step. */
  handOver: (jobID: UUID, options?: { finishFirst?: boolean }) => void;
  reopenJob: (jobID: UUID) => void;
  addPayment: (
    jobID: UUID,
    amount: number,
    method: PaymentMethod,
    note: string,
  ) => Payment | null;
  refundPayment: (paymentID: UUID, reason: string) => void;
  issueInvoice: (jobID: UUID, sentTo: string) => void;
  addPhoto: (jobID: UUID, stage: "before" | "after", data: string) => void;
  removePhoto: (jobID: UUID, photoID: UUID) => void;
  /** False when the shelf does not hold that much. */
  addMaterial: (jobID: UUID, item: InventoryItem, quantity: number) => boolean;
  removeMaterial: (jobID: UUID, materialID: UUID) => void;

  // Clients & leads
  addCustomer: (customer: Customer) => Customer;
  updateCustomer: (customer: Customer) => void;
  addVehicle: (vehicle: Vehicle) => Vehicle;
  findOrCreateCustomer: (name: string, phone: string) => Customer;
  addLead: (lead: Lead) => void;
  deleteLead: (id: UUID) => void;
  convertLead: (leadID: UUID, job: Job) => void;

  // Price list
  addService: (service: ServiceItem) => void;
  updateService: (service: ServiceItem) => void;
  /** Removes a service from the price list; orders keep their own copy. */
  deleteService: (id: string) => void;

  // Zones and bays (permission structure.manage)
  addZone: (name: string) => StructureError | null;
  renameZone: (zoneID: string, name: string) => StructureError | null;
  setZoneActive: (zoneID: string, active: boolean) => void;
  moveZone: (zoneID: string, direction: -1 | 1) => void;
  /** Checks first; when allowed, removes (or archives, if jobs used it) the zone and its bays. */
  deleteZone: (zoneID: string) => DeleteCheck;
  addBays: (zoneID: string, count: number) => number;
  renameBay: (bayID: string, name: string) => StructureError | null;
  setBayActive: (bayID: string, active: boolean) => void;
  moveBay: (bayID: string, direction: -1 | 1) => void;
  /** Moves a bay (and its bookings) to another zone; fails on a duplicate name there. */
  moveBayToZone: (bayID: string, zoneID: string) => StructureError | null;
  deleteBay: (bayID: string) => DeleteCheck;

  // Warehouse
  addInventoryItem: (item: InventoryItem) => void;
  updateInventoryItem: (item: InventoryItem) => void;
  deleteInventoryItem: (id: UUID) => void;
  consumeStock: (itemID: UUID, quantity: number, reason: string) => void;
  restock: (itemID: UUID, quantity: number, reason: string) => void;
  reorderLowStock: () => SupplierOrder[];

  // Senis (tasks, reminders, notes, decisions, issues, conversation)
  addSenis: (record: SenisRecord) => void;
  /** In-app notification (respects the person's notification settings). */
  notify: (kind: NotificationKind, title: string, message: string) => void;
  updateSenis: (record: SenisRecord) => void;
  removeSenis: (id: UUID) => void;

  // Shifts
  startShift: () => void;
  endShift: () => void;

  // Staff
  addStaff: (member: StaffMember, password: string) => Promise<void>;
  updateStaffRole: (id: UUID, role: StaffRole) => void;
  deactivateStaff: (id: UUID) => void;
  reissuePassword: (id: UUID, password: string) => Promise<void>;

  // Notifications
  markNotificationsRead: () => void;
  clearNotifications: () => void;

  // Security, consent, settings
  logAudit: (
    action: AuditAction,
    options?: { object?: string; details?: string; objectID?: UUID },
  ) => void;
  auditEventsIn: (group: AuditGroup) => AuditEvent[];
  hasConsent: (type: ConsentType) => boolean;
  needsConsent: boolean;
  grantConsent: (type: ConsentType, source?: string) => void;
  revokeConsent: (type: ConsentType) => void;
  revokeSession: (id: UUID) => void;
  setAppLock: (enabled: boolean) => void;
  setNotificationKind: (kind: NotificationKind, enabled: boolean) => void;
  setAuditRetention: (days: number) => void;
  setAppearance: (appearance: AppSettings["appearance"]) => void;
  setLanguage: (language: AppSettings["language"]) => void;
  toggleStudioPin: (sectionID: string) => void;
  isStudioPinned: (sectionID: string) => boolean;
  updateStudioProfile: (profile: StudioProfile) => void;
  addDataRequest: (
    kind: DataRequestKind,
    subjectName: string,
    contact: string,
    details: string,
  ) => void;
  advanceDataRequest: (id: UUID, status: DataRequest["status"], resolution: string) => void;
  purgeAllData: () => void;
  deleteAccount: () => void;

  // Sync between the studio's devices
  syncStatus: SyncStatus;
  syncConfig: SyncConfig | null;
  connectSync: (config: SyncConfig) => Promise<void>;
  /** Joins an existing studio: this device's records are replaced by the studio's. */
  joinStudio: (config: SyncConfig) => Promise<void>;
  disconnectSync: () => void;
  syncNow: () => Promise<void>;
}

/** One engine per tab; the UI reads its status through the store. */
export const syncEngine = new SyncEngine();

const byDateDesc = <T,>(pick: (item: T) => string) => (a: T, b: T) => pick(b).localeCompare(pick(a));

const StoreContext = createContext<StoreValue | null>(null);

/** Loads persisted state, falling back to seed data outside production. */
const initial = <T,>(key: string, seed: (() => T) | null, empty: T): T => {
  const stored = loadValue<T>(key);
  if (stored !== null) return stored;
  return seed ? seed() : empty;
};

export function StoreProvider({ children }: { children: ReactNode }) {
  const [jobs, setJobs] = useState<Job[]>(() =>
    initial("jobs", null, []),
  );
  const [customers, setCustomers] = useState<Customer[]>(() =>
    initial("customers", null, []),
  );
  const [vehicles, setVehicles] = useState<Vehicle[]>(() =>
    initial("vehicles", null, []),
  );
  const [leads, setLeads] = useState<Lead[]>(() => initial("leads", null, []));
  const [senis, setSenis] = useState<SenisRecord[]>(() => initial("senis", null, []));
  // The price list is the studio's own catalogue, not demo data: it ships in
  // every build so the first order can be created immediately.
  const [services, setServices] = useState<ServiceItem[]>(
    () => loadValue<ServiceItem[]>("services") ?? seedServices,
  );
  const [zones, setZones] = useState<Zone[]>(() => loadValue<Zone[]>("zones") ?? []);
  const [offers, setOffers] = useState<Offer[]>(() => loadValue<Offer[]>("offers") ?? []);
  const [cashClosings, setCashClosings] = useState<CashClosing[]>(() => loadValue<CashClosing[]>("cashClosings") ?? []);
  const [passkeys, setPasskeys] = useState<PasskeyRecord[]>(() => loadValue<PasskeyRecord[]>("passkeys") ?? []);
  const [bays, setBays] = useState<Bay[]>(() => loadValue<Bay[]>("bays") ?? []);
  const [payments, setPayments] = useState<Payment[]>(() =>
    initial("payments", null, []),
  );
  const [inventory, setInventory] = useState<InventoryItem[]>(() =>
    initial("inventory", null, []),
  );
  const [movements, setMovements] = useState<StockMovement[]>(
    () => loadValue<StockMovement[]>("movements") ?? [],
  );
  const [staff, setStaff] = useState<StaffMember[]>(() =>
    initial("staff", null, []),
  );
  const [shifts, setShifts] = useState<ShiftRecord[]>(() =>
    initial("shifts", null, []),
  );
  const [notifications, setNotifications] = useState<AppNotification[]>(() =>
    initial("notifications", null, []),
  );
  const [auditEvents, setAuditEvents] = useState<AuditEvent[]>(
    () => loadValue<AuditEvent[]>("audit") ?? [],
  );
  const [consents, setConsents] = useState<ConsentRecord[]>(
    () => loadValue<ConsentRecord[]>("consents") ?? [],
  );
  const [sessions, setSessions] = useState<SessionRecord[]>(
    () => loadValue<SessionRecord[]>("sessions") ?? [],
  );
  const [dataRequests, setDataRequests] = useState<DataRequest[]>(
    () => loadValue<DataRequest[]>("dataRequests") ?? [],
  );
  const [settings, setSettings] = useState<AppSettings>(
    // Merged over the defaults: settings saved by an older version (or partly
    // written) never leave a field undefined.
    () => ({ ...defaultSettings(), ...(loadValue<Partial<AppSettings>>("settings") ?? {}) }),
  );
  const [studioProfile, setStudioProfile] = useState<StudioProfile>(
    () => ({ ...defaultStudioProfile(), ...(loadValue<Partial<StudioProfile>>("studioProfile") ?? {}) }),
  );
  const [account, setAccount] = useState<StaffMember | null>(
    () => loadValue<StaffMember>("account"),
  );
  const [invoiceCounter, setInvoiceCounter] = useState<number>(
    () => loadValue<number>("invoiceCounter") ?? 4100,
  );
  const [currentSessionID, setCurrentSessionID] = useState<UUID | null>(
    () => loadValue<UUID>("currentSession"),
  );
  const [isLocked, setLocked] = useState<boolean>(
    () => (loadValue<AppSettings>("settings")?.isAppLockEnabled ?? false) && loadValue<StaffMember>("account") !== null,
  );
  const [requiresPasswordChange, setRequiresPasswordChange] = useState(false);
  const [failedAttempts, setFailedAttempts] = useState(0);
  const [lockoutUntil, setLockoutUntil] = useState<number | null>(null);
  const [now, setNow] = useState(() => Date.now());

  // Persist every slice as it changes — the studio's state survives a reload.
  useEffect(() => saveValue("jobs", jobs), [jobs]);
  useEffect(() => saveValue("customers", customers), [customers]);
  useEffect(() => saveValue("vehicles", vehicles), [vehicles]);
  useEffect(() => saveValue("leads", leads), [leads]);
  useEffect(() => saveValue("senis", senis), [senis]);
  useEffect(() => saveValue("services", services), [services]);
  useEffect(() => saveValue("zones", zones), [zones]);
  useEffect(() => saveValue("passkeys", passkeys), [passkeys]);
  useEffect(() => saveValue("offers", offers), [offers]);
  useEffect(() => saveValue("cashClosings", cashClosings), [cashClosings]);
  useEffect(() => saveValue("bays", bays), [bays]);
  useEffect(() => saveValue("payments", payments), [payments]);
  useEffect(() => saveValue("inventory", inventory), [inventory]);
  useEffect(() => saveValue("movements", movements), [movements]);
  useEffect(() => saveValue("staff", staff), [staff]);
  useEffect(() => saveValue("shifts", shifts), [shifts]);
  useEffect(() => saveValue("notifications", notifications), [notifications]);
  useEffect(() => saveValue("audit", auditEvents), [auditEvents]);
  useEffect(() => saveValue("consents", consents), [consents]);
  useEffect(() => saveValue("sessions", sessions), [sessions]);
  useEffect(() => saveValue("dataRequests", dataRequests), [dataRequests]);
  useEffect(() => saveValue("settings", settings), [settings]);
  useEffect(() => saveValue("studioProfile", studioProfile), [studioProfile]);
  useEffect(() => saveValue("invoiceCounter", invoiceCounter), [invoiceCounter]);

  /* ------------------------------------------------------------------------ */
  /* Sync — every shared collection travels to the studio's other devices.    */
  /* ------------------------------------------------------------------------ */

  const [syncStatus, setSyncStatus] = useState<SyncStatus>(syncEngine.status);
  const [syncConfig, setSyncConfig] = useState<SyncConfig | null>(() => loadSyncConfig());
  const latest = useRef({
    jobs, customers, vehicles, leads, services, zones, bays, passkeys, offers, cashClosings, payments, inventory, movements,
    staff, shifts, auditEvents, consents, dataRequests, studioProfile, invoiceCounter, senis,
  });
  latest.current = {
    jobs, customers, vehicles, leads, services, zones, bays, passkeys, offers, cashClosings, payments, inventory, movements,
    staff, shifts, auditEvents, consents, dataRequests, studioProfile, invoiceCounter, senis,
  };

  useEffect(() => {
    const listOf = <T extends { id: string }>(
      collection: string,
      read: () => T[],
      write: (update: (current: T[]) => T[]) => void,
      order?: (a: T, b: T) => number,
    ): SyncAdapter => ({
      collection,
      list: () => keyById(read()),
      apply: (changes: SyncChange[]) => {
        write((current) => {
          const merged = mergeById(current, changes);
          if (order) merged.sort(order);
          // Keep the ref current, so the engine re-fingerprints what it applied.
          return merged;
        });
        // React applies state asynchronously; mirror into the ref right away.
        const merged = mergeById(read(), changes);
        if (order) merged.sort(order);
        (latest.current as Record<string, unknown>)[refKey[collection]] = merged;
      },
    });
    const refKey: Record<string, string> = {
      jobs: "jobs", customers: "customers", vehicles: "vehicles", leads: "leads", services: "services", zones: "zones", bays: "bays", passkeys: "passkeys", offers: "offers", cashClosings: "cashClosings",
      payments: "payments", inventory: "inventory", movements: "movements", staff: "staff", shifts: "shifts",
      audit: "auditEvents", consents: "consents", dataRequests: "dataRequests", senis: "senis",
    };
    const L = () => latest.current;
    syncEngine.register([
      listOf("jobs", () => L().jobs, setJobs, (a, b) => a.start.localeCompare(b.start)),
      listOf("customers", () => L().customers, setCustomers),
      listOf("vehicles", () => L().vehicles, setVehicles),
      listOf("leads", () => L().leads, setLeads, byDateDesc((lead) => lead.createdAt)),
      listOf("services", () => L().services, setServices),
      listOf("zones", () => L().zones, setZones),
      listOf("bays", () => L().bays, setBays),
      listOf("passkeys", () => L().passkeys, setPasskeys),
      listOf("offers", () => L().offers, setOffers),
      listOf("cashClosings", () => L().cashClosings, setCashClosings),
      listOf("payments", () => L().payments, setPayments, byDateDesc((payment) => payment.date)),
      listOf("inventory", () => L().inventory, setInventory),
      listOf("movements", () => L().movements, setMovements, byDateDesc((movement) => movement.date)),
      listOf("staff", () => L().staff, setStaff),
      listOf("shifts", () => L().shifts, setShifts, byDateDesc((shift) => shift.start)),
      listOf("audit", () => L().auditEvents, setAuditEvents, byDateDesc((event) => event.date)),
      listOf("consents", () => L().consents, setConsents),
      listOf("dataRequests", () => L().dataRequests, setDataRequests, byDateDesc((request) => request.createdAt)),
      listOf("senis", () => L().senis, setSenis, byDateDesc((record) => record.createdAt)),
      {
        collection: "meta",
        list: () => ({
          studioProfile: L().studioProfile as unknown as Record<string, unknown>,
          invoiceCounter: { value: L().invoiceCounter },
        }),
        apply: (changes) => {
          for (const change of changes) {
            if (!change.data) continue;
            if (change.id === "studioProfile") {
              const profile = { ...defaultStudioProfile(), ...(change.data as unknown as StudioProfile) };
              latest.current.studioProfile = profile;
              setStudioProfile(profile);
            } else if (change.id === "invoiceCounter") {
              // Counters only move forward: two devices never reuse a number.
              const value = Math.max(Number((change.data as { value?: number }).value ?? 0), latest.current.invoiceCounter);
              latest.current.invoiceCounter = value;
              setInvoiceCounter(value);
            }
          }
        },
      },
      {
        collection: "credentials",
        list: () => credentials.exportWire() as unknown as Record<string, Record<string, unknown>>,
        apply: (changes) =>
          credentials.importWire(changes as Array<{ id: string; data: never }>),
      },
    ]);
    const unsubscribe = syncEngine.subscribe(setSyncStatus);
    const offCredentials = credentials.subscribe(() => syncEngine.schedulePush());
    syncEngine.start();
    const onVisible = () => {
      if (document.visibilityState === "visible") void syncEngine.sync();
    };
    document.addEventListener("visibilitychange", onVisible);
    window.addEventListener("online", onVisible);
    return () => {
      unsubscribe();
      offCredentials();
      syncEngine.stop();
      document.removeEventListener("visibilitychange", onVisible);
      window.removeEventListener("online", onVisible);
    };
  }, []);

  // Any local edit to shared data is pushed within a second.
  useEffect(() => {
    syncEngine.schedulePush();
  }, [jobs, customers, vehicles, leads, services, zones, bays, passkeys, offers, cashClosings, payments, inventory, movements,
      staff, shifts, auditEvents, consents, dataRequests, studioProfile, invoiceCounter]);

  const connectSync = useCallback(async (config: SyncConfig) => {
    saveSyncConfig(config);
    syncEngine.reset();
    setSyncConfig(config);
    syncEngine.start();
    await syncEngine.sync();
  }, []);

  const joinStudio = useCallback(async (config: SyncConfig) => {
    // A joining device takes the studio's data as it is: anything typed on this
    // device before (tests, an old install) must not leak into the studio.
    const cleared = {
      jobs: [], customers: [], vehicles: [], leads: [], services: [], zones: [], bays: [], passkeys: [], offers: [], cashClosings: [], payments: [], inventory: [],
      movements: [], staff: [], shifts: [], auditEvents: [], consents: [], dataRequests: [], senis: [],
    };
    latest.current = { ...latest.current, ...cleared };
    setSenis([]);
    setJobs([]); setCustomers([]); setVehicles([]); setLeads([]); setServices([]); setZones([]); setBays([]); setPasskeys([]); setOffers([]); setCashClosings([]); setPayments([]);
    setInventory([]); setMovements([]); setStaff([]); setShifts([]); setAuditEvents([]); setConsents([]);
    setDataRequests([]);
    credentials.clear();
    setAccount(null);
    setCurrentSessionID(null);
    await connectSync(config);
  }, [connectSync]);

  const unlock = useCallback(async (password: string) => {
    const email = latest.current.staff.find((member) => member.id === account?.id)?.email ?? account?.email;
    if (!email || !(await credentials.verify(email, password))) return false;
    setLocked(false);
    return true;
  }, [account]);

  const disconnectSync = useCallback(() => {
    saveSyncConfig(null);
    syncEngine.reset();
    syncEngine.stop();
    setSyncConfig(null);
    setSyncStatus({ phase: "off", lastSyncAt: null, lastError: null, pending: 0 });
  }, []);

  const syncNow = useCallback(() => syncEngine.sync(), []);
  useEffect(() => {
    if (account) saveValue("account", account);
    else removeValue("account");
  }, [account]);
  useEffect(() => {
    if (currentSessionID) saveValue("currentSession", currentSessionID);
    else removeValue("currentSession");
  }, [currentSessionID]);

  // One clock for the whole app, so every timer ticks together.
  useEffect(() => {
    const id = window.setInterval(() => setNow(Date.now()), 1000);
    return () => window.clearInterval(id);
  }, []);

  // Language and appearance are applied to the document, never per-component.
  useEffect(() => {
    L10n.setLanguage(settings.language);
    document.documentElement.lang = settings.language;
  }, [settings.language]);

  useEffect(() => {
    const apply = () => {
      const prefersDark =
        window.matchMedia?.("(prefers-color-scheme: dark)").matches ?? true;
      const resolved =
        settings.appearance === "system"
          ? prefersDark
            ? "dark"
            : "light"
          : settings.appearance === "hybrid"
            ? "light"
            : settings.appearance;
      document.documentElement.dataset.theme = resolved;
      // Half dark: the working area is light, the side panel stays dark.
      if (settings.appearance === "hybrid") document.documentElement.dataset.sidebar = "dark";
      else delete document.documentElement.dataset.sidebar;
      // shadcn primitives key off the `dark` class.
      document.documentElement.classList.toggle("dark", resolved === "dark");
    };
    apply();
    if (settings.appearance !== "system") return;
    const query = window.matchMedia("(prefers-color-scheme: dark)");
    query.addEventListener("change", apply);
    return () => query.removeEventListener("change", apply);
  }, [settings.appearance]);

  const actor = account?.fullName ?? "—";
  const role: StaffRole = account?.role ?? "master";

  /* ---------------------------------------------------------------------- */
  /* Audit                                                                  */
  /* ---------------------------------------------------------------------- */

  const logAudit = useCallback(
    (
      action: AuditAction,
      options: { object?: string; details?: string; objectID?: UUID } = {},
    ) => {
      setAuditEvents((current) => [
        {
          id: uuid(),
          date: new Date().toISOString(),
          action,
          actor: account?.fullName ?? "—",
          actorRole: account?.role ?? "master",
          object: options.object ?? "",
          details: options.details ?? "",
          objectID: options.objectID ?? null,
        },
        ...current,
      ]);
    },
    [account],
  );

  const pushNotification = useCallback(
    (kind: NotificationKind, title: string, message: string) => {
      // Security notifications are always delivered and have no switch.
      if (kind !== "security" && !settings.enabledNotificationKinds.includes(kind)) return;
      setNotifications((current) => [
        { id: uuid(), kind, title, message, date: new Date().toISOString(), isRead: false },
        ...current,
      ]);
    },
    [settings.enabledNotificationKinds],
  );

  /* ---------------------------------------------------------------------- */
  /* Auth                                                                   */
  /* ---------------------------------------------------------------------- */

  const needsOwnerSetup = staff.filter((member) => member.isActive).length === 0;

  const lockoutRemaining = lockoutUntil
    ? Math.max(Math.ceil((lockoutUntil - now) / 1000), 0)
    : 0;

  const signIn = useCallback(
    async (email: string, password: string) => {
      if (lockoutUntil && lockoutUntil > Date.now()) {
        throw new Error(
          L10n.t("Per daug bandymų. Šiek tiek palaukite.", "Too many attempts. Please wait.", "Слишком много попыток. Подождите немного."),
        );
      }
      const member = staff.find(
        (entry) => entry.email.toLowerCase() === email.trim().toLowerCase() && entry.isActive,
      );
      const ok = member ? await credentials.verify(email, password) : false;

      // A wrong password and an address that does not exist give the same
      // answer — the form never doubles as a staff directory.
      if (!ok || !member) {
        const attempts = failedAttempts + 1;
        setFailedAttempts(attempts);
        if (attempts >= MAX_FAILED_ATTEMPTS) {
          setLockoutUntil(Date.now() + LOCKOUT_SECONDS * 1000);
          setFailedAttempts(0);
        }
        logAudit("signInFailed", { object: email });
        throw new Error(L10n.t("Neteisingas el. paštas arba slaptažodis.", "Wrong e-mail or password.", "Неверная почта или пароль."));
      }

      completeSignIn(member, "");
      // Server session: lets the server apply this person's role (background, offline-safe).
      void requestUserSession(email, password, () => syncEngine.repull());
    },
    [failedAttempts, lockoutUntil, logAudit, staff],
  );

  /** What every successful sign-in does (password or passkey). */
  const completeSignIn = useCallback(
    (member: StaffMember, details: string) => {
      const session: SessionRecord = {
        id: uuid(),
        accountEmail: member.email,
        deviceName: navigator.userAgent.includes("Mac")
          ? L10n.t("Mac · naršyklė", "Mac · browser", "Mac · браузер")
          : navigator.userAgent.includes("Windows")
            ? L10n.t("Windows · naršyklė", "Windows · browser", "Windows · браузер")
            : L10n.t("Naršyklė", "Browser", "Браузер"),
        startedAt: new Date().toISOString(),
        lastSeenAt: new Date().toISOString(),
        endedAt: null,
        endReason: "active",
      };
      setFailedAttempts(0);
      setLockoutUntil(null);
      setSessions((current) => [session, ...current]);
      setCurrentSessionID(session.id);
      setAccount(member);
      setRequiresPasswordChange(credentials.isTemporary(member.email));
      setLocked(false);
      setAuditEvents((current) => [
        {
          id: uuid(),
          date: new Date().toISOString(),
          action: "signIn",
          actor: member.fullName,
          actorRole: member.role,
          object: member.email,
          details,
          objectID: null,
        },
        ...current,
      ]);
    },
    [],
  );

  const signInWithPasskey = useCallback(async () => {
    let record: PasskeyRecord;
    try {
      record = await verifyPasskey(latest.current.passkeys);
    } catch (error) {
      const reason = error instanceof Error ? error.message : "";
      if (reason === "cancelled" || (error instanceof DOMException && error.name === "NotAllowedError")) {
        throw new Error(L10n.t("Prisijungimas atšauktas.", "Sign-in cancelled.", "Вход отменён."));
      }
      if (reason === "unknown passkey") {
        throw new Error(L10n.t("Šis passkey neužregistruotas studijoje. Prisijunkite slaptažodžiu ir pridėkite jį paskyroje.", "This passkey is not registered with the studio. Sign in with your password and add it in your account.", "Этот passkey не зарегистрирован в студии. Войдите по паролю и добавьте его в аккаунте."));
      }
      logAudit("signInFailed", { object: "passkey", details: reason });
      throw new Error(L10n.t("Passkey patikrinti nepavyko.", "The passkey could not be verified.", "Не удалось проверить passkey."));
    }
    const member = latest.current.staff.find((entry) => entry.email.toLowerCase() === record.email && entry.isActive);
    if (!member) throw new Error(L10n.t("Ši paskyra uždaryta.", "This account is closed.", "Этот аккаунт закрыт."));
    setPasskeys((current) => current.map((entry) => (entry.id === record.id ? { ...entry, lastUsedAt: new Date().toISOString() } : entry)));
    setFailedAttempts(0);
    setLockoutUntil(null);
    completeSignIn(member, "passkey");
    // A passkey proves the person, but a temporary password must still be replaced.
  }, [completeSignIn, logAudit]);

  const addPasskey = useCallback(async () => {
    if (!account) return;
    const device = navigator.userAgent.includes("iPhone") ? "iPhone" : navigator.userAgent.includes("Mac") ? "Mac" : navigator.userAgent.includes("Windows") ? "Windows" : navigator.userAgent.includes("Android") ? "Android" : L10n.t("Naršyklė", "Browser", "Браузер");
    const record = await createPasskey(account.email, account.fullName, account.id, device);
    setPasskeys((current) => [...current.filter((entry) => entry.id !== record.id), record]);
    logAudit("settingsChanged", { object: "Passkey", details: L10n.t(`Pridėtas · ${device}`, `Added · ${device}`, `Добавлен · ${device}`) });
  }, [account, logAudit]);

  const removePasskey = useCallback(
    (id: string) => {
      const record = latest.current.passkeys.find((entry) => entry.id === id);
      // Only the owner or a staff manager removes a passkey.
      if (!record || !account || (record.email !== account.email.toLowerCase() && !roleCan(account.role, "staff.manage"))) return;
      setPasskeys((current) => current.filter((entry) => entry.id !== id));
      logAudit("settingsChanged", { object: "Passkey", details: L10n.t(`Pašalintas · ${record.deviceName}`, `Removed · ${record.deviceName}`, `Удалён · ${record.deviceName}`) });
    },
    [account, logAudit],
  );

  const signOut = useCallback(() => {
    logAudit("signOut", { object: account?.email ?? "" });
    setSessions((current) =>
      current.map((session) =>
        session.id === currentSessionID
          ? { ...session, endedAt: new Date().toISOString(), endReason: "signedOut" }
          : session,
      ),
    );
    setCurrentSessionID(null);
    setAccount(null);
    setRequiresPasswordChange(false);
    clearUserSession();
  }, [account, currentSessionID, logAudit]);

  // The server wants a fresh sign-in (strict mode, session ran out): back to
  // the sign-in screen; signing in again restores the server session.
  useEffect(() => {
    if (syncStatus.needsSignIn && account) signOut();
  }, [syncStatus.needsSignIn, account, signOut]);

  // A manager on another device changed this person's role or closed access.
  useEffect(() => {
    if (!account) return;
    const member = staff.find((entry) => entry.id === account.id);
    if (!member) return;
    if (!member.isActive) {
      signOut();
    } else if (member.role !== account.role || member.fullName !== account.fullName) {
      setAccount(member);
    }
  }, [staff, account, signOut]);

  const createOwnerAccount = useCallback(
    async (fullName: string, email: string, password: string, address: string) => {
      const initials = fullName
        .split(" ")
        .slice(0, 2)
        .map((part) => part.charAt(0))
        .join("")
        .toUpperCase();
      const owner: StaffMember = {
        id: uuid(),
        fullName,
        email: email.trim().toLowerCase(),
        role: "manager",
        initials,
        dailyTarget: 6,
        isActive: true,
        createdAt: new Date().toISOString(),
      };
      await credentials.set(owner.email, password);
      setStaff((current) => [...current, owner]);
      setStudioProfile((current) => ({ ...current, address }));
      const session: SessionRecord = {
        id: uuid(),
        accountEmail: owner.email,
        deviceName: L10n.t("Naršyklė", "Browser", "Браузер"),
        startedAt: new Date().toISOString(),
        lastSeenAt: new Date().toISOString(),
        endedAt: null,
        endReason: "active",
      };
      setSessions((current) => [session, ...current]);
      setCurrentSessionID(session.id);
      setAccount(owner);
      setAuditEvents((current) => [
        {
          id: uuid(),
          date: new Date().toISOString(),
          action: "staffCreated",
          actor: owner.fullName,
          actorRole: "manager",
          object: owner.email,
          details: L10n.t("Pirmoji studijos paskyra", "First studio account", "Первый аккаунт студии"),
          objectID: null,
        },
        ...current,
      ]);
    },
    [],
  );

  const changePassword = useCallback(
    async (current: string, next: string) => {
      if (!account) return;
      const ok = await credentials.verify(account.email, current);
      if (!ok) {
        throw new Error(L10n.t("Dabartinis slaptažodis neteisingas.", "Current password is wrong.", "Текущий пароль неверен."));
      }
      await credentials.set(account.email, next, false);
      setRequiresPasswordChange(false);
      // Once the new password has reached the server, renew the server session with it.
      const email = account.email;
      window.setTimeout(() => void requestUserSession(email, next), 4000);
      logAudit("passwordChanged", { object: account.email });
      pushNotification(
        "security",
        L10n.t("Slaptažodis pakeistas", "Password changed", "Пароль изменён"),
        L10n.t("Jūsų paskyros slaptažodis sėkmingai pakeistas.", "Your account password was changed successfully.", "Пароль вашего аккаунта был успешно изменён."),
      );
    },
    [account, logAudit, pushNotification],
  );

  // A session that ran out must not survive a reload.
  useEffect(() => {
    if (!account || !currentSessionID) return;
    const session = sessions.find((entry) => entry.id === currentSessionID);
    if (!session) return;
    const age = now - Date.parse(session.startedAt);
    if (age > SESSION_HOURS * 3_600_000) {
      setSessions((current) =>
        current.map((entry) =>
          entry.id === currentSessionID
            ? { ...entry, endedAt: new Date().toISOString(), endReason: "expired" }
            : entry,
        ),
      );
      setCurrentSessionID(null);
      setAccount(null);
    }
  }, [account, currentSessionID, now, sessions]);

  /* ---------------------------------------------------------------------- */
  /* Derived reads                                                          */
  /* ---------------------------------------------------------------------- */

  const jobsOn = useCallback(
    (date: Date) => jobs.filter((job) => fmt.isSameDay(job.start, date)),
    [jobs],
  );

  const todayJobs = useMemo(
    () =>
      jobs
        .filter((job) => fmt.isSameDay(job.start, new Date()))
        .sort((a, b) => Date.parse(a.start) - Date.parse(b.start)),
    [jobs],
  );

  const job = useCallback((id: UUID) => jobs.find((entry) => entry.id === id), [jobs]);

  const jobsInStudio = useMemo(() => jobs.filter((entry) => isInStudio(entry.status)), [jobs]);
  const readyJobs = useMemo(() => jobs.filter((entry) => entry.status === "ready"), [jobs]);

  const paymentsFor = useCallback(
    (jobID: UUID) =>
      payments
        .filter((payment) => payment.jobID === jobID)
        .sort((a, b) => Date.parse(b.date) - Date.parse(a.date)),
    [payments],
  );

  const paidAmount = useCallback(
    (entry: Job) =>
      payments
        .filter((payment) => payment.jobID === entry.id && payment.status === "paid")
        .reduce((total, payment) => total + payment.amount, 0),
    [payments],
  );

  const dueAmount = useCallback(
    (entry: Job) => Math.max(jobTotal(entry) - paidAmount(entry), 0),
    [paidAmount],
  );

  const debtJobs = useMemo(
    () => jobs.filter((entry) => entry.status === "done" && dueAmount(entry) > 0),
    [dueAmount, jobs],
  );

  const totalDebt = useMemo(
    () => debtJobs.reduce((total, entry) => total + dueAmount(entry), 0),
    [debtJobs, dueAmount],
  );

  const clientBalance = useCallback(
    (customerID: UUID) =>
      jobs
        .filter((entry) => entry.clientID === customerID)
        .reduce((total, entry) => total + dueAmount(entry), 0),
    [dueAmount, jobs],
  );

  const revenue = useCallback(
    (from: Date, to: Date) =>
      payments
        .filter((payment) => {
          const date = Date.parse(payment.date);
          return payment.status === "paid" && date >= from.getTime() && date <= to.getTime();
        })
        .reduce((total, payment) => total + payment.amount, 0),
    [payments],
  );

  const todayRevenue = useMemo(
    () => revenue(fmt.startOfDay(), new Date()),
    [revenue],
  );
  const revenueThisWeek = useMemo(() => revenue(fmt.startOfWeek(), new Date()), [revenue]);
  const revenueThisMonth = useMemo(() => revenue(fmt.startOfMonth(), new Date()), [revenue]);

  const jobsCompleted = useCallback(
    (from: Date, to: Date) =>
      jobs.filter((entry) => {
        if (!entry.completedAt) return false;
        const date = Date.parse(entry.completedAt);
        return date >= from.getTime() && date <= to.getTime();
      }),
    [jobs],
  );

  const search = useCallback(
    (query: string): SearchHit[] => {
      const needle = query.trim().toLowerCase();
      if (needle.length < 2) return [];
      const hits: SearchHit[] = [];
      for (const entry of jobs) {
        if (
          entry.plate.toLowerCase().includes(needle) ||
          entry.customerName.toLowerCase().includes(needle) ||
          entry.customerPhone.toLowerCase().includes(needle) ||
          entry.vehicle.toLowerCase().includes(needle)
        ) {
          hits.push({
            id: entry.id,
            kind: "job",
            title: `${entry.vehicle} · ${entry.plate}`,
            subtitle: `${entry.customerName} · ${entry.service}`,
          });
        }
      }
      for (const entry of customers) {
        if (
          entry.fullName.toLowerCase().includes(needle) ||
          entry.phone.toLowerCase().includes(needle)
        ) {
          hits.push({
            id: entry.id,
            kind: "customer",
            title: entry.fullName,
            subtitle: entry.phone,
          });
        }
      }
      return hits.slice(0, 12);
    },
    [customers, jobs],
  );

  const lowStockItems = useMemo(() => inventory.filter(isLow), [inventory]);

  const openLeads = useMemo(
    () =>
      leads
        .filter((lead) => !lead.isConverted)
        .sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt)),
    [leads],
  );

  const leadsAwaitingCallback = useMemo(
    () =>
      openLeads
        .filter((lead) => lead.callbackAt != null)
        .sort((a, b) => Date.parse(a.callbackAt ?? "") - Date.parse(b.callbackAt ?? "")),
    [openLeads],
  );

  const customer = useCallback(
    (id: UUID) => customers.find((entry) => entry.id === id),
    [customers],
  );
  const vehicle = useCallback(
    (id: UUID) => vehicles.find((entry) => entry.id === id),
    [vehicles],
  );
  const vehiclesFor = useCallback(
    (customerID: UUID) => vehicles.filter((entry) => entry.customerID === customerID),
    [vehicles],
  );
  const jobsForCustomer = useCallback(
    (customerID: UUID) =>
      jobs
        .filter((entry) => entry.clientID === customerID)
        .sort((a, b) => Date.parse(b.start) - Date.parse(a.start)),
    [jobs],
  );
  const jobsForVehicle = useCallback(
    (vehicleID: UUID) =>
      jobs
        .filter((entry) => entry.vehicleID === vehicleID)
        .sort((a, b) => Date.parse(b.start) - Date.parse(a.start)),
    [jobs],
  );
  const inventoryItem = useCallback(
    (id: UUID) => inventory.find((entry) => entry.id === id),
    [inventory],
  );

  const unreadNotificationCount = useMemo(
    () => notifications.filter((entry) => !entry.isRead).length,
    [notifications],
  );

  const activeShift = useMemo(
    () =>
      shifts.find((shift) => shift.staffID === account?.id && shift.end == null) ?? null,
    [account, shifts],
  );

  const shiftSeconds = activeShift ? shiftDurationSeconds(activeShift, now) : 0;

  const shiftSecondsFor = useCallback(
    (staffID: UUID, period: "day" | "week" | "month") => {
      const from =
        period === "day"
          ? fmt.startOfDay()
          : period === "week"
            ? fmt.startOfWeek()
            : fmt.startOfMonth();
      return shifts
        .filter((shift) => shift.staffID === staffID)
        .filter((shift) => Date.parse(shift.start) >= from.getTime())
        .reduce((total, shift) => total + shiftDurationSeconds(shift, now), 0);
    },
    [now, shifts],
  );

  const completedToday = useMemo(
    () => jobs.filter((entry) => entry.completedAt && fmt.isSameDay(entry.completedAt, new Date())),
    [jobs],
  );

  const completedTodayFor = useCallback(
    (masterName: string) => completedToday.filter((entry) => entry.assignedTo === masterName),
    [completedToday],
  );

  const weeklyCompletion = useCallback(() => {
    const start = fmt.startOfWeek();
    return Array.from({ length: 7 }, (_, index) => {
      const day = fmt.addDays(start, index);
      return {
        label: fmt.shortWeekday(day),
        count: jobs.filter(
          (entry) => entry.completedAt && fmt.isSameDay(entry.completedAt, day),
        ).length,
      };
    });
  }, [jobs]);

  const topServices = useCallback(
    (limit = 5) => {
      const totals = new Map<string, { count: number; revenue: number }>();
      for (const entry of jobs) {
        if (!entry.completedAt) continue;
        const current = totals.get(entry.service) ?? { count: 0, revenue: 0 };
        totals.set(entry.service, {
          count: current.count + 1,
          revenue: current.revenue + jobTotal(entry),
        });
      }
      return Array.from(totals.entries())
        .map(([name, value]) => ({ name, ...value }))
        .sort((a, b) => b.revenue - a.revenue)
        .slice(0, limit);
    },
    [jobs],
  );

  const averageJobSeconds = useMemo(() => {
    const finished = jobs.filter((entry) => entry.completedAt);
    if (finished.length === 0) return 0;
    const total = finished.reduce(
      (sum, entry) =>
        sum + entry.steps.reduce((stepSum, step) => stepSum + step.elapsedSeconds, 0),
      0,
    );
    return Math.round(total / finished.length);
  }, [jobs]);

  const accountSessions = useMemo(
    () =>
      sessions
        .filter((session) => session.accountEmail === account?.email)
        .sort((a, b) => Date.parse(b.startedAt) - Date.parse(a.startedAt)),
    [account, sessions],
  );

  /* ---------------------------------------------------------------------- */
  /* Order mutations                                                        */
  /* ---------------------------------------------------------------------- */

  const mutateJob = useCallback((jobID: UUID, transform: (draft: Job) => Job) => {
    setJobs((current) =>
      current.map((entry) => (entry.id === jobID ? transform({ ...entry }) : entry)),
    );
  }, []);

  const appendEvent = (entry: Job, title: string, detail: string, who: string): Job => ({
    ...entry,
    history: [
      ...entry.history,
      { id: uuid(), date: new Date().toISOString(), title, detail, actor: who },
    ],
  });

  const addJob = useCallback(
    (entry: Job) => {
      setJobs((current) => [...current, entry]);
      logAudit("jobCreated", {
        object: `${entry.vehicle} · ${entry.plate}`,
        details: entry.service,
        objectID: entry.id,
      });
      pushNotification(
        "orders",
        L10n.t("Nauja rezervacija", "New booking", "Новая запись"),
        `${entry.vehicle} — ${entry.service}, ${placeLabel(latest.current.zones, latest.current.bays, entry)}, ${fmt.time(entry.start)}.`,
      );
    },
    [logAudit, pushNotification],
  );

  const updateJob = useCallback(
    (entry: Job) => {
      setJobs((current) => {
        const previous = current.find((item) => item.id === entry.id);
        // Routine no-op saves stay unlogged: a journal that records everything
        // buries the one event that mattered.
        if (
          previous &&
          (previous.price !== entry.price ||
            previous.assignedTo !== entry.assignedTo ||
            previous.service !== entry.service)
        ) {
          queueMicrotask(() =>
            logAudit("jobUpdated", {
              object: `${entry.vehicle} · ${entry.plate}`,
              details: entry.service,
              objectID: entry.id,
            }),
          );
        }
        return current.map((item) => (item.id === entry.id ? entry : item));
      });
    },
    [logAudit],
  );

  const deleteJob = useCallback(
    (id: UUID): DeleteJobBlock => {
      const entry = latest.current.jobs.find((item) => item.id === id);
      if (!entry) return null;
      const block = deleteJobBlock(entry, latest.current.payments);
      if (block) return block;
      setJobs((current) => current.filter((item) => item.id !== id));
      if (entry) {
        logAudit("jobDeleted", {
          object: `${entry.vehicle} · ${entry.plate}`,
          objectID: entry.id,
        });
      }
      return null;
    },
    [logAudit],
  );

  /* ---------------------------------------------------------------------- */
  /* Offers and discounts                                                   */
  /* ---------------------------------------------------------------------- */

  const saveOffer = useCallback(
    (offer: Offer) => {
      if (!account || !roleCan(account.role, "offers.manage")) return;
      const clean: Offer = {
        ...offer,
        name: offer.name.trim(),
        code: offer.code.trim().toUpperCase(),
        value: offer.kind === "percent" ? Math.min(Math.max(Math.round(offer.value), 1), 100) : Math.max(Math.round(offer.value), 1),
        minVisits: Math.max(Math.round(offer.minVisits || 0), 0),
      };
      const exists = latest.current.offers.some((entry) => entry.id === clean.id);
      setOffers((current) => (exists ? current.map((entry) => (entry.id === clean.id ? clean : entry)) : [...current, clean]));
      logAudit("offerChanged", {
        object: clean.name,
        details: `${clean.kind === "percent" ? `${clean.value} %` : fmt.money(clean.value)}${clean.active ? "" : L10n.t(" · išjungta", " · off", " · выключена")}`,
      });
    },
    [account, logAudit],
  );

  const deleteOffer = useCallback(
    (id: string) => {
      if (!account || !roleCan(account.role, "offers.manage")) return;
      const offer = latest.current.offers.find((entry) => entry.id === id);
      // Orders keep their own snapshot (offerName, discount): deleting an offer never reprices them.
      setOffers((current) => current.filter((entry) => entry.id !== id));
      if (offer) logAudit("offerChanged", { object: offer.name, details: L10n.t("Pašalinta", "Deleted", "Удалена") });
    },
    [account, logAudit],
  );

  const closeCash = useCallback(
    (day: string, counted: number, note: string): ClosingBlock => {
      if (!account || !roleCan(account.role, "payments.create")) return "negative";
      const [y, m, d] = day.split("-").map(Number);
      const from = new Date(y, m - 1, d);
      const to = new Date(y, m - 1, d + 1);
      const expected = cashUp(latest.current.payments, from, to).byMethod.cash ?? 0;
      const block = closingBlock(latest.current.cashClosings, day, expected, Math.round(counted), note, dayKey(new Date()));
      if (block) return block;
      const closing: CashClosing = {
        id: crypto.randomUUID(),
        day,
        expected,
        counted: Math.round(counted),
        difference: Math.round(counted) - expected,
        note: note.trim(),
        closedBy: account.fullName,
        closedAt: new Date().toISOString(),
      };
      setCashClosings((current) => [...current, closing]);
      const diff = closing.difference === 0 ? L10n.t("sutampa", "matches", "совпадает") : `${closing.difference > 0 ? "+" : "−"}${fmt.money(Math.abs(closing.difference))}`;
      logAudit("cashClosed", {
        object: day,
        details: `${fmt.money(closing.counted)} / ${fmt.money(expected)} · ${diff}${closing.note ? ` · ${closing.note}` : ""}`,
      });
      if (closing.difference !== 0) {
        pushNotification(
          "money",
          L10n.t("Kasos neatitikimas", "Cash difference", "Расхождение в кассе"),
          `${day}: ${diff} · ${closing.note}`,
        );
      }
      return null;
    },
    [account, logAudit, pushNotification],
  );

  const setDiscount = useCallback(
    (jobID: UUID, change: { amount: number; reason: string; offer?: Offer | null }): DiscountBlock => {
      const job = latest.current.jobs.find((entry) => entry.id === jobID);
      if (!job || !account) return "overPrice";
      if (!canChangeDiscount(job, account.role)) return "handedOver";
      const amount = change.offer ? offerDiscount(change.offer, job.price) : Math.round(change.amount);
      // Offers are the studio's own rules: only manual amounts face the front-desk limit.
      const block = change.offer
        ? amount > job.price ? "overPrice" : null
        : manualDiscountBlock(job, amount, change.reason, account.role);
      if (block) return block;
      const name = change.offer?.name ?? null;
      mutateJob(jobID, (draft) =>
        appendEvent(
          { ...draft, discount: amount, offerId: change.offer?.id ?? null, offerName: name, discountReason: change.offer ? null : change.reason.trim() || null },
          amount > 0
            ? L10n.t(`Nuolaida ${fmt.money(amount)}`, `Discount ${fmt.money(amount)}`, `Скидка ${fmt.money(amount)}`)
            : L10n.t("Nuolaida panaikinta", "Discount removed", "Скидка снята"),
          name ?? change.reason.trim(),
          actor,
        ),
      );
      logAudit("discountApplied", {
        object: `${job.vehicle} · ${job.plate}`,
        details: `${fmt.money(job.discount)} → ${fmt.money(amount)}${name ? ` · ${name}` : change.reason.trim() ? ` · ${change.reason.trim()}` : ""}`,
        objectID: jobID,
      });
      return null;
    },
    [account, actor, logAudit, mutateJob],
  );

  const toggleStep = useCallback(
    (jobID: UUID, stepID: UUID) => {
      mutateJob(jobID, (draft) => {
        const steps = draft.steps.map((step) => {
          if (step.id !== stepID) return step;
          const isDone = !step.isDone;
          // Finishing a running step banks its time.
          if (isDone && step.startedAt) {
            return {
              ...step,
              isDone,
              elapsedSeconds:
                step.elapsedSeconds +
                Math.floor((Date.now() - Date.parse(step.startedAt)) / 1000),
              startedAt: null,
            };
          }
          return { ...step, isDone };
        });
        const next = { ...draft, steps };
        // First finished step moves a waiting order into work.
        if (next.status === "checkedIn" || next.status === "pending") {
          if (steps.some((step) => step.isDone)) next.status = "inProgress";
        }
        return next;
      });
    },
    [mutateJob],
  );

  const toggleStepTimer = useCallback(
    (jobID: UUID, stepID: UUID) => {
      mutateJob(jobID, (draft) => {
        const steps = draft.steps.map((step) => {
          if (step.id !== stepID) return step;
          if (step.startedAt) {
            return {
              ...step,
              elapsedSeconds:
                step.elapsedSeconds +
                Math.floor((Date.now() - Date.parse(step.startedAt)) / 1000),
              startedAt: null,
            };
          }
          return { ...step, startedAt: new Date().toISOString() };
        });
        const next = { ...draft, steps };
        if (next.status === "checkedIn" || next.status === "pending") {
          next.status = "inProgress";
        }
        return next;
      });
    },
    [mutateJob],
  );

  const setStatus = useCallback(
    (jobID: UUID, status: JobStatus) => {
      // "Ready" and "handed over" have their own flows (completeWork, handOver):
      // they close steps, stamp times and feed reports. Never a bare status flip.
      if (!directStatuses.includes(status)) return;
      mutateJob(jobID, (draft) => (draft.status === "done" ? draft : { ...draft, status }));
    },
    [mutateJob],
  );

  const updateNotes = useCallback(
    (jobID: UUID, notes: string) => {
      mutateJob(jobID, (draft) => ({ ...draft, notes }));
    },
    [mutateJob],
  );

  const checkInVehicle = useCallback(
    (jobID: UUID, mileage: number, damageNotes: string, signature: string | null) => {
      const current = latest.current.jobs.find((item) => item.id === jobID);
      if (!current || !canCheckIn(current.status)) return;
      mutateJob(jobID, (draft) => {
        const next = appendEvent(
          {
            ...draft,
            status: "checkedIn",
            checkIn: {
              mileage,
              damageNotes,
              signature,
              checkedAt: new Date().toISOString(),
              receivedBy: actor,
            },
          },
          L10n.t("Automobilis priimtas", "Car checked in", "Авто принято"),
          damageNotes
            ? L10n.t(`Rida ${fmt.mileage(mileage)} · ${damageNotes}`, `Mileage ${fmt.mileage(mileage)} · ${damageNotes}`, `Пробег ${fmt.mileage(mileage)} · ${damageNotes}`)
            : L10n.t(`Rida ${fmt.mileage(mileage)}`, `Mileage ${fmt.mileage(mileage)}`, `Пробег ${fmt.mileage(mileage)}`),
          actor,
        );
        return next;
      });
      const entry = jobs.find((item) => item.id === jobID);
      logAudit("jobCheckedIn", {
        object: entry ? `${entry.vehicle} · ${entry.plate}` : "",
        objectID: jobID,
      });
      pushNotification("orders", L10n.t("Automobilis priimtas", "Car checked in", "Авто принято"), L10n.t(`${entry?.vehicle ?? ""} studijoje.`, `${entry?.vehicle ?? ""} is in the studio.`, `${entry?.vehicle ?? ""} в студии.`));
    },
    [actor, jobs, logAudit, mutateJob, pushNotification],
  );

  const completeWork = useCallback(
    (jobID: UUID) => {
      const current = latest.current.jobs.find((item) => item.id === jobID);
      if (!current || !canCompleteWork(current.status)) return;
      mutateJob(jobID, (draft) => {
        const steps = draft.steps.map((step) => ({
          ...step,
          isDone: true,
          elapsedSeconds: step.startedAt
            ? step.elapsedSeconds +
              Math.floor((Date.now() - Date.parse(step.startedAt)) / 1000)
            : step.elapsedSeconds,
          startedAt: null,
        }));
        return appendEvent(
          { ...draft, steps, status: "ready" },
          L10n.t("Darbas baigtas", "Work finished", "Работа завершена"),
          L10n.t("Visi etapai atlikti", "All steps done", "Все этапы выполнены"),
          actor,
        );
      });
      const entry = jobs.find((item) => item.id === jobID);
      pushNotification(
        "orders",
        L10n.t("Automobilis paruoštas", "Car ready", "Машина готова"),
        L10n.t(`${entry?.vehicle ?? ""} paruoštas atiduoti.`, `${entry?.vehicle ?? ""} is ready for handover.`, `${entry?.vehicle ?? ""} готова к выдаче.`),
      );
    },
    [actor, jobs, mutateJob, pushNotification],
  );

  const handOver = useCallback(
    (jobID: UUID, options?: { finishFirst?: boolean }) => {
      const entry = latest.current.jobs.find((item) => item.id === jobID);
      if (!entry) return;
      const finish = !canHandOver(entry.status) && options?.finishFirst && canCompleteWork(entry.status);
      if (!canHandOver(entry.status) && !finish) return;
      const due = dueAmount(entry);
      mutateJob(jobID, (draft) =>
        appendEvent(
          {
            ...draft,
            steps: finish
              ? draft.steps.map((step) => ({
                  ...step,
                  isDone: true,
                  elapsedSeconds: step.startedAt ? step.elapsedSeconds + Math.floor((Date.now() - Date.parse(step.startedAt)) / 1000) : step.elapsedSeconds,
                  startedAt: null,
                }))
              : draft.steps,
            status: "done",
            completedAt: new Date().toISOString(),
            handover: {
              inspectionDone: true,
              handedAt: new Date().toISOString(),
              receivedBy: actor,
            },
          },
          L10n.t("Automobilis atiduotas", "Car handed over", "Авто выдано"),
          due > 0 ? L10n.t(`Likutis ${fmt.money(due)} neapmokėtas`, `Balance ${fmt.money(due)} unpaid`, `Остаток ${fmt.money(due)} не оплачен`) : L10n.t("Apmokėta pilnai", "Paid in full", "Оплачено полностью"),
          actor,
        ),
      );
      logAudit("jobHandedOver", {
        object: entry ? `${entry.vehicle} · ${entry.plate}` : "",
        objectID: jobID,
      });
    },
    [actor, dueAmount, jobs, logAudit, mutateJob],
  );

  const reopenJob = useCallback(
    (jobID: UUID) => {
      mutateJob(jobID, (draft) =>
        appendEvent(
          { ...draft, status: "inProgress", completedAt: null, handover: null },
          L10n.t("Grąžinimas į darbą", "Reopen work", "Возврат в работу"),
          "",
          actor,
        ),
      );
      const entry = jobs.find((item) => item.id === jobID);
      logAudit("jobReopened", {
        object: entry ? `${entry.vehicle} · ${entry.plate}` : "",
        objectID: jobID,
      });
    },
    [actor, jobs, logAudit, mutateJob],
  );

  const addPayment = useCallback(
    (jobID: UUID, amount: number, method: PaymentMethod, note: string): Payment | null => {
      if (!(amount > 0) || !latest.current.jobs.some((entry) => entry.id === jobID)) return null;
      const payment: Payment = {
        id: uuid(),
        jobID,
        amount,
        method,
        note,
        date: new Date().toISOString(),
        receivedBy: actor,
        status: "paid",
        externalID: `CD-${Math.random().toString(36).slice(2, 10).toUpperCase()}`,
        provider: "cashdesk",
        idempotencyKey: uuid(),
        refundOf: null,
      };
      setPayments((current) => [payment, ...current]);
      mutateJob(jobID, (draft) =>
        appendEvent(draft, L10n.t(`Mokėjimas ${fmt.money(amount)}`, `Payment ${fmt.money(amount)}`, `Оплата ${fmt.money(amount)}`), note, actor),
      );
      const entry = jobs.find((item) => item.id === jobID);
      logAudit("paymentTaken", {
        object: entry ? `${entry.vehicle} · ${entry.plate}` : "",
        details: `${fmt.money(amount)} · ${method}`,
        objectID: jobID,
      });
      pushNotification("money", L10n.t("Mokėjimas priimtas", "Payment received", "Принята оплата"), `${fmt.money(amount)} — ${entry?.vehicle ?? ""}.`);
      return payment;
    },
    [actor, jobs, logAudit, mutateJob, pushNotification],
  );

  const refundPayment = useCallback(
    (paymentID: UUID, reason: string) => {
      const original = latest.current.payments.find((entry) => entry.id === paymentID);
      // One refund per payment, and never a refund of a refund.
      if (!original || !canRefund(original, latest.current.payments)) return;
      // A refund is a linked negative payment, never an edit or a deletion.
      const refund: Payment = {
        ...original,
        id: uuid(),
        amount: -original.amount,
        note: reason,
        date: new Date().toISOString(),
        receivedBy: actor,
        status: "paid",
        idempotencyKey: uuid(),
        refundOf: original.id,
      };
      setPayments((current) => [refund, ...current]);
      mutateJob(original.jobID, (draft) =>
        appendEvent(draft, L10n.t(`Grąžinimas ${fmt.money(original.amount)}`, `Refund ${fmt.money(original.amount)}`, `Возврат ${fmt.money(original.amount)}`), reason, actor),
      );
      logAudit("paymentRefunded", {
        details: `${fmt.money(original.amount)} · ${reason}`,
        objectID: original.jobID,
      });
    },
    [actor, logAudit, mutateJob],
  );

  const issueInvoice = useCallback(
    (jobID: UUID, sentTo: string) => {
      // An order has one invoice: sending it again keeps its number.
      const existing = latest.current.jobs.find((entry) => entry.id === jobID)?.invoice;
      const number = existing?.number ?? invoiceCounter + 1;
      if (!existing) setInvoiceCounter(number);
      mutateJob(jobID, (draft) =>
        appendEvent(
          {
            ...draft,
            invoice: { number, issuedAt: new Date().toISOString(), sentTo },
          },
          L10n.t(`Sąskaita Nr. ${number}`, `Invoice No. ${number}`, `Счёт № ${number}`),
          sentTo ? L10n.t(`Išsiųsta: ${sentTo}`, `Sent: ${sentTo}`, `Отправлен: ${sentTo}`) : "",
          actor,
        ),
      );
      logAudit("invoiceIssued", { object: `Nr. ${number}`, details: sentTo, objectID: jobID });
    },
    [actor, invoiceCounter, logAudit, mutateJob],
  );

  const addPhoto = useCallback(
    (jobID: UUID, stage: "before" | "after", data: string) => {
      mutateJob(jobID, (draft) => ({
        ...draft,
        photos: [
          ...draft.photos,
          { id: uuid(), stage, data, date: new Date().toISOString() },
        ],
      }));
      logAudit("photoAdded", {
        details: stage === "before" ? L10n.t("Prieš darbus", "Before work", "До работ") : L10n.t("Po darbų", "After work", "После работ"),
        objectID: jobID,
      });
    },
    [logAudit, mutateJob],
  );

  const removePhoto = useCallback(
    (jobID: UUID, photoID: UUID) => {
      mutateJob(jobID, (draft) => ({
        ...draft,
        photos: draft.photos.filter((photo) => photo.id !== photoID),
      }));
      logAudit("photoRemoved", { objectID: jobID });
    },
    [logAudit, mutateJob],
  );

  /* ---------------------------------------------------------------------- */
  /* Warehouse                                                              */
  /* ---------------------------------------------------------------------- */

  const consumeStock = useCallback(
    (itemID: UUID, quantity: number, reason: string) => {
      let consumed: InventoryItem | undefined;
      setInventory((current) =>
        current.map((entry) => {
          if (entry.id !== itemID) return entry;
          consumed = entry;
          return { ...entry, quantity: Math.max(entry.quantity - quantity, 0) };
        }),
      );
      if (!consumed) return;
      const item = consumed;
      setMovements((current) => [
        {
          id: uuid(),
          itemName: item.name,
          kind: "issued",
          quantity,
          unit: item.unit,
          reason,
          date: new Date().toISOString(),
        },
        ...current,
      ]);
      logAudit("materialUsed", {
        object: item.name,
        details: `${fmt.decimal(quantity)} ${item.unit} · ${reason}`,
        objectID: itemID,
      });
      if (item.quantity - quantity <= item.lowThreshold) {
        pushNotification(
          "inventory",
          L10n.t("Medžiaga baigiasi", "Material running out", "Материал заканчивается"),
          L10n.t(`${item.name} — liko ${fmt.decimal(Math.max(item.quantity - quantity, 0))} ${item.unit}.`, `${item.name} — ${fmt.decimal(Math.max(item.quantity - quantity, 0))} ${item.unit} left.`, `${item.name} — осталось ${fmt.decimal(Math.max(item.quantity - quantity, 0))} ${item.unit}.`),
        );
      }
    },
    [logAudit, pushNotification],
  );

  const restock = useCallback(
    (itemID: UUID, quantity: number, reason: string) => {
      let restocked: InventoryItem | undefined;
      setInventory((current) =>
        current.map((entry) => {
          if (entry.id !== itemID) return entry;
          restocked = entry;
          return { ...entry, quantity: entry.quantity + quantity };
        }),
      );
      if (!restocked) return;
      const item = restocked;
      setMovements((current) => [
        {
          id: uuid(),
          itemName: item.name,
          kind: "received",
          quantity,
          unit: item.unit,
          reason,
          date: new Date().toISOString(),
        },
        ...current,
      ]);
      logAudit("inventoryUpdated", {
        object: item.name,
        details: L10n.t(`Gauta ${fmt.decimal(quantity)} ${item.unit}`, `Received ${fmt.decimal(quantity)} ${item.unit}`, `Поступление ${fmt.decimal(quantity)} ${item.unit}`),
        objectID: itemID,
      });
    },
    [logAudit],
  );

  const addMaterial = useCallback(
    (jobID: UUID, item: InventoryItem, quantity: number): boolean => {
      const onHand = latest.current.inventory.find((entry) => entry.id === item.id)?.quantity ?? 0;
      if (!fitsStock(onHand, quantity)) return false;
      mutateJob(jobID, (draft) => ({
        ...draft,
        materials: [
          ...draft.materials,
          { id: uuid(), itemID: item.id, name: item.name, quantity, unit: item.unit },
        ],
      }));
      const entry = jobs.find((candidate) => candidate.id === jobID);
      consumeStock(item.id, quantity, entry ? `${entry.vehicle} · ${entry.plate}` : L10n.t("Nurašymas", "Write-off", "Списание"));
      return true;
    },
    [consumeStock, jobs, mutateJob],
  );

  const removeMaterial = useCallback(
    (jobID: UUID, materialID: UUID) => {
      // Removing a written-off material puts it back on the shelf (same as iOS / Android).
      const material = latest.current.jobs.find((entry) => entry.id === jobID)?.materials.find((entry) => entry.id === materialID);
      mutateJob(jobID, (draft) => ({
        ...draft,
        materials: draft.materials.filter((entry) => entry.id !== materialID),
      }));
      if (material) restock(material.itemID, material.quantity, L10n.t("Grąžinimas iš užsakymo", "Returned from order", "Возврат с заказа"));
    },
    [mutateJob, restock],
  );

  const addInventoryItem = useCallback(
    (item: InventoryItem) => {
      setInventory((current) => [...current, item]);
      logAudit("inventoryCreated", { object: item.name, objectID: item.id });
    },
    [logAudit],
  );

  const updateInventoryItem = useCallback(
    (item: InventoryItem) => {
      setInventory((current) =>
        current.map((entry) => (entry.id === item.id ? item : entry)),
      );
      logAudit("inventoryUpdated", { object: item.name, objectID: item.id });
    },
    [logAudit],
  );

  const deleteInventoryItem = useCallback(
    (id: UUID) => {
      const item = inventory.find((entry) => entry.id === id);
      setInventory((current) => current.filter((entry) => entry.id !== id));
      if (item) logAudit("inventoryDeleted", { object: item.name, objectID: id });
    },
    [inventory, logAudit],
  );

  const reorderLowStock = useCallback(() => {
    const items = inventory.filter(isLow);
    if (items.length === 0) return [];
    for (const item of items) {
      logAudit("stockOrdered", {
        object: item.name,
        details: L10n.t(`Užsakymas iki ${fmt.decimal(item.capacity)} ${item.unit}`, `Order up to ${fmt.decimal(item.capacity)} ${item.unit}`, `Заказ до ${fmt.decimal(item.capacity)} ${item.unit}`),
        objectID: item.id,
      });
    }
    // Nothing is sent behind the user's back: the orders are prepared as
    // e-mails the manager reviews and sends from their own mail app.
    return supplierOrders(items, studioProfile.name, studioProfile.phone);
  }, [inventory, logAudit, studioProfile.name, studioProfile.phone]);

  /* ---------------------------------------------------------------------- */
  /* Clients, leads, price list                                             */
  /* ---------------------------------------------------------------------- */

  const addCustomer = useCallback(
    (entry: Customer) => {
      setCustomers((current) => [...current, entry]);
      logAudit("clientCreated", { object: entry.fullName, objectID: entry.id });
      return entry;
    },
    [logAudit],
  );

  const updateCustomer = useCallback(
    (entry: Customer) => {
      setCustomers((current) =>
        current.map((item) => (item.id === entry.id ? entry : item)),
      );
      logAudit("clientUpdated", { object: entry.fullName, objectID: entry.id });
    },
    [logAudit],
  );

  const addVehicle = useCallback((entry: Vehicle) => {
    setVehicles((current) => [...current, entry]);
    return entry;
  }, []);

  const findOrCreateCustomer = useCallback(
    (name: string, rawPhone: string): Customer => {
      const phone = fmt.normalizePhone(rawPhone);
      const existing = customers.find(
        (entry) => (phone !== "" && entry.phone === phone) || entry.fullName === name,
      );
      if (existing) return existing;
      const created: Customer = {
        id: uuid(),
        fullName: name,
        phone,
        email: "",
        note: "",
        createdAt: new Date().toISOString(),
      };
      setCustomers((current) => [...current, created]);
      logAudit("clientCreated", { object: created.fullName, objectID: created.id });
      return created;
    },
    [customers, logAudit],
  );

  const addSenis = useCallback(
    (record: SenisRecord) => {
      setSenis((current) => [record, ...current.filter((entry) => entry.id !== record.id)]);
      if (record.kind !== "chat") logAudit("assistantAction", { object: record.kind, details: record.text.slice(0, 120), objectID: record.id });
    },
    [logAudit],
  );

  const updateSenis = useCallback(
    (record: SenisRecord) => {
      setSenis((current) => current.map((entry) => (entry.id === record.id ? record : entry)));
      if (record.kind !== "chat") logAudit("assistantAction", { object: `${record.kind}:${record.status}`, details: record.text.slice(0, 120), objectID: record.id });
    },
    [logAudit],
  );

  const removeSenis = useCallback(
    (id: UUID) => {
      const record = senis.find((entry) => entry.id === id);
      setSenis((current) => current.filter((entry) => entry.id !== id));
      if (record && record.kind !== "chat") logAudit("assistantAction", { object: `${record.kind}:removed`, details: record.text.slice(0, 120), objectID: id });
    },
    [logAudit, senis],
  );

  const addLead = useCallback(
    (rawLead: Lead) => {
      const lead = { ...rawLead, phone: fmt.normalizePhone(rawLead.phone) };
      setLeads((current) => [lead, ...current]);
      logAudit("leadCreated", { object: lead.fullName, details: lead.serviceName });
    },
    [logAudit],
  );

  const deleteLead = useCallback(
    (id: UUID) => {
      const lead = leads.find((entry) => entry.id === id);
      setLeads((current) => current.filter((entry) => entry.id !== id));
      if (lead) logAudit("leadDeleted", { object: lead.fullName });
    },
    [leads, logAudit],
  );

  const convertLead = useCallback(
    (leadID: UUID, entry: Job) => {
      // A lead becomes one order: a second tap must not book the car twice.
      if (latest.current.leads.find((lead) => lead.id === leadID)?.isConverted) return;
      setJobs((current) => [...current, entry]);
      setLeads((current) =>
        current.map((lead) =>
          lead.id === leadID ? { ...lead, isConverted: true, convertedJobID: entry.id } : lead,
        ),
      );
      logAudit("leadConverted", {
        object: entry.customerName,
        details: entry.service,
        objectID: entry.id,
      });
    },
    [logAudit],
  );

  const addService = useCallback(
    (service: ServiceItem) => {
      setServices((current) => [...current, service]);
      logAudit("priceChanged", {
        object: service.name,
        details: L10n.t(`Pridėta paslauga · ${fmt.money(service.price)}`, `Service added · ${fmt.money(service.price)}`, `Добавлена услуга · ${fmt.money(service.price)}`),
      });
    },
    [logAudit],
  );

  const updateService = useCallback(
    (service: ServiceItem) => {
      const previous = latest.current.services.find((entry) => entry.id === service.id);
      setServices((current) => current.map((entry) => (entry.id === service.id ? service : entry)));
      if (!previous) return;
      if (previous.name !== service.name) {
        // Offers and open leads point at a service by name: carry the rename over.
        // Orders keep the name they were made with — they are business records.
        const from = previous.name;
        const to = service.name;
        setOffers((current) =>
          current.map((offer) =>
            offer.services.includes(from) ? { ...offer, services: offer.services.map((name) => (name === from ? to : name)) } : offer,
          ),
        );
        setLeads((current) => current.map((lead) => (lead.serviceName === from ? { ...lead, serviceName: to } : lead)));
        logAudit("priceChanged", {
          object: to,
          details: L10n.t(`Pervadinta: ${from} → ${to}`, `Renamed: ${from} → ${to}`, `Переименована: ${from} → ${to}`),
        });
      }
      if (previous.price !== service.price || previous.hours !== service.hours) {
        logAudit("priceChanged", {
          object: service.name,
          details: `${fmt.money(previous.price)} → ${fmt.money(service.price)}`,
        });
      }
    },
    [logAudit],
  );

  const deleteService = useCallback(
    (id: string) => {
      if (!account || !roleCan(account.role, "prices.edit")) return;
      const service = latest.current.services.find((entry) => entry.id === id);
      if (!service) return;
      setServices((current) => current.filter((entry) => entry.id !== id));
      // An offer limited to this service alone is switched off, not left with an
      // empty list — empty would mean "every service".
      setOffers((current) =>
        current.map((offer) => {
          if (!offer.services.includes(service.name)) return offer;
          const services = offer.services.filter((name) => name !== service.name);
          return { ...offer, services, active: services.length ? offer.active : false };
        }),
      );
      logAudit("priceChanged", { object: service.name, details: L10n.t("Paslauga pašalinta", "Service deleted", "Услуга удалена") });
    },
    [account, logAudit],
  );

  /* ---------------------------------------------------------------------- */
  /* Zones and bays                                                         */
  /* ---------------------------------------------------------------------- */

  // Migration: the first time this studio has no zones, the defaults appear;
  // any legacy bay number used by a job gets its bay. Deterministic ids keep
  // two devices doing this at once from creating duplicates. Waits until the
  // first sync so a linked device takes the studio's structure instead.
  useEffect(() => {
    if (!account) return;
    if (syncConfig && !syncStatus.lastSyncAt) return;
    const initialized = loadValue<boolean>("zonesInitialized") === true;
    const add = missingStructure(zones, bays, jobs, initialized);
    if (add.zones.length) setZones((current) => [...current, ...add.zones.filter((z) => !current.some((c) => c.id === z.id))]);
    if (add.bays.length) setBays((current) => [...current, ...add.bays.filter((b) => !current.some((c) => c.id === b.id))]);
    if (!initialized && (zones.length > 0 || add.zones.length > 0)) saveValue("zonesInitialized", true);
  }, [account, syncConfig, syncStatus.lastSyncAt, zones, bays, jobs]);

  const structureAudit = useCallback(
    (object: string, details: string) => logAudit("structureChanged", { object, details }),
    [logAudit],
  );

  const addZone = useCallback(
    (name: string): StructureError | null => {
      const error = zoneNameError(latest.current.zones, name);
      if (error) return error;
      const zone: Zone = { id: uuid(), name: name.trim(), order: nextOrder(visibleZones(latest.current.zones)), active: true, createdAt: new Date().toISOString() };
      latest.current.zones = [...latest.current.zones, zone];
      setZones((current) => [...current, zone]);
      structureAudit(zone.name, L10n.t("Pridėta zona", "Zone added", "Добавлена зона"));
      return null;
    },
    [structureAudit],
  );

  const renameZone = useCallback(
    (zoneID: string, name: string): StructureError | null => {
      const error = zoneNameError(latest.current.zones, name, zoneID);
      if (error) return error;
      const previous = latest.current.zones.find((zone) => zone.id === zoneID);
      setZones((current) => current.map((zone) => (zone.id === zoneID ? { ...zone, name: name.trim() } : zone)));
      structureAudit(name.trim(), `${previous?.name ?? ""} → ${name.trim()}`);
      return null;
    },
    [structureAudit],
  );

  const setZoneActive = useCallback(
    (zoneID: string, active: boolean) => {
      const zone = latest.current.zones.find((entry) => entry.id === zoneID);
      setZones((current) => current.map((entry) => (entry.id === zoneID ? { ...entry, active } : entry)));
      structureAudit(zone?.name ?? "", active ? L10n.t("Zona įjungta", "Zone activated", "Зона включена") : L10n.t("Zona išjungta", "Zone deactivated", "Зона отключена"));
    },
    [structureAudit],
  );

  const moveZone = useCallback((zoneID: string, direction: -1 | 1) => {
    const changed = reorder(visibleZones(latest.current.zones), zoneID, direction);
    if (!changed.length) return;
    setZones((current) => current.map((zone) => changed.find((entry) => entry.id === zone.id) ?? zone));
  }, []);

  const deleteZone = useCallback(
    (zoneID: string): DeleteCheck => {
      const check = checkDeleteZone(latest.current.jobs, latest.current.bays, zoneID);
      if (!check.ok) return check;
      const zone = latest.current.zones.find((entry) => entry.id === zoneID);
      const used = (bayID: string) => latest.current.jobs.some((job) => (job.bayId || `bay-${job.bay}`) === bayID);
      if (check.archive) {
        setZones((current) => current.map((entry) => (entry.id === zoneID ? { ...entry, archived: true, active: false } : entry)));
        setBays((current) =>
          current
            .filter((bay) => bay.zoneId !== zoneID || used(bay.id))
            .map((bay) => (bay.zoneId === zoneID ? { ...bay, archived: true, active: false } : bay)),
        );
      } else {
        setZones((current) => current.filter((entry) => entry.id !== zoneID));
        setBays((current) => current.filter((bay) => bay.zoneId !== zoneID));
      }
      structureAudit(zone?.name ?? "", L10n.t("Zona pašalinta", "Zone deleted", "Зона удалена"));
      return check;
    },
    [structureAudit],
  );

  const addBays = useCallback(
    (zoneID: string, count: number): number => {
      const amount = Math.max(0, Math.min(Math.floor(count), 200));
      if (!amount || !latest.current.zones.some((zone) => zone.id === zoneID)) return 0;
      const siblings = zoneBays(latest.current.bays, zoneID, true);
      const names = nextBayNames(latest.current.bays, zoneID, amount, L10n.t("Boksas", "Bay", "Бокс"));
      const base = nextOrder(siblings);
      const created: Bay[] = names.map((name, index) => ({
        id: uuid(), zoneId: zoneID, name, order: base + index, active: true, createdAt: new Date().toISOString(),
      }));
      latest.current.bays = [...latest.current.bays, ...created];
      setBays((current) => [...current, ...created]);
      const zone = latest.current.zones.find((entry) => entry.id === zoneID);
      structureAudit(zone?.name ?? "", L10n.t(`Pridėta boksų: ${created.length}`, `Bays added: ${created.length}`, `Добавлено боксов: ${created.length}`));
      return created.length;
    },
    [structureAudit],
  );

  const renameBay = useCallback(
    (bayID: string, name: string): StructureError | null => {
      const bay = latest.current.bays.find((entry) => entry.id === bayID);
      if (!bay) return "empty";
      const error = bayNameError(latest.current.bays, bay.zoneId, name, bayID);
      if (error) return error;
      setBays((current) => current.map((entry) => (entry.id === bayID ? { ...entry, name: name.trim() } : entry)));
      structureAudit(name.trim(), `${bay.name} → ${name.trim()}`);
      return null;
    },
    [structureAudit],
  );

  const setBayActive = useCallback(
    (bayID: string, active: boolean) => {
      const bay = latest.current.bays.find((entry) => entry.id === bayID);
      setBays((current) => current.map((entry) => (entry.id === bayID ? { ...entry, active } : entry)));
      structureAudit(bay?.name ?? "", active ? L10n.t("Boksas įjungtas", "Bay activated", "Бокс включён") : L10n.t("Boksas išjungtas", "Bay deactivated", "Бокс отключён"));
    },
    [structureAudit],
  );

  const moveBay = useCallback((bayID: string, direction: -1 | 1) => {
    const bay = latest.current.bays.find((entry) => entry.id === bayID);
    if (!bay) return;
    const changed = reorder(zoneBays(latest.current.bays, bay.zoneId, true), bayID, direction);
    if (!changed.length) return;
    setBays((current) => current.map((entry) => changed.find((item) => item.id === entry.id) ?? entry));
  }, []);

  const moveBayToZone = useCallback(
    (bayID: string, zoneID: string): StructureError | null => {
      const bay = latest.current.bays.find((entry) => entry.id === bayID);
      if (!bay || bay.zoneId === zoneID) return null;
      const error = bayNameError(latest.current.bays, zoneID, bay.name, bayID);
      if (error) return error;
      const order = nextOrder(zoneBays(latest.current.bays, zoneID, true));
      setBays((current) => current.map((entry) => (entry.id === bayID ? { ...entry, zoneId: zoneID, order } : entry)));
      const from = latest.current.zones.find((zone) => zone.id === bay.zoneId)?.name ?? "";
      const to = latest.current.zones.find((zone) => zone.id === zoneID)?.name ?? "";
      structureAudit(bay.name, `${from} → ${to}`);
      return null;
    },
    [structureAudit],
  );

  const deleteBay = useCallback(
    (bayID: string): DeleteCheck => {
      const check = checkDeleteBay(latest.current.jobs, bayID);
      if (!check.ok) return check;
      const bay = latest.current.bays.find((entry) => entry.id === bayID);
      setBays((current) =>
        check.archive
          ? current.map((entry) => (entry.id === bayID ? { ...entry, archived: true, active: false } : entry))
          : current.filter((entry) => entry.id !== bayID),
      );
      structureAudit(bay?.name ?? "", L10n.t("Boksas pašalintas", "Bay deleted", "Бокс удалён"));
      return check;
    },
    [structureAudit],
  );

  /* ---------------------------------------------------------------------- */
  /* Shifts & staff                                                         */
  /* ---------------------------------------------------------------------- */

  const startShift = useCallback(() => {
    if (!account) return;
    // One open shift per person: a second tap must not start a parallel one.
    if (latest.current.shifts.some((shift) => shift.staffID === account.id && shift.end == null)) return;
    setShifts((current) => [
      ...current,
      { id: uuid(), staffID: account.id, start: new Date().toISOString(), end: null },
    ]);
  }, [account]);

  const endShift = useCallback(() => {
    setShifts((current) =>
      current.map((shift) =>
        shift.staffID === account?.id && shift.end == null
          ? { ...shift, end: new Date().toISOString() }
          : shift,
      ),
    );
  }, [account]);

  const addStaff = useCallback(
    async (member: StaffMember, password: string) => {
      // A manager sets only a starting password and never learns the one the
      // person ends up using.
      await credentials.set(member.email, password, true);
      setStaff((current) => [...current, member]);
      logAudit("staffCreated", { object: member.fullName, details: member.email });
    },
    [logAudit],
  );

  const updateStaffRole = useCallback(
    (id: UUID, nextRole: StaffRole) => {
      // Nobody changes their own role: a studio can never lock its last manager out.
      if (id === account?.id) return;
      setStaff((current) =>
        current.map((member) => (member.id === id ? { ...member, role: nextRole } : member)),
      );
      const member = staff.find((entry) => entry.id === id);
      logAudit("staffUpdated", { object: member?.fullName ?? "", details: nextRole });
    },
    [account, logAudit, staff],
  );

  const deactivateStaff = useCallback(
    (id: UUID) => {
      if (id === account?.id) return;
      const member = staff.find((entry) => entry.id === id);
      setStaff((current) =>
        current.map((entry) => (entry.id === id ? { ...entry, isActive: false } : entry)),
      );
      if (member) {
        credentials.remove(member.email);
        // Closed access closes every way in: passwords and passkeys.
        setPasskeys((current) => current.filter((entry) => entry.email !== member.email.toLowerCase()));
        logAudit("staffDeactivated", { object: member.fullName });
      }
    },
    [account, logAudit, staff],
  );

  const reissuePassword = useCallback(
    async (id: UUID, password: string) => {
      const member = staff.find((entry) => entry.id === id);
      if (!member) return;
      await credentials.set(member.email, password, true);
      logAudit("passwordChanged", {
        object: member.fullName,
        details: L10n.t("Išduotas pradinis slaptažodis", "Starting password issued", "Выдан стартовый пароль"),
      });
    },
    [logAudit, staff],
  );

  /* ---------------------------------------------------------------------- */
  /* Notifications, consent, settings                                       */
  /* ---------------------------------------------------------------------- */

  const markNotificationsRead = useCallback(() => {
    setNotifications((current) => current.map((entry) => ({ ...entry, isRead: true })));
  }, []);

  const clearNotifications = useCallback(() => setNotifications([]), []);

  const auditEventsIn = useCallback(
    (group: AuditGroup) =>
      group === "all"
        ? auditEvents
        : auditEvents.filter((entry) => auditActionGroup[entry.action] === group),
    [auditEvents],
  );

  const hasConsent = useCallback(
    (type: ConsentType) => {
      const latest = consents
        .filter((entry) => entry.type === type)
        .sort((a, b) => Date.parse(b.date) - Date.parse(a.date))[0];
      return latest?.isGranted ?? false;
    },
    [consents],
  );

  const needsConsent = account !== null && !hasConsent("dataProcessing");

  const grantConsent = useCallback(
    (type: ConsentType, source = "sign_in") => {
      setConsents((current) => [
        {
          id: uuid(),
          type,
          isGranted: true,
          date: new Date().toISOString(),
          email: account?.email ?? "",
          source,
          policyVersion: POLICY_VERSION,
        },
        ...current,
      ]);
      logAudit("consentGranted", { object: type });
    },
    [account, logAudit],
  );

  const revokeConsent = useCallback(
    (type: ConsentType) => {
      setConsents((current) => [
        {
          id: uuid(),
          type,
          isGranted: false,
          date: new Date().toISOString(),
          email: account?.email ?? "",
          source: "settings",
          policyVersion: POLICY_VERSION,
        },
        ...current,
      ]);
      logAudit("consentRevoked", { object: type });
    },
    [account, logAudit],
  );

  const revokeSession = useCallback(
    (id: UUID) => {
      setSessions((current) =>
        current.map((session) =>
          session.id === id
            ? { ...session, endedAt: new Date().toISOString(), endReason: "revoked" }
            : session,
        ),
      );
      logAudit("sessionRevoked");
      if (id === currentSessionID) {
        setCurrentSessionID(null);
        setAccount(null);
      }
    },
    [currentSessionID, logAudit],
  );

  const setAppLock = useCallback(
    (enabled: boolean) => {
      setSettings((current) => ({ ...current, isAppLockEnabled: enabled }));
      logAudit("settingsChanged", {
        object: L10n.t("Užraktas", "Lock", "Блокировка"),
        details: enabled ? L10n.t("įjungtas", "on", "включена") : L10n.t("išjungtas", "off", "выключена"),
      });
    },
    [logAudit],
  );

  const setNotificationKind = useCallback((kind: NotificationKind, enabled: boolean) => {
    // Security reads «always» and has no switch.
    if (kind === "security") return;
    setSettings((current) => ({
      ...current,
      enabledNotificationKinds: enabled
        ? Array.from(new Set([...current.enabledNotificationKinds, kind]))
        : current.enabledNotificationKinds.filter((entry) => entry !== kind),
    }));
  }, []);

  const setAuditRetention = useCallback(
    (days: number) => {
      setSettings((current) => ({ ...current, auditRetentionDays: days }));
      logAudit("settingsChanged", { object: L10n.t("Žurnalo saugojimas", "Journal retention", "Хранение журнала"), details: L10n.t(`${days} d.`, `${days} d`, `${days} дн.`) });
    },
    [logAudit],
  );

  const setAppearance = useCallback((appearance: AppSettings["appearance"]) => {
    setSettings((current) => ({ ...current, appearance }));
  }, []);

  const setLanguage = useCallback((language: AppSettings["language"]) => {
    // Switch synchronously, so the render triggered below is already translated.
    L10n.setLanguage(language);
    setSettings((current) => ({ ...current, language }));
  }, []);

  const toggleStudioPin = useCallback((sectionID: string) => {
    setSettings((current) => {
      const pinned = current.pinnedStudioSections.includes(sectionID)
        ? current.pinnedStudioSections.filter((entry) => entry !== sectionID)
        : [...current.pinnedStudioSections, sectionID].slice(0, 6);
      return { ...current, pinnedStudioSections: pinned };
    });
  }, []);

  const isStudioPinned = useCallback(
    (sectionID: string) => settings.pinnedStudioSections.includes(sectionID),
    [settings.pinnedStudioSections],
  );

  const updateStudioProfile = useCallback(
    (profile: StudioProfile) => {
      setStudioProfile(profile);
      logAudit("settingsChanged", { object: L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии") });
    },
    [logAudit],
  );

  const addDataRequest = useCallback(
    (kind: DataRequestKind, subjectName: string, contact: string, details: string) => {
      const due = new Date();
      due.setDate(due.getDate() + DATA_REQUEST_DEADLINE_DAYS);
      setDataRequests((current) => [
        {
          id: uuid(),
          kind,
          subjectName,
          contact,
          details,
          status: "new",
          createdAt: new Date().toISOString(),
          dueAt: due.toISOString(),
          closedAt: null,
          resolution: "",
        },
        ...current,
      ]);
      logAudit("settingsChanged", { object: L10n.t("Prašymas", "Request", "Обращение"), details: subjectName });
    },
    [logAudit],
  );

  const advanceDataRequest = useCallback(
    (id: UUID, status: DataRequest["status"], resolution: string) => {
      setDataRequests((current) =>
        current.map((entry) =>
          entry.id === id
            ? {
                ...entry,
                status,
                resolution,
                closedAt:
                  status === "completed" || status === "rejected"
                    ? new Date().toISOString()
                    : null,
              }
            : entry,
        ),
      );
    },
    [],
  );

  // Retention: journal entries older than the configured window are dropped.
  useEffect(() => {
    const cutoff = Date.now() - settings.auditRetentionDays * 86_400_000;
    setAuditEvents((current) => {
      const kept = current.filter((entry) => Date.parse(entry.date) >= cutoff);
      return kept.length === current.length ? current : kept;
    });
  }, [settings.auditRetentionDays]);

  const purgeAllData = useCallback(() => {
    setSenis([]);
    setJobs([]);
    setCustomers([]);
    setVehicles([]);
    setLeads([]);
    setPayments([]);
    setMovements([]);
    setNotifications([]);
    logAudit("settingsChanged", { object: L10n.t("Duomenų bazė", "Database", "База данных"), details: L10n.t("Išvalyta", "Purged", "Очищена") });
  }, [logAudit]);

  const deleteAccount = useCallback(() => {
    if (!account) return;
    // Destroys the sign-in identity and the credential, not merely the session.
    // Business records stay — the studio is required to keep them.
    credentials.remove(account.email);
    setStaff((current) =>
      current.map((member) =>
        member.id === account.id ? { ...member, isActive: false } : member,
      ),
    );
    logAudit("staffDeactivated", { object: account.fullName, details: L10n.t("Paskyra pašalinta", "Account deleted", "Аккаунт удалён") });
    setAccount(null);
    setCurrentSessionID(null);
  }, [account, logAudit]);

  const value = useMemo<StoreValue>(
    () => ({
      jobs,
      customers,
      vehicles,
      leads,
      services,
      zones,
      bays,
      payments,
      inventory,
      movements,
      shifts,
      staff,
      notifications,
      auditEvents,
      consents,
      sessions,
      dataRequests,
      senis,
      settings,
      studioProfile,
      account,
      invoiceCounter,

      isSignedIn: account !== null,
      needsOwnerSetup,
      isLocked,
      setLocked,
      unlock,
      requiresPasswordChange,
      role,
      can: (permission: Permission) => roleCan(role, permission),
      lockoutRemaining,
      now,

      signIn,
      signOut,
      createOwnerAccount,
      changePassword,

      jobsOn,
      todayJobs,
      job,
      jobsInStudio,
      readyJobs,
      debtJobs,
      paymentsFor,
      paidAmount,
      dueAmount,
      totalDebt,
      clientBalance,
      revenue,
      todayRevenue,
      revenueThisWeek,
      revenueThisMonth,
      jobsCompleted,
      search,
      lowStockItems,
      openLeads,
      leadsAwaitingCallback,
      customer,
      vehicle,
      vehiclesFor,
      jobsForCustomer,
      jobsForVehicle,
      inventoryItem,
      unreadNotificationCount,
      activeShift,
      isOnShift: activeShift !== null,
      shiftSeconds,
      shiftSecondsFor,
      completedToday,
      completedTodayFor,
      weeklyCompletion,
      topServices,
      averageJobSeconds,
      accountSessions,

      addJob,
      updateJob,
      deleteJob,
      toggleStep,
      toggleStepTimer,
      setStatus,
      updateNotes,
      checkInVehicle,
      completeWork,
      handOver,
      reopenJob,
      addPayment,
      refundPayment,
      issueInvoice,
      addPhoto,
      removePhoto,
      addMaterial,
      removeMaterial,

      addCustomer,
      updateCustomer,
      addVehicle,
      findOrCreateCustomer,
      addLead,
      addSenis,
      notify: pushNotification,
      updateSenis,
      removeSenis,
      deleteLead,
      convertLead,

      addService,
      updateService,
      deleteService,
      addZone, renameZone, setZoneActive, moveZone, deleteZone,
      addBays, renameBay, setBayActive, moveBay, moveBayToZone, deleteBay,
      passkeys, addPasskey, removePasskey, signInWithPasskey,
      offers, saveOffer, deleteOffer, setDiscount, cashClosings, closeCash,

      addInventoryItem,
      updateInventoryItem,
      deleteInventoryItem,
      consumeStock,
      restock,
      reorderLowStock,

      startShift,
      endShift,

      addStaff,
      updateStaffRole,
      deactivateStaff,
      reissuePassword,

      markNotificationsRead,
      clearNotifications,

      logAudit,
      auditEventsIn,
      hasConsent,
      needsConsent,
      grantConsent,
      revokeConsent,
      revokeSession,
      setAppLock,
      setNotificationKind,
      setAuditRetention,
      setAppearance,
      setLanguage,
      toggleStudioPin,
      isStudioPinned,
      updateStudioProfile,
      addDataRequest,
      advanceDataRequest,
      purgeAllData,
      deleteAccount,
      syncStatus,
      syncConfig,
      connectSync,
      joinStudio,
      disconnectSync,
      syncNow,
    }),
    [
      jobs, customers, vehicles, leads, services, zones, bays, payments, inventory, movements,
      addZone, renameZone, setZoneActive, moveZone, deleteZone,
      addBays, renameBay, setBayActive, moveBay, moveBayToZone, deleteBay,
      passkeys, addPasskey, removePasskey, signInWithPasskey,
      offers, saveOffer, deleteOffer, setDiscount, cashClosings, closeCash,
      shifts, staff, notifications, auditEvents, consents, sessions, dataRequests, senis, addSenis, updateSenis, removeSenis, pushNotification,
      settings, studioProfile, account, invoiceCounter, needsOwnerSetup, isLocked,
      requiresPasswordChange, role, lockoutRemaining, now, signIn, signOut,
      createOwnerAccount, changePassword, jobsOn, todayJobs, job, jobsInStudio,
      readyJobs, paymentsFor, paidAmount, dueAmount, debtJobs, totalDebt,
      clientBalance, revenue, todayRevenue, revenueThisWeek, revenueThisMonth,
      jobsCompleted, search, lowStockItems, openLeads, leadsAwaitingCallback,
      customer, vehicle, vehiclesFor, jobsForCustomer, jobsForVehicle,
      inventoryItem, unreadNotificationCount, activeShift, shiftSeconds,
      shiftSecondsFor, completedToday, completedTodayFor, weeklyCompletion,
      topServices, averageJobSeconds, accountSessions, addJob, updateJob,
      deleteJob, toggleStep, toggleStepTimer, setStatus, updateNotes,
      checkInVehicle, completeWork, handOver, reopenJob, addPayment,
      refundPayment, issueInvoice, addPhoto, removePhoto, addMaterial,
      removeMaterial, addCustomer, updateCustomer, addVehicle,
      findOrCreateCustomer, addLead, deleteLead, convertLead, addService,
      updateService, deleteService, addInventoryItem, updateInventoryItem, deleteInventoryItem,
      consumeStock, restock, reorderLowStock, startShift, endShift, addStaff,
      updateStaffRole, deactivateStaff, reissuePassword, markNotificationsRead,
      clearNotifications, logAudit, auditEventsIn, hasConsent, needsConsent,
      grantConsent, revokeConsent, revokeSession, setAppLock,
      setNotificationKind, setAuditRetention, setAppearance, setLanguage,
      toggleStudioPin, isStudioPinned, updateStudioProfile, addDataRequest,
      advanceDataRequest, purgeAllData, deleteAccount,
      syncStatus, syncConfig, connectSync, joinStudio, disconnectSync, syncNow, unlock,
    ],
  );

  return <StoreContext.Provider value={value}>{children}</StoreContext.Provider>;
}

export function useStore(): StoreValue {
  const value = useContext(StoreContext);
  if (!value) throw new Error("useStore must be used inside StoreProvider");
  return value;
}
