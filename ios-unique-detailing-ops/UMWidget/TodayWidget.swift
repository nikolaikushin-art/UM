import SwiftUI
import WidgetKit

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// One entry now and one at every booking start / end today, so "next" moves
/// on by itself; a fresh timeline after midnight and whenever the app saves.
struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry { TodayEntry(date: Date(), snapshot: .preview) }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(TodayEntry(date: Date(), snapshot: context.isPreview ? .preview : WidgetSnapshot.load() ?? .preview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshot.load()
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now.addingTimeInterval(3_600)
        var moments = Set<Date>([now])
        for item in snapshot?.items ?? [] {
            for moment in [item.start, item.end] where moment > now && moment < midnight { moments.insert(moment) }
        }
        let entries = moments.sorted().prefix(30).map { TodayEntry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: Array(entries), policy: .after(midnight)))
    }
}

private enum Palette {
    static let canvas = Color(red: 0.04, green: 0.04, blue: 0.045)
    static let elevated = Color(red: 0.12, green: 0.12, blue: 0.14)
    static let accent = Color(red: 0.945, green: 0.051, blue: 0.263)
    static let secondary = Color(white: 0.63)
    static let success = Color(red: 0.18, green: 0.62, blue: 0.36)
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: TodayEntry

    private var words: Words { Words(language: entry.snapshot?.language ?? "lt") }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .accessoryInline: inline(snapshot)
                case .accessoryRectangular: rectangular(snapshot)
                case .accessoryCircular: circular(snapshot)
                case .systemMedium: medium(snapshot)
                default: small(snapshot)
                }
            } else {
                signedOut
            }
        }
        .containerBackground(for: .widget) { Palette.canvas }
    }

    private var signedOut: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("UNIQUE")
                .font(.system(size: 15, weight: .black))
                .foregroundStyle(.white)
            Text(words.t("Atidarykite programėlę ir prisijunkite", "Open the app and sign in", "Откройте приложение и войдите"))
                .font(.system(size: 13))
                .foregroundStyle(Palette.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func header(_ snapshot: WidgetSnapshot) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Palette.accent).frame(width: 7, height: 7)
            Text(words.t("Šiandien", "Today", "Сегодня").uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(Palette.secondary)
        }
    }

    private func nextLine(_ item: WidgetSnapshot.Item?, compact: Bool = false) -> some View {
        Group {
            if let item {
                let running = item.start <= entry.date
                VStack(alignment: .leading, spacing: 1) {
                    Text(running ? words.t("Dabar", "Now", "Сейчас") : "\(words.t("Kitas", "Next", "Далее")) \(words.time(item.start))")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(running ? Palette.success : Palette.accent)
                    Text(item.vehicle)
                        .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if !compact {
                        Text(item.service)
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.secondary)
                            .lineLimit(1)
                    }
                }
            } else {
                Text(words.t("Daugiau užsakymų nėra", "No more bookings", "Больше записей нет"))
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.secondary)
            }
        }
    }

    private func small(_ snapshot: WidgetSnapshot) -> some View {
        let fresh = snapshot.isFresh(at: entry.date)
        return VStack(alignment: .leading, spacing: 6) {
            header(snapshot)
            if fresh {
                Text(words.cars(snapshot.cars))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                if snapshot.showsMoney {
                    Text(words.money(snapshot.bookedToday))
                        .font(.system(size: 14, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 0)
            nextLine(snapshot.next(after: entry.date), compact: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func medium(_ snapshot: WidgetSnapshot) -> some View {
        let fresh = snapshot.isFresh(at: entry.date)
        let list = snapshot.upcoming(after: entry.date, limit: 3)
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                header(snapshot)
                if fresh {
                    Text(words.cars(snapshot.cars))
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    HStack(spacing: 10) {
                        Label("\(snapshot.inWork)", systemImage: "wrench.and.screwdriver.fill")
                        Label("\(snapshot.finished)", systemImage: "checkmark.circle.fill")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.secondary)
                    if snapshot.showsMoney {
                        Spacer(minLength: 0)
                        Text(words.money(snapshot.bookedToday))
                            .font(.system(size: 17, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                        Text(words.t("užsakyta šiandien", "booked today", "записано сегодня"))
                            .font(.system(size: 10))
                            .foregroundStyle(Palette.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            VStack(alignment: .leading, spacing: 7) {
                if list.isEmpty {
                    Text(words.t("Daugiau užsakymų nėra", "No more bookings", "Больше записей нет"))
                        .font(.system(size: 12))
                        .foregroundStyle(Palette.secondary)
                }
                ForEach(list, id: \.self) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text(item.start <= entry.date ? words.t("Dabar", "Now", "Сейчас") : words.time(item.start))
                            .font(.system(size: 12, weight: .bold).monospacedDigit())
                            .foregroundStyle(item.start <= entry.date ? Palette.success : Palette.accent)
                            .frame(width: 42, alignment: .leading)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(item.vehicle)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text(item.service)
                                .font(.system(size: 10))
                                .foregroundStyle(Palette.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)
            .background(Palette.elevated, in: .rect(cornerRadius: 12))
        }
    }

    private func rectangular(_ snapshot: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if let item = snapshot.next(after: entry.date) {
                Text(item.start <= entry.date ? words.t("Dabar", "Now", "Сейчас") : "\(words.t("Kitas", "Next", "Далее")) \(words.time(item.start))")
                    .font(.system(size: 13, weight: .bold))
                Text(item.vehicle).font(.system(size: 13)).lineLimit(1)
            } else {
                Text(words.t("Daugiau užsakymų nėra", "No more bookings", "Больше записей нет")).font(.system(size: 13, weight: .semibold))
            }
            if snapshot.isFresh(at: entry.date) {
                Text(words.cars(snapshot.cars)).font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func inline(_ snapshot: WidgetSnapshot) -> some View {
        if let item = snapshot.next(after: entry.date) {
            Text("\(words.time(item.start)) · \(item.vehicle)")
        } else {
            Text(words.cars(snapshot.isFresh(at: entry.date) ? snapshot.cars : 0))
        }
    }

    private func circular(_ snapshot: WidgetSnapshot) -> some View {
        VStack(spacing: 0) {
            Text("\(snapshot.isFresh(at: entry.date) ? snapshot.cars : 0)")
                .font(.system(size: 20, weight: .bold))
            Image(systemName: "car.fill").font(.system(size: 10))
        }
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UMToday", provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Unique Motorworks")
        .description("Šiandien: automobiliai, pajamos ir kitas užsakymas. Today: cars, revenue and the next booking.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

@main
struct UMWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        JobLiveActivityWidget()
    }
}
