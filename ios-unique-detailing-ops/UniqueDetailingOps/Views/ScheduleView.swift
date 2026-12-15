import SwiftUI

/// Box schedule content: day strip, one column per bay, job blocks positioned
/// by their real time window. Presented inside the Orders section — it owns no
/// navigation chrome of its own.
struct ScheduleContentView: View {
    @Environment(AppStore.self) private var store
    @Environment(TabRouter.self) private var router
    @Environment(\.isWideLayout) private var isWideLayout

    @State private var selectedDate: Date = Date()
    @State private var mode: CalendarMode = .day
    @State private var editing: Job?
    @State private var masterFilter = ""
    @State private var statusFilter: JobStatus?
    @State private var zoneFilter = ""

    /// Columns from Studio → Zones and bays: bookable bays zone by zone, plus a
    /// deactivated bay only on a day it still holds a booking.
    private var bays: [BayOption] {
        Zones.calendarBays(zones: store.zones, bays: store.bays, jobs: dayJobs)
            .filter { option in
                (zoneFilter.isEmpty || option.zoneId == zoneFilter)
                    && (option.bookable || dayJobs.contains { Zones.jobBayID($0) == option.id })
            }
    }

    private func zoneOf(_ job: Job) -> String { store.bays.first { $0.id == Zones.jobBayID(job) }?.zoneId ?? "" }
    private let startHour: Int = 8
    private let endHour: Int = 20
    private let hourHeight: CGFloat = 68
    private let compactColumnWidth: CGFloat = 150

    /// The Monday-to-Sunday week around the selected day.
    private var days: [Date] { CalendarLogic.days(from: CalendarLogic.startOfWeek(selectedDate), count: 7) }

    private var filteredJobs: [Job] {
        store.jobs.filter {
            (masterFilter.isEmpty || $0.assignedTo == masterFilter) && (statusFilter == nil || $0.status == statusFilter)
                && (zoneFilter.isEmpty || zoneOf($0) == zoneFilter)
        }
    }

    private func jobs(on day: Date) -> [Job] {
        filteredJobs.filter { $0.occurs(on: day) }.sorted { $0.start < $1.start }
    }

    private var dayJobs: [Job] { jobs(on: selectedDate) }

    private var masters: [String] { Array(Set(store.staff.filter(\.isActive).map(\.fullName))).sorted() }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().background(Theme.divider)

            switch mode {
            case .day:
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
            case .week:
                dayList(days)
            case .agenda:
                dayList(CalendarLogic.days(from: selectedDate, count: 14))
            case .month:
                monthGrid
            }

