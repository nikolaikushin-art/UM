import SwiftUI

/// Zona → Boksas picker for forms: the zone first, then a bay of that zone only.
/// Picking a zone selects its first bay, so a bay of another zone can never stay
/// chosen. Options come from Studio → Zones and bays.
struct ZoneBayPicker: View {
    let options: [BayOption]
    @Binding var selection: String
    /// Card forms (outside `Form`) show each picker as a labelled row.
    var labelledRows = false
    /// false when the form already asked for the zone (New booking: zone → service → bay).
    var showZone = true

    private var zones: [(id: String, name: String)] {
        var seen: [(id: String, name: String)] = []
        for option in options where !seen.contains(where: { $0.id == option.zoneId }) {
            seen.append((option.zoneId, option.zoneName))
        }
        return seen
    }

    private var zoneID: String {
        options.first { $0.id == selection }?.zoneId ?? zones.first?.id ?? ""
    }

    var body: some View {
        if labelledRows {
            if showZone { row(L10n.t("Zona", "Zone", "Зона")) { zonePicker } }
            row(L10n.t("Boksas", "Bay", "Бокс")) { bayPicker }
        } else {
            if showZone { zonePicker }
            bayPicker
        }
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 8)
            content()
                .pickerStyle(.menu)
                .tint(Theme.accent)
                // A menu picker's label ignores lineLimit: natural width keeps it on one line.
                .fixedSize()
        }
    }

    private var zonePicker: some View {
        Picker(L10n.t("Zona", "Zone", "Зона"), selection: Binding(
            get: { zoneID },
            set: { picked in if let first = options.first(where: { $0.zoneId == picked }) { selection = first.id } }
        )) {
            ForEach(zones, id: \.id) { zone in
                Text(zone.name.isEmpty ? L10n.t("Be zonos", "No zone", "Без зоны") : zone.name).tag(zone.id)
            }
        }
        .accessibilityIdentifier("zone.picker")
    }

    private var bayPicker: some View {
        Picker(L10n.t("Boksas", "Bay", "Бокс"), selection: $selection) {
            ForEach(options.filter { $0.zoneId == zoneID }) { bay in
                Text(bay.bookable ? bay.bayName : "\(bay.bayName) (\(L10n.t("išjungtas", "inactive", "отключён")))").tag(bay.id)
            }
        }
        .accessibilityIdentifier("bay.picker")
    }
}
