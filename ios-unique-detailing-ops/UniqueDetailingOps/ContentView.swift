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
        .sheet(isPresented: .constant(store.isSignedIn && !store.isLocked && store.needsConsent)) {
            ConsentSheet()
        }
        // A manager-issued password must be replaced before any work happens.
        .sheet(isPresented: .constant(
            store.isSignedIn && !store.isLocked && !store.needsConsent && store.requiresPasswordChange
        )) {
            ChangePasswordSheet(isForced: true)
        }
        .onChange(of: store.isSignedIn) { _, isSignedIn in
            if !isSignedIn { router.reset() }
        }
        .onChange(of: store.account?.id) { _, _ in
            router.reset()
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.touchSession()
            case .background:
                // Re-arm the lock so a device left on the counter stays closed.
                if store.settings.isAppLockEnabled, store.isSignedIn {
                    store.isLocked = true
                }
            default:
                break
            }
        }
        .onReceive(clock) { now in
            store.tick = now
        }
    }

    private var signedInShell: some View {
        let isWide = shellWidth >= 700

        // The sections are stacked plainly and the canvas is a *background*, not a
        // ZStack child. A child that ignores the safe area stretches the stack past
        // the screen, and the bottom bar is then inset against that taller frame —
        // which is exactly how the last row of a list ended up sliced by the bar.
        return ZStack {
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
        // The assistant floats bottom-right above the tab bar; it steps aside
        // while a full-screen card is open so it never covers its actions.
        .overlay(alignment: .bottomTrailing) {
            if !router.isDetailPresented {
                AssistantFloatingButton()
                    .transition(.opacity)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        // Measured in the background so the reader never wraps the content: a
        // GeometryReader around the whole shell swallows the bottom safe-area
        // inset before the sections inside it can read it.
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { shellWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, width in
                        shellWidth = width
                    }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !router.isDetailPresented {
                BottomTabBar(tabs: tabs, selection: router.selection, isWide: isWide) { tab in
                    router.select(tab)
                }
                .transition(.move(edge: .bottom))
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
