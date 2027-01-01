package com.rork.uniquedetailingopsandroid.ui.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.rork.uniquedetailingopsandroid.data.AppStore
import com.rork.uniquedetailingopsandroid.data.AssistantEngine
import com.rork.uniquedetailingopsandroid.data.L10n
import com.rork.uniquedetailingopsandroid.data.NotificationKind
import com.rork.uniquedetailingopsandroid.data.SenisCore
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.delay
import com.rork.uniquedetailingopsandroid.data.Permission
import com.rork.uniquedetailingopsandroid.ui.components.AssistantButton
import com.rork.uniquedetailingopsandroid.ui.components.AssistantPanel
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.dp
import com.rork.uniquedetailingopsandroid.ui.components.AppTab
import com.rork.uniquedetailingopsandroid.ui.components.BottomTabBar
import com.rork.uniquedetailingopsandroid.ui.screens.ZoneSwitcherBar
import com.rork.uniquedetailingopsandroid.ui.components.NavigationRail
import com.rork.uniquedetailingopsandroid.ui.components.WideLayoutBreakpoint
import com.rork.uniquedetailingopsandroid.ui.screens.AppLockScreen
import com.rork.uniquedetailingopsandroid.ui.screens.ClientDetailScreen
import com.rork.uniquedetailingopsandroid.ui.screens.ClientsScreen
import com.rork.uniquedetailingopsandroid.ui.screens.ConsentGate
import com.rork.uniquedetailingopsandroid.ui.screens.ForcedPasswordChange
import com.rork.uniquedetailingopsandroid.ui.screens.JobDetailScreen
import com.rork.uniquedetailingopsandroid.ui.screens.NewOrderSheet
import com.rork.uniquedetailingopsandroid.ui.screens.NotificationsSheet
import com.rork.uniquedetailingopsandroid.ui.screens.OrdersScreen
import com.rork.uniquedetailingopsandroid.ui.screens.SignInScreen
import com.rork.uniquedetailingopsandroid.ui.screens.StaffDetailScreen
import com.rork.uniquedetailingopsandroid.ui.screens.StaffManagementScreen
import com.rork.uniquedetailingopsandroid.ui.screens.StudioPage
import com.rork.uniquedetailingopsandroid.ui.screens.StudioRoute
import com.rork.uniquedetailingopsandroid.ui.screens.StudioScreen
import com.rork.uniquedetailingopsandroid.ui.screens.TeamScreen
import com.rork.uniquedetailingopsandroid.ui.screens.TodayScreen
import com.rork.uniquedetailingopsandroid.ui.theme.AppTheme
import com.rork.uniquedetailingopsandroid.ui.theme.Brand

/** What is pushed on top of a section, if anything. */
private sealed interface Detail {
    data class JobCard(val id: String) : Detail
    data class Client(val id: String) : Detail
    data class Staff(val id: String) : Detail
    data object StaffManagement : Detail
    data class Studio(val route: StudioRoute) : Detail
}

/**
 * Root: gates the app behind sign-in, consent and the optional lock, then
 * serves the role's sections under navigation we draw ourselves.
 */
