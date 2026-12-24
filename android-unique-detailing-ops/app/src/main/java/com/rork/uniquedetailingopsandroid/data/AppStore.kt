package com.rork.uniquedetailingopsandroid.data

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.rork.uniquedetailingopsandroid.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Single source of truth for orders, clients, warehouse, shifts and the
 * signed-in account. All mutations persist immediately, so the studio's state
 * survives relaunch.
 */
data class StudioState(
    val jobs: List<Job> = emptyList(),
    val customers: List<Customer> = emptyList(),
    val vehicles: List<Vehicle> = emptyList(),
    val leads: List<Lead> = emptyList(),
    val services: List<ServiceItem> = emptyList(),
    /** Operational structure (Zona → Boksas), edited in Studio → Zones and bays. */
    val zones: List<Zone> = emptyList(),
    val offers: List<Offer> = emptyList(),
    val cashClosings: List<CashClosing> = emptyList(),
    val bays: List<Bay> = emptyList(),
    val payments: List<Payment> = emptyList(),
    val inventory: List<InventoryItem> = emptyList(),
    val movements: List<StockMovement> = emptyList(),
    val shifts: List<ShiftRecord> = emptyList(),
    val staff: List<StaffMember> = emptyList(),
    val notifications: List<AppNotification> = emptyList(),
    val auditEvents: List<AuditEvent> = emptyList(),
    val consents: List<ConsentRecord> = emptyList(),
    val sessions: List<SessionRecord> = emptyList(),
    val dataRequests: List<DataRequest> = emptyList(),
    val senis: List<SenisRecord> = emptyList(),
    val settings: AppSettings = AppSettings(),
    val studioProfile: StudioProfile = StudioProfile(),
    val account: StaffMember? = null,
    val invoiceCounter: Int = 4100,
    val currentSessionID: String? = null,
    val isLocked: Boolean = false,
    val requiresPasswordChange: Boolean = false,
    val failedAttempts: Int = 0,
    val lockoutUntil: Long? = null,
    /** Ticks every second so shift and step timers stay live. */
    val now: Long = System.currentTimeMillis(),
) {
    val isSignedIn: Boolean get() = account != null
    val role: StaffRole get() = account?.role ?: StaffRole.MASTER
    val needsOwnerSetup: Boolean get() = staff.none { it.isActive }

    fun can(permission: Permission): Boolean = role.can(permission)

    val lockoutRemaining: Int
        get() = lockoutUntil?.let { max(((it - now) / 1000).toInt(), 0) } ?: 0
}

class AppStore(application: Application) : AndroidViewModel(application) {

    private val store = LocalStore(application)
    private val credentials = CredentialStore(store)

    private val _state = MutableStateFlow(StudioState())
    val state: StateFlow<StudioState> = _state.asStateFlow()

    /**
     * Demonstration data exists outside production only. A production build
     * starts empty — a real studio must never find invented clients in its books.
     */
    // No demo data in any build (logins are provided) — except the debug-only screenshot mode.
    private val usesDemoData: Boolean = com.rork.uniquedetailingopsandroid.UiScreenshots.enabled
    val showsTestAccounts: Boolean get() = usesDemoData

    companion object {
        const val POLICY_VERSION = "1.0"
        private const val SESSION_HOURS = 12
        private const val MAX_FAILED_ATTEMPTS = 5
        private const val LOCKOUT_SECONDS = 60
    }

    /* ---------------------------------------------------------------------- */
    /* Sync between the studio's devices                                      */
    /* ---------------------------------------------------------------------- */

    private val json get() = store.jsonInstance
    private val codec = WireCodec(store)
    private val sync = SyncEngine(store, viewModelScope)
    /** Client pages: photo reports, warranty certificates, gift cards (server-side). */
    val publicLinks = PublicLinks { sync.config to sync.userToken }
    val syncStatus: StateFlow<SyncStatus> = sync.status
    private val _syncConfig = MutableStateFlow(sync.config)
    val syncConfig: StateFlow<SyncConfig?> = _syncConfig.asStateFlow()

    private fun <T> listAdapter(
        collection: String,
        serializer: KSerializer<T>,
        read: (StudioState) -> List<T>,
        id: (T) -> String,
        write: (StudioState, List<T>) -> StudioState,
        sort: ((List<T>) -> List<T>)? = null,
    ) = SyncAdapter(
        collection = collection,
        list = { json.keyed(read(_state.value), serializer, id) },
        apply = { changes ->
            mutate { current ->
                val map = LinkedHashMap(read(current).associateBy(id))
                for ((key, data) in changes) {
                    if (data == null) {
                        map.remove(key)
                        continue
                    }
                    val existing = map[key]?.let { json.encodeToJsonElement(serializer, it).jsonObject }
                    val local = codec.fromWire(collection, data, existing)
                    runCatching { json.decodeFromJsonElement(serializer, local) }.getOrNull()?.let { map[key] = it }
                }
                val list = map.values.toList()
                write(current, sort?.invoke(list) ?: list)
            }
        },
        toWire = { codec.toWire(collection, it) },
    )

    private fun registerSync() {
        sync.register(
            listOf(
                listAdapter("jobs", Job.serializer(), { it.jobs }, { it.id }, { s, l -> s.copy(jobs = l) }) { l -> l.sortedBy { it.start } },
                listAdapter("customers", Customer.serializer(), { it.customers }, { it.id }, { s, l -> s.copy(customers = l) }),
                listAdapter("vehicles", Vehicle.serializer(), { it.vehicles }, { it.id }, { s, l -> s.copy(vehicles = l) }),
                listAdapter("leads", Lead.serializer(), { it.leads }, { it.id }, { s, l -> s.copy(leads = l) }) { l -> l.sortedByDescending { it.createdAt } },
                listAdapter("services", ServiceItem.serializer(), { it.services }, { it.id }, { s, l -> s.copy(services = l) }),
                listAdapter("zones", Zone.serializer(), { it.zones }, { it.id }, { s, l -> s.copy(zones = l) }),
                listAdapter("offers", Offer.serializer(), { it.offers }, { it.id }, { s, l -> s.copy(offers = l) }),
                listAdapter("cashClosings", CashClosing.serializer(), { it.cashClosings }, { it.id }, { s, l -> s.copy(cashClosings = l) }),
                listAdapter("bays", Bay.serializer(), { it.bays }, { it.id }, { s, l -> s.copy(bays = l) }),
                listAdapter("payments", Payment.serializer(), { it.payments }, { it.id }, { s, l -> s.copy(payments = l) }) { l -> l.sortedByDescending { it.date } },
                listAdapter("inventory", InventoryItem.serializer(), { it.inventory }, { it.id }, { s, l -> s.copy(inventory = l) }),
                listAdapter("movements", StockMovement.serializer(), { it.movements }, { it.id }, { s, l -> s.copy(movements = l) }) { l -> l.sortedByDescending { it.date } },
                listAdapter("staff", StaffMember.serializer(), { it.staff }, { it.id }, { s, l -> s.copy(staff = l) }),
                listAdapter("shifts", ShiftRecord.serializer(), { it.shifts }, { it.id }, { s, l -> s.copy(shifts = l) }) { l -> l.sortedByDescending { it.start } },
                listAdapter("audit", AuditEvent.serializer(), { it.auditEvents }, { it.id }, { s, l -> s.copy(auditEvents = l) }) { l -> l.sortedByDescending { it.date } },
                listAdapter("consents", ConsentRecord.serializer(), { it.consents }, { it.id }, { s, l -> s.copy(consents = l) }),
                listAdapter("dataRequests", DataRequest.serializer(), { it.dataRequests }, { it.id }, { s, l -> s.copy(dataRequests = l) }) { l -> l.sortedByDescending { it.createdAt } },
                listAdapter("senis", SenisRecord.serializer(), { it.senis }, { it.id }, { s, l -> s.copy(senis = l) }) { l -> l.sortedByDescending { it.createdAt } },
                SyncAdapter(
                    collection = "meta",
                    list = {
                        val current = _state.value
                        mapOf(
                            "studioProfile" to json.encodeToJsonElement(StudioProfile.serializer(), current.studioProfile).jsonObject,
                            "invoiceCounter" to buildJsonObject { put("value", current.invoiceCounter) },
                        )
                    },
                    apply = { changes ->
                        for ((id, data) in changes) {
                            if (data == null) continue
                            when (id) {
                                "studioProfile" -> runCatching { json.decodeFromJsonElement(StudioProfile.serializer(), data) }
                                    .getOrNull()?.let { profile -> mutate { it.copy(studioProfile = profile) } }
                                // Counters only move forward: two devices never reuse an invoice number.
                                "invoiceCounter" -> data["value"]?.jsonPrimitive?.intOrNull?.let { value ->
                                    mutate { it.copy(invoiceCounter = maxOf(it.invoiceCounter, value)) }
                                }
                            }
                        }
                    },
                ),
                SyncAdapter(
                    collection = "credentials",
                    list = { credentials.exportWire() },
                    apply = { changes -> credentials.importWire(changes) },
                ),
            ),
        )
        credentials.onChange = { sync.schedulePush() }
        sync.start()
    }

    /** Joins (or creates) the studio's shared space with a pairing code or new settings. */
    fun connectSync(config: SyncConfig) {
        sync.stop()
        sync.configure(config)
        _syncConfig.value = config
        sync.start()
    }

    /**
     * Joins an existing studio with a pairing code. The studio's data replaces
     * whatever this device held, so tests or an old install never leak into it.
     */
    fun joinStudio(config: SyncConfig) {
        sync.stop()
        credentials.clear()
        _state.update { current ->
            val next = current.copy(
                jobs = emptyList(), customers = emptyList(), vehicles = emptyList(), leads = emptyList(),
                services = emptyList(), zones = emptyList(), offers = emptyList(), cashClosings = emptyList(), bays = emptyList(), payments = emptyList(), inventory = emptyList(), movements = emptyList(),
                shifts = emptyList(), staff = emptyList(), auditEvents = emptyList(), consents = emptyList(),
                dataRequests = emptyList(), senis = emptyList(), account = null, currentSessionID = null,
            )
            persist(next)
            next
        }
        connectSync(config)
    }

