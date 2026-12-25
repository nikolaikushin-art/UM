import SwiftUI

/// The owner's morning numbers: revenue today / this week / this month against
/// the same stretch of the previous period, a 30-day trend, the masters'
/// output and how many clients come back. Same rules as web lib/pulse.ts.
struct OwnerPulse {
    struct Figure {
        var revenue = 0
        var previous = 0
        var orders = 0
        var change: Int? { previous > 0 ? Int((Double(revenue - previous) / Double(previous) * 100).rounded()) : nil }
    }

    var today = Figure()
    var week = Figure()
    var month = Figure()
    var averageCheck = 0
    var trend: [Int] = []
    struct Master: Identifiable {
        let name: String
        let revenue: Int
        let orders: Int
        var id: String { name }
    }

    var masters: [Master] = []
    var returning = 0.0
    var pipeline = 0

    private static func doneAt(_ job: Job) -> Date? { job.status == .done ? (job.completedAt ?? job.end) : nil }
    private static func total(_ job: Job) -> Int { max(job.price - job.discount, 0) }

    private static func revenue(_ jobs: [Job], from: Date, to: Date) -> (Int, Int) {
        var revenue = 0, orders = 0
        for job in jobs {
            if let at = doneAt(job), at >= from, at <= to {
                revenue += total(job); orders += 1
            }
        }
        return (revenue, orders)
    }

    private static func figure(_ jobs: [Job], from: Date, now: Date, previousFrom: Date) -> Figure {
        let current = revenue(jobs, from: from, to: now)
        let before = revenue(jobs, from: previousFrom, to: previousFrom.addingTimeInterval(now.timeIntervalSince(from)))
        return Figure(revenue: current.0, previous: before.0, orders: current.1)
    }

    init() {}

    init(jobs: [Job], now: Date = Date(), calendar: Calendar = .current) {
        var calendar = calendar
        calendar.firstWeekday = 2
        let today = calendar.startOfDay(for: now)
        let week = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? today
        let month = calendar.dateInterval(of: .month, for: now)?.start ?? today
        let previousMonth = calendar.date(byAdding: .month, value: -1, to: month) ?? month

        self.today = Self.figure(jobs, from: today, now: now, previousFrom: today.addingTimeInterval(-7 * 86_400))
        self.week = Self.figure(jobs, from: week, now: now, previousFrom: week.addingTimeInterval(-7 * 86_400))
        self.month = Self.figure(jobs, from: month, now: now, previousFrom: previousMonth)

        let monthDone = jobs.filter { job in Self.doneAt(job).map { $0 >= month && $0 <= now } ?? false }
        averageCheck = monthDone.isEmpty ? 0 : Int((Double(monthDone.reduce(0) { $0 + Self.total($1) }) / Double(monthDone.count)).rounded())

        trend = (0..<30).map { index in
            let day = calendar.date(byAdding: .day, value: index - 29, to: today) ?? today
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            // Today only up to now, like the "today" figure.
            return Self.revenue(jobs, from: day, to: index == 29 ? now : next.addingTimeInterval(-0.001)).0
        }

        var byMaster: [String: (Int, Int)] = [:]
        for job in monthDone {
            let name = job.assignedTo.trimmingCharacters(in: .whitespaces).isEmpty ? "—" : job.assignedTo
            let entry = byMaster[name] ?? (0, 0)
            byMaster[name] = (entry.0 + Self.total(job), entry.1 + 1)
        }
        masters = byMaster.map { Master(name: $0.key, revenue: $0.value.0, orders: $0.value.1) }.sorted { $0.revenue > $1.revenue }

        let key: (Job) -> String = { job in job.clientID?.uuidString ?? String(job.customerPhone.filter(\.isNumber).suffix(8)) }
        let monthClients = Set(monthDone.map(key))
        let earlier = Set(jobs.filter { job in Self.doneAt(job).map { $0 < month } ?? false }.map(key))
        returning = monthClients.isEmpty ? 0 : Double(monthClients.intersection(earlier).count) / Double(monthClients.count)

        let monthEnd = calendar.date(byAdding: .month, value: 1, to: month) ?? now
        pipeline = jobs.filter { $0.status != .done && $0.start >= now && $0.start < monthEnd }.reduce(0) { $0 + Self.total($1) }
    }
}

/// Reports → the owner's pulse.
struct OwnerPulseCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let pulse = OwnerPulse(jobs: store.jobs)
        let peak = max(pulse.trend.max() ?? 1, 1)
        let topMaster = max(pulse.masters.first?.revenue ?? 1, 1)
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Savininko pulsas", "Owner's pulse", "Пульс владельца"))
            Text(L10n.t(
                "Atiduotų užsakymų suma (po nuolaidų). % — palyginimas su tuo pačiu ankstesnio periodo laiku.",
                "Value of handed-over orders (after discounts). % — against the same stretch of the previous period.",
                "Сумма выданных заказов (после скидок). % — сравнение с тем же отрезком прошлого периода."
            ))
            .font(.app(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { figures(pulse) }
                VStack(spacing: 8) { figures(pulse) }
            }
            HStack {
                StatBlock(caption: L10n.t("Vidutinis čekis", "Average check", "Средний чек"), value: Formatters.money(pulse.averageCheck))
                StatBlock(caption: L10n.t("Grįžtantys", "Returning", "Постоянные"), value: "\(Int((pulse.returning * 100).rounded()))%")
                StatBlock(caption: L10n.t("Užsakyta", "Booked", "Записано"), value: Formatters.money(pulse.pipeline))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Pajamos per 30 dienų", "Revenue, last 30 days", "Выручка за 30 дней"))
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(Array(pulse.trend.enumerated()), id: \.offset) { index, value in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(index == pulse.trend.count - 1 ? Theme.accent : value > 0 ? Theme.textSecondary.opacity(0.5) : Theme.surfaceElevated)
                            .frame(height: max(4, CGFloat(value) / CGFloat(peak) * 84))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 84, alignment: .bottom)
                .accessibilityElement()
                .accessibilityLabel(L10n.t("Pajamų grafikas", "Revenue chart", "График выручки"))
            }
            if !pulse.masters.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("Meistrai šį mėnesį", "Masters this month", "Мастера в этом месяце"))
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                    ForEach(Array(pulse.masters.prefix(6))) { master in
                        HStack(spacing: 10) {
                            Text(master.name)
                                .font(.app(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .frame(width: 96, alignment: .leading)
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Theme.surfaceElevated)
                                    Capsule().fill(Theme.accent).frame(width: proxy.size.width * CGFloat(master.revenue) / CGFloat(topMaster))
                                }
                            }
                            .frame(height: 8)
                            Text(Formatters.money(master.revenue))
                                .font(.app(size: 13).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    @ViewBuilder
    private func figures(_ pulse: OwnerPulse) -> some View {
        figure(L10n.t("Šiandien", "Today", "Сегодня"), pulse.today)
        figure(L10n.t("Ši savaitė", "This week", "Эта неделя"), pulse.week)
        figure(L10n.t("Šis mėnuo", "This month", "Этот месяц"), pulse.month)
    }

    private func figure(_ label: String, _ value: OwnerPulse.Figure) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.app(size: 12))
                .foregroundStyle(Theme.textSecondary)
            Text(Formatters.money(value.revenue))
                .font(.app(size: 20, weight: .bold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let change = value.change {
                Label("\(change >= 0 ? "+" : "")\(change)%", systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(change >= 0 ? Theme.success : Theme.accent)
            } else {
                Text(L10n.t("\(value.orders) užs.", "\(value.orders) orders", "\(value.orders) зак."))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
    }
}
