import ActivityKit
import SwiftUI
import WidgetKit

/// Same type as UniqueDetailingOps/Services/JobLiveActivity.swift — ActivityKit
/// matches it by name. Keep the two in step.
struct JobActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var status: String
        var done: Int
        var total: Int
        var step: String
        var end: Date
    }

    var jobID: String
    var vehicle: String
    var service: String
    var bay: Int
    var language: String
}

private enum LivePalette {
    static let accent = Color(red: 0.945, green: 0.051, blue: 0.263)
    static let success = Color(red: 0.18, green: 0.62, blue: 0.36)
    static let secondary = Color(white: 0.63)
    static let background = Color(red: 0.04, green: 0.04, blue: 0.045)
}

private struct LiveProgress: View {
    let state: JobActivityAttributes.ContentState
    var body: some View {
        let ready = state.status == "ready"
        ProgressView(value: ready ? 1 : Double(state.done), total: ready ? 1 : Double(max(state.total, 1)))
            .tint(ready ? LivePalette.success : LivePalette.accent)
    }
}

private struct TimeLeft: View {
    let state: JobActivityAttributes.ContentState
    let words: Words
    var body: some View {
        if state.status == "ready" {
            Text(words.t("Paruošta", "Ready", "Готово")).foregroundStyle(LivePalette.success)
        } else if state.end > Date() {
            Text(timerInterval: Date()...state.end, countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        } else {
            Text(words.t("Vėluoja", "Overdue", "Опаздывает")).foregroundStyle(LivePalette.accent)
        }
    }
}

struct JobLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: JobActivityAttributes.self) { context in
            let words = Words(language: context.attributes.language)
            let state = context.state
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Image(systemName: state.status == "ready" ? "checkmark.seal.fill" : "car.side.fill")
                        .foregroundStyle(state.status == "ready" ? LivePalette.success : LivePalette.accent)
                    Text(context.attributes.vehicle)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    TimeLeft(state: state, words: words)
                        .font(.headline)
                        .frame(maxWidth: 90, alignment: .trailing)
                }
                Text(context.attributes.service)
                    .font(.subheadline)
                    .foregroundStyle(LivePalette.secondary)
                    .lineLimit(1)
                LiveProgress(state: state)
                HStack {
                    Text(state.status == "ready"
                        ? words.t("Visi darbai atlikti", "All steps done", "Все этапы выполнены")
                        : state.step.isEmpty ? words.t("Liko patikra", "Final check left", "Осталась проверка") : words.t("Toliau: \(state.step)", "Next: \(state.step)", "Далее: \(state.step)"))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(state.done)/\(state.total) · \(words.t("vieta", "bay", "пост")) \(context.attributes.bay)")
                        .monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(LivePalette.secondary)
            }
            .padding(16)
            .foregroundStyle(.white)
            .activityBackgroundTint(LivePalette.background)
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let words = Words(language: context.attributes.language)
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text("\(state.done)/\(state.total)").monospacedDigit()
                    } icon: {
                        Image(systemName: "car.side.fill").foregroundStyle(LivePalette.accent)
                    }
                    .font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimeLeft(state: state, words: words)
                        .font(.headline)
                        .frame(maxWidth: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.vehicle)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        LiveProgress(state: state)
                        Text(state.status == "ready"
                            ? words.t("Paruošta atiduoti", "Ready for collection", "Готово к выдаче")
                            : state.step.isEmpty ? context.attributes.service : words.t("Toliau: \(state.step)", "Next: \(state.step)", "Далее: \(state.step)"))
                            .font(.caption)
                            .foregroundStyle(LivePalette.secondary)
                            .lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: state.status == "ready" ? "checkmark.seal.fill" : "car.side.fill")
                    .foregroundStyle(state.status == "ready" ? LivePalette.success : LivePalette.accent)
            } compactTrailing: {
                Text("\(state.done)/\(state.total)")
                    .monospacedDigit()
                    .font(.caption.weight(.semibold))
            } minimal: {
                Image(systemName: state.status == "ready" ? "checkmark.seal.fill" : "car.side.fill")
                    .foregroundStyle(state.status == "ready" ? LivePalette.success : LivePalette.accent)
            }
            .keylineTint(LivePalette.accent)
        }
    }
}