    fun disconnectSync() {
        sync.stop()
        sync.configure(null)
        _syncConfig.value = null
        sync.start()
    }

    fun syncNow() {
        viewModelScope.launch { sync.syncNow() }
    }

    init {
        load()
        registerSync()
        if (com.rork.uniquedetailingopsandroid.UiScreenshots.enabled) {
            val shots = com.rork.uniquedetailingopsandroid.UiScreenshots
            setLanguage(AppLanguage.entries.firstOrNull { it.name.equals(shots.language, true) } ?: AppLanguage.LT)
            viewModelScope.launch {
                signIn("mantas@uniquemotorworks.lt", SeedData.DEMO_PASSWORD)
                ConsentType.entries.forEach { grantConsent(it) }
            }
        }
        // Zona → Boksas migration: defaults the first time, legacy bay numbers get
        // their bay. Waits for the first sync on a linked device. Converges: once
        // nothing is missing, nothing is written.
        viewModelScope.launch {
            kotlinx.coroutines.flow.combine(_state, sync.status) { state, status -> state to status }.collect { (state, status) ->
                if (state.account == null) return@collect
                if (sync.config != null && status.lastSyncAt == null) return@collect
                ensureStructure(state)
            }
        }
        // The server wants a fresh sign-in (strict mode, session ran out): back
        // to the sign-in screen; signing in again restores the server session.
        viewModelScope.launch {
            sync.status.collect { status ->
                if (status.needsSignIn && _state.value.account != null) signOut()
            }
        }
        // One clock for the whole app, so every timer ticks together.
        viewModelScope.launch {
            while (true) {
                delay(1000)
                _state.update { it.copy(now = System.currentTimeMillis()) }
            }
        }
    }

    private fun load() {
        val demo = usesDemoData
        val staff = store.load<List<StaffMember>>("staff")
            ?: if (demo) SeedData.demoStaff else emptyList()
        val inventory = store.load<List<InventoryItem>>("inventory")
            ?: if (demo) SeedData.inventory else emptyList()
        val settings = store.load<AppSettings>("settings") ?: AppSettings()
        L10n.language = settings.language

        val account = store.load<StaffMember>("account")

        _state.value = StudioState(
            jobs = store.load<List<Job>>("jobs") ?: if (demo) SeedData.jobs(inventory) else emptyList(),
            customers = store.load<List<Customer>>("customers") ?: if (demo) SeedData.customers else emptyList(),
            vehicles = store.load<List<Vehicle>>("vehicles") ?: if (demo) SeedData.vehicles else emptyList(),
            leads = store.load<List<Lead>>("leads") ?: if (demo) SeedData.leads else emptyList(),
            // The price list is the studio's own catalogue, not demo data: it
            // ships in every build so the first order can be created immediately.
            services = store.load<List<ServiceItem>>("services") ?: SeedData.services,
            zones = store.load<List<Zone>>("zones") ?: emptyList(),
            offers = store.load<List<Offer>>("offers") ?: emptyList(),
            cashClosings = store.load<List<CashClosing>>("cashClosings") ?: emptyList(),
            bays = store.load<List<Bay>>("bays") ?: emptyList(),
            payments = store.load<List<Payment>>("payments") ?: if (demo) SeedData.payments else emptyList(),
            inventory = inventory,
            movements = store.load<List<StockMovement>>("movements") ?: emptyList(),
            shifts = store.load<List<ShiftRecord>>("shifts") ?: if (demo) SeedData.shifts(staff) else emptyList(),
            staff = staff,
            notifications = store.load<List<AppNotification>>("notifications")
                ?: if (demo) SeedData.notifications else emptyList(),
            auditEvents = store.load<List<AuditEvent>>("audit") ?: emptyList(),
            consents = store.load<List<ConsentRecord>>("consents") ?: emptyList(),
            sessions = store.load<List<SessionRecord>>("sessions") ?: emptyList(),
            dataRequests = store.load<List<DataRequest>>("dataRequests") ?: emptyList(),
            senis = store.load<List<SenisRecord>>("senis") ?: emptyList(),
            settings = settings,
            studioProfile = store.load<StudioProfile>("studioProfile") ?: StudioProfile(),
            account = account,
            invoiceCounter = store.load<Int>("invoiceCounter") ?: 4100,
            currentSessionID = store.load<String>("currentSession"),
            isLocked = settings.isAppLockEnabled && account != null,
        )

        // Demonstration accounts get their demo password once, so development
        // behaves exactly like production: the same verification path.
        if (demo && credentials.isEmpty) {
            viewModelScope.launch(Dispatchers.IO) {
                SeedData.demoStaff.forEach { credentials.set(it.email, SeedData.DEMO_PASSWORD) }
            }
        }

        purgeExpiredAudit()
    }

    /* ---------------------------------------------------------------------- */
    /* Persistence                                                            */
    /* ---------------------------------------------------------------------- */

    private fun persist(state: StudioState) {
        viewModelScope.launch(Dispatchers.IO) {
            store.save("jobs", state.jobs)
            store.save("customers", state.customers)
            store.save("vehicles", state.vehicles)
            store.save("leads", state.leads)
            store.save("services", state.services)
            store.save("zones", state.zones)
            store.save("offers", state.offers)
            store.save("cashClosings", state.cashClosings)
            store.save("bays", state.bays)
            store.save("payments", state.payments)
            store.save("inventory", state.inventory)
            store.save("movements", state.movements)
            store.save("shifts", state.shifts)
            store.save("staff", state.staff)
            store.save("notifications", state.notifications)
            store.save("audit", state.auditEvents)
            store.save("consents", state.consents)
            store.save("sessions", state.sessions)
            store.save("dataRequests", state.dataRequests)
            store.save("senis", state.senis)
            store.save("settings", state.settings)
            store.save("studioProfile", state.studioProfile)
            store.save("invoiceCounter", state.invoiceCounter)
            state.account?.let { store.save("account", it) } ?: store.remove("account")
            state.currentSessionID?.let { store.save("currentSession", it) }
                ?: store.remove("currentSession")
        }
    }

    /** Every mutation goes through here, so nothing can change without saving. */
    private fun mutate(transform: (StudioState) -> StudioState) {
        _state.update { current ->
            var next = transform(current)
            // A manager on another device changed this person's role or closed access.
            val account = next.account
            if (account != null) {
                val member = next.staff.firstOrNull { it.id == account.id }
                if (member != null && !member.isActive) {
                    next = next.copy(account = null, currentSessionID = null)
                } else if (member != null && (member.role != account.role || member.fullName != account.fullName)) {
                    next = next.copy(account = member)
                }
            }
            persist(next)
            next
        }
        sync.schedulePush()
    }

    fun photoFile(name: String) = store.photoFile(name)

    /** The order's own picture for lists: the newest "after" photo, else the newest. */
    fun coverPhoto(job: Job): java.io.File? =
        (job.photos.filter { it.stage == PhotoStage.AFTER }.maxByOrNull { it.date } ?: job.photos.maxByOrNull { it.date })
            ?.let { store.photoFile(it.fileName) }
            ?.takeIf { it.exists() }

    /* ---------------------------------------------------------------------- */
    /* Audit                                                                  */
    /* ---------------------------------------------------------------------- */

    fun logAudit(
        action: AuditAction,
        objectName: String = "",
        details: String = "",
        objectID: String? = null,
    ) {
        mutate { current ->
            current.copy(
                auditEvents = listOf(
                    AuditEvent(
                        action = action,
                        actor = current.account?.fullName ?: "—",
                        actorRole = current.account?.role ?: StaffRole.MASTER,
                        objectName = objectName,
                        details = details,
                        objectID = objectID,
                    ),
                ) + current.auditEvents,
            )
        }
    }

    fun auditEvents(group: AuditGroup): List<AuditEvent> =
        if (group == AuditGroup.ALL) state.value.auditEvents
        else state.value.auditEvents.filter { it.action.group == group }

    private fun purgeExpiredAudit() {
        val cutoff = System.currentTimeMillis() -
            state.value.settings.auditRetentionDays * 86_400_000L
        mutate { it.copy(auditEvents = it.auditEvents.filter { event -> event.date >= cutoff }) }
    }

    private fun pushNotification(kind: NotificationKind, title: String, message: String) {
        mutate { current ->
            // Security notifications are always delivered and have no switch.
            if (kind != NotificationKind.SECURITY &&
                !current.settings.enabledNotificationKinds.contains(kind)
            ) {
                return@mutate current
            }
            current.copy(
                notifications = listOf(
                    AppNotification(kind = kind, title = title, message = message),
                ) + current.notifications,
            )
        }
    }

    /* ---------------------------------------------------------------------- */
    /* Auth                                                                   */
    /* ---------------------------------------------------------------------- */

