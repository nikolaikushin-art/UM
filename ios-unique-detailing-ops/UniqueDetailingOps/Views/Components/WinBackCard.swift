import SwiftUI

/// Clients → "Time to come back": who to invite again, with a one-tap
/// invitation (WhatsApp or SMS) from the person's own apps. Sending records a
/// repeat-visit lead, so the client drops off the list on every device and
/// waits in Leads for a follow-up call in 3 days.
struct WinBackCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var expanded = false
    @State private var bookURL: String?
    @State private var notice: String?

    private let collapsed = 4

    var body: some View {
        let rows = WinBack.rows(jobs: store.jobs, services: store.services, leads: store.leads, customers: store.customers)
        if store.can(.clientsCreate), !rows.isEmpty {
            card(rows)
                .task {
                    guard PublicLinks.available(store.sync) else { return }
                    if let settings = try? await PublicLinks.bookingSettings(store.sync) {
                        bookURL = settings.enabled ? PublicLinks.bookingURL : nil
                    }
                }
        }
    }

    private func card(_ rows: [WinBack.Row]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Laikas sugrįžti", "Time to come back", "Пора вернуться"), trailing: "\(rows.count)")
            Text(L10n.t(
                "Klientai, kuriems laikas pakartoti paslaugą arba kurie seniai lankėsi. Kvietimas — vienu paspaudimu.",
                "Clients due for a repeat service or not seen for a while. One tap sends the invitation.",
                "Клиенты, которым пора повторить услугу или которые давно не были. Приглашение — в одно касание."
            ))
            .font(.app(size: 13))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(Array((expanded ? rows : Array(rows.prefix(collapsed))).enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().overlay(Theme.divider) }
                    rowView(row)
                }
            }

            if rows.count > collapsed {
                Button {
                    withAnimation(.snappy) { expanded.toggle() }
                } label: {
                    Text(expanded ? L10n.t("Rodyti mažiau", "Show less", "Свернуть") : L10n.t("Rodyti visus · \(rows.count)", "Show all · \(rows.count)", "Показать всех · \(rows.count)"))
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }

            if let notice {
                Text(notice)
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.success)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.success.opacity(0.1), in: .rect(cornerRadius: 10))
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
    }

    private func rowView(_ row: WinBack.Row) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock")
                .font(.app(size: 17, weight: .semibold))
                .foregroundStyle(row.kind == .repeatService ? Theme.accent : Theme.textSecondary)
                .frame(width: 40, height: 40)
                .background(row.kind == .repeatService ? Theme.accent.opacity(0.12) : Theme.surfaceElevated, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name)
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(reason(row))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            inviteButton(row, .whatsapp)
            inviteButton(row, .sms)
        }
        .padding(.vertical, 10)
    }

    private func inviteButton(_ row: WinBack.Row, _ channel: ContactChannel) -> some View {
        Button {
            invite(row, channel)
        } label: {
            Image(systemName: channel.symbol)
                .font(.app(size: 17, weight: .semibold))
                .foregroundStyle(channel.tint)
                .frame(width: 44, height: 44)
                .background(Theme.surfaceElevated, in: .circle)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(channel == .whatsapp
            ? L10n.t("Pakviesti per WhatsApp: \(row.name)", "Invite on WhatsApp: \(row.name)", "Пригласить в WhatsApp: \(row.name)")
            : L10n.t("Pakviesti SMS žinute: \(row.name)", "Invite by SMS: \(row.name)", "Пригласить по SMS: \(row.name)"))
    }

    private func reason(_ row: WinBack.Row) -> String {
        var parts: [String] = []
        if !row.vehicle.isEmpty { parts.append(row.vehicle) }
        if row.kind == .repeatService, let due = row.due {
            parts.append(row.service)
            parts.append(due < Date()
                ? L10n.t("terminas buvo \(Formatters.longDate(due))", "was due \(Formatters.longDate(due))", "срок был \(Formatters.longDate(due))")
                : L10n.t("terminas \(Formatters.longDate(due))", "due \(Formatters.longDate(due))", "срок \(Formatters.longDate(due))"))
        } else {
            parts.append(L10n.t("nesilankė \(row.months) mėn.", "no visit for \(row.months) months", "не был \(row.months) мес."))
        }
        parts.append(L10n.t("\(row.visits) viz.", "\(row.visits) visits", "\(row.visits) виз."))
        if store.role.canSeeMoney, row.spent > 0 { parts.append(Formatters.money(row.spent)) }
        return parts.joined(separator: " · ")
    }

    private func invite(_ row: WinBack.Row, _ channel: ContactChannel) {
        guard let number = PhoneNumber.international(row.phone) else {
            withAnimation { notice = L10n.t("\(row.name): neteisingas telefono numeris.", "\(row.name): the phone number is not valid.", "\(row.name): неверный номер телефона.") }
            return
        }
        let text = WinBack.text(row, studio: store.studioProfile.displayName, bookURL: bookURL)
        guard let url = channel.url(phone: number, text: text) else { return }
        openURL(url)
        store.addLead(WinBack.lead(row, channel: channel == .whatsapp ? "WhatsApp" : "SMS"))
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        let first = row.name.split(separator: " ").first.map(String.init) ?? row.name
        withAnimation {
            notice = L10n.t(
                "\(first) pakviestas. Priminimas paskambinti — po 3 dienų, Užklausose.",
                "\(first) invited. A call-back reminder is in Leads in 3 days.",
                "\(first) приглашён. Напоминание перезвонить — через 3 дня, в Заявках."
            )
        }
    }
}
