import ActivityKit
import Foundation

/// What a Live Activity shows for the car in the bay. ActivityKit matches the
/// type by name, so UMWidget/JobLiveActivityWidget.swift declares the same
/// struct — keep the two in step. No client names or phones: a Lock Screen is
/// seen by anyone nearby.
nonisolated struct JobActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable, Sendable {
        /// JobStatus raw value: "inProgress" while working, "ready" at the end.
        var status: String
        var done: Int
        var total: Int
        /// The next unfinished step, or "" when all are done.
        var step: String
        /// The planned finish (the booking's end).
        var end: Date
    }

    var jobID: String
    var vehicle: String
    var service: String
    var bay: Int
    var language: String
}

/// Keeps one Live Activity on the Lock Screen and Dynamic Island for the order
/// the signed-in person is working on: steps done, the next step and the time
/// left. Started, updated and ended from the app (no push server needed); ends
/// a few minutes after the car is ready.
enum JobLiveActivity {
    struct Target: Equatable {
        var attributes: JobActivityAttributes
        var state: JobActivityAttributes.ContentState

        static func == (a: Target, b: Target) -> Bool {
            a.attributes.jobID == b.attributes.jobID && a.attributes.vehicle == b.attributes.vehicle
                && a.attributes.service == b.attributes.service && a.attributes.language == b.attributes.language && a.state == b.state
        }
    }

    private static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The order in the bay assigned to this person (the earliest started), if any.
    static func target(jobs: [Job], me: StaffMember?, language: AppLanguage) -> Target? {
        guard let me else { return nil }
        let mine = key(me.fullName)
        guard let job = jobs
            .filter({ $0.status == .inProgress && key($0.assignedTo) == mine })
            .min(by: { $0.start < $1.start }) else { return nil }
        let done = job.steps.filter(\.isDone).count
        return Target(
            attributes: JobActivityAttributes(jobID: job.id.uuidString, vehicle: job.vehicle, service: job.service, bay: job.bay, language: language.rawValue),
            state: .init(status: job.status.rawValue, done: done, total: job.steps.count, step: job.steps.first { !$0.isDone }?.title ?? "", end: job.end)
        )
    }

    private static var lastApplied: Target??

    /// Brings the system's activities in line with `target`; `jobs` tells how an ended one finished.
    static func apply(_ target: Target?, jobs: [Job]) {
        if let lastApplied, lastApplied == target { return }
        lastApplied = .some(target)
        guard ActivityAuthorizationInfo().areActivitiesEnabled || target == nil else { return }
        Task {
            for activity in Activity<JobActivityAttributes>.activities where activity.attributes.jobID != target?.attributes.jobID {
                let job = jobs.first { $0.id.uuidString == activity.attributes.jobID }
                let finished = job.map { $0.status == .ready || $0.status == .done } ?? false
                if finished, let job {
                    // Show "ready" for a few minutes, then leave the Lock Screen.
                    var state = activity.content.state
                    state.status = JobStatus.ready.rawValue
                    state.done = job.steps.filter(\.isDone).count
                    state.step = ""
                    await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(15 * 60)))
                } else {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
            guard let target else { return }
            let content = ActivityContent(state: target.state, staleDate: target.state.end.addingTimeInterval(4 * 3600))
            if let current = Activity<JobActivityAttributes>.activities.first(where: { $0.attributes.jobID == target.attributes.jobID }) {
                if current.content.state != target.state { await current.update(content) }
            } else {
                _ = try? Activity.request(attributes: target.attributes, content: content, pushType: nil)
            }
        }
    }
}