    suspend fun signIn(email: String, password: String): Result<Unit> {
        val current = state.value
        current.lockoutUntil?.let {
            if (it > System.currentTimeMillis()) {
                return Result.failure(
                    IllegalStateException(
                        L10n.t("Per daug bandymų. Šiek tiek palaukite.", "Too many attempts. Please wait a moment.", "Слишком много попыток. Подождите немного."),
                    ),
                )
            }
        }

        val member = current.staff.firstOrNull {
            it.email.equals(email.trim(), ignoreCase = true) && it.isActive
        }
        val ok = member != null && withContext(Dispatchers.IO) {
            credentials.verify(email, password)
        }

        // A wrong password and an address that does not exist give the same
        // answer — the form never doubles as a staff directory.
        if (!ok || member == null) {
            val attempts = current.failedAttempts + 1
            mutate {
                it.copy(
                    failedAttempts = if (attempts >= MAX_FAILED_ATTEMPTS) 0 else attempts,
                    lockoutUntil = if (attempts >= MAX_FAILED_ATTEMPTS) {
                        System.currentTimeMillis() + LOCKOUT_SECONDS * 1000L
                    } else {
                        it.lockoutUntil
                    },
                )
            }
            logAudit(AuditAction.SIGN_IN_FAILED, objectName = email)
            return Result.failure(
                IllegalArgumentException(L10n.t("Neteisingas el. paštas arba slaptažodis.", "Wrong e-mail or password.", "Неверная почта или пароль.")),
            )
        }

        val session = SessionRecord(
            accountEmail = member.email,
            deviceName = "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}".trim(),
        )
        val isTemporary = withContext(Dispatchers.IO) { credentials.isTemporary(member.email) }

        mutate {
            it.copy(
                account = member,
                sessions = listOf(session) + it.sessions,
                currentSessionID = session.id,
                failedAttempts = 0,
                lockoutUntil = null,
                isLocked = false,
                requiresPasswordChange = isTemporary,
                auditEvents = listOf(
                    AuditEvent(
                        action = AuditAction.SIGN_IN,
                        actor = member.fullName,
                        actorRole = member.role,
                        objectName = member.email,
                    ),
                ) + it.auditEvents,
            )
        }
        // Server session: lets the server apply this person's role (background, offline-safe).
        viewModelScope.launch { sync.signInOnServer(email.trim().lowercase(), password) }
        return Result.success(Unit)
    }

    /** The signed-in person's server token, for Senis' server questions. */
    val userToken: String? get() = sync.userToken

    fun signOut() {
        sync.clearUserSession()
        val email = state.value.account?.email ?: ""
        logAudit(AuditAction.SIGN_OUT, objectName = email)
        mutate { current ->
            current.copy(
                sessions = current.sessions.map { session ->
                    if (session.id == current.currentSessionID) {
                        session.copy(
                            endedAt = System.currentTimeMillis(),
                            endReason = SessionEndReason.SIGNED_OUT,
                        )
                    } else {
                        session
                    }
                },
                account = null,
                currentSessionID = null,
                requiresPasswordChange = false,
            )
        }
    }

    suspend fun createOwnerAccount(
        fullName: String,
        email: String,
        password: String,
        address: String,
    ) {
        val initials = fullName.split(" ").take(2)
            .mapNotNull { it.firstOrNull()?.toString() }
            .joinToString("").uppercase()
        val owner = StaffMember(
            fullName = fullName,
            email = email.trim().lowercase(),
            role = StaffRole.MANAGER,
            initials = initials,
        )
        withContext(Dispatchers.IO) { credentials.set(owner.email, password) }
        val session = SessionRecord(
            accountEmail = owner.email,
            deviceName = "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}".trim(),
        )
        mutate {
            it.copy(
                staff = it.staff + owner,
                studioProfile = it.studioProfile.copy(address = address),
                account = owner,
                sessions = listOf(session) + it.sessions,
                currentSessionID = session.id,
                auditEvents = listOf(
                    AuditEvent(
                        action = AuditAction.STAFF_CREATED,
                        actor = owner.fullName,
                        actorRole = StaffRole.MANAGER,
                        objectName = owner.email,
                        details = L10n.t("Pirmoji studijos paskyra", "First studio account", "Первый аккаунт студии"),
                    ),
                ) + it.auditEvents,
            )
        }
    }

    suspend fun changePassword(current: String, next: String): Result<Unit> {
        val account = state.value.account ?: return Result.failure(IllegalStateException())
        val ok = withContext(Dispatchers.IO) { credentials.verify(account.email, current) }
        if (!ok) {
            return Result.failure(
                IllegalArgumentException(L10n.t("Dabartinis slaptažodis neteisingas.", "Current password is wrong.", "Текущий пароль неверен.")),
            )
        }
        withContext(Dispatchers.IO) { credentials.set(account.email, next, false) }
        mutate { it.copy(requiresPasswordChange = false) }
        logAudit(AuditAction.PASSWORD_CHANGED, objectName = account.email)
        pushNotification(
            NotificationKind.SECURITY,
            L10n.t("Slaptažodis pakeistas", "Password changed", "Пароль изменён"),
            L10n.t("Jūsų paskyros slaptažodis sėkmingai pakeistas.", "Your account password was changed successfully.", "Пароль вашего аккаунта был успешно изменён."),
        )
        return Result.success(Unit)
    }

    fun setLocked(locked: Boolean) = mutate { it.copy(isLocked = locked) }

    /** Unlocks the app only with the signed-in account's password. */
    suspend fun unlock(password: String): Boolean {
        val email = state.value.account?.email ?: return false
        val ok = withContext(Dispatchers.Default) { credentials.verify(email, password) }
        if (ok) setLocked(false)
        return ok
    }

    fun revokeSession(id: String) {
        mutate { current ->
            current.copy(
                sessions = current.sessions.map {
                    if (it.id == id) {
                        it.copy(endedAt = System.currentTimeMillis(), endReason = SessionEndReason.REVOKED)
                    } else {
                        it
                    }
                },
                account = if (id == current.currentSessionID) null else current.account,
                currentSessionID = if (id == current.currentSessionID) null else current.currentSessionID,
            )
        }
        logAudit(AuditAction.SESSION_REVOKED)
    }

    /* ---------------------------------------------------------------------- */
    /* Derived reads                                                          */
    /* ---------------------------------------------------------------------- */

    fun job(id: String): Job? = state.value.jobs.firstOrNull { it.id == id }

    fun todayJobs(): List<Job> =
        state.value.jobs.filter { Fmt.isSameDay(it.start, System.currentTimeMillis()) }
            .sortedBy { it.start }

    fun jobsInStudio(): List<Job> = state.value.jobs.filter { it.status.isInStudio }

    fun readyJobs(): List<Job> = state.value.jobs.filter { it.status == JobStatus.READY }

    fun paymentsFor(jobID: String): List<Payment> =
        state.value.payments.filter { it.jobID == jobID }.sortedByDescending { it.date }

    fun paidAmount(job: Job): Int =
        state.value.payments
            .filter { it.jobID == job.id && it.status == PaymentStatus.PAID }
            .sumOf { it.amount }

    fun dueAmount(job: Job): Int = max(job.total - paidAmount(job), 0)

    fun debtJobs(): List<Job> =
        state.value.jobs.filter { it.status == JobStatus.DONE && dueAmount(it) > 0 }

    fun totalDebt(): Int = debtJobs().sumOf { dueAmount(it) }

    fun clientBalance(customerID: String): Int =
        state.value.jobs.filter { it.clientID == customerID }.sumOf { dueAmount(it) }

    fun revenue(from: Long, to: Long): Int =
        state.value.payments
            .filter { it.status == PaymentStatus.PAID && it.date in from..to }
            .sumOf { it.amount }

    fun todayRevenue(): Int = revenue(Fmt.startOfDay(), System.currentTimeMillis())
    fun revenueThisWeek(): Int = revenue(Fmt.startOfWeek(), System.currentTimeMillis())
    fun revenueThisMonth(): Int = revenue(Fmt.startOfMonth(), System.currentTimeMillis())

    fun jobsCompleted(from: Long, to: Long): List<Job> =
        state.value.jobs.filter { it.completedAt != null && it.completedAt in from..to }

    fun search(query: String): List<SearchHit> {
        val needle = query.trim().lowercase()
        if (needle.length < 2) return emptyList()
        val hits = mutableListOf<SearchHit>()
        state.value.jobs.forEach { job ->
            if (job.plate.lowercase().contains(needle) ||
                job.customerName.lowercase().contains(needle) ||
                job.customerPhone.lowercase().contains(needle) ||
                job.vehicle.lowercase().contains(needle)
            ) {
                hits += SearchHit(
                    job.id, true, "${job.vehicle} · ${job.plate}",
                    "${job.customerName} · ${job.service}",
                )
            }
        }
        state.value.customers.forEach { customer ->
            if (customer.fullName.lowercase().contains(needle) ||
                customer.phone.lowercase().contains(needle)
            ) {
                hits += SearchHit(customer.id, false, customer.fullName, customer.phone)
            }
        }
        return hits.take(12)
    }

    fun lowStockItems(): List<InventoryItem> = state.value.inventory.filter { it.isLow }

    fun openLeads(): List<Lead> =
        state.value.leads.filter { !it.isConverted }.sortedByDescending { it.createdAt }

    fun leadsAwaitingCallback(): List<Lead> =
        openLeads().filter { it.callbackAt != null }.sortedBy { it.callbackAt }

    fun customer(id: String): Customer? = state.value.customers.firstOrNull { it.id == id }
    fun vehicle(id: String): Vehicle? = state.value.vehicles.firstOrNull { it.id == id }
    fun vehiclesFor(customerID: String): List<Vehicle> =
        state.value.vehicles.filter { it.customerID == customerID }
    fun jobsForCustomer(customerID: String): List<Job> =
        state.value.jobs.filter { it.clientID == customerID }.sortedByDescending { it.start }
    fun jobsForVehicle(vehicleID: String): List<Job> =
        state.value.jobs.filter { it.vehicleID == vehicleID }.sortedByDescending { it.start }
    fun inventoryItem(id: String): InventoryItem? =
        state.value.inventory.firstOrNull { it.id == id }
    fun staffMember(id: String): StaffMember? = state.value.staff.firstOrNull { it.id == id }

    fun unreadNotificationCount(): Int = state.value.notifications.count { !it.isRead }

    fun activeShift(): ShiftRecord? =
        state.value.shifts.firstOrNull { it.staffID == state.value.account?.id && it.end == null }

