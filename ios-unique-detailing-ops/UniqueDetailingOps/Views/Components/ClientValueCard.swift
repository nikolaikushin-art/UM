import SwiftUI

/// Client page → what this client is worth and which protection or care
/// services come due on their cars, so the talk at the counter starts with
/// "your coating is due in March".
struct ClientValueCard: View {
    @Environment(AppStore.self) private var store
    let jobs: [Job]

    var body: some View {
        let insights = ClientInsights(jobs: jobs, services: store.services)
        if insights.visits > 0 {
            content(insights)
        }
    }

    private func content(_ insights: ClientInsights) -> some View {
        let money = store.role.canSeeMoney
        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(
                title: L10n.t("Kliento vertė", "Client value", "Ценность клиента"),
                trailing: insights.firstVisit.map { date in
                    let text = Formatters.longDate(date)
                    return L10n.t("nuo \(text)", "since \(text)", "с \(text)")
                }
            )
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 12) {
                if money { StatBlock(caption: L10n.t("Išleido", "Spent", "Потратил"), value: Formatters.money(insights.spent)) }
                StatBlock(caption: L10n.t("Vizitai", "Visits", "Визиты"), value: "\(insights.visits)")
                if money { StatBlock(caption: L10n.t("Vidutinis čekis", "Average check", "Средний чек"), value: Formatters.money(insights.average)) }
                StatBlock(caption: L10n.t("Paskutinis vizitas", "Last visit", "Последний визит"), value: insights.lastVisit.map(Formatters.longDate) ?? "—")
            }
            if money, insights.upcoming > 0 {
                Text(L10n.t("Užregistruota dar už \(Formatters.money(insights.upcoming)).", "Booked for another \(Formatters.money(insights.upcoming)).", "Записано ещё на \(Formatters.money(insights.upcoming))."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
            }
            if !insights.plan.isEmpty {
                Divider().overlay(Theme.divider)
                Text(L10n.t("Priežiūros planas", "Care plan", "План ухода").uppercased())
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
                VStack(spacing: 0) {
                    ForEach(insights.plan) { item in
                        HStack(spacing: 12) {
                            Image(systemName: "checkmark.shield")
                                .font(.app(size: 16))
                                .foregroundStyle(Theme.textTertiary)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.service)
                                    .font(.app(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(2)
                                Text("\(item.vehicle) · \(L10n.t("kartoti", "repeat by", "повторить")) \(Formatters.longDate(item.due))")
                                    .font(.app(size: 12))
                                    .foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            chip(item.state)
                        }
                        .padding(.vertical, 9)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private func chip(_ state: ClientInsights.PlanState) -> some View {
        let (title, tint): (String, Color) = switch state {
        case .ok: (L10n.t("Galioja", "Valid", "Действует"), Theme.success)
        case .soon: (L10n.t("Netrukus", "Due soon", "Скоро"), Theme.warning)
        case .overdue: (L10n.t("Laikas kartoti", "Due now", "Пора повторить"), Theme.accent)
        }
        return Text(title)
            .font(.app(size: 11, weight: .semibold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tint.opacity(0.12), in: .capsule)
    }
}
