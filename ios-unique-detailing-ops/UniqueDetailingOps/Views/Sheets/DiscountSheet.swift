import SwiftUI

/// Discount on an order: an offer from Studio → Offers (best first), a manual
/// discount with a reason (front desk up to 10 %, manager unlimited), or none.
/// The same rules as web and Android (Models/Pricing.swift).
struct DiscountSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID

    private enum Mode: Hashable { case offer, manual }

    @State private var mode: Mode = .offer
    @State private var code: String = ""
    @State private var isPercent: Bool = true
    @State private var valueText: String = ""
    @State private var reason: String = ""
    @State private var errorMessage: String?

    private var job: Job? { store.job(id: jobID) }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()
                if let job {
                    content(job)
                }
            }
            .navigationTitle(L10n.t("Nuolaida", "Discount", "Скидка"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
        .onAppear { reason = job?.discountReason ?? "" }
    }

    private func content(_ job: Job) -> some View {
        let visits = Pricing.clientVisits(jobs: store.jobs, clientID: job.clientID, phone: job.customerPhone, excluding: job.id)
        let offers = Pricing.applicableOffers(store.offers, service: job.service, date: job.start, clientVisits: visits, price: job.price, code: code)
        let manualAmount = manualAmount(price: job.price)
        let isManager = store.account?.role == .manager

        return ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(job.service) · \(Formatters.money(job.price))")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    if job.discount > 0 {
                        Text(L10n.t("Dabar", "Now", "Сейчас") + ": −\(Formatters.money(job.discount))" + (job.offerName.map { " (\($0))" } ?? ""))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if visits > 0 {
                        Text(L10n.t("Atliktų vizitų: \(visits)", "Completed visits: \(visits)", "Выполненных визитов: \(visits)"))
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Picker("", selection: $mode) {
                        Text(L10n.t("Akcija", "Offer", "Акция")).tag(Mode.offer)
                        Text(L10n.t("Rankinė", "Manual", "Ручная")).tag(Mode.manual)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _, _ in errorMessage = nil }
                }
                .brandCard()

                if mode == .offer {
                    VStack(alignment: .leading, spacing: 10) {
                        field(L10n.t("Akcijos kodas (jei klientas nurodė)", "Offer code (if the client named one)", "Код акции (если клиент назвал)"), text: $code)
                            .textInputAutocapitalization(.characters)
                        if offers.isEmpty {
                            Text(L10n.t("Šiam užsakymui akcijų nėra.", "No offers apply to this order.", "Для этого заказа акций нет."))
                                .font(.system(size: 13))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        ForEach(Array(offers.enumerated()), id: \.element.offer.id) { index, match in
                            Button {
                                apply(amount: 0, reason: "", offer: match.offer)
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(match.offer.name + (index == 0 ? " · " + L10n.t("Geriausia", "Best", "Лучшая") : ""))
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(Theme.textPrimary)
                                            .lineLimit(1)
                                        Text(match.offer.kind == .percent ? "\(match.offer.value) %" : Formatters.money(match.offer.value))
                                            .font(.system(size: 12))
                                            .foregroundStyle(Theme.textSecondary)
                                    }
                                    Spacer()
                                    Text("−\(Formatters.money(match.discount))")
                                        .font(.system(size: 15, weight: .bold))
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.accent)
                                }
                                .padding(12)
                                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    .brandCard()
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("", selection: $isPercent) {
                            Text("%").tag(true)
                            Text(Formatters.currencySymbol).tag(false)
                        }
                        .pickerStyle(.segmented)
                        field(isPercent ? "%" : Formatters.currencySymbol, text: $valueText)
                            .keyboardType(.decimalPad)
                        if manualAmount > 0 {
                            Text("−\(Formatters.money(manualAmount))")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                        field(L10n.t("Priežastis", "Reason", "Причина"), text: $reason)
                        if !isManager {
                            Text(L10n.t("Administratorius — iki \(Pricing.frontDeskManualLimitPercent) %", "Front desk — up to \(Pricing.frontDeskManualLimitPercent)%", "Администратор — до \(Pricing.frontDeskManualLimitPercent) %"))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        PrimaryActionButton(title: L10n.t("Taikyti nuolaidą", "Apply discount", "Применить скидку"), systemImage: "percent", isEnabled: manualAmount > 0) {
                            apply(amount: manualAmount, reason: reason, offer: nil)
                        }
                    }
                    .brandCard()
                }

                if job.discount > 0 {
                    Button {
                        apply(amount: 0, reason: "", offer: nil)
                    } label: {
                        Text(L10n.t("Panaikinti nuolaidą", "Remove discount", "Снять скидку"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Theme.surfaceElevated, in: .rect(cornerRadius: 23))
                    }
                    .buttonStyle(.pressable)
                }

                if let errorMessage {
                    InlineErrorBanner(message: errorMessage)
                }
            }
            .padding(Theme.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        TextField(title, text: text)
            .font(.system(size: 14))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
    }

    private func manualAmount(price: Int) -> Int {
        if isPercent {
            let percent = min(max(Double(valueText.replacingOccurrences(of: ",", with: ".")) ?? 0, 0), 100)
            return Int((Double(price) * percent / 100).rounded())
        }
        return Formatters.parseMoney(valueText) ?? 0
    }

    private func apply(amount: Int, reason: String, offer: Offer?) {
        do {
            try store.setDiscount(jobID: jobID, amount: amount, reason: reason, offer: offer)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