    fun isOnShift(): Boolean = activeShift() != null

    fun shiftSeconds(): Int = activeShift()?.durationSeconds(state.value.now) ?: 0

    fun shiftSecondsFor(staffID: String, period: String): Int {
        val from = when (period) {
            "day" -> Fmt.startOfDay()
            "week" -> Fmt.startOfWeek()
            else -> Fmt.startOfMonth()
        }
        return state.value.shifts
            .filter { it.staffID == staffID && it.start >= from }
            .sumOf { it.durationSeconds(state.value.now) }
    }

    fun completedToday(): List<Job> = state.value.jobs.filter {
        it.completedAt != null && Fmt.isSameDay(it.completedAt, System.currentTimeMillis())
    }

    fun completedTodayFor(masterName: String): List<Job> =
        completedToday().filter { it.assignedTo == masterName }

    fun weeklyCompletion(): List<Pair<String, Int>> {
        val start = Fmt.startOfWeek()
        return (0 until 7).map { index ->
            val day = Fmt.addDays(start, index)
            Fmt.shortWeekday(day) to state.value.jobs.count {
                it.completedAt != null && Fmt.isSameDay(it.completedAt, day)
            }
        }
    }

    fun topServices(limit: Int = 5): List<Triple<String, Int, Int>> {
        val totals = mutableMapOf<String, Pair<Int, Int>>()
        state.value.jobs.filter { it.completedAt != null }.forEach { job ->
            val current = totals[job.service] ?: (0 to 0)
            totals[job.service] = (current.first + 1) to (current.second + job.total)
        }
        return totals.entries
            .map { Triple(it.key, it.value.first, it.value.second) }
            .sortedByDescending { it.third }
            .take(limit)
    }

    fun averageJobSeconds(): Int {
        val finished = state.value.jobs.filter { it.completedAt != null }
        if (finished.isEmpty()) return 0
        return finished.sumOf { job -> job.steps.sumOf { it.elapsedSeconds } } / finished.size
    }

    fun accountSessions(): List<SessionRecord> =
        state.value.sessions
            .filter { it.accountEmail == state.value.account?.email }
            .sortedByDescending { it.startedAt }

    /* ---------------------------------------------------------------------- */
    /* Order mutations                                                        */
    /* ---------------------------------------------------------------------- */

    private fun mutateJob(jobID: String, transform: (Job) -> Job) {
        mutate { current ->
            current.copy(jobs = current.jobs.map { if (it.id == jobID) transform(it) else it })
        }
    }

    private fun Job.withEvent(title: String, detail: String, actor: String): Job =
        copy(history = history + JobEvent(title = title, detail = detail, actor = actor))

    private val actorName: String get() = state.value.account?.fullName ?: ""

    fun addJob(job: Job) {
        mutate { it.copy(jobs = it.jobs + job) }
        logAudit(
            AuditAction.JOB_CREATED,
            objectName = "${job.vehicle} · ${job.plate}",
            details = job.service,
            objectID = job.id,
        )
        pushNotification(
            NotificationKind.ORDERS,
            L10n.t("Nauja rezervacija", "New booking", "Новая запись"),
            "${job.vehicle} — ${job.service}, ${Zones.placeLabel(state.value.zones, state.value.bays, job)}, ${Fmt.time(job.start)}.",
        )
    }

    fun updateJob(job: Job) {
        val previous = job(job.id)
        mutate { current -> current.copy(jobs = current.jobs.map { if (it.id == job.id) job else it }) }
        // Routine no-op saves stay unlogged: a journal that records everything
        // buries the one event that mattered.
        if (previous != null &&
            (previous.price != job.price ||
                previous.assignedTo != job.assignedTo ||
                previous.service != job.service)
        ) {
            logAudit(
                AuditAction.JOB_UPDATED,
                objectName = "${job.vehicle} · ${job.plate}",
                details = job.service,
                objectID = job.id,
            )
        }
    }

    /** Returns why the order cannot be deleted, or null once it is. */
    fun deleteJob(id: String): Rules.DeleteBlock? {
        val job = job(id) ?: return null
        Rules.deleteJobBlock(job, state.value.payments)?.let { return it }
        mutate { current -> current.copy(jobs = current.jobs.filterNot { it.id == id }) }
        logAudit(AuditAction.JOB_DELETED, objectName = "${job.vehicle} · ${job.plate}", objectID = id)
        return null
    }

    fun toggleStep(jobID: String, stepID: String) {
        mutateJob(jobID) { job ->
            val steps = job.steps.map { step ->
                if (step.id != stepID) return@map step
                val isDone = !step.isDone
                // Finishing a running step banks its time.
                if (isDone && step.startedAt != null) {
                    step.copy(
                        isDone = true,
                        elapsedSeconds = step.liveSeconds(),
                        startedAt = null,
                    )
                } else {
                    step.copy(isDone = isDone)
                }
            }
            val status = if (
                (job.status == JobStatus.CHECKED_IN || job.status == JobStatus.PENDING) &&
                steps.any { it.isDone }
            ) JobStatus.IN_PROGRESS else job.status
            job.copy(steps = steps, status = status)
        }
    }

    fun toggleStepTimer(jobID: String, stepID: String) {
        mutateJob(jobID) { job ->
            val steps = job.steps.map { step ->
                if (step.id != stepID) return@map step
                if (step.startedAt != null) {
                    step.copy(elapsedSeconds = step.liveSeconds(), startedAt = null)
                } else {
                    step.copy(startedAt = System.currentTimeMillis())
                }
            }
            val status = if (job.status == JobStatus.CHECKED_IN || job.status == JobStatus.PENDING) {
                JobStatus.IN_PROGRESS
            } else {
                job.status
            }
            job.copy(steps = steps, status = status)
        }
    }

    fun updateNotes(jobID: String, notes: String) = mutateJob(jobID) { it.copy(notes = notes) }

    fun checkInVehicle(jobID: String, mileage: Int, damages: String, signature: ByteArray?) {
        if (job(jobID)?.status?.let(Rules::canCheckIn) != true) return
        val signatureFile = signature?.let { store.writePhoto(it) }
        mutateJob(jobID) { job ->
            job.copy(
                status = JobStatus.CHECKED_IN,
                checkIn = CheckInRecord(
                    mileage = mileage,
                    damageNotes = damages,
                    signatureFile = signatureFile,
                    receivedBy = actorName,
                ),
            ).withEvent(
                L10n.t("Automobilis priimtas", "Car checked in", "Авто принято"),
                if (damages.isEmpty()) L10n.t("Rida ${Fmt.mileage(mileage)}", "Mileage ${Fmt.mileage(mileage)}", "Пробег ${Fmt.mileage(mileage)}")
                else L10n.t("Rida ${Fmt.mileage(mileage)} · ${damages}", "Mileage ${Fmt.mileage(mileage)} · ${damages}", "Пробег ${Fmt.mileage(mileage)} · ${damages}"),
                actorName,
            )
        }
        val job = job(jobID)
        logAudit(
            AuditAction.JOB_CHECKED_IN,
            objectName = job?.let { "${it.vehicle} · ${it.plate}" } ?: "",
            objectID = jobID,
        )
        pushNotification(NotificationKind.ORDERS, L10n.t("Automobilis priimtas", "Car checked in", "Авто принято"), L10n.t("${job?.vehicle ?: ""} studijoje.", "${job?.vehicle ?: ""} is in the studio.", "${job?.vehicle ?: ""} в студии."))
    }

    fun completeWork(jobID: String) {
        if (job(jobID)?.status?.let(Rules::canCompleteWork) != true) return
        mutateJob(jobID) { job ->
            job.copy(
                steps = job.steps.map {
                    it.copy(isDone = true, elapsedSeconds = it.liveSeconds(), startedAt = null)
                },
                status = JobStatus.READY,
            ).withEvent(L10n.t("Darbas baigtas", "Work finished", "Работа завершена"), L10n.t("Visi etapai atlikti", "All steps done", "Все этапы выполнены"), actorName)
        }
        val job = job(jobID)
        pushNotification(
            NotificationKind.ORDERS,
            L10n.t("Automobilis paruoštas", "Car ready", "Машина готова"),
            L10n.t("${job?.vehicle ?: ""} paruoštas atiduoti.", "${job?.vehicle ?: ""} is ready for handover.", "${job?.vehicle ?: ""} готова к выдаче."),
        )
    }

    /** Hands over a finished car; [finishFirst] also closes the work in one step. */
    fun handOver(jobID: String, finishFirst: Boolean = false) {
        val job = job(jobID) ?: return
        val finish = !Rules.canHandOver(job.status) && finishFirst && Rules.canCompleteWork(job.status)
        if (!Rules.canHandOver(job.status) && !finish) return
        val due = dueAmount(job)
        mutateJob(jobID) { current ->
            current.copy(
                steps = if (finish) current.steps.map { it.copy(isDone = true, elapsedSeconds = it.liveSeconds(), startedAt = null) } else current.steps,
                status = JobStatus.DONE,
                completedAt = System.currentTimeMillis(),
                handover = HandoverRecord(receivedBy = actorName),
            ).withEvent(
                L10n.t("Automobilis atiduotas", "Car handed over", "Авто выдано"),
                if (due > 0) L10n.t("Likutis ${Fmt.money(due)} neapmokėtas", "Balance ${Fmt.money(due)} unpaid", "Остаток ${Fmt.money(due)} не оплачен") else L10n.t("Apmokėta pilnai", "Paid in full", "Оплачено полностью"),
                actorName,
            )
        }
        logAudit(
            AuditAction.JOB_HANDED_OVER,
            objectName = "${job.vehicle} · ${job.plate}",
            objectID = jobID,
        )
    }

