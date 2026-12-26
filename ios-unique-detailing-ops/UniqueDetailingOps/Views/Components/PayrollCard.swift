import SwiftUI

/// Reports → pay for the month: commission on handed-over orders + fixed pay,
/// hours from shifts. Manager only; rates are kept on the server.
struct PayrollCard: View {
    @Environment(AppStore.self) private var store
    @State private var rates: [UUID: Payroll.Rate]?
    @State private var offset = 0
    @State private var editing = false
    @State private var draft: [UUID: (percent: String, base: String)] = [:]
    @State private var error: String?
    @State private var busy = false
    @State private var document: ShareableDocument?

    private var people: [StaffMember] { store.staff.filter(\.isActive) }

    var body: some View {
        if store.role == .manager, PublicLinks.available(store.sync) {
            content
                .task {
                    guard rates == nil else { return }
                    do { rates = try await PublicLinks.payrollRates(store.sync) } catch let failure as PublicLinks.Failure { error = failure.message } catch {}
                }
                .documentShare($document)
        }
    }

    private var content: some View {
        let result = rates.map { Payroll(jobs: store.jobs, staff: store.staff, shifts: store.shifts, rates: $0, offset: offset) }
        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Atlyginimai", "Pay", "Зарплаты"), trailing: result.map { monthName($0.from) })
            HStack(spacing: 8) {
                monthButton(0, L10n.t("Šis mėnuo", "This month", "Этот месяц"))
                monthButton(-1, L10n.t("Praėjęs mėnuo", "Last month", "Прошлый месяц"))
            }
            if let error {
                Text(error)
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if editing {
                editor
            } else if let result {
                table(result)
            } else if error == nil {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private func monthButton(_ value: Int, _ title: String) -> some View {
        Button {
            withAnimation(.snappy) { offset = value }
        } label: {
            Text(title)
                .font(.app(size: 14, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(offset == value ? Color.white : Theme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(offset == value ? Theme.accent : Theme.surfaceElevated, in: .capsule)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(offset == value ? .isSelected : [])
    }

    @ViewBuilder
    private func table(_ result: Payroll) -> some View {
        if result.rows.isEmpty {
            Text(L10n.t("Šį mėnesį dar nėra atiduotų užsakymų. Nustatykite procentus — atlyginimai bus skaičiuojami automatiškai.", "No handed-over orders this month yet. Set the rates and pay is worked out automatically.", "В этом месяце ещё нет выданных заказов. Задайте ставки — зарплата посчитается автоматически."))
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 0) {
                ForEach(result.rows) { row in
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.name)
                                .font(.app(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text(details(row))
                                .font(.app(size: 12))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 6)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Formatters.money(row.total))
                                .font(.app(size: 15, weight: .bold).monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                            Text(Formatters.money(row.revenue))
                                .font(.app(size: 12).monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .lineLimit(1)
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                    Divider().overlay(Theme.divider)
                }
                HStack {
                    Text(L10n.t("Iš viso", "Total", "Итого"))
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(Formatters.money(result.totalPay))
                        .font(.app(size: 16, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.accent)
                }
                .padding(.top, 10)
            }
        }
        HStack(spacing: 8) {
            secondary(L10n.t("Tarifai", "Rates", "Ставки"), symbol: "pencil") { startEdit() }
            secondary("CSV", symbol: "square.and.arrow.up") { share(result) }
                .disabled(result.rows.isEmpty)
                .opacity(result.rows.isEmpty ? 0.5 : 1)
        }
    }

    private func details(_ row: Payroll.Row) -> String {
        var parts = [L10n.t("\(row.orders) užs.", "\(row.orders) orders", "\(row.orders) зак.")]
        if row.percent > 0 { parts.append("\(Payroll.number(row.percent))%") }
        if row.base > 0 { parts.append("\(L10n.t("bazė", "fixed", "оклад")) \(Formatters.money(row.base))") }
        if row.hours > 0 { parts.append(L10n.t("\(Payroll.number(row.hours)) val.", "\(Payroll.number(row.hours)) h", "\(Payroll.number(row.hours)) ч")) }
        if row.staffID == nil { parts.append(L10n.t("ne komandos narys", "not on the team", "не в команде")) }
        return parts.joined(separator: " · ")
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t(
                "Procentas — nuo meistrui priskirtų atiduotų užsakymų sumos (po nuolaidos). Bazė — fiksuota mėnesio suma.",
                "Percent — of the handed-over orders assigned to the person (after discount). Fixed — a monthly amount.",
                "Процент — от суммы выданных заказов, назначенных сотруднику (после скидки). Оклад — фиксированная сумма в месяц."
            ))
            .font(.app(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            ForEach(people) { person in
                // Name above, the two fields side by side: a full name stays
                // readable on the narrowest iPhone.
                VStack(alignment: .leading, spacing: 6) {
                    Text(person.fullName)
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        field(person.id, isPercent: true)
                        field(person.id, isPercent: false)
                    }
                }
            }
            HStack(spacing: 8) {
                secondary(L10n.t("Atšaukti", "Cancel", "Отмена"), symbol: nil) { editing = false; error = nil }
                Button {
                    Task { await save() }
                } label: {
                    HStack(spacing: 6) {
                        if busy { ProgressView().tint(.white) }
                        Text(L10n.t("Išsaugoti", "Save", "Сохранить")).font(.app(size: 15, weight: .bold))
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Theme.accent, in: .capsule)
                }
                .buttonStyle(.pressable)
                .disabled(busy)
            }
        }
    }

    private func field(_ id: UUID, isPercent: Bool) -> some View {
        let binding = Binding<String>(
            get: { isPercent ? draft[id]?.percent ?? "" : draft[id]?.base ?? "" },
            set: { value in
                var entry = draft[id] ?? ("", "")
                if isPercent { entry.percent = value } else { entry.base = value }
                draft[id] = entry
            }
        )
        return HStack(spacing: 4) {
            TextField("0", text: binding)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.app(size: 15).monospacedDigit())
            Text(isPercent ? "%" : "€")
                .font(.app(size: 13))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(Theme.surfaceElevated, in: .rect(cornerRadius: 10))
        .accessibilityLabel(isPercent ? "%" : L10n.t("Bazė", "Fixed pay", "Оклад"))
    }

    private func secondary(_ title: String, symbol: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.app(size: 13, weight: .semibold)) }
                Text(title).font(.app(size: 14, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(Capsule().stroke(Theme.divider, lineWidth: 1))
        }
        .buttonStyle(.pressable)
    }

    private func monthName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: L10n.language.rawValue == "lt" ? "lt_LT" : L10n.language.rawValue == "ru" ? "ru_RU" : "en_GB")
        formatter.setLocalizedDateFormatFromTemplate("LLLL yyyy")
        return formatter.string(from: date)
    }

    private func startEdit() {
        var next: [UUID: (percent: String, base: String)] = [:]
        for person in people {
            let rate = rates?[person.id]
            next[person.id] = (
                rate.map { $0.percent > 0 ? Payroll.number($0.percent) : "" } ?? "",
                rate.map { $0.base > 0 ? Payroll.number(Double($0.base) / 100) : "" } ?? ""
            )
        }
        draft = next
        error = nil
        editing = true
    }

    private func save() async {
        var next: [UUID: Payroll.Rate] = [:]
        for (id, entry) in draft {
            let percentText = entry.percent.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            let baseText = entry.base.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            let percent = percentText.isEmpty ? 0 : Double(percentText)
            let base = baseText.isEmpty ? 0 : Double(baseText).map { Int(($0 * 100).rounded()) }
            guard let percent, percent >= 0, percent <= 100 else {
                error = L10n.t("Procentas turi būti nuo 0 iki 100.", "The percent must be 0–100.", "Процент должен быть от 0 до 100.")
                return
            }
            guard let base, base >= 0 else {
                error = L10n.t("Bazinė suma negali būti neigiama.", "Fixed pay can't be negative.", "Оклад не может быть отрицательным.")
                return
            }
            if percent > 0 || base > 0 { next[id] = Payroll.Rate(percent: percent, base: base) }
        }
        busy = true
        defer { busy = false }
        do {
            rates = try await PublicLinks.savePayrollRates(store.sync, next)
            error = nil
            editing = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {}
    }

    private func share(_ result: Payroll) {
        let month = Calendar.current.dateComponents([.year, .month], from: result.from)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(String(format: "atlyginimai-%04d-%02d.csv", month.year ?? 0, month.month ?? 0))
        do {
            try result.csv().write(to: url, atomically: true, encoding: .utf8)
            document = ShareableDocument(url: url)
        } catch {
            self.error = L10n.t("Nepavyko paruošti failo.", "Couldn't prepare the file.", "Не удалось подготовить файл.")
        }
    }
}
