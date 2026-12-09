import Foundation

/// A single stage of work inside a job, with its own running timer.
nonisolated struct ChecklistStep: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var isDone: Bool = false
    /// Accumulated work time in seconds, logged when the step is running.
    var elapsedSeconds: Int = 0
    /// Set while the step is actively being worked on.
    var startedAt: Date?

    var isRunning: Bool { startedAt != nil }

    /// Total logged time including the currently running interval.
    func liveSeconds(now: Date = Date()) -> Int {
        guard let startedAt else { return elapsedSeconds }
        return elapsedSeconds + Int(now.timeIntervalSince(startedAt))
    }
}