    fun reopenJob(jobID: String) {
        mutateJob(jobID) { job ->
            job.copy(status = JobStatus.IN_PROGRESS, completedAt = null, handover = null)
                .withEvent(L10n.t("Grąžinimas į darbą", "Reopen work", "Возврат в работу"), "", actorName)
        }
        val job = job(jobID)
        logAudit(
            AuditAction.JOB_REOPENED,
            objectName = job?.let { "${it.vehicle} · ${it.plate}" } ?: "",
            objectID = jobID,
        )
    }

    /** Closes the drawer for `day`: counted cash against the system's cash. */
    fun closeCash(day: String, counted: Int, note: String): CashClosings.Block? {
        val current = state.value
        val account = current.account ?: return CashClosings.Block.NEGATIVE
        if (!current.can(Permission.PAYMENTS_CREATE)) return CashClosings.Block.NEGATIVE
        val (from, to) = CashClosings.dayRange(day)
        val expected = Pricing.cashUp(current.payments, from, to).byMethod[PaymentMethod.CASH] ?: 0
        CashClosings.block(current.cashClosings, day, expected, counted, note, CashClosings.dayKey(System.currentTimeMillis()))?.let { return it }
        val closing = CashClosing(
            day = day, expected = expected, counted = counted, difference = counted - expected,
            note = note.trim(), closedBy = account.fullName, closedAt = java.time.Instant.now().toString(),
        )
        mutate { it.copy(cashClosings = it.cashClosings + closing) }
        val diff = if (closing.difference == 0) L10n.t("sutampa", "matches", "совпадает")
            else (if (closing.difference > 0) "+" else "−") + Fmt.money(kotlin.math.abs(closing.difference))
        logAudit(AuditAction.CASH_CLOSED, objectName = day, details = "${Fmt.money(counted)} / ${Fmt.money(expected)} · $diff" + if (closing.note.isNotEmpty()) " · ${closing.note}" else "")
        if (closing.difference != 0) {
            pushNotification(NotificationKind.MONEY, L10n.t("Kasos neatitikimas", "Cash difference", "Расхождение в кассе"), "$day: $diff · ${closing.note}")
        }
        return null
    }

    /** Creates or updates an offer (manager). Returns an error text, or null. */
    fun saveOffer(offer: Offer): String? {
        if (!state.value.can(Permission.OFFERS_MANAGE)) return L10n.t("Keisti gali tik vadovas.", "Only a manager can change this.", "Изменять может только руководитель.")
        Pricing.offerError(state.value.offers, offer)?.let { return it }
        val clean = offer.copy(name = offer.name.trim(), code = offer.code.trim().uppercase(), createdAt = offer.createdAt.ifEmpty { java.time.Instant.now().toString() })
        mutate { s -> s.copy(offers = if (s.offers.any { it.id == clean.id }) s.offers.map { if (it.id == clean.id) clean else it } else s.offers + clean) }
        logAudit(
            AuditAction.OFFER_CHANGED, objectName = clean.name,
            details = (if (clean.kind == OfferKind.PERCENT) "${clean.value} %" else Fmt.money(clean.value)) + if (clean.active) "" else L10n.t(" · išjungta", " · off", " · выключена"),
        )
        return null
    }

    fun deleteOffer(id: String) {
        if (!state.value.can(Permission.OFFERS_MANAGE)) return
        val offer = state.value.offers.firstOrNull { it.id == id } ?: return
        // Orders keep their own snapshot (offerName, discount): deleting never reprices them.
        mutate { s -> s.copy(offers = s.offers.filterNot { it.id == id }) }
        logAudit(AuditAction.OFFER_CHANGED, objectName = offer.name, details = L10n.t("Pašalinta", "Deleted", "Удалена"))
    }

    /**
     * Sets an order's discount: an offer (snapshotted), a manual amount with a
     * reason, or 0 to remove it. Returns why it was refused, or null.
     */
    fun setDiscount(jobID: String, amount: Int, reason: String, offer: Offer? = null): Pricing.DiscountBlock? {
        val job = job(jobID) ?: return Pricing.DiscountBlock.OVER_PRICE
        val role = state.value.account?.role ?: return Pricing.DiscountBlock.NEEDS_MANAGER
        if (!Pricing.canChangeDiscount(job, role)) return Pricing.DiscountBlock.HANDED_OVER
        val value = offer?.let { Pricing.offerDiscount(it, job.price) } ?: amount
        // Offers are the studio's own rules: only manual amounts face the front-desk limit.
        val block = if (offer != null) (if (value > job.price) Pricing.DiscountBlock.OVER_PRICE else null)
            else Pricing.manualDiscountBlock(job, value, reason, role)
        if (block != null) return block
        val note = offer?.name ?: reason.trim()
        mutateJob(jobID) {
            it.copy(
                discount = value,
                offerId = offer?.id,
                offerName = offer?.name,
                discountReason = if (offer == null) reason.trim().ifEmpty { null } else null,
            ).withEvent(
                if (value > 0) L10n.t("Nuolaida ${Fmt.money(value)}", "Discount ${Fmt.money(value)}", "Скидка ${Fmt.money(value)}")
                else L10n.t("Nuolaida panaikinta", "Discount removed", "Скидка снята"),
                note,
                actorName,
            )
        }
        logAudit(
            AuditAction.DISCOUNT_APPLIED,
            objectName = "${job.vehicle} · ${job.plate}",
            details = "${Fmt.money(job.discount)} → ${Fmt.money(value)}" + if (note.isNotEmpty()) " · $note" else "",
            objectID = jobID,
        )
        return null
    }

    fun addPayment(jobID: String, amount: Int, method: PaymentMethod, note: String) {
        if (amount <= 0 || job(jobID) == null) return
        val payment = Payment(
            jobID = jobID,
            amount = amount,
            method = method,
            note = note,
            receivedBy = actorName,
            externalID = "CD-" + newId().take(8).uppercase(),
            provider = "cashdesk",
            idempotencyKey = newId(),
        )
        mutate { it.copy(payments = listOf(payment) + it.payments) }
        mutateJob(jobID) { it.withEvent(L10n.t("Mokėjimas ${Fmt.money(amount)}", "Payment ${Fmt.money(amount)}", "Оплата ${Fmt.money(amount)}"), note, actorName) }
        val job = job(jobID)
        logAudit(
            AuditAction.PAYMENT_TAKEN,
            objectName = job?.let { "${it.vehicle} · ${it.plate}" } ?: "",
            details = "${Fmt.money(amount)} · ${method.title}",
            objectID = jobID,
        )
        pushNotification(
            NotificationKind.MONEY,
            L10n.t("Mokėjimas priimtas", "Payment received", "Принята оплата"),
            "${Fmt.money(amount)} — ${job?.vehicle ?: ""}.",
        )
    }

    fun refundPayment(paymentID: String, reason: String) {
        val original = state.value.payments.firstOrNull { it.id == paymentID } ?: return
        // One refund per payment, and never a refund of a refund.
        if (!Rules.canRefund(original, state.value.payments)) return
        // A refund is a linked negative payment, never an edit or a deletion.
        val refund = original.copy(
            id = newId(),
            amount = -original.amount,
            note = reason,
            date = System.currentTimeMillis(),
            receivedBy = actorName,
            idempotencyKey = newId(),
            refundOf = original.id,
        )
        mutate { it.copy(payments = listOf(refund) + it.payments) }
        mutateJob(original.jobID) {
            it.withEvent(L10n.t("Grąžinimas ${Fmt.money(original.amount)}", "Refund ${Fmt.money(original.amount)}", "Возврат ${Fmt.money(original.amount)}"), reason, actorName)
        }
        logAudit(
            AuditAction.PAYMENT_REFUNDED,
            details = "${Fmt.money(original.amount)} · $reason",
            objectID = original.jobID,
        )
    }

    fun issueInvoice(jobID: String, sentTo: String) {
        // An order has one invoice: sending it again keeps its number.
        val existing = job(jobID)?.invoice
        val number = existing?.number ?: (state.value.invoiceCounter + 1)
        if (existing == null) mutate { it.copy(invoiceCounter = number) }
        mutateJob(jobID) { job ->
            job.copy(invoice = InvoiceRecord(number = number, sentTo = sentTo))
                .withEvent(L10n.t("Sąskaita Nr. ${number}", "Invoice No. ${number}", "Счёт № ${number}"), if (sentTo.isEmpty()) "" else L10n.t("Išsiųsta: ${sentTo}", "Sent: ${sentTo}", "Отправлен: ${sentTo}"), actorName)
        }
        logAudit(AuditAction.INVOICE_ISSUED, objectName = "Nr. $number", details = sentTo, objectID = jobID)
    }

    fun addPhoto(jobID: String, stage: PhotoStage, bytes: ByteArray) {
        val fileName = store.writePhoto(bytes)
        mutateJob(jobID) { it.copy(photos = it.photos + JobPhoto(stage = stage, fileName = fileName)) }
        logAudit(AuditAction.PHOTO_ADDED, details = stage.title, objectID = jobID)
    }

    fun removePhoto(jobID: String, photoID: String) {
        job(jobID)?.photos?.firstOrNull { it.id == photoID }?.let { store.deletePhoto(it.fileName) }
        mutateJob(jobID) { it.copy(photos = it.photos.filterNot { photo -> photo.id == photoID }) }
        logAudit(AuditAction.PHOTO_REMOVED, objectID = jobID)
    }

    /** False when the shelf does not hold that much. */
    fun addMaterial(jobID: String, item: InventoryItem, quantity: Double): Boolean {
        val onHand = state.value.inventory.firstOrNull { it.id == item.id }?.quantity ?: 0.0
        if (!Rules.fitsStock(onHand, quantity)) return false
        mutateJob(jobID) {
            it.copy(
                materials = it.materials + MaterialUse(
                    itemID = item.id, name = item.name, quantity = quantity, unit = item.unit,
                ),
            )
        }
        val job = job(jobID)
        consumeStock(item.id, quantity, job?.let { "${it.vehicle} · ${it.plate}" } ?: L10n.t("Nurašymas", "Write-off", "Списание"))
        return true
    }

