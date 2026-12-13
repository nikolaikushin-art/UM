import SwiftUI

/// Studio → Offers and discounts: what is running now, so the front desk can
/// tell a client. Offers are created on web/desktop; they sync here, and the
/// order's discount sheet applies them (Models/Pricing.swift).
struct OffersView: View {
    @Environment(AppStore.self) private var store

    private var offers: [Offer] {
        store.offers.sorted { $0.active != $1.active ? $0.active : $0.name < $1.name }
    }

    var body: some View {
        List {
            Section {
                Text(L10n.t(
                    "Akciją pritaikykite užsakyme: Mokėjimas → Taikyti nuolaidą. Rankinė nuolaida — su priežastimi; administratoriui iki \(Pricing.frontDeskManualLimitPercent) %. Akcijas kuria vadovas internete arba kompiuteryje.",
                    "Apply an offer on the order: Payment → Apply discount. Manual discounts need a reason; the front desk may give up to \(Pricing.frontDeskManualLimitPercent)%. A manager creates offers on web or desktop.",
                    "Акцию применяйте в заказе: Оплата → Применить скидку. Ручная скидка — с причиной; администратору до \(Pricing.frontDeskManualLimitPercent) %. Акции создаёт руководитель в веб-версии или на компьютере."
                ))
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
            }
            .listRowBackground(Theme.surface)

            Section {
                if offers.isEmpty {
                    Text(L10n.t("Akcijų dar nėra.", "No offers yet.", "Акций пока нет."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
                ForEach(offers) { offer in
                    row(offer)
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas)
        .navigationTitle(L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ offer: Offer) -> some View {
        let block = Pricing.offerBlock(offer, service: offer.services.first ?? "", date: Date(), clientVisits: .max, code: offer.code)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(offer.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(terms(offer))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(offer.kind == .percent ? "−\(offer.value) %" : "−\(Formatters.money(offer.value))")
                    .font(.system(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(block == nil ? Theme.accent : Theme.textTertiary)
                Text(status(block))
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.vertical, 4)
    }

    private func status(_ block: Pricing.OfferBlock?) -> String {
        switch block {
        case .inactive: return L10n.t("Išjungta", "Off", "Выключена")
        case .notStarted: return L10n.t("Dar neprasidėjo", "Not started", "Ещё не началась")
        case .ended: return L10n.t("Pasibaigė", "Ended", "Закончилась")
        default: return L10n.t("Galioja", "Active", "Действует")
        }
    }

    private func terms(_ offer: Offer) -> String {
        var parts = [offer.services.isEmpty ? L10n.t("Visos paslaugos", "All services", "Все услуги") : offer.services.joined(separator: ", ")]
        if offer.startsOn != nil || offer.endsOn != nil { parts.append("\(offer.startsOn ?? "…") – \(offer.endsOn ?? "…")") }
        if !offer.code.isEmpty { parts.append(L10n.t("kodas \(offer.code)", "code \(offer.code)", "код \(offer.code)")) }
        if offer.minVisits > 0 {
            parts.append(L10n.t("po \(offer.minVisits) atliktų vizitų", "after \(offer.minVisits) completed visits", "после \(offer.minVisits) выполненных визитов"))
        }
        return parts.joined(separator: " · ")
    }
}
