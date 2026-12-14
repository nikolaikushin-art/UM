import SwiftUI

/// Studio → Zones and bays: the administrator's editor for Zona → Boksas.
/// Booking forms, the calendar, filters, labels and Senis all read from what is
/// configured here. Same safeguards as web and Android: validated names, no
/// delete while unfinished orders use a bay, archive instead of delete when
/// history uses it, and every delete asks for confirmation first.
struct ZonesView: View {
    @Environment(AppStore.self) private var store

    private enum Prompt: Identifiable {
        case newZone
        case renameZone(Zone)
        case renameBay(Bay)

        var id: String {
            switch self {
            case .newZone: return "new"
            case .renameZone(let zone): return "z-\(zone.id)"
            case .renameBay(let bay): return "b-\(bay.id)"
            }
        }
    }

    private enum Pending: Identifiable {
        case zone(Zone)
        case bay(Bay)
        var id: String {
            switch self {
            case .zone(let zone): return "z-\(zone.id)"
            case .bay(let bay): return "b-\(bay.id)"
            }
        }
        var name: String {
            switch self {
            case .zone(let zone): return zone.name
            case .bay(let bay): return bay.name
            }
        }
    }

    @State private var prompt: Prompt?
    @State private var promptText = ""
    @State private var pendingDelete: Pending?
    @State private var notice: (ok: Bool, text: String)?
    @State private var counts: [String: Int] = [:]

    private var canEdit: Bool { store.can(.structureManage) }
    private var zones: [Zone] { Zones.visibleZones(store.zones) }

