import Combine
import SwiftUI

/// Root shell: gates the app behind e-mail sign-in, the consent screen and the
/// optional biometric lock, then serves the role's sections under a bottom
/// navigation bar we draw ourselves, so placement is identical on iPhone and
/// iPad. Masters get four sections, reception and the manager get five.
struct ContentView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase

    @State private var router = TabRouter()
    @State private var quickActions = QuickActions.shared
    @State private var isSharingBooking = false
    @State private var showsWhatsNew = false
    /// Measured shell width. Wide layout stays a width decision, so split-screen
    /// and Slide Over are judged by the room actually available, not by device.
    @State private var shellWidth: CGFloat = 0

    /// Drives live shift and step timers app-wide.
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var tabs: [AppTab] {
        AppTab.tabs(for: store.role)
    }

    var body: some View {
        Group {
            if !store.isSignedIn {
                // No registration: logins are provided by the studio. A fresh
                // device links once with the pairing code, then signs in.
                SignInView()
                    .transition(.opacity)
            } else if store.isLocked {
                AppLockView()
                    .transition(.opacity)
            } else {
                signedInShell
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: store.isSignedIn)
        .animation(.easeInOut(duration: 0.25), value: store.isLocked)
        // System controls (date and time pickers, calendars, "Cancel"/"Done",
        // search fields) follow the app's language, not the phone's.
        .environment(\.locale, Self.locale(for: store.settings.language))
        .sheet(isPresented: .constant(store.isSignedIn && !store.isLocked && store.needsConsent)) {
            ConsentSheet()
        }
        // A manager-issued password must be replaced before any work happens.
        .sheet(isPresented: .constant(
            store.isSignedIn && !store.isLocked && !store.needsConsent && store.requiresPasswordChange
        )) {
            ChangePasswordSheet(isForced: true)
        }
        // Once after sign-in: create the 6-digit quick-unlock code.
        .sheet(isPresented: Binding(
            get: { store.isSignedIn && !store.isLocked && !store.needsConsent && !store.requiresPasswordChange && store.needsPasscodeSetup },
            set: { if !$0 && store.needsPasscodeSetup { store.declinePasscode() } }
        )) {
            PasscodeSetupSheet()
        }
        // The studio server wants the password again (session expired): ask
        // once, keep working meanwhile.
        .sheet(isPresented: Binding(
            get: {
                store.isSignedIn && !store.isLocked && !store.needsConsent && !store.requiresPasswordChange
                    && !store.needsPasscodeSetup && store.sync.needsServerSignIn
            },
            set: { if !$0 { store.sync.needsServerSignIn = false } }
        )) {
            ServerSignInSheet()
        }
        .onChange(of: store.isSignedIn) { _, isSignedIn in
            if !isSignedIn { router.reset() }
        }
        // Home Screen quick actions: installed for the signed-in role, run once
        // the app is open (after Face ID / the code).
        .task(id: store.account?.id) {
            QuickActions.install(for: store.isSignedIn ? store.role : nil)
        }
        .onChange(of: quickActions.pending, initial: true) { _, _ in performQuickAction() }
        // Home / Lock Screen widget: today's cars, revenue and next bookings.
        .onChange(of: widgetSnapshot, initial: true) { _, snapshot in WidgetBridge.publish(snapshot) }
        // Lock Screen / Dynamic Island: the car this person is working on.
        .onChange(of: liveActivity, initial: true) { _, target in JobLiveActivity.apply(target, jobs: store.jobs) }
        .onChange(of: isReadyForActions) { _, _ in performQuickAction() }
        // "What's new" once after an update, when the person is in.
        .onChange(of: isReadyForActions, initial: true) { _, ready in
            guard ready, WhatsNewSheet.isDue, !ProcessInfo.processInfo.arguments.contains("-uiScreenshots"),
                  !ProcessInfo.processInfo.arguments.contains("-uiTesting") else { return }
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                if isReadyForActions && !store.sync.needsServerSignIn { showsWhatsNew = true }
            }
        }
        .sheet(isPresented: $showsWhatsNew) {
            WhatsNewSheet()
        }
        .sheet(isPresented: $isSharingBooking) {
            ActivitySheet(items: [PublicLinks.bookingURL])
                .presentationDetents([.medium, .large])
        }
        .onChange(of: store.account?.id) { _, _ in
            router.reset()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                // Back after more than a minute: Face ID or the quick code,
                // never the full password (that is once a month).
                store.appDidBecomeActive()
            case .background:
                store.appDidEnterBackground()
            default:
                break
            }
        }
        .onReceive(clock) { now in
            store.tick = now
        }
    }

    private var widgetSnapshot: WidgetBridge.Snapshot? {
        guard store.isSignedIn else { return nil }
        return WidgetBridge.snapshot(jobs: store.jobs, role: store.role, language: store.settings.language)
    }

    private var liveActivity: JobLiveActivity.Target? {
        guard store.isSignedIn else { return nil }
        return JobLiveActivity.target(jobs: store.jobs, me: store.account, language: store.settings.language)
    }

    private var isReadyForActions: Bool {
        store.isSignedIn && !store.isLocked && !store.needsConsent && !store.requiresPasswordChange && !store.needsPasscodeSetup
    }

    private func performQuickAction() {
        guard isReadyForActions, let action = quickActions.pending else { return }
        quickActions.pending = nil
        switch action {
        // Siri / Spotlight shortcuts reach here for every role, so the
        // front-desk actions are checked again.
        case .newOrder:
            router.reset()
            if store.role.runsFrontDesk { router.wantsNewOrder = true }
        case .today:
            router.reset()
        case .orders:
            router.reset()
            router.selection = .orders
        case .shareBooking:
            if store.role.runsFrontDesk { isSharingBooking = true } else { router.reset() }
        }
    }

    private static func locale(for language: AppLanguage) -> Locale {
        switch language {
        case .lt: return Locale(identifier: "lt_LT")
        case .en: return Locale(identifier: "en_IE")
        case .ru: return Locale(identifier: "ru_RU")
        }
    }

    private var signedInShell: some View {
        let isWide = shellWidth >= 700

        // The tab bar sits *below* the sections in a VStack instead of being a
        // bottom safe-area inset. On iOS 26 a NavigationStack inside the sections
        // doesn't honour an ancestor's safeAreaInset, so its own bottom buttons
        // (e.g. "Nauja rezervacija") and the last list rows slid under the bar on
        // smaller iPhones. A plain stack gives the sections a frame that ends at
        // the bar's top edge on every device, whatever the iOS version.
        return VStack(spacing: 0) {
            ZStack {
                TodayView()
                    .tabVisible(router.selection == .today)
                OrdersView()
                    .tabVisible(router.selection == .orders)
                ClientsView()
                    .tabVisible(router.selection == .clients)
                TeamView()
                    .tabVisible(router.selection == .team)
                StudioView()
                    .tabVisible(router.selection == .studio)
            }
            // Senis' host: watches for reminders and presents the sheet the
            // header capsule asks for.
            .background { AssistantFloatingButton() }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !router.isDetailPresented && router.selection == .today {
                ZoneSwitcherBar(isWide: isWide)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if !router.isDetailPresented {
                BottomTabBar(tabs: tabs, selection: router.selection, isWide: isWide) { tab in
                    router.select(tab)
                }
                .transition(.move(edge: .bottom))
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        // Measured in the background so the reader never wraps the content.
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { shellWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, width in
                        shellWidth = width
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: router.isDetailPresented)
        .environment(router)
        .environment(\.isWideLayout, isWide)
    }
}

#Preview {
    // Throwaway storage: a preview must never read or write the studio's data.
    ContentView()
        .environment(AppStore.ephemeral())
}
