import SwiftUI

/// Calendar views over the same `store.jobs` — a change in one shows in all.
enum CalendarMode: String, CaseIterable, Identifiable {
    case day, week, month, agenda
    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: L10n.t("Diena", "Day", "День")
        case .week: L10n.t("Savaitė", "Week", "Неделя")
        case .month: L10n.t("Mėnuo", "Month", "Месяц")
        case .agenda: L10n.t("Sąrašas", "Agenda", "Список")
        }
    }
}

/// Bay and master clash checks shared by the calendar and booking forms.
enum CalendarLogic {
    static func overlaps(_ aStart: Date, _ aEnd: Date, _ bStart: Date, _ bEnd: Date) -> Bool {
        aStart < bEnd && bStart < aEnd
    }

    /// Clashes go by bay id: "Boksas 1" in two zones are two different bays.
    static func bayConflicts(_ jobs: [Job], bay: String, start: Date, end: Date, excluding id: UUID? = nil) -> [Job] {
        Zones.bayConflicts(jobs, bayID: bay, start: start, end: end, excluding: id)
    }

    static func staffConflicts(_ jobs: [Job], master: String, start: Date, end: Date, excluding id: UUID? = nil) -> [Job] {
        guard !master.isEmpty else { return [] }
        return jobs.filter { $0.id != id && $0.assignedTo == master && $0.status != .done && overlaps(start, end, $0.start, $0.end) }
    }

    static func startOfWeek(_ date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2 // Monday, as in Lithuania
        return calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? Calendar.current.startOfDay(for: date)
    }

    static func days(from start: Date, count: Int) -> [Date] {
        (0..<count).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: start)) }
    }

    /// 6×7 grid starting on the Monday before the 1st of the month.
    static func monthGrid(_ date: Date) -> [Date] {
        let calendar = Calendar.current
        let first = calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date
        return days(from: startOfWeek(first), count: 42)
    }

    static func hours(_ jobs: [Job]) -> Double {
        jobs.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) / 3600 }
    }
}

