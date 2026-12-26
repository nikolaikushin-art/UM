import SwiftUI

/// Reports → Cash-up: the day's takings by payment method, refunds apart, and
/// closing the drawer (counted cash against the system). Same rules as web and
/// Android: once per day, a difference needs a note and notifies the manager.
struct CashUpCard: View {
    @Environment(AppStore.self) private var store

    @State private var day: String = CashClosings.dayKey(Date())
    @State private var isClosing = false
    @State private var countedText = ""
    @State private var note = ""
    @State private var errorMessage: String?

    private var today: String { CashClosings.dayKey(Date()) }

    var body: some View {
        let range = CashClosings.dayRange(day)
        let cash = Pricing.cashUp(store.payments, from: range.0, to: range.1)
        let expected = cash.byMethod[.cash] ?? 0
        let closing = CashClosings.closing(store.cashClosings, day: day)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(
                    title: L10n.t("Kasos suvestinė", "Cash-up", "Кассовая сводка")
                )
                .layoutPriority(1)
                // The day as a compact stepper: ‹ today › — the title never wraps on a 320 pt screen.
                Button { shift(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 32, height: 32)
                }
                .accessibilityLabel(L10n.t("Ankstesnė diena", "Previous day", "Предыдущий день"))
                Text(day == today ? L10n.t("šiandien", "today", "сегодня") : day)
                    .font(.app(size: 13, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                Button { shift(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 32, height: 32)
                }
                .disabled(day >= today)
                .accessibilityLabel(L10n.t("Kita diena", "Next day", "Следующий день"))
            }
            .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 0) {
                StatBlock(caption: L10n.t("Gauta", "Received", "Получено"), value: Formatters.money(cash.received), tint: Theme.accent)
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34).padding(.horizontal, 12)
                StatBlock(caption: L10n.t("Grąžinta", "Refunded", "Возвращено"), value: Formatters.money(cash.refunded))
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34).padding(.horizontal, 12)
                StatBlock(caption: L10n.t("Grynoji", "Net", "Итого"), value: Formatters.money(cash.net))
            }

            if cash.count == 0 {
                Text(L10n.t("Šią dieną mokėjimų nebuvo.", "No payments that day.", "В этот день оплат не было."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textTertiary)
            }
            ForEach(PaymentMethod.allCases.filter { cash.byMethod[$0] != nil }, id: \.self) { method in
                HStack {
                    Image(systemName: method.symbol).foregroundStyle(Theme.textTertiary).frame(width: 22)
                    Text(method.title).foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(Formatters.money(cash.byMethod[method] ?? 0)).monospacedDigit().fontWeight(.semibold).foregroundStyle(Theme.textPrimary)
                }
                .font(.app(size: 14))
            }

            if let closing {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Kasa uždaryta", "Drawer closed", "Касса закрыта") + " · \(closing.closedBy)")
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t("Suskaičiuota", "Counted", "Посчитано") + " \(Formatters.money(closing.counted)) · " + L10n.t("sistemoje", "system", "в системе") + " \(Formatters.money(closing.expected)) · " + differenceText(closing.difference))
                        .font(.app(size: 13))
                        .foregroundStyle(closing.difference == 0 ? Theme.success : Theme.accent)
                    if !closing.note.isEmpty {
                        Text(closing.note).font(.app(size: 13)).foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            } else if isClosing {
                closingForm(expected: expected)
            } else if store.can(.paymentsCreate) {
                Button {
                    isClosing = true
                    errorMessage = nil
                } label: {
                    Text(L10n.t("Uždaryti kasą", "Close the drawer", "Закрыть кассу"))
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Theme.surfaceElevated, in: .rect(cornerRadius: 23))
                }
                .buttonStyle(.pressable)
            }

            Text(L10n.t(
                "Dienos pabaigoje suskaičiuokite grynuosius ir uždarykite kasą: neatitikimas įrašomas į žurnalą ir praneša vadovui.",
                "At closing, count the cash and close the drawer: a difference goes to the journal and notifies the manager.",
                "В конце дня посчитайте наличные и закройте кассу: расхождение попадает в журнал и уведомляет руководителя."
            ))
            .font(.app(size: 12))
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .brandCard(padding: 16)
    }

    private func closingForm(expected: Int) -> some View {
        let counted = Formatters.parseMoney(countedText)
        return VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("Grynųjų pagal sistemą", "Cash per the system", "Наличные по системе") + ": \(Formatters.money(expected))")
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)
            TextField(L10n.t("Suskaičiuota kasoje, €", "Counted in the drawer, €", "Посчитано в кассе, €"), text: $countedText)
                .keyboardType(.decimalPad)
                .font(.app(size: 15))
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            if let counted, counted != expected {
                Text((counted > expected ? L10n.t("Perteklius", "Surplus", "Излишек") : L10n.t("Trūkumas", "Shortfall", "Недостача")) + " \(Formatters.money(abs(counted - expected)))")
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            TextField(L10n.t("Pastaba (privaloma, jei nesutampa)", "Note (required if different)", "Комментарий (обязателен при расхождении)"), text: $note)
                .font(.app(size: 14))
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            if let errorMessage {
                InlineErrorBanner(message: errorMessage)
            }
            PrimaryActionButton(title: L10n.t("Uždaryti kasą", "Close the drawer", "Закрыть кассу"), systemImage: "banknote", isEnabled: counted != nil) {
                do {
                    try store.closeCash(day: day, counted: counted ?? -1, note: note)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    isClosing = false
                    countedText = ""
                    note = ""
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { isClosing = false }
                .font(.app(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func differenceText(_ difference: Int) -> String {
        difference == 0 ? L10n.t("sutampa", "matches", "совпадает") : (difference > 0 ? "+" : "−") + Formatters.money(abs(difference))
    }

    private func shift(_ days: Int) {
        let start = CashClosings.dayRange(day).0
        if let next = Calendar.current.date(byAdding: .day, value: days, to: start) { day = CashClosings.dayKey(next) }
        isClosing = false
        errorMessage = nil
    }
}