@Composable
fun AppNavigation() {
    val store: AppStore = viewModel()
    val state by store.state.collectAsStateWithLifecycle()

    // Lock screen / notification shade: the car this person is working on
    // (Android's counterpart of the iPhone Live Activity).
    val workContext = androidx.compose.ui.platform.LocalContext.current
    val workTarget = if (state.isSignedIn) com.rork.uniquedetailingopsandroid.ui.components.WorkNotification.target(state.jobs, state.account) else null
    val askNotifications = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission(),
    ) { granted ->
        if (granted) com.rork.uniquedetailingopsandroid.ui.components.WorkNotification.apply(workContext, workTarget, state.jobs)
    }
    // Home Screen widget: today's cars and the next bookings.
    LaunchedEffect(state.jobs, state.isSignedIn, state.account?.role, state.settings.language) {
        com.rork.uniquedetailingopsandroid.ui.components.TodayWidget.publish(
            workContext,
            com.rork.uniquedetailingopsandroid.ui.components.TodayWidget.snapshot(state),
        )
    }
    LaunchedEffect(workTarget) {
        val notes = com.rork.uniquedetailingopsandroid.ui.components.WorkNotification
        if (workTarget != null && !notes.canPost(workContext) && android.os.Build.VERSION.SDK_INT >= 33) {
            // Asked once, the first time a car is in work, never at launch.
            val prefs = workContext.getSharedPreferences("umw.ui", android.content.Context.MODE_PRIVATE)
            if (!prefs.getBoolean("askedNotifications", false)) {
                prefs.edit().putBoolean("askedNotifications", true).apply()
                askNotifications.launch(android.Manifest.permission.POST_NOTIFICATIONS)
            }
        }
        notes.apply(workContext, workTarget, state.jobs)
    }

    // "What's new" once per release, after sign-in, lock and consent.
    var showsWhatsNew by remember { mutableStateOf(false) }
    val readyForNews = state.isSignedIn && !state.isLocked && !store.needsConsent() && !state.requiresPasswordChange
    LaunchedEffect(readyForNews) {
        if (readyForNews && !com.rork.uniquedetailingopsandroid.UiScreenshots.enabled &&
            com.rork.uniquedetailingopsandroid.ui.components.WhatsNew.isDue(workContext)
        ) {
            kotlinx.coroutines.delay(900)
            showsWhatsNew = true
        }
    }

    // The theme follows the studio's own setting, not the device's.
    AppTheme(appearance = state.settings.appearance) {
        // Every label resolves through L10n while composing; keying the tree on
        // the language recomposes all of it at once on an LT / EN / RU switch.
        key(state.settings.language) {
        Box(Modifier.fillMaxSize().background(Brand.colors.canvas)) {
            when {
                !state.isSignedIn -> SignInScreen(store, state)
                state.isLocked -> AppLockScreen(store, state)
                else -> SignedInShell(store, state)
            }

            // Consent is a gate, asked once, with nothing pre-ticked.
            if (state.isSignedIn && !state.isLocked && store.needsConsent()) {
                ConsentGate(store)
            } else if (state.isSignedIn && !state.isLocked && state.requiresPasswordChange) {
                ForcedPasswordChange(store)
            } else if (showsWhatsNew && readyForNews) {
                com.rork.uniquedetailingopsandroid.ui.components.WhatsNewSheet(state) { showsWhatsNew = false }
            }
        }
        }
    }
}