    var body: some View {
        List {
            Section {
                Text(L10n.t(
                    "Zona → Boksas. Pakeitimai iš karto matomi rezervacijose, kalendoriuje, filtruose ir visuose įrenginiuose.",
                    "Zone → Bay. Changes appear at once in bookings, the calendar, filters and on every device.",
                    "Зона → Бокс. Изменения сразу видны в записях, календаре, фильтрах и на всех устройствах."
                ))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                if !canEdit {
                    Text(L10n.t("Keisti gali tik vadovas.", "Only a manager can change this.", "Изменять может только руководитель."))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                if let notice {
                    Text(notice.text)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(notice.ok ? Theme.success : Theme.accent)
                        .onTapGesture { self.notice = nil }
                }
                if canEdit {
                    Button {
                        promptText = ""
                        prompt = .newZone
                    } label: {
                        Label(L10n.t("Pridėti zoną", "Add zone", "Добавить зону"), systemImage: "plus.circle.fill")
                    }
                    .accessibilityIdentifier("zones.add")
                }
            }

            ForEach(Array(zones.enumerated()), id: \.element.id) { index, zone in
                zoneSection(zone, index: index)
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle(L10n.t("Zonos ir boksai", "Zones and bays", "Зоны и боксы"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .alert(promptTitle, isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } })) {
            TextField(L10n.t("Pavadinimas", "Name", "Название"), text: $promptText)
            Button(L10n.t("Išsaugoti", "Save", "Сохранить")) { submitPrompt() }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { prompt = nil }
        }
        .confirmationDialog(
            deleteTitle,
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button(L10n.t("Pašalinti", "Delete", "Удалить"), role: .destructive) { runDelete() }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { pendingDelete = nil }
        }
    }

    // MARK: Sections

    @ViewBuilder
    private func zoneSection(_ zone: Zone, index: Int) -> some View {
        let bays = Zones.zoneBays(store.bays, zoneID: zone.id, includeInactive: true)
        Section {
            if canEdit {
                Toggle(L10n.t("Zona aktyvi", "Zone active", "Зона активна"), isOn: Binding(
                    get: { zone.active },
                    set: { store.setZoneActive(zone.id, $0) }
                ))
                .tint(Theme.success)
            }
            if bays.isEmpty {
                Text(L10n.t("Boksų nėra.", "No bays.", "Боксов нет."))
                    .foregroundStyle(Theme.textTertiary)
            }
            ForEach(bays) { bay in
                bayRow(bay, zone: zone)
            }
            .onMove { from, to in
                guard canEdit, let source = from.first else { return }
                let target = to > source ? to - 1 : to
                let step = target > source ? 1 : -1
                var position = source
                while position != target {
                    store.moveBay(bays[source].id, by: step)
                    position += step
                }
            }
            if canEdit {
                HStack {
                    Stepper(value: Binding(get: { counts[zone.id] ?? 1 }, set: { counts[zone.id] = $0 }), in: 1...50) {
                        Text(L10n.t("Boksų: \(counts[zone.id] ?? 1)", "Bays: \(counts[zone.id] ?? 1)", "Боксов: \(counts[zone.id] ?? 1)"))
                            .monospacedDigit()
                    }
                }
                Button {
                    let added = store.addBays(to: zone.id, count: counts[zone.id] ?? 1)
                    notice = (true, L10n.t("\(zone.name): pridėta boksų \(added).", "\(zone.name): \(added) bay(s) added.", "\(zone.name): добавлено боксов \(added)."))
                } label: {
                    Label(L10n.t("Pridėti boksų", "Add bays", "Добавить боксы"), systemImage: "plus")
                }
            }
        } header: {
            HStack {
                Text(Zones.zoneTitle(zone.name))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(zone.active ? Theme.textPrimary : Theme.textTertiary)
                    .textCase(nil)
                Text(L10n.t("· \(bays.count) boks.", "· \(bays.count) bays", "· \(bays.count) бокс."))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .textCase(nil)
                Spacer()
                if canEdit {
                    Menu {
                        Button(L10n.t("Pervadinti", "Rename", "Переименовать"), systemImage: "pencil") {
                            promptText = zone.name
                            prompt = .renameZone(zone)
                        }
                        Button(L10n.t("Aukštyn", "Move up", "Выше"), systemImage: "arrow.up") { store.moveZone(zone.id, by: -1) }
                            .disabled(index == 0)
                        Button(L10n.t("Žemyn", "Move down", "Ниже"), systemImage: "arrow.down") { store.moveZone(zone.id, by: 1) }
                            .disabled(index == zones.count - 1)
                        Button(L10n.t("Pašalinti zoną", "Delete zone", "Удалить зону"), systemImage: "trash", role: .destructive) {
                            pendingDelete = .zone(zone)
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 18))
                            .foregroundStyle(Theme.accent)
                    }
                    .accessibilityLabel(L10n.t("Zonos veiksmai", "Zone actions", "Действия с зоной"))
                }
            }
        }
    }

    private func bayRow(_ bay: Bay, zone: Zone) -> some View {
        let active = Zones.activeJobsInBay(store.jobs, bayID: bay.id)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Zones.bayTitle(bay.name))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(bay.active ? Theme.textPrimary : Theme.textTertiary)
                Text(active > 0
                     ? L10n.t("Nebaigtų užsakymų: \(active)", "Unfinished orders: \(active)", "Незавершённых заказов: \(active)")
                     : L10n.t("Laisvas", "Free", "Свободен"))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer()
            if canEdit {
                Toggle("", isOn: Binding(get: { bay.active }, set: { store.setBayActive(bay.id, $0) }))
                    .labelsHidden()
                    .tint(Theme.success)
                    .accessibilityLabel(L10n.t("Boksas aktyvus", "Bay active", "Бокс активен"))
            } else {
                Text(bay.active ? L10n.t("Aktyvus", "Active", "Активен") : L10n.t("Išjungtas", "Inactive", "Отключён"))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if canEdit {
                Button(role: .destructive) { pendingDelete = .bay(bay) } label: {
                    Label(L10n.t("Pašalinti", "Delete", "Удалить"), systemImage: "trash")
                }
                Button {
                    promptText = bay.name
                    prompt = .renameBay(bay)
                } label: {
                    Label(L10n.t("Pervadinti", "Rename", "Переименовать"), systemImage: "pencil")
                }
                .tint(Theme.info)
            }
        }
        .contextMenu {
            if canEdit {
                Button(L10n.t("Pervadinti", "Rename", "Переименовать"), systemImage: "pencil") {
                    promptText = bay.name
                    prompt = .renameBay(bay)
                }
                Menu(L10n.t("Perkelti į zoną", "Move to zone", "Перенести в зону")) {
                    ForEach(zones.filter { $0.id != zone.id }) { target in
                        Button(target.name) { move(bay, to: target) }
                    }
                }
                Button(L10n.t("Pašalinti boksą", "Delete bay", "Удалить бокс"), systemImage: "trash", role: .destructive) {
                    pendingDelete = .bay(bay)
                }
            }
        }
    }

