import Foundation
import Security
import WidgetKit

/// Hands the Home / Lock Screen widget a small snapshot of today: how many
/// cars, revenue (only for roles that see money), and the next bookings.
///
/// The widget runs in its own process. The snapshot travels through a shared
/// keychain item (group `<team>.lt.uniquemotorworks.shared`), which needs no
/// App Group: every provisioning profile already allows the team's keychain
/// groups. No client names or phone numbers leave the app — a Lock Screen is
/// seen by anyone nearby. Keep in step with UMWidget/WidgetSnapshot.swift.
enum WidgetBridge {
    struct Item: Codable, Equatable {
        var start: Date
        var end: Date
        var vehicle: String
        var service: String
        var status: String
        var bay: Int
    }

    struct Snapshot: Codable, Equatable {
        /// Ignored when comparing: a redraw is needed only when the content changes.
        var updatedAt: Date
        var language: String
        var showsMoney: Bool
        var cars: Int
        var finished: Int
        var inWork: Int
        var revenueToday: Int
        var bookedToday: Int
        var items: [Item]

        static func == (a: Snapshot, b: Snapshot) -> Bool {
            a.language == b.language && a.showsMoney == b.showsMoney && a.cars == b.cars && a.finished == b.finished
                && a.inWork == b.inWork && a.revenueToday == b.revenueToday && a.bookedToday == b.bookedToday && a.items == b.items
        }
    }

    private static let service = "lt.uniquemotorworks.widget"
    private static let account = "today"
    private static let sharedGroupSuffix = "lt.uniquemotorworks.shared"
    private static var lastWritten: Snapshot?

    /// What the widget shows for the signed-in person, or nil when signed out / locked.
    static func snapshot(jobs: [Job], role: StaffRole, language: AppLanguage, now: Date = Date(), calendar: Calendar = .current) -> Snapshot {
        let dayStart = calendar.startOfDay(for: now)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? now
        let today = jobs.filter { $0.start < dayEnd && $0.end > dayStart }
        let total: (Job) -> Int = { max($0.price - $0.discount, 0) }
        let upcoming = jobs
            .filter { $0.end > now && $0.status != .done }
            .sorted { $0.start < $1.start }
            .prefix(12)
            .map { Item(start: $0.start, end: $0.end, vehicle: $0.vehicle, service: $0.service, status: $0.status.rawValue, bay: $0.bay) }
        let doneToday = jobs.filter { job in
            guard job.status == .done else { return false }
            let at = job.completedAt ?? job.end
            return at >= dayStart && at < dayEnd
        }
        return Snapshot(
            updatedAt: now,
            language: language.rawValue,
            showsMoney: role.canSeeMoney,
            cars: today.count,
            finished: today.filter { $0.status == .done || $0.status == .ready }.count,
            inWork: today.filter { $0.status == .inProgress }.count,
            revenueToday: role.canSeeMoney ? doneToday.reduce(0) { $0 + total($1) } : 0,
            bookedToday: role.canSeeMoney ? today.reduce(0) { $0 + total($1) } : 0,
            items: Array(upcoming)
        )
    }

    /// Writes the snapshot (only when it changed) and asks WidgetKit to redraw.
    static func publish(_ snapshot: Snapshot?) {
        guard snapshot != lastWritten || snapshot == nil else { return }
        lastWritten = snapshot
        guard let group = sharedGroup else { return }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: group,
        ]
        SecItemDelete(query as CFDictionary)
        if let snapshot, let data = try? JSONEncoder.widget.encode(snapshot) {
            var item = query
            item[kSecValueData as String] = data
            // Readable by the widget after the first unlock (it refreshes in the background).
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// `<team prefix>.lt.uniquemotorworks.shared`. The team prefix is read from
    /// a probe item in the app's own keychain group (unsigned simulator builds
    /// have none: the widget then simply stays empty).
    private static let sharedGroup: String? = {
        let probe: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "lt.uniquemotorworks.prefix",
            kSecAttrAccount as String: "probe",
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        if SecItemCopyMatching(probe as CFDictionary, &result) != errSecSuccess {
            var add = probe
            add.removeValue(forKey: kSecReturnAttributes as String)
            add[kSecValueData as String] = Data()
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess,
                  SecItemCopyMatching(probe as CFDictionary, &result) == errSecSuccess else { return nil }
        }
        guard let attributes = result as? [String: Any],
              let group = attributes[kSecAttrAccessGroup as String] as? String,
              let dot = group.firstIndex(of: ".") else { return nil }
        let prefix = group[..<dot]
        guard prefix.count == 10 else { return nil }
        return "\(prefix).\(sharedGroupSuffix)"
    }()
}

extension JSONEncoder {
    static let widget: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }()
}