    fun removeMaterial(jobID: String, materialID: String) {
        // Removing a written-off material puts it back on the shelf (same as iOS / web).
        val material = job(jobID)?.materials?.firstOrNull { it.id == materialID } ?: return
        mutateJob(jobID) { it.copy(materials = it.materials.filterNot { m -> m.id == materialID }) }
        restock(material.itemID, material.quantity, L10n.t("Grąžinimas iš užsakymo", "Returned from order", "Возврат с заказа"))
    }

    /* ---------------------------------------------------------------------- */
    /* Warehouse                                                              */
    /* ---------------------------------------------------------------------- */

    fun consumeStock(itemID: String, quantity: Double, reason: String) {
        val item = inventoryItem(itemID) ?: return
        mutate { current ->
            current.copy(
                inventory = current.inventory.map {
                    if (it.id == itemID) it.copy(quantity = max(it.quantity - quantity, 0.0)) else it
                },
                movements = listOf(
                    StockMovement(
                        itemName = item.name, kind = StockMovement.Kind.ISSUED,
                        quantity = quantity, unit = item.unit, reason = reason,
                    ),
                ) + current.movements,
            )
        }
        logAudit(
            AuditAction.MATERIAL_USED,
            objectName = item.name,
            details = "${Fmt.decimal(quantity)} ${item.unit} · $reason",
            objectID = itemID,
        )
        if (item.quantity - quantity <= item.lowThreshold) {
            pushNotification(
                NotificationKind.INVENTORY,
                L10n.t("Medžiaga baigiasi", "Material running out", "Материал заканчивается"),
                L10n.t("${item.name} — liko ${Fmt.decimal(max(item.quantity - quantity, 0.0))} ${item.unit}.", "${item.name} — ${Fmt.decimal(max(item.quantity - quantity, 0.0))} ${item.unit} left.", "${item.name} — осталось ${Fmt.decimal(max(item.quantity - quantity, 0.0))} ${item.unit}."),
            )
        }
    }

    fun restock(itemID: String, quantity: Double, reason: String) {
        val item = inventoryItem(itemID) ?: return
        mutate { current ->
            current.copy(
                inventory = current.inventory.map {
                    if (it.id == itemID) it.copy(quantity = it.quantity + quantity) else it
                },
                movements = listOf(
                    StockMovement(
                        itemName = item.name, kind = StockMovement.Kind.RECEIVED,
                        quantity = quantity, unit = item.unit, reason = reason,
                    ),
                ) + current.movements,
            )
        }
        logAudit(
            AuditAction.INVENTORY_UPDATED,
            objectName = item.name,
            details = L10n.t("Gauta ${Fmt.decimal(quantity)} ${item.unit}", "Received ${Fmt.decimal(quantity)} ${item.unit}", "Поступление ${Fmt.decimal(quantity)} ${item.unit}"),
            objectID = itemID,
        )
    }

    fun addInventoryItem(item: InventoryItem) {
        mutate { it.copy(inventory = it.inventory + item) }
        logAudit(AuditAction.INVENTORY_CREATED, objectName = item.name, objectID = item.id)
    }

    fun updateInventoryItem(item: InventoryItem) {
        mutate { current ->
            current.copy(inventory = current.inventory.map { if (it.id == item.id) item else it })
        }
        logAudit(AuditAction.INVENTORY_UPDATED, objectName = item.name, objectID = item.id)
    }

    fun setInventoryPhoto(itemID: String, bytes: ByteArray) {
        val item = inventoryItem(itemID) ?: return
        item.photoFileName?.let { store.deletePhoto(it) }
        updateInventoryItem(item.copy(photoFileName = store.writePhoto(bytes)))
    }

    fun deleteInventoryItem(id: String) {
        val item = inventoryItem(id) ?: return
        // The photo is deleted with the position, so no orphaned file survives.
        item.photoFileName?.let { store.deletePhoto(it) }
        mutate { current -> current.copy(inventory = current.inventory.filterNot { it.id == id }) }
        logAudit(AuditAction.INVENTORY_DELETED, objectName = item.name, objectID = id)
    }

    /**
     * Prepares one order e-mail per supplier for everything running low. Nothing
     * is sent behind the user's back: the manager reviews and sends it from
     * their own mail app.
     */
    fun reorderLowStock(): List<SupplierOrder> {
        val items = lowStockItems()
        if (items.isEmpty()) return emptyList()
        items.forEach { item ->
            logAudit(
                AuditAction.STOCK_ORDERED,
                objectName = item.name,
                details = L10n.t("Užsakymas iki ${Fmt.decimal(item.capacity)} ${item.unit}", "Order up to ${Fmt.decimal(item.capacity)} ${item.unit}", "Заказ до ${Fmt.decimal(item.capacity)} ${item.unit}"),
                objectID = item.id,
            )
        }
        val profile = _state.value.studioProfile
        return supplierOrders(items, profile.name, profile.phone)
    }

    /* ---------------------------------------------------------------------- */
    /* Clients, leads, price list                                             */
    /* ---------------------------------------------------------------------- */

    fun addCustomer(customer: Customer) {
        mutate { it.copy(customers = it.customers + customer) }
        logAudit(AuditAction.CLIENT_CREATED, objectName = customer.fullName, objectID = customer.id)
    }

    fun updateCustomer(customer: Customer) {
        mutate { current ->
            current.copy(customers = current.customers.map { if (it.id == customer.id) customer else it })
        }
        logAudit(AuditAction.CLIENT_UPDATED, objectName = customer.fullName, objectID = customer.id)
    }

    fun addVehicle(vehicle: Vehicle) = mutate { it.copy(vehicles = it.vehicles + vehicle) }

    fun findOrCreateCustomer(name: String, rawPhone: String): Customer {
        val phone = Fmt.normalizePhone(rawPhone)
        state.value.customers.firstOrNull { (phone.isNotEmpty() && it.phone == phone) || it.fullName == name }
            ?.let { return it }
        val created = Customer(fullName = name, phone = phone)
        addCustomer(created)
        return created
    }

    fun addLead(rawLead: Lead) {
        val lead = rawLead.copy(phone = Fmt.normalizePhone(rawLead.phone))
        mutate { it.copy(leads = listOf(lead) + it.leads) }
        logAudit(AuditAction.LEAD_CREATED, objectName = lead.fullName, details = lead.serviceName)
    }

    fun deleteLead(id: String) {
        val lead = state.value.leads.firstOrNull { it.id == id }
        mutate { current -> current.copy(leads = current.leads.filterNot { it.id == id }) }
        lead?.let { logAudit(AuditAction.LEAD_DELETED, objectName = it.fullName) }
    }

    fun convertLead(leadID: String, job: Job) {
        // A lead becomes one order: a second tap must not book the car twice.
        if (state.value.leads.firstOrNull { it.id == leadID }?.isConverted == true) return
        mutate { current ->
            current.copy(
                jobs = current.jobs + job,
                leads = current.leads.map {
                    if (it.id == leadID) it.copy(isConverted = true, convertedJobID = job.id) else it
                },
            )
        }
        logAudit(
            AuditAction.LEAD_CONVERTED,
            objectName = job.customerName,
            details = job.service,
            objectID = job.id,
        )
    }

    fun addService(service: ServiceItem) {
        if (!state.value.can(Permission.PRICES_EDIT)) return
        mutate { current -> current.copy(services = current.services + service) }
        logAudit(
            AuditAction.PRICE_CHANGED,
            objectName = service.name,
            details = L10n.t("Pridėta paslauga · ${Fmt.money(service.price)}", "Service added · ${Fmt.money(service.price)}", "Добавлена услуга · ${Fmt.money(service.price)}"),
        )
    }

    fun updateService(service: ServiceItem) {
        if (!state.value.can(Permission.PRICES_EDIT)) return
        val previous = state.value.services.firstOrNull { it.id == service.id } ?: return
        val from = previous.name
        val to = service.name
        mutate { current ->
            val renamed = from != to
            current.copy(
                services = current.services.map { if (it.id == service.id) service else it },
                // Offers and open leads point at a service by name: carry a rename over.
                // Orders keep the name they were made with — they are business records.
                offers = if (!renamed) current.offers else current.offers.map { offer ->
                    if (from in offer.services) offer.copy(services = offer.services.map { if (it == from) to else it }) else offer
                },
                leads = if (!renamed) current.leads else current.leads.map { lead ->
                    if (lead.serviceName == from) lead.copy(serviceName = to) else lead
                },
            )
        }
        if (from != to) {
            logAudit(
                AuditAction.PRICE_CHANGED,
                objectName = to,
                details = L10n.t("Pervadinta: $from → $to", "Renamed: $from → $to", "Переименована: $from → $to"),
            )
        }
        if (previous.price != service.price || previous.hours != service.hours) {
            logAudit(
                AuditAction.PRICE_CHANGED,
                objectName = service.name,
                details = "${Fmt.money(previous.price)} → ${Fmt.money(service.price)}",
            )
        }
    }

    /** True when another service already uses this name (offers and leads find services by name). */
    fun serviceNameTaken(name: String, exceptId: String?): Boolean {
        val clean = name.trim().lowercase()
        return state.value.services.any { it.id != exceptId && it.name.trim().lowercase() == clean }
    }

    /**
     * Removes a service from the price list. Orders keep their own copy. An offer
     * limited to this service alone is switched off rather than left with an
     * empty list — empty means "every service".
     */
    fun deleteService(id: String) {
        if (!state.value.can(Permission.PRICES_EDIT)) return
        val service = state.value.services.firstOrNull { it.id == id } ?: return
        mutate { current ->
            current.copy(
                services = current.services.filterNot { it.id == id },
                offers = current.offers.map { offer ->
                    if (service.name !in offer.services) offer else {
                        val rest = offer.services.filterNot { it == service.name }
                        offer.copy(services = rest, active = if (rest.isEmpty()) false else offer.active)
                    }
                },
            )
        }
        logAudit(AuditAction.PRICE_CHANGED, objectName = service.name, details = L10n.t("Paslauga pašalinta", "Service deleted", "Услуга удалена"))
    }