    // MARK: Actions

    private var promptTitle: String {
        switch prompt {
        case .newZone: return L10n.t("Nauja zona", "New zone", "Новая зона")
        case .renameZone: return L10n.t("Pervadinti zoną", "Rename zone", "Переименовать зону")
        case .renameBay: return L10n.t("Pervadinti boksą", "Rename bay", "Переименовать бокс")
        case nil: return ""
        }
    }

    private var deleteTitle: String {
        guard let pendingDelete else { return "" }
        switch pendingDelete {
        case .zone(let zone):
            return L10n.t("Pašalinti zoną „\(zone.name)“ ir visus jos boksus?", "Delete zone “\(zone.name)” and all its bays?", "Удалить зону «\(zone.name)» и все её боксы?")
        case .bay(let bay):
            return L10n.t("Pašalinti „\(bay.name)“?", "Delete “\(bay.name)”?", "Удалить «\(bay.name)»?")
        }
    }

    private func submitPrompt() {
        let error: StructureError?
        switch prompt {
        case .newZone: error = store.addZone(promptText)
        case .renameZone(let zone): error = store.renameZone(zone.id, to: promptText)
        case .renameBay(let bay): error = store.renameBay(bay.id, to: promptText)
        case nil: error = nil
        }
        if let error {
            notice = (false, error.message)
        } else if case .newZone = prompt {
            notice = (true, L10n.t("Zona „\(promptText.trimmingCharacters(in: .whitespaces))“ pridėta.", "Zone “\(promptText.trimmingCharacters(in: .whitespaces))” added.", "Зона «\(promptText.trimmingCharacters(in: .whitespaces))» добавлена."))
        }
        prompt = nil
    }

    private func move(_ bay: Bay, to target: Zone) {
        if store.moveBay(bay.id, toZone: target.id) != nil {
            notice = (false, L10n.t("\(target.name): jau yra „\(bay.name)“. Pirmiausia pervadinkite.", "\(target.name) already has “\(bay.name)”. Rename it first.", "В зоне «\(target.name)» уже есть «\(bay.name)». Сначала переименуйте."))
        } else {
            notice = (true, L10n.t("\(bay.name) perkeltas į „\(target.name)“ kartu su rezervacijomis.", "\(bay.name) moved to “\(target.name)” with its bookings.", "\(bay.name) перенесён в «\(target.name)» вместе с записями."))
        }
    }

    private func runDelete() {
        guard let pendingDelete else { return }
        let name = pendingDelete.name
        let check: DeleteCheck
        switch pendingDelete {
        case .zone(let zone): check = store.deleteZone(zone.id)
        case .bay(let bay): check = store.deleteBay(bay.id)
        }
        switch check {
        case .blocked(let count):
            notice = (false, L10n.t(
                "\(name): yra nebaigtų užsakymų (\(count)). Pirmiausia juos perkelkite į kitą boksą arba užbaikite.",
                "\(name): \(count) unfinished order(s). Move them to another bay or finish them first.",
                "\(name): есть незавершённые заказы (\(count)). Сначала перенесите их в другой бокс или завершите."
            ))
        case .allowed(let archive):
            notice = (true, archive
                ? L10n.t("„\(name)“ archyvuota: senų užsakymų istorija išsaugota.", "“\(name)” archived: past orders keep their history.", "«\(name)» в архиве: история прошлых заказов сохранена.")
                : L10n.t("„\(name)“ pašalinta.", "“\(name)” deleted.", "«\(name)» удалено."))
        }
        self.pendingDelete = nil
    }
}