/// Edit, reschedule or cancel a booking, with clash checks before saving.
struct BookingEditSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let job: Job

    @State private var start: Date
    @State private var hours: Double
    @State private var bay: String
    @State private var master: String
    @State private var status: JobStatus
    @State private var notes: String
    @State private var confirmCancel = false
    @State private var cancelBlocked = false

    init(job: Job) {
        self.job = job
        _start = State(initialValue: job.start)
        _hours = State(initialValue: max(0.5, (job.end.timeIntervalSince(job.start) / 3600 * 2).rounded() / 2))
        _bay = State(initialValue: Zones.jobBayID(job))
        _master = State(initialValue: job.assignedTo)
        _status = State(initialValue: job.status)
        _notes = State(initialValue: job.notes)
    }

    private var end: Date { start.addingTimeInterval(hours * 3600) }
    private var bayClash: [Job] { CalendarLogic.bayConflicts(store.jobs, bay: bay, start: start, end: end, excluding: job.id) }
    private var masterClash: [Job] { CalendarLogic.staffConflicts(store.jobs, master: master, start: start, end: end, excluding: job.id) }
    private var masters: [String] {
        var names = store.staff.filter(\.isActive).map(\.fullName)
        if !job.assignedTo.isEmpty, !names.contains(job.assignedTo) { names.insert(job.assignedTo, at: 0) }
        return names
    }
    /// Bookable bays, plus this booking's own bay even if it was deactivated since.
    private var bays: [BayOption] {
        Zones.calendarBays(zones: store.zones, bays: store.bays, jobs: [job]).filter { $0.bookable || $0.id == Zones.jobBayID(job) }
    }
    private var bayOption: BayOption? { bays.first { $0.id == bay } }
    private var whereText: String { bayOption?.label ?? store.placeLabel(job) }
    private var canCancel: Bool { (job.status == .scheduled || job.status == .checkedIn) && store.can(.ordersDelete) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("\(job.service) · \(job.customerName)")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textSecondary)
                }
                Section(L10n.t("Laikas", "Time", "Время")) {
                    DatePicker(L10n.t("Pradžia", "Start", "Начало"), selection: $start, displayedComponents: [.date, .hourAndMinute])
                    // Klijavimas runs 6–72 h; other zones keep up to 24 h here so
                    // an existing long booking can still be moved.
                    Stepper(
                        value: $hours,
                        in: bayOption?.zoneId == Zones.wrap ? Zones.durationRange(zoneID: Zones.wrap) : 0.5...24,
                        step: bayOption?.zoneId == Zones.wrap ? 1 : 0.5
                    ) {
                        Text(L10n.t("Trukmė: \(hoursText)", "Duration: \(hoursText)", "Длительность: \(hoursText)"))
                    }
                    .onChange(of: bay) { _, _ in
                        if bayOption?.zoneId == Zones.wrap {
                            hours = Zones.clampDuration(hours, zoneID: Zones.wrap)
                        }
                    }
                }
                if cancelBlocked {
                    Section {
                        Text(L10n.t("Rezervacija turi mokėjimą — pirmiausia jį grąžinkite.", "The booking has a payment — refund it first.", "У записи есть оплата — сначала оформите возврат."))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.accent)
                    }
                }
                Section(L10n.t("Priskyrimas", "Assignment", "Назначение")) {
                    ZoneBayPicker(options: bays, selection: $bay)
                    Picker(L10n.t("Meistras", "Master", "Мастер"), selection: $master) {
                        Text(L10n.t("Nepriskirta", "Unassigned", "Не назначен")).tag("")
                        ForEach(masters, id: \.self) { Text($0).tag($0) }
                    }
                    Picker(L10n.t("Būsena", "Status", "Статус"), selection: $status) {
                        // "Ready" and "handed over" come from the order's own flow.
                        ForEach(Rules.directStatuses.contains(job.status) ? Rules.directStatuses : [job.status]) { Text($0.title).tag($0) }
                    }
                }
                Section(L10n.t("Vidinės pastabos", "Internal notes", "Внутренние заметки")) {
                    TextField(L10n.t("Pastabos", "Notes", "Заметки"), text: $notes, axis: .vertical)
                        .lineLimit(2...6)
                }
                if !bayClash.isEmpty || !masterClash.isEmpty {
                    Section {
                        if let clash = bayClash.first {
                            Label(
                                L10n.t("\(whereText) užimtas: \(clash.vehicle) \(clash.timeRangeText)", "\(whereText) is taken: \(clash.vehicle) \(clash.timeRangeText)", "\(whereText) занят: \(clash.vehicle) \(clash.timeRangeText)"),
                                systemImage: "exclamationmark.triangle.fill"
                            )
                            .foregroundStyle(Theme.accent)
                        }
                        if let clash = masterClash.first {
                            Label(
                                L10n.t("\(master) tuo metu dirba su \(clash.vehicle)", "\(master) is busy with \(clash.vehicle)", "\(master) занят: \(clash.vehicle)"),
                                systemImage: "person.fill.questionmark"
                            )
                            .foregroundStyle(Theme.warning)
                        }
                    }
                }
                if canCancel {
                    Section {
                        Button(L10n.t("Atšaukti rezervaciją", "Cancel booking", "Отменить запись"), role: .destructive) {
                            confirmCancel = true
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas)
            .navigationTitle(job.plate.isEmpty ? job.vehicle : "\(job.vehicle) · \(job.plate)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.t("Išsaugoti", "Save", "Сохранить")) { save() }
                        .disabled(!bayClash.isEmpty)
                }
            }
            .confirmationDialog(
                L10n.t("Atšaukti šią rezervaciją?", "Cancel this booking?", "Отменить эту запись?"),
                isPresented: $confirmCancel,
                titleVisibility: .visible
            ) {
                Button(L10n.t("Taip, atšaukti", "Yes, cancel", "Да, отменить"), role: .destructive) {
                    // A booking with a deposit is refunded first; the store refuses otherwise.
                    if store.deleteJob(id: job.id) == nil { dismiss() } else { cancelBlocked = true }
                }
            } message: {
                Text(L10n.t("Ji bus pašalinta iš grafiko visuose įrenginiuose.", "It will be removed from the schedule on every device.", "Она исчезнет из графика на всех устройствах."))
            }
        }
    }

    private var hoursText: String {
        hours == hours.rounded() ? "\(Int(hours)) h" : String(format: "%.1f h", hours)
    }

    private func save() {
        guard bayClash.isEmpty else { return }
        var updated = job
        updated.start = start
        updated.end = end
        updated.bay = bayOption?.number ?? job.bay
        updated.bayId = bay
        updated.assignedTo = master
        updated.notes = notes
        store.updateJob(updated)
        if status != job.status { store.setStatus(jobID: job.id, status: status) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

/// One row in the week and agenda lists.
struct CalendarJobRow: View {
    @Environment(AppStore.self) private var store
    let job: Job

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(job.status.tint)
                .frame(width: 4, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(job.vehicle) \(job.plate)")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text("\(job.service) · \(store.placeLabel(job)) · \(job.assignedTo)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Text(job.timeRangeText)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                Text(job.status.title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(job.status.tint)
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
