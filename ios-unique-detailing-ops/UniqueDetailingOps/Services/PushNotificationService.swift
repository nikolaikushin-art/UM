import Foundation
import UserNotifications

/// Delivery channel for out-of-app alerts. iOS uses APNs; an Android/RuStore
/// build swaps in RuStore Push behind this same protocol, so business logic
/// never names a vendor.
nonisolated protocol PushNotificationService: Sendable {
    var displayName: String { get }
    var jurisdiction: String { get }
    /// Whether the channel can actually deliver right now.
    func isAuthorized() async -> Bool
    /// Asks the person for permission, in context — never at first launch.
    func requestAuthorization() async -> Bool
    /// Schedules a local alert. Remote pushes require the studio's API and are
    /// added in version 2 behind this same call.
    func deliver(title: String, body: String, category: String, after delay: TimeInterval) async
}

/// Version 1: alerts are produced by the device itself. No token is registered
/// with Apple, nothing is sent to any server, and no identifier leaves the app.
nonisolated struct LocalNotificationService: PushNotificationService {
    var displayName: String { L10n.t("Vietiniai iOS pranešimai", "Local iOS notifications", "Локальные уведомления iOS") }
    var jurisdiction: String { L10n.t("Studijos įrenginys", "Studio device", "Устройство студии") }

    func isAuthorized() async -> Bool {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    func deliver(title: String, body: String, category: String, after delay: TimeInterval) async {
        guard await isAuthorized() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = category
        content.sound = .default

        let trigger = delay > 0
            ? UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            : nil
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(request)
    }
}

/// Placeholder for the version 2 remote channel, kept so the architecture
/// document and the code agree on where APNs will plug in.
nonisolated struct APNsNotificationService: PushNotificationService {
    let displayName = "Apple Push Notification service"
    var jurisdiction: String { L10n.t("JAV (Apple)", "United States (Apple)", "США (Apple)") }

    func isAuthorized() async -> Bool { false }
    func requestAuthorization() async -> Bool { false }
    func deliver(title: String, body: String, category: String, after delay: TimeInterval) async {}
}