    /* ---------------------------------------------------------------------- */
    /* Zones and bays (Zona → Boksas)                                         */
    /* ---------------------------------------------------------------------- */

    private fun ensureStructure(state: StudioState) {
        val initialized = store.loadString("zonesInitialized") == "true"
        val (addZones, addBays) = Zones.missingStructure(state.zones, state.bays, state.jobs, initialized)
        if (addZones.isNotEmpty() || addBays.isNotEmpty()) {
            mutate { current ->
                current.copy(
                    zones = current.zones + addZones.filter { z -> current.zones.none { it.id == z.id } },
                    bays = current.bays + addBays.filter { b -> current.bays.none { it.id == b.id } },
                )
            }
        }
        if (!initialized && (state.zones.isNotEmpty() || addZones.isNotEmpty())) store.saveString("zonesInitialized", "true")
    }

    private fun structureAudit(objectName: String, details: String) =
        logAudit(AuditAction.STRUCTURE_CHANGED, objectName = objectName, details = details)

    fun addZone(name: String): StructureError? {
        val current = state.value
        Zones.zoneNameError(current.zones, name)?.let { return it }
        val zone = Zone(name = name.trim(), order = Zones.nextOrder(Zones.visibleZones(current.zones).map { it.order }))
        mutate { it.copy(zones = it.zones + zone) }
        structureAudit(zone.name, L10n.t("Pridėta zona", "Zone added", "Добавлена зона"))
        return null
    }

    fun renameZone(zoneID: String, name: String): StructureError? {
        Zones.zoneNameError(state.value.zones, name, zoneID)?.let { return it }
        val previous = state.value.zones.firstOrNull { it.id == zoneID }?.name ?: ""
        mutate { s -> s.copy(zones = s.zones.map { if (it.id == zoneID) it.copy(name = name.trim()) else it }) }
        structureAudit(name.trim(), "$previous → ${name.trim()}")
        return null
    }

    fun setZoneActive(zoneID: String, active: Boolean) {
        val zone = state.value.zones.firstOrNull { it.id == zoneID }
        mutate { s -> s.copy(zones = s.zones.map { if (it.id == zoneID) it.copy(active = active) else it }) }
        structureAudit(zone?.name ?: "", if (active) L10n.t("Zona įjungta", "Zone activated", "Зона включена") else L10n.t("Zona išjungta", "Zone deactivated", "Зона отключена"))
    }

    private fun <T> swapped(list: List<T>, index: Int, direction: Int): List<T>? {
        val target = index + direction
        if (index < 0 || target !in list.indices) return null
        return list.toMutableList().also { val tmp = it[index]; it[index] = it[target]; it[target] = tmp }
    }

    fun moveZone(zoneID: String, direction: Int) {
        val list = Zones.visibleZones(state.value.zones)
        val next = swapped(list, list.indexOfFirst { it.id == zoneID }, direction) ?: return
        val orders = next.mapIndexed { index, zone -> zone.id to index + 1 }.toMap()
        mutate { s -> s.copy(zones = s.zones.map { z -> orders[z.id]?.let { z.copy(order = it) } ?: z }) }
    }

    fun deleteZone(zoneID: String): DeleteCheck {
        val current = state.value
        val check = Zones.checkDeleteZone(current.jobs, current.bays, zoneID)
        if (check !is DeleteCheck.Allowed) return check
        val zone = current.zones.firstOrNull { it.id == zoneID }
        val used = { bayID: String -> current.jobs.any { Zones.jobBayID(it) == bayID } }
        mutate { s ->
            if (check.archive) s.copy(
                zones = s.zones.map { if (it.id == zoneID) it.copy(archived = true, active = false) else it },
                bays = s.bays.filter { it.zoneId != zoneID || used(it.id) }.map { if (it.zoneId == zoneID) it.copy(archived = true, active = false) else it },
            ) else s.copy(zones = s.zones.filter { it.id != zoneID }, bays = s.bays.filter { it.zoneId != zoneID })
        }
        structureAudit(zone?.name ?: "", L10n.t("Zona pašalinta", "Zone deleted", "Зона удалена"))
        return check
    }

    fun addBays(zoneID: String, count: Int): Int {
        val current = state.value
        val amount = count.coerceIn(0, 200)
        if (amount == 0 || current.zones.none { it.id == zoneID }) return 0
        val names = Zones.nextBayNames(current.bays, zoneID, amount, L10n.t("Boksas", "Bay", "Бокс"))
        val base = Zones.nextOrder(Zones.zoneBays(current.bays, zoneID, true).map { it.order })
        val created = names.mapIndexed { index, name -> Bay(zoneId = zoneID, name = name, order = base + index) }
        mutate { it.copy(bays = it.bays + created) }
        val zone = current.zones.firstOrNull { it.id == zoneID }
        structureAudit(zone?.name ?: "", L10n.t("Pridėta boksų: ${created.size}", "Bays added: ${created.size}", "Добавлено боксов: ${created.size}"))
        return created.size
    }

    fun renameBay(bayID: String, name: String): StructureError? {
        val bay = state.value.bays.firstOrNull { it.id == bayID } ?: return StructureError.EMPTY
        Zones.bayNameError(state.value.bays, bay.zoneId, name, bayID)?.let { return it }
        mutate { s -> s.copy(bays = s.bays.map { if (it.id == bayID) it.copy(name = name.trim()) else it }) }
        structureAudit(name.trim(), "${bay.name} → ${name.trim()}")
        return null
    }

    fun setBayActive(bayID: String, active: Boolean) {
        val bay = state.value.bays.firstOrNull { it.id == bayID }
        mutate { s -> s.copy(bays = s.bays.map { if (it.id == bayID) it.copy(active = active) else it }) }
        structureAudit(bay?.name ?: "", if (active) L10n.t("Boksas įjungtas", "Bay activated", "Бокс включён") else L10n.t("Boksas išjungtas", "Bay deactivated", "Бокс отключён"))
    }

    fun moveBay(bayID: String, direction: Int) {
        val bay = state.value.bays.firstOrNull { it.id == bayID } ?: return
        val list = Zones.zoneBays(state.value.bays, bay.zoneId, true)
        val next = swapped(list, list.indexOfFirst { it.id == bayID }, direction) ?: return
        val orders = next.mapIndexed { index, entry -> entry.id to index + 1 }.toMap()
        mutate { s -> s.copy(bays = s.bays.map { b -> orders[b.id]?.let { b.copy(order = it) } ?: b }) }
    }

    /** Moves a bay (and its bookings, which follow its id) to another zone. */
    fun moveBayToZone(bayID: String, zoneID: String): StructureError? {
        val current = state.value
        val bay = current.bays.firstOrNull { it.id == bayID } ?: return null
        if (bay.zoneId == zoneID) return null
        Zones.bayNameError(current.bays, zoneID, bay.name, bayID)?.let { return it }
        val order = Zones.nextOrder(Zones.zoneBays(current.bays, zoneID, true).map { it.order })
        mutate { s -> s.copy(bays = s.bays.map { if (it.id == bayID) it.copy(zoneId = zoneID, order = order) else it }) }
        val from = current.zones.firstOrNull { it.id == bay.zoneId }?.name ?: ""
        val to = current.zones.firstOrNull { it.id == zoneID }?.name ?: ""
        structureAudit(bay.name, "$from → $to")
        return null
    }

    fun deleteBay(bayID: String): DeleteCheck {
        val current = state.value
        val check = Zones.checkDeleteBay(current.jobs, bayID)
        if (check !is DeleteCheck.Allowed) return check
        val bay = current.bays.firstOrNull { it.id == bayID }
        mutate { s ->
            s.copy(bays = if (check.archive) s.bays.map { if (it.id == bayID) it.copy(archived = true, active = false) else it } else s.bays.filter { it.id != bayID })
        }
        structureAudit(bay?.name ?: "", L10n.t("Boksas pašalintas", "Bay deleted", "Бокс удалён"))
        return check
    }

    /* ---------------------------------------------------------------------- */
    /* Shifts & staff                                                         */
    /* ---------------------------------------------------------------------- */

    fun startShift() {
        val id = state.value.account?.id ?: return
        // One open shift per person.
        if (state.value.shifts.any { it.staffID == id && it.end == null }) return
        mutate {
            it.copy(shifts = it.shifts + ShiftRecord(staffID = id, start = System.currentTimeMillis()))
        }
    }

    fun endShift() {
        val id = state.value.account?.id ?: return
        mutate { current ->
            current.copy(
                shifts = current.shifts.map {
                    if (it.staffID == id && it.end == null) {
                        it.copy(end = System.currentTimeMillis())
                    } else {
                        it
                    }
                },
            )
        }
    }

    suspend fun addStaff(member: StaffMember, password: String) {
        // A manager sets only a starting password and never learns the one the
        // person ends up using.
        withContext(Dispatchers.IO) { credentials.set(member.email, password, true) }
        mutate { it.copy(staff = it.staff + member) }
        logAudit(AuditAction.STAFF_CREATED, objectName = member.fullName, details = member.email)
    }

    fun updateStaffRole(id: String, role: StaffRole) {
        // Nobody changes their own role: the studio never loses its last manager.
        if (id == state.value.account?.id) return
        val member = staffMember(id)
        mutate { current ->
            current.copy(staff = current.staff.map { if (it.id == id) it.copy(role = role) else it })
        }
        logAudit(AuditAction.STAFF_UPDATED, objectName = member?.fullName ?: "", details = role.title)
    }

