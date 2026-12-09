import SwiftUI

/// Box schedule content: day strip, one column per bay, job blocks positioned
/// by their real time window. Presented inside the Orders section — it owns no
/// navigation chrome of its own.
struct ScheduleContentView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var selectedDate: Date = Date()

    private let bays: [Int] = [1, 2, 3]
    private let startHour: Int = 9
    private let endHour: Int = 19
    private let hourHeight: CGFloat = 68
    private let compactColumnWidth: CGFloat = 150

    private var days: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (-1...4).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    private var dayJobs: [Job] { store.jobs(on: selectedDate) }

    var body: some View {
        VStack(spacing: 0) {
            dayStrip
            Divider().background(Theme.divider)

            if dayJobs.isEmpty {
                EmptyStateView(
                    systemImage: "calendar.badge.exclamationmark",
                    title: L10n.t("Rezervacijų nėra", "No bookings", "Нет записей"),
                    message: L10n.t("Pasirinktą dieną boksai laisvi.", "The bays are free on the selected day.", "На выбранный день боксы свободны.")
                )
                Spacer()
            } else {
                timeline
            }

            legend
        }
    }

    // MARK: - Day strip

    private var dayStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L10n.t("Boksų grafikas", "Bay schedule", "График по боксам"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    AccentRule(width: 34)
                }
                Spacer()
                Text(Formatters.longDate(selectedDate))
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, Theme.gutter)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(days, id: \.self) { day in
                        let isSelected = Calendar.current.isDate(day, inSameDayAs: selectedDate)
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                selectedDate = day
                            }
                            UISelectionFeedbackGenerator().selectionChanged()
                        } label: {
                            VStack(spacing: 2) {
                                Text(Formatters.shortWeekday(day))
                                    .font(.system(size: 12, weight: .medium))
                                Text(dayNumber(day))
                                    .font(.system(size: 15, weight: .bold))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(isSelected ? .white : Theme.textSecondary)
                            .frame(width: 62, height: 54)
                            .background(isSelected ? Theme.accent : Theme.surface, in: .rect(cornerRadius: 14))
                            .overlay {
                                if !isSelected {
                                    RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(Theme.divider, lineWidth: 1)
                                }
                            }
                        }
                        .buttonStyle(.pressable)
                    }
                }
            }
            .contentMargins(.horizontal, Theme.gutter)
        }
        .padding(.vertical, 10)
    }

    private func dayNumber(_ date: Date) -> String {
        "\(Calendar.current.component(.day, from: date))"
    }

    // MARK: - Timeline grid

    private var timeline: some View {
        ScrollView(.vertical, showsIndicators: false) {
            if isWideLayout {
                // Tablet: every bay fits on screen, so the columns share the width.
                GeometryReader { proxy in
                    let available = proxy.size.width - gutterWidth - Theme.gutter * 2
                    let width = max((available - CGFloat(bays.count - 1) * 10) / CGFloat(bays.count), 180)

                    HStack(alignment: .top, spacing: 0) {
                        hourGutter
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(bays, id: \.self) { bay in
                                bayColumn(bay, width: width)
                            }
                        }
                        .padding(.trailing, Theme.gutter)
                    }
                }
                .frame(height: timelineHeight)
                .padding(.top, 10)
                .padding(.bottom, 16)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    hourGutter

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(bays, id: \.self) { bay in
                                bayColumn(bay, width: compactColumnWidth)
                            }
                        }
                        .padding(.trailing, Theme.gutter)
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 16)
            }
        }
    }

    private var gutterWidth: CGFloat { 52 }

    private var timelineHeight: CGFloat {
        CGFloat(endHour - startHour + 1) * hourHeight + 44
    }

    private var hourGutter: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Color.clear.frame(height: 44)
            ForEach(startHour...endHour, id: \.self) { hour in
                Text(String(format: "%02d:00", hour))
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textTertiary)
                    .frame(height: hourHeight, alignment: .top)
            }
        }
        .frame(width: gutterWidth - 6)
        .padding(.trailing, 6)
    }

    private func bayColumn(_ bay: Int, width: CGFloat) -> some View {
        let jobs = dayJobs.filter { $0.bay == bay }
        let master = jobs.first?.assignedTo ?? L10n.t("Laisva", "Free", "Свободно")

        return VStack(spacing: 0) {
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "car.side")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                    Text(L10n.t("Boksas \(bay)", "Bay \(bay)", "Бокс \(bay)"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                }
                Text(master)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
            .frame(width: width, height: 44)

            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(startHour...endHour, id: \.self) { hour in
                        VStack(spacing: 0) {
                            Rectangle()
                                .fill(Theme.divider.opacity(0.55))
                                .frame(height: 1)
                            Spacer(minLength: 0)
                        }
                        .frame(height: hourHeight)
                    }
                }

                ForEach(jobs) { job in
                    Button {
                        router.push(.job(job.id))
                    } label: {
                        scheduleBlock(job, width: width)
                    }
                    .buttonStyle(.pressable)
                    .offset(y: offset(for: job.start))
                }
            }
            .frame(width: width, height: CGFloat(endHour - startHour + 1) * hourHeight, alignment: .topLeading)
            .background(Theme.surface.opacity(0.35), in: .rect(cornerRadius: 12))
        }
    }

    private func scheduleBlock(_ job: Job, width: CGFloat) -> some View {
        let height = max(blockHeight(job), 56)
        let hasRoomForService = height >= 86 && width >= 180

        return VStack(alignment: .leading, spacing: 3) {
            Text(job.vehicle)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Text(job.customerName)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Text(job.timeRangeText)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
            if hasRoomForService {
                Text(job.service)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Circle()
                    .fill(job.status.tint)
                    .frame(width: 7, height: 7)
                Text(job.status.title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(9)
        .frame(width: width - 10, height: height, alignment: .topLeading)
        .background(blockBackground(job), in: .rect(cornerRadius: 11))
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(job.status.tint)
                .frame(width: 3)
                .clipShape(.rect(cornerRadius: 2))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(job.status.tint.opacity(0.35), lineWidth: 1)
        }
        .padding(.leading, 5)
    }

    private func blockBackground(_ job: Job) -> Color {
        switch job.status {
        case .inProgress: return Theme.accent.opacity(0.22)
        case .checkedIn: return Theme.warning.opacity(0.2)
        case .ready, .done: return Theme.success.opacity(0.18)
        default: return Theme.surfaceElevated
        }
    }

    private func offset(for date: Date) -> CGFloat {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let hoursFromStart = CGFloat(hour - startHour) + CGFloat(minute) / 60
        return max(0, hoursFromStart * hourHeight)
    }

    private func blockHeight(_ job: Job) -> CGFloat {
        let seconds = job.end.timeIntervalSince(job.start)
        return CGFloat(seconds / 3600) * hourHeight - 6
    }

    // MARK: - Legend

    private var legend: some View {
        HStack(spacing: 18) {
            legendItem(color: Theme.success, title: L10n.t("Užregistruotas", "Booked", "Записан"))
            legendItem(color: Theme.warning, title: L10n.t("Priimtas", "Checked in", "Принят"))
            legendItem(color: Theme.accent, title: L10n.t("Vykdoma", "In progress", "В работе"))
            legendItem(color: Theme.success, title: L10n.t("Atiduotas", "Handed over", "Выдан"))
            Spacer()
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 12)
        .background(Theme.canvas)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.divider).frame(height: 1)
        }
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
