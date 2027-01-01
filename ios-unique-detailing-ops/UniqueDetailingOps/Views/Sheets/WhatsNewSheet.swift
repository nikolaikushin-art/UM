import SwiftUI

/// Shown once after an update that brings something people should know about.
struct WhatsNewSheet: View {
    static let version = "1.0.1"
    /// Raised when the list gains something, so people who saw an older list see it again.
    private static let revision = "\(version)#2"
    private static let key = "whatsNewSeen"

    static var isDue: Bool { UserDefaults.standard.string(forKey: key) != revision }
    static func markSeen() { UserDefaults.standard.set(revision, forKey: key) }

    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store

    private struct Row: Identifiable {
        let symbol: String
        let title: String
        let detail: String
        var id: String { symbol }
    }

    private var rows: [Row] {
        var list = [
            Row(symbol: "rectangle.stack.badge.plus", title: L10n.t("Valdiklis ekrane", "Home Screen widget", "Виджет на экране"),
                detail: L10n.t("Šiandienos automobiliai ir kitas užsakymas — pagrindiniame ir užrakinimo ekrane.", "Today's cars and the next booking — on the Home and Lock Screen.", "Машины на сегодня и следующая запись — на экране «Домой» и блокировки.")),
            Row(symbol: "sparkles", title: L10n.t("Foto ataskaita klientui", "Photo report for the client", "Фотоотчёт клиенту"),
                detail: L10n.t("Užsakyme → „Klientui“: nuotraukos prieš ir po, sertifikatas, siuntimas per WhatsApp.", "In an order → “For the client”: before/after photos, certificate, send via WhatsApp.", "В заказе → «Клиенту»: фото до и после, сертификат, отправка в WhatsApp.")),
            Row(symbol: "car.side.fill", title: L10n.t("Užrakinimo ekrane", "On the Lock Screen", "На экране блокировки"),
                detail: L10n.t("Automobilis, kurį dabar ruošiate: atlikti žingsniai ir likęs laikas — ir Dynamic Island.", "The car you are working on: steps done and time left — in the Dynamic Island too.", "Машина в работе: выполненные этапы и оставшееся время — и в Dynamic Island.")),
            Row(symbol: "checkmark.shield", title: L10n.t("Kliento vertė ir priežiūros planas", "Client value and care plan", "Ценность клиента и план ухода"),
                detail: L10n.t("Kliento puslapyje: vizitai, išleista suma ir kada kartoti keramiką ar PPF.", "On the client page: visits, amount spent and when ceramic or PPF is due.", "На странице клиента: визиты, потраченная сумма и когда повторить керамику или PPF.")),
            Row(symbol: "mic", title: L10n.t("Siri ir Spotlight", "Siri and Spotlight", "Siri и Spotlight"),
                detail: L10n.t("Komandos „Šiandien“, „Naujas užsakymas“, „Užsakymai“ — paieškoje, Siri ir veiksmo mygtuke.", "“Today”, “New order”, “Orders” — in search, Siri and the Action button.", "Команды «Сегодня», «Новый заказ», «Заказы» — в поиске, Siri и кнопке действия.")),
            Row(symbol: "hand.tap", title: L10n.t("Greiti veiksmai", "Quick actions", "Быстрые действия"),
                detail: L10n.t("Ilgai paspauskite programėlės ikoną: naujas užsakymas, šiandien, registracijos nuoroda.", "Touch and hold the app icon: new order, today, booking link.", "Удерживайте иконку приложения: новый заказ, сегодня, ссылка на запись.")),
        ]
        if store.role.runsFrontDesk {
            list.insert(Row(symbol: "calendar.badge.checkmark", title: L10n.t("Registracija internetu", "Online booking", "Онлайн-запись"),
                            detail: L10n.t("Klientai registruojasi patys — registracija iškart kalendoriuje. Studija → Registracija internetu.", "Clients book themselves — straight into the calendar. Studio → Online booking.", "Клиенты записываются сами — сразу в календарь. Студия → Онлайн-запись.")), at: 1)
            list.insert(Row(symbol: "heart.circle", title: L10n.t("Laikas sugrįžti", "Time to come back", "Пора вернуться"),
                            detail: L10n.t("Klientai → kam laikas pakartoti paslaugą ar kas seniai lankėsi; kvietimas vienu paspaudimu.", "Clients → who is due for a repeat or hasn't visited for a while; invite in one tap.", "Клиенты → кому пора повторить услугу или кто давно не был; приглашение в одно касание.")), at: 2)
            list.insert(Row(symbol: "gift", title: L10n.t("Kuponai ir abonementai", "Gift cards & packages", "Сертификаты и абонементы"),
                            detail: L10n.t("Dovanų kuponai ir vizitų abonementai su QR kodu.", "Gift cards and visit packages with a QR code.", "Подарочные сертификаты и абонементы с QR-кодом.")), at: 3)
        }
        if store.role == .manager {
            list.append(Row(symbol: "chart.line.uptrend.xyaxis", title: L10n.t("Savininko pulsas", "Owner's pulse", "Пульс владельца"),
                            detail: L10n.t("Ataskaitose: pajamos, palyginimas, meistrai, grįžtantys klientai.", "In Reports: revenue, comparison, masters, returning clients.", "В отчётах: выручка, сравнение, мастера, постоянные клиенты.")))
            list.append(Row(symbol: "banknote", title: L10n.t("Atlyginimai", "Pay", "Зарплаты"),
                            detail: L10n.t("Ataskaitose: meistrų procentai ir bazė, suma už mėnesį, CSV buhalterei.", "In Reports: masters' percent and fixed pay, the month's total, CSV for the accountant.", "В отчётах: проценты и оклад мастеров, сумма за месяц, CSV для бухгалтера.")))
        }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.t("Kas naujo", "What's new", "Что нового"))
                            .font(.app(size: 34, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("Unique Motorworks \(Self.version)")
                            .font(.app(size: 15))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.top, 36)
                    ForEach(rows) { row in
                        HStack(alignment: .top, spacing: 16) {
                            Image(systemName: row.symbol)
                                .font(.app(size: 24, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 40)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(row.title)
                                    .font(.app(size: 17, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(row.detail)
                                    .font(.app(size: 15))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            PrimaryActionButton(title: L10n.t("Tęsti", "Continue", "Продолжить"), systemImage: "arrow.right") {
                Self.markSeen()
                dismiss()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .frame(maxWidth: 560)
        }
        .background(Theme.canvas)
        .interactiveDismissDisabled()
    }
}