@Composable
private fun SignedInShell(
    store: AppStore,
    state: com.rork.uniquedetailingopsandroid.data.StudioState,
) {
    val tabs = AppTab.forRole(state.role)
    val shot = com.rork.uniquedetailingopsandroid.UiScreenshots
    var tab by remember {
        mutableStateOf(
            if (!shot.enabled) AppTab.TODAY else when {
                shot.screen.startsWith("orders") || shot.screen.startsWith("schedule") -> AppTab.ORDERS
                shot.screen.startsWith("client") -> AppTab.CLIENTS
                shot.screen == "team" -> AppTab.TEAM
                shot.screen == "studio" || shot.screen == "inventory" || shot.screen == "prices" || shot.screen == "reports" -> AppTab.STUDIO
                else -> AppTab.TODAY
            }
        )
    }
    var detail by remember {
        mutableStateOf<Detail?>(
            when {
                !shot.enabled -> null
                shot.screen == "inventory" -> Detail.Studio(StudioRoute.INVENTORY)
                shot.screen == "prices" -> Detail.Studio(StudioRoute.PRICES)
                shot.screen == "reports" -> Detail.Studio(StudioRoute.REPORTS)
                // The client with the most orders: value card and care plan have something to show.
                shot.screen == "client-detail" -> state.customers
                    .maxByOrNull { customer -> state.jobs.count { it.clientID == customer.id } }
                    ?.let { Detail.Client(it.id) }
                else -> null
            }
        )
    }
    var isCreatingOrder by remember { mutableStateOf(shot.enabled && shot.screen == "neworder") }
    // A free bay tapped on Apžvalga: the booking opens for that bay.
    var bookingBay by remember { mutableStateOf<String?>(null) }
    var convertingLeadID by remember { mutableStateOf<String?>(null) }
    var isShowingNotifications by remember { mutableStateOf(false) }
    var isShowingAssistant by remember { mutableStateOf(shot.enabled && shot.screen == "senis") }
    val assistantSession = remember { AssistantEngine.Session() }
    val androidContext = LocalContext.current
    var attention by remember { mutableIntStateOf(0) }

    // Senis keeps watch: the badge counts what needs attention now, and due
    // reminders are announced once (in-app notification) even with the panel closed.
    LaunchedEffect(state.account?.id) {
        val prefs = androidContext.getSharedPreferences("senis", android.content.Context.MODE_PRIVATE)
        val key = "announced.${state.account?.id ?: ""}"
        while (true) {
            val watch = AssistantEngine.Context(store, assistantSession, {}, { false }, {})
            val now = System.currentTimeMillis()
            val announced = prefs.getStringSet(key, emptySet())?.toMutableSet() ?: mutableSetOf()
            val due = SenisCore.dueReminders(watch, now, announced)
            for (record in due) {
                store.notify(NotificationKind.ORDERS, L10n.t("Senis primena", "Senis reminds you", "Сенис напоминает"), record.text)
                announced.add(record.id)
            }
            if (due.isNotEmpty()) prefs.edit().putStringSet(key, announced.toList().takeLast(300).toSet()).apply()
            attention = SenisCore.attentionCount(watch, now)
            delay(30_000)
        }
    }

    /** The assistant opens any tab or studio section the role may see. */
    val assistantNavigate: (String) -> Boolean = navigate@{ target ->
        val asTab = when (target) {
            "today" -> AppTab.TODAY; "orders" -> AppTab.ORDERS; "clients" -> AppTab.CLIENTS
            "team" -> AppTab.TEAM; "studio" -> AppTab.STUDIO; else -> null
        }
        if (asTab != null) {
            if (!tabs.contains(asTab)) return@navigate false
            tab = asTab; detail = null
            return@navigate true
        }
        val route = runCatching { StudioRoute.valueOf(target.uppercase()) }.getOrNull() ?: return@navigate false
        val needs = when (route) {
            StudioRoute.INVENTORY -> Permission.INVENTORY_READ
            StudioRoute.PRICES, StudioRoute.OFFERS -> Permission.PRICES_READ
            StudioRoute.ONLINE -> Permission.ORDERS_READ
            StudioRoute.GIFTS -> Permission.PAYMENTS_CREATE
            StudioRoute.REQUISITES, StudioRoute.STAFF, StudioRoute.PERMISSIONS -> Permission.STAFF_MANAGE
            StudioRoute.REPORTS -> Permission.REPORTS_READ
            StudioRoute.PAYMENTS -> Permission.PAYMENTS_READ
            StudioRoute.COMPLIANCE -> Permission.COMPLIANCE_READ
            StudioRoute.REQUESTS -> Permission.DATAREQUESTS_MANAGE
            StudioRoute.AUDIT -> Permission.AUDIT_READ
            else -> null
        }
        if (needs != null && !state.can(needs)) return@navigate false
        tab = AppTab.STUDIO
        detail = if (route == StudioRoute.STAFF) Detail.StaffManagement else Detail.Studio(route)
        true
    }

    // Launcher shortcuts: installed for the signed-in role and language, run
    // once the person is in (not over the lock screen).
    LaunchedEffect(state.account?.role, state.settings.language) {
        com.rork.uniquedetailingopsandroid.ui.components.installLauncherShortcuts(androidContext, state.account?.role)
    }
    val quick by com.rork.uniquedetailingopsandroid.QuickLaunch.pending.collectAsState()
    LaunchedEffect(quick, state.account?.id, state.isLocked) {
        val action = quick ?: return@LaunchedEffect
        if (state.account == null || state.isLocked) return@LaunchedEffect
        com.rork.uniquedetailingopsandroid.QuickLaunch.pending.value = null
        when (action) {
            "new" -> if (state.account.role != com.rork.uniquedetailingopsandroid.data.StaffRole.MASTER) {
                detail = null; tab = AppTab.TODAY; isCreatingOrder = true
            }
            "today" -> { detail = null; tab = AppTab.TODAY }
            "orders" -> { detail = null; tab = AppTab.ORDERS }
            "share" -> {
                val send = android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain")
                    .putExtra(android.content.Intent.EXTRA_TEXT, com.rork.uniquedetailingopsandroid.data.PublicLinks.BOOKING_URL)
                runCatching { androidContext.startActivity(android.content.Intent.createChooser(send, null)) }
            }
        }
    }

    // A section the role cannot see must never stay selected after a role change.
    if (!tabs.contains(tab)) tab = AppTab.TODAY
    // The zone shown in detail on Šiandien (bottom zone switches); null = all zones.
    var zoneFocus by remember { mutableStateOf<String?>(null) }

    // System back closes the pushed card before it leaves the app.
    BackHandler(enabled = detail != null) { detail = null }

    BoxWithConstraints(Modifier.fillMaxSize()) {
        // A width decision, never a device check, so split-screen and a folded
        // foldable stay correct.
        val isWide = maxWidth >= WideLayoutBreakpoint

        if (isWide) {
            Row(Modifier.fillMaxSize()) {
                // On a tablet the rail is permanent — it never covers content and
                // never hides while a card is open, because there is room for both.
                NavigationRail(tabs = tabs, selection = tab) { tab = it; detail = null }
                // No bottom tab bar here, so the content itself keeps clear of the
                // system bar (the tablet taskbar would cover the action bar).
                Box(Modifier.weight(1f).navigationBarsPadding()) {
                    androidx.compose.runtime.CompositionLocalProvider(
                        com.rork.uniquedetailingopsandroid.ui.components.LocalAssistantInset provides (detail == null),
                    ) {
                    ShellContent(
                        store = store,
                        state = state,
                        tab = tab,
                        detail = detail,
                        onDetail = { detail = it },
                        onNewOrder = { isCreatingOrder = true },
                        onBookBay = { bookingBay = it },
                        zoneFocus = zoneFocus,
                        onOpenNotifications = { isShowingNotifications = true },
                        onConvertLead = { convertingLeadID = it },
                    )
                    }
                    if (detail == null) {
                        AssistantButton(
                            attention = attention,
                            onClick = { isShowingAssistant = true },
                            modifier = Modifier.align(Alignment.BottomEnd).padding(end = 16.dp, bottom = 16.dp),
                        )
                    }
                }
            }
        } else {
            Column(Modifier.fillMaxSize()) {
                Box(Modifier.weight(1f)) {
                    androidx.compose.runtime.CompositionLocalProvider(
                        com.rork.uniquedetailingopsandroid.ui.components.LocalAssistantInset provides (detail == null),
                    ) {
                    ShellContent(
                        store = store,
                        state = state,
                        tab = tab,
                        detail = detail,
                        onDetail = { detail = it },
                        onNewOrder = { isCreatingOrder = true },
                        onBookBay = { bookingBay = it },
                        zoneFocus = zoneFocus,
                        onOpenNotifications = { isShowingNotifications = true },
                        onConvertLead = { convertingLeadID = it },
                    )
                    }
                    if (detail == null) {
                        AssistantButton(
                            attention = attention,
                            onClick = { isShowingAssistant = true },
                            modifier = Modifier.align(Alignment.BottomEnd).padding(end = 16.dp, bottom = 16.dp),
                        )
                    }
                }
                // The bar steps aside while a full-screen card is open.
                if (detail == null && tab == AppTab.TODAY) {
                    ZoneSwitcherBar(state, zoneFocus) { zoneFocus = it }
                }
                if (detail == null) {
                    BottomTabBar(tabs = tabs, selection = tab) { tab = it }
                }
            }
        }
    }

    if (isCreatingOrder) {
        NewOrderSheet(
            store, state,
            onCreated = {
                tab = AppTab.ORDERS
                detail = Detail.JobCard(it)
            },
            onDismiss = { isCreatingOrder = false },
        )
    }

    bookingBay?.let { bayID ->
        NewOrderSheet(
            store, state,
            initialBay = bayID,
            onCreated = {
                tab = AppTab.ORDERS
                detail = Detail.JobCard(it)
            },
            onDismiss = { bookingBay = null },
        )
    }

    convertingLeadID?.let { leadID ->
        NewOrderSheet(
            store, state,
            leadID = leadID,
            onCreated = {
                tab = AppTab.ORDERS
                detail = Detail.JobCard(it)
            },
            onDismiss = { convertingLeadID = null },
        )
    }

    if (isShowingNotifications) {
        NotificationsSheet(store, state) { isShowingNotifications = false }
    }

    if (isShowingAssistant) {
        AssistantPanel(
            store = store,
            state = state,
            session = assistantSession,
            onOpenJob = { id -> tab = AppTab.ORDERS; detail = Detail.JobCard(id) },
            onNavigate = assistantNavigate,
            onDismiss = { isShowingAssistant = false },
        )
    }
}