            // Week and list rows already name their status; the colour key is
            // only needed where colour is all there is (day timeline, month dots).
            if mode == .day || mode == .month {
                legend
            }
        }
        .sheet(item: $editing) { job in
            BookingEditSheet(job: job)
        }
    }

    // MARK: - Header: navigation, views, filters

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                navButton("chevron.left", label: L10n.t("Ankstesnis", "Previous", "Назад")) { shift(-1) }
                Button {
                    withAnimation { selectedDate = Date() }
                } label: {
                    // Never wraps ("Сегод-ня"): the date picker gives way instead.
                    Text(L10n.t("Šiandien", "Today", "Сегодня"))
                        .lineLimit(1)
                        .fixedSize()
                }
                .font(.app(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(Theme.surface, in: .rect(cornerRadius: 10))
                .buttonStyle(.pressable)
                navButton("chevron.right", label: L10n.t("Kitas", "Next", "Вперёд")) { shift(1) }
                Spacer(minLength: 4)
                DatePicker("", selection: $selectedDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .minimumScaleFactor(0.8)
                filterMenu
            }
            .padding(.horizontal, Theme.gutter)

            Text(periodTitle)
                .font(.app(size: 17, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, Theme.gutter)

            Picker("", selection: $mode) {
                ForEach(CalendarMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("calendar.mode")
            .padding(.horizontal, Theme.gutter)

            if mode == .day { dayStrip }
        }
        .padding(.vertical, 10)
    }

    private func navButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.app(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 36, height: 36)
                .background(Theme.surface, in: .rect(cornerRadius: 10))
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(label)
    }

    private var filterMenu: some View {
        Menu {
            Picker(L10n.t("Meistras", "Master", "Мастер"), selection: $masterFilter) {
                Text(L10n.t("Visi meistrai", "All masters", "Все мастера")).tag("")
                ForEach(masters, id: \.self) { Text($0).tag($0) }
            }
            Picker(L10n.t("Zona", "Zone", "Зона"), selection: $zoneFilter) {
                Text(L10n.t("Visos zonos", "All zones", "Все зоны")).tag("")
                ForEach(Zones.activeZones(store.zones)) { Text($0.name).tag($0.id) }
            }
            Picker(L10n.t("Būsena", "Status", "Статус"), selection: $statusFilter) {
                Text(L10n.t("Visos būsenos", "All statuses", "Все статусы")).tag(JobStatus?.none)
                ForEach(JobStatus.allCases) { Text($0.title).tag(JobStatus?.some($0)) }
            }
            if !masterFilter.isEmpty || statusFilter != nil || !zoneFilter.isEmpty {
                Button(L10n.t("Išvalyti filtrus", "Clear filters", "Сбросить фильтры"), role: .destructive) {
                    masterFilter = ""
                    statusFilter = nil
                    zoneFilter = ""
                }
            }
        } label: {
            Image(systemName: masterFilter.isEmpty && statusFilter == nil && zoneFilter.isEmpty
                  ? "line.3.horizontal.decrease.circle"
                  : "line.3.horizontal.decrease.circle.fill")
                .font(.app(size: 22))
                .foregroundStyle(masterFilter.isEmpty && statusFilter == nil && zoneFilter.isEmpty ? Theme.textPrimary : Theme.accent)
                .frame(width: 36, height: 36)
        }
        .accessibilityLabel(L10n.t("Filtrai", "Filters", "Фильтры"))
    }

    private func shift(_ direction: Int) {
        let calendar = Calendar.current
        let next: Date?
        switch mode {
        case .day: next = calendar.date(byAdding: .day, value: direction, to: selectedDate)
        case .week: next = calendar.date(byAdding: .day, value: 7 * direction, to: selectedDate)
        case .agenda: next = calendar.date(byAdding: .day, value: 14 * direction, to: selectedDate)
        case .month: next = calendar.date(byAdding: .month, value: direction, to: selectedDate)
        }
        if let next { withAnimation { selectedDate = next } }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private var periodTitle: String {
        switch mode {
        case .day:
            return "\(Formatters.weekdayName(selectedDate)), \(Formatters.longDate(selectedDate))"
        case .week:
            return "\(Formatters.longDate(days.first ?? selectedDate)) – \(Formatters.longDate(days.last ?? selectedDate))"
        case .agenda:
            let range = CalendarLogic.days(from: selectedDate, count: 14)
            return "\(Formatters.longDate(range.first ?? selectedDate)) – \(Formatters.longDate(range.last ?? selectedDate))"
        case .month:
            let formatter = DateFormatter()
            formatter.locale = L10n.locale
            formatter.setLocalizedDateFormatFromTemplate("LLLLyyyy")
            return formatter.string(from: selectedDate).capitalized(with: L10n.locale)
        }
    }

    // MARK: - Week and agenda: days with their bookings

    private func dayList(_ range: [Date]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(range, id: \.self) { day in
                    let items = jobs(on: day)
                    if mode == .week || !items.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Button {
                                selectedDate = day
                                mode = .day
                            } label: {
                                HStack {
                                    Text("\(Formatters.weekdayName(day)), \(Formatters.longDate(day))")
                                        .font(.app(size: 14, weight: .bold))
                                        .foregroundStyle(Calendar.current.isDateInToday(day) ? Theme.accent : Theme.textPrimary)
                                    Spacer()
                                    Text(items.isEmpty ? L10n.t("laisva", "free", "свободно") : String(format: "%d · %.1f h", items.count, CalendarLogic.hours(items)))
                                        .font(.app(size: 12))
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                            .buttonStyle(.plain)
                            ForEach(items) { job in
                                Button { router.push(.job(job.id)) } label: { CalendarJobRow(job: job) }
                                    .buttonStyle(.plain)
                                    .contextMenu { jobMenu(job) }
                            }
                        }
                        .padding(12)
                        .background(Theme.surface, in: .rect(cornerRadius: 14))
                    }
                }
                if mode == .agenda && range.allSatisfy({ jobs(on: $0).isEmpty }) {
                    EmptyStateView(
                        systemImage: "calendar",
                        title: L10n.t("Rezervacijų nėra", "No bookings", "Нет записей"),
                        message: L10n.t("Per šias dvi savaites rezervacijų nėra.", "No bookings in these two weeks.", "За эти две недели записей нет.")
                    )
                }
            }
            .padding(Theme.gutter)
        }
        .senisClearance()
    }

    // MARK: - Month

    private var monthGrid: some View {
        let grid = CalendarLogic.monthGrid(selectedDate)
        let month = Calendar.current.component(.month, from: selectedDate)
        return ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(grid.prefix(7), id: \.self) { day in
                    Text(Formatters.shortWeekday(day))
                        .font(.app(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                ForEach(grid, id: \.self) { day in
                    let items = jobs(on: day)
                    let inMonth = Calendar.current.component(.month, from: day) == month
                    Button {
                        selectedDate = day
                        mode = .day
                    } label: {
                        VStack(spacing: 4) {
                            Text(dayNumber(day))
                                .font(.app(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Calendar.current.isDateInToday(day) ? .white : Theme.textPrimary)
                                .frame(width: 28, height: 28)
                                .background(Calendar.current.isDateInToday(day) ? Theme.accent : .clear, in: Circle())
                            HStack(spacing: 2) {
                                ForEach(items.prefix(3)) { job in
                                    Circle().fill(job.status.tint).frame(width: 5, height: 5)
                                }
                            }
                            .frame(height: 6)
                            Text(items.isEmpty ? " " : "\(items.count)")
                                .font(.app(size: 10, weight: .medium))
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(Theme.surface.opacity(inMonth ? 1 : 0.35), in: .rect(cornerRadius: 10))
                        .opacity(inMonth ? 1 : 0.5)
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(Theme.gutter)
        }
    }

    @ViewBuilder
    private func jobMenu(_ job: Job) -> some View {
        Button {
            router.push(.job(job.id))
        } label: {
            Label(L10n.t("Atidaryti užsakymą", "Open order", "Открыть заказ"), systemImage: "doc.text")
        }
        if store.can(.ordersCreate) {
            Button {
                editing = job
            } label: {
                Label(L10n.t("Keisti laiką, boksą, meistrą", "Change time, bay, master", "Изменить время, бокс, мастера"), systemImage: "calendar.badge.clock")
            }
        }
    }

    // MARK: - Day strip

    private var dayStrip: some View {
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
                                    .font(.app(size: 12, weight: .medium))
                                Text(dayNumber(day))
                                    .font(.app(size: 15, weight: .bold))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(isSelected ? .white : Theme.textSecondary)
                            .frame(width: 46, height: 50)
                            .background(isSelected ? Theme.accent : Theme.surface, in: .rect(cornerRadius: 12))
                            .overlay {
                                if !isSelected {
                                    RoundedRectangle(cornerRadius: 12)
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

    private func dayNumber(_ date: Date) -> String {
        "\(Calendar.current.component(.day, from: date))"
    }

    // MARK: - Timeline grid

    private var timeline: some View {
        ScrollView(.vertical, showsIndicators: false) {
            if isWideLayout && bays.count <= 4 {
                // Tablet: every bay fits on screen, so the columns share the width.
                GeometryReader { proxy in
                    let available = proxy.size.width - gutterWidth - Theme.gutter * 2
                    let width = max((available - CGFloat(bays.count - 1) * 10) / CGFloat(bays.count), 180)

                    HStack(alignment: .top, spacing: 0) {
                        hourGutter
                        HStack(alignment: .top, spacing: 10) {
                            ForEach(bays) { bay in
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
                            ForEach(bays) { bay in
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
                    .font(.app(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textTertiary)
                    .frame(height: hourHeight, alignment: .top)
            }
        }
        .frame(width: gutterWidth - 6)
        .padding(.trailing, 6)
    }

    private func bayColumn(_ bay: BayOption, width: CGFloat) -> some View {
        let jobs = dayJobs.filter { Zones.jobBayID($0) == bay.id }
        let master = jobs.first?.assignedTo ?? L10n.t("Laisva", "Free", "Свободно")

        return VStack(spacing: 0) {
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "car.side")
                        .font(.app(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                    Text(bay.bayName)
                        .font(.app(size: 15, weight: .bold))
                        .foregroundStyle(bay.bookable ? Theme.textPrimary : Theme.textTertiary)
                        .lineLimit(1)
                }
                // Zone above every column (Zona → Boksas), then who works there.
                Text(bay.zoneName.isEmpty ? master : "\(bay.zoneName) · \(master)")
                    .font(.app(size: 11))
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
                    .contextMenu { jobMenu(job) }
                    .offset(y: offset(for: visibleStart(job)))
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
                .font(.app(size: 13, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
            Text(job.customerName)
                .font(.app(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Text(job.timeRangeText)
                .font(.app(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
            if hasRoomForService {
                Text(job.service)
                    .font(.app(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                Circle()
                    .fill(job.status.tint)
                    .frame(width: 7, height: 7)
                Text(job.status.title)
                    .font(.app(size: 10, weight: .semibold))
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

    /// The part of a booking that falls inside this day's grid: a 48-hour wrap
    /// fills the whole grid on its middle day instead of running off the page.
    private func dayWindow() -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: selectedDate)
        let start = calendar.date(byAdding: .hour, value: startHour, to: day) ?? day
        let end = calendar.date(byAdding: .hour, value: endHour + 1, to: day) ?? day
        return (start, end)
    }

    private func visibleStart(_ job: Job) -> Date {
        max(job.start, dayWindow().start)
    }

    private func blockHeight(_ job: Job) -> CGFloat {
        let window = dayWindow()
        let start = max(job.start, window.start)
        let end = min(job.end, window.end)
        let seconds = max(end.timeIntervalSince(start), 0)
        return CGFloat(seconds / 3600) * hourHeight - 6
    }

    // MARK: - Legend

    private var legend: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                ForEach(JobStatus.allCases) { status in
                    legendItem(color: status.tint, title: status.title)
                }
            }
            .padding(.leading, Theme.gutter)
            .padding(.trailing, Theme.gutter)
        }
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
                .font(.app(size: 12))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
