import Foundation
import MetricKit

/// Crash and hang reports from Apple's own MetricKit — no third-party SDK and
/// nothing leaves the device. iOS delivers a report at most once a day, after a
/// crash, hang or excessive resource use; each is kept as JSON in Application
/// Support/Diagnostics (newest 20) so it can be exported for support.
final class CrashDiagnostics: NSObject, MXMetricManagerSubscriber {
    static let shared = CrashDiagnostics()

    private let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Diagnostics", isDirectory: true)
    }()

    func start() {
        MXMetricManager.shared.add(self)
    }

    /// Saved reports, newest first.
    var reports: [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.creationDateKey])) ?? []
        return files.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        for (index, payload) in payloads.enumerated() {
            let url = folder.appendingPathComponent("diagnostic-\(stamp)-\(index).json")
            try? payload.jsonRepresentation().write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        for old in reports.dropFirst(20) {
            try? FileManager.default.removeItem(at: old)
        }
    }
}