    fun deactivateStaff(id: String) {
        if (id == state.value.account?.id) return
        val member = staffMember(id) ?: return
        viewModelScope.launch(Dispatchers.IO) { credentials.remove(member.email) }
        mutate { current ->
            current.copy(staff = current.staff.map { if (it.id == id) it.copy(isActive = false) else it })
        }
        logAudit(AuditAction.STAFF_DEACTIVATED, objectName = member.fullName)
    }

    suspend fun reissuePassword(id: String, password: String) {
        val member = staffMember(id) ?: return
        withContext(Dispatchers.IO) { credentials.set(member.email, password, true) }
        logAudit(
            AuditAction.PASSWORD_CHANGED,
            objectName = member.fullName,
            details = L10n.t("Išduotas pradinis slaptažodis", "Starting password issued", "Выдан стартовый пароль"),
        )
    }

    /* ---------------------------------------------------------------------- */
    /* Notifications, consent, settings                                       */
    /* ---------------------------------------------------------------------- */

    fun markNotificationsRead() =
        mutate { it.copy(notifications = it.notifications.map { n -> n.copy(isRead = true) }) }

    fun clearNotifications() = mutate { it.copy(notifications = emptyList()) }

    fun hasConsent(type: ConsentType): Boolean =
        state.value.consents.filter { it.type == type }.maxByOrNull { it.date }?.isGranted ?: false

    fun needsConsent(): Boolean =
        state.value.account != null && !hasConsent(ConsentType.DATA_PROCESSING)

    fun grantConsent(type: ConsentType, source: String = "sign_in") {
        mutate { current ->
            current.copy(
                consents = listOf(
                    ConsentRecord(
                        type = type, isGranted = true,
                        email = current.account?.email ?: "", source = source,
                        policyVersion = POLICY_VERSION,
                    ),
                ) + current.consents,
            )
        }
        logAudit(AuditAction.CONSENT_GRANTED, objectName = type.title)
    }

    fun revokeConsent(type: ConsentType) {
        mutate { current ->
            current.copy(
                consents = listOf(
                    ConsentRecord(
                        type = type, isGranted = false,
                        email = current.account?.email ?: "", source = "settings",
                        policyVersion = POLICY_VERSION,
                    ),
                ) + current.consents,
            )
        }
        logAudit(AuditAction.CONSENT_REVOKED, objectName = type.title)
    }

    fun setAppLock(enabled: Boolean) {
        mutate { it.copy(settings = it.settings.copy(isAppLockEnabled = enabled)) }
        logAudit(
            AuditAction.SETTINGS_CHANGED,
            objectName = L10n.t("Užraktas", "Lock", "Блокировка"),
            details = if (enabled) L10n.t("įjungtas", "on", "включена") else L10n.t("išjungtas", "off", "выключена"),
        )
    }

    fun setNotificationKind(kind: NotificationKind, enabled: Boolean) {
        // Security reads «always» and has no switch.
        if (kind == NotificationKind.SECURITY) return
        mutate { current ->
            val kinds = current.settings.enabledNotificationKinds.toMutableList()
            if (enabled) { if (!kinds.contains(kind)) kinds += kind } else kinds.remove(kind)
            current.copy(settings = current.settings.copy(enabledNotificationKinds = kinds))
        }
    }

    fun setAuditRetention(days: Int) {
        mutate { it.copy(settings = it.settings.copy(auditRetentionDays = days)) }
        logAudit(AuditAction.SETTINGS_CHANGED, objectName = L10n.t("Žurnalo saugojimas", "Journal retention", "Хранение журнала"), details = L10n.t("${days} d.", "${days} d", "${days} дн."))
    }

    fun setAppearance(appearance: AppAppearance) =
        mutate { it.copy(settings = it.settings.copy(appearance = appearance)) }

    fun setLanguage(language: AppLanguage) {
        L10n.language = language
        mutate { it.copy(settings = it.settings.copy(language = language)) }
    }

    fun toggleStudioPin(sectionID: String) {
        mutate { current ->
            val pinned = current.settings.pinnedStudioSections.toMutableList()
            if (pinned.contains(sectionID)) pinned.remove(sectionID)
            else if (pinned.size < 6) pinned += sectionID
            current.copy(settings = current.settings.copy(pinnedStudioSections = pinned))
        }
    }

    fun isStudioPinned(sectionID: String): Boolean =
        state.value.settings.pinnedStudioSections.contains(sectionID)

    fun updateStudioProfile(profile: StudioProfile) {
        mutate { it.copy(studioProfile = profile) }
        logAudit(AuditAction.SETTINGS_CHANGED, objectName = L10n.t("Studijos rekvizitai", "Studio details", "Реквизиты студии"))
    }

    fun addDataRequest(
        kind: DataRequestKind,
        subjectName: String,
        contact: String,
        details: String,
    ) {
        val due = System.currentTimeMillis() + DataRequest.DEADLINE_DAYS * 86_400_000L
        mutate { current ->
            current.copy(
                dataRequests = listOf(
                    DataRequest(
                        kind = kind, subjectName = subjectName, contact = contact,
                        details = details, dueAt = due,
                    ),
                ) + current.dataRequests,
            )
        }
        logAudit(AuditAction.SETTINGS_CHANGED, objectName = L10n.t("Prašymas", "Request", "Обращение"), details = subjectName)
    }

    fun advanceDataRequest(id: String, status: DataRequestStatus, resolution: String) {
        mutate { current ->
            current.copy(
                dataRequests = current.dataRequests.map {
                    if (it.id != id) it
                    else it.copy(
                        status = status,
                        resolution = resolution,
                        closedAt = if (status == DataRequestStatus.COMPLETED ||
                            status == DataRequestStatus.REJECTED
                        ) System.currentTimeMillis() else null,
                    )
                },
            )
        }
    }

    // ------------------------------------------------------------------ Senis

    fun addSenis(record: SenisRecord) {
        mutate { it.copy(senis = listOf(record) + it.senis.filter { entry -> entry.id != record.id }) }
        if (record.kind != "chat") logAudit(AuditAction.ASSISTANT_ACTION, objectName = record.kind, details = record.text.take(120), objectID = record.id)
    }

    fun updateSenis(record: SenisRecord) {
        mutate { it.copy(senis = it.senis.map { entry -> if (entry.id == record.id) record else entry }) }
        if (record.kind != "chat") logAudit(AuditAction.ASSISTANT_ACTION, objectName = "${record.kind}:${record.status}", details = record.text.take(120), objectID = record.id)
    }

    fun removeSenis(id: String) {
        val record = state.value.senis.firstOrNull { it.id == id }
        mutate { it.copy(senis = it.senis.filter { entry -> entry.id != id }) }
        if (record != null && record.kind != "chat") logAudit(AuditAction.ASSISTANT_ACTION, objectName = "${record.kind}:removed", details = record.text.take(120), objectID = id)
    }

    /** In-app notification (respects the person's notification settings). */
    fun notify(kind: NotificationKind, title: String, message: String) = pushNotification(kind, title, message)

    fun purgeAllData() {
        mutate {
            it.copy(
                jobs = emptyList(), customers = emptyList(), vehicles = emptyList(),
                leads = emptyList(), payments = emptyList(), movements = emptyList(),
                notifications = emptyList(), senis = emptyList(),
            )
        }
        logAudit(AuditAction.SETTINGS_CHANGED, objectName = L10n.t("Duomenų bazė", "Database", "База данных"), details = L10n.t("Išvalyta", "Purged", "Очищена"))
    }

    /**
     * Destroys the sign-in identity and the credential, not merely the session.
     * Business records stay — the studio is required to keep them.
     */
    fun deleteAccount() {
        val account = state.value.account ?: return
        viewModelScope.launch(Dispatchers.IO) { credentials.remove(account.email) }
        logAudit(
            AuditAction.STAFF_DEACTIVATED,
            objectName = account.fullName,
            details = L10n.t("Paskyra pašalinta", "Account deleted", "Аккаунт удалён"),
        )
        mutate { current ->
            current.copy(
                staff = current.staff.map {
                    if (it.id == account.id) it.copy(isActive = false) else it
                },
                account = null,
                currentSessionID = null,
            )
        }
    }

    /** Excel-compatible CSV: semicolon separator + UTF-8 BOM. */
    fun exportJobsCsv(): String {
        val rows = mutableListOf(
            listOf(L10n.t("Data", "Date", "Дата"), L10n.t("Automobilis", "Car", "Автомобиль"), L10n.t("Valst. numeris", "Plate", "Госномер"), L10n.t("Klientas", "Client", "Клиент"), L10n.t("Paslauga", "Service", "Услуга"), L10n.t("Meistras", "Technician", "Мастер"), L10n.t("Iš viso", "Total", "Итого"), L10n.t("Apmokėta", "Paid", "Оплачено"), L10n.t("Likutis", "Balance", "Остаток")),
        )
        state.value.jobs.forEach { job ->
            rows += listOf(
                Fmt.invoiceDate(job.start), job.vehicle, job.plate, job.customerName,
                job.service, job.assignedTo, Fmt.moneyExport(job.total),
                Fmt.moneyExport(paidAmount(job)), Fmt.moneyExport(dueAmount(job)),
            )
        }
        logAudit(AuditAction.DATA_EXPORTED, objectName = L10n.t("Užsakymų ataskaita", "Orders report", "Отчёт по заказам"), details = "CSV")
        return "\uFEFF" + rows.joinToString("\r\n") { row ->
            row.joinToString(";") { "\"$it\"" }
        }
    }

    fun averageCheck(): Int {
        val jobs = jobsCompleted(Fmt.startOfMonth(), System.currentTimeMillis())
        if (jobs.isEmpty()) return 0
        return (jobs.sumOf { it.total }.toDouble() / jobs.size).roundToInt()
    }
}
