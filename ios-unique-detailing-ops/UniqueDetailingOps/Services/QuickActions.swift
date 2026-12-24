import SwiftUI
import UIKit

/// Home Screen quick actions (touch and hold the app icon): New order, Today,
/// Calendar, Online booking link. The system hands the chosen action to the
/// scene; ContentView turns it into navigation once the app is unlocked.
@Observable
final class QuickActions {
    static let shared = QuickActions()

    enum Action: String {
        case newOrder = "lt.uniquemotorworks.ops.newOrder"
        case today = "lt.uniquemotorworks.ops.today"
        case orders = "lt.uniquemotorworks.ops.orders"
        case shareBooking = "lt.uniquemotorworks.ops.shareBooking"
    }

    /// The action waiting to be performed (cleared once handled).
    var pending: Action?

    /// Shortcuts follow the role and the app language, so a master never sees
    /// "New order" and labels switch with LT / EN / RU.
    static func install(for role: StaffRole?) {
        guard let role else {
            UIApplication.shared.shortcutItems = []
            return
        }
        var items: [UIApplicationShortcutItem] = []
        if role.runsFrontDesk {
            items.append(UIApplicationShortcutItem(
                type: Action.newOrder.rawValue,
                localizedTitle: L10n.t("Naujas užsakymas", "New order", "Новый заказ"),
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "plus.circle"),
                userInfo: nil
            ))
        }
        items.append(UIApplicationShortcutItem(
            type: Action.today.rawValue,
            localizedTitle: L10n.t("Šiandien", "Today", "Сегодня"),
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "sun.max"),
            userInfo: nil
        ))
        items.append(UIApplicationShortcutItem(
            type: Action.orders.rawValue,
            localizedTitle: L10n.t("Užsakymai", "Orders", "Заказы"),
            localizedSubtitle: nil,
            icon: UIApplicationShortcutIcon(systemImageName: "calendar"),
            userInfo: nil
        ))
        if role.runsFrontDesk {
            items.append(UIApplicationShortcutItem(
                type: Action.shareBooking.rawValue,
                localizedTitle: L10n.t("Siųsti registracijos nuorodą", "Send booking link", "Отправить ссылку на запись"),
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "link"),
                userInfo: nil
            ))
        }
        UIApplication.shared.shortcutItems = items
    }
}

/// Receives quick actions: at launch (scene connect) and while running.
final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem { QuickActions.shared.pending = QuickActions.Action(rawValue: item.type) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        let action = QuickActions.Action(rawValue: shortcutItem.type)
        QuickActions.shared.pending = action
        completionHandler(action != nil)
    }
}

final class QuickActionAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }
}

/// The system share sheet for a piece of text (the booking link).
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