/**
 * The section currently on screen.
 *
 * Pushing a card slides it in from the trailing edge and switching sections
 * cross-fades with a short rise — the movement tells the person whether they
 * went deeper or sideways, which an instant swap cannot.
 */
@Composable
private fun ShellContent(
    store: AppStore,
    state: com.rork.uniquedetailingopsandroid.data.StudioState,
    tab: AppTab,
    detail: Detail?,
    onDetail: (Detail?) -> Unit,
    onNewOrder: () -> Unit,
    onBookBay: (String) -> Unit,
    onOpenNotifications: () -> Unit,
    onConvertLead: (String) -> Unit,
    zoneFocus: String? = null,
) {
    AnimatedContent(
        targetState = detail to tab,
        transitionSpec = {
            val isPush = initialState.first == null && targetState.first != null
            val isPop = initialState.first != null && targetState.first == null
            when {
                isPush ->
                    (slideInHorizontally(tween(260)) { it / 6 } + fadeIn(tween(200))) togetherWith
                        fadeOut(tween(160))
                isPop ->
                    fadeIn(tween(200)) togetherWith
                        (slideOutHorizontally(tween(240)) { it / 6 } + fadeOut(tween(180)))
                else ->
                    (slideInVertically(tween(240)) { it / 22 } + fadeIn(tween(200))) togetherWith
                        fadeOut(tween(140))
            }
        },
        label = "section",
    ) { (current, currentTab) ->
        Box(Modifier.fillMaxSize()) {
            when {
                current is Detail.JobCard ->
                    JobDetailScreen(store, state, current.id) { onDetail(null) }

                current is Detail.Client ->
                    ClientDetailScreen(
                        store, state, current.id,
                        onBack = { onDetail(null) },
                        onOpenJob = { onDetail(Detail.JobCard(it)) },
                    )

                current is Detail.Staff ->
                    StaffDetailScreen(store, state, current.id) { onDetail(null) }

                current is Detail.StaffManagement ->
                    StaffManagementScreen(store, state) { onDetail(null) }

                current is Detail.Studio ->
                    StudioPage(
                        store, state, current.route,
                        onBack = { onDetail(null) },
                        onOpen = { onDetail(Detail.Studio(it)) },
                    )

                else -> when (currentTab) {
                    AppTab.TODAY -> TodayScreen(
                        store, state,
                        onOpenJob = { onDetail(Detail.JobCard(it)) },
                        onNewOrder = onNewOrder,
                        onBookBay = onBookBay,
                        onOpenNotifications = onOpenNotifications,
                        zoneFocus = zoneFocus,
                    )

                    AppTab.ORDERS -> OrdersScreen(
                        store, state,
                        onOpenJob = { onDetail(Detail.JobCard(it)) },
                        onNewOrder = onNewOrder,
                    )

                    AppTab.CLIENTS -> ClientsScreen(
                        store, state,
                        onOpenClient = { onDetail(Detail.Client(it)) },
                        onConvertLead = onConvertLead,
                    )

                    AppTab.TEAM -> TeamScreen(
                        store, state,
                        onOpenStaff = { onDetail(Detail.Staff(it)) },
                        onOpenStaffManagement = { onDetail(Detail.StaffManagement) },
                    )

                    AppTab.STUDIO -> StudioScreen(store, state) { route ->
                        // Staff and access lives in Team, so the row opens
                        // the same screen rather than a second copy of it.
                        onDetail(
                            if (route == StudioRoute.STAFF) {
                                Detail.StaffManagement
                            } else {
                                Detail.Studio(route)
                            },
                        )
                    }
                }
            }
        }
    }
}
