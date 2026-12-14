import SwiftUI

/// The best offer for a new booking (client, service, day), suggested and
/// never forced: it can be unticked, and a code the client names unlocks
/// code-only offers. Same behaviour as the web and Android booking forms.
struct BookingOfferPicker: View {
    @Environment(AppStore.self) private var store

    let suggestion: OfferMatch?
    let visits: Int
    @Binding var code: String
    @Binding var skip: Bool

    var body: some View {
        if store.role.canSeeMoney && !store.offers.contains(where: \.active) {
            // Visible even before the studio has offers, so staff know where discounts live.
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: L10n.t("Akcijos ir nuolaidos", "Offers and discounts", "Акции и скидки"))
                Text(L10n.t("Aktyvių akcijų nėra. Jas sukuria vadovas: Studija → Akcijos ir nuolaidos. Rankinę nuolaidą galima pritaikyti užsakymo kortelėje.", "No active offers. A manager creates them in Studio → Offers and discounts. A manual discount can be applied on the order card.", "Активных акций нет. Их создаёт руководитель: Студия → Акции и скидки. Ручную скидку можно дать в карточке заказа."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .brandCard()
        } else if store.offers.contains(where: \.active) && store.role.canSeeMoney {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: L10n.t("Akcija", "Offer", "Акция"))
                if let suggestion {
                    Button {
                        skip.toggle()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: skip ? "square" : "checkmark.square.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(skip ? Theme.textTertiary : Theme.accent)
                            Text(suggestion.offer.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text("−\(Formatters.money(suggestion.discount))")
                                .font(.system(size: 14, weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .buttonStyle(.pressable)
                } else {
                    Text(L10n.t("Akcijų šiam užsakymui nėra.", "No offers for this booking.", "Для этой записи акций нет."))
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                }
                TextField(L10n.t("Akcijos kodas (jei yra)", "Offer code (if any)", "Код акции (если есть)"), text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 14))
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                if visits > 0 {
                    Text(L10n.t("Nuolatinis klientas: \(visits) vizitai", "Returning client: \(visits) visits", "Постоянный клиент: визитов \(visits)"))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .brandCard()
        }
    }
}
