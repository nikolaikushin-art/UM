import SwiftUI

/// The studio's action journal: who did what and when. Read-only by design —
/// entries are never edited, only aged out by the retention policy.
struct AuditJournalView: View {
    @Environment(AppStore.self) private var store

    @State private var group: AuditGroup = .all
    @State private var isShowingRetention: Bool = false

    private var events: [AuditEvent] {
        Array(store.auditEvents(group: group).prefix(300))
    }

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 12) {
                    filterBar

                    if events.isEmpty {
                        EmptyStateView(
                            systemImage: "list.bullet.rectangle.portrait",
                            title: L10n.t("Įrašų nėra", "No records", "Записей нет"),
                            message: L10n.t("Čia atsiras darbuotojų veiksmai: priėmimai, mokėjimai, sąskaitos, prisijungimai.", "Staff actions will appear here: check-ins, payments, invoices, sign-ins.", "Здесь появятся действия сотрудников: приёмка, оплаты, счета, входы в систему.")
                        )
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(events.enumerated()), id: \.element.id) { index, event in
                                row(event)
                                if index < events.count - 1 {
                                    Divider().background(Theme.divider)
                                }
                            }
                        }
                        .brandCard(padding: 12)

                        retentionNote
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .readablePageWidth(720)
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(L10n.t("Veiksmų žurnalas", "Audit journal", "Журнал действий"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .confirmationDialog(L10n.t("Kiek laiko saugoti žurnalą?", "How long to keep the journal?", "Сколько хранить журнал?"), isPresented: $isShowingRetention, titleVisibility: .visible) {
            Button(L10n.t("30 dienų", "30 days", "30 дней")) { store.setAuditRetention(days: 30) }
            Button(L10n.t("90 dienų", "90 days", "90 дней")) { store.setAuditRetention(days: 90) }
            Button(L10n.t("180 dienų", "180 days", "180 дней")) { store.setAuditRetention(days: 180) }
            Button(L10n.t("365 dienos", "365 days", "365 дней")) { store.setAuditRetention(days: 365) }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(AuditGroup.allCases, id: \.self) { option in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { group = option }
                        UISelectionFeedbackGenerator().selectionChanged()
                    } label: {
                        Text(option.title)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(group == option ? .white : Theme.textSecondary)
                            .padding(.horizontal, 14)
                            .frame(height: 34)
                            .background(group == option ? Theme.accent : Theme.surfaceElevated, in: Capsule())
                    }
                    .buttonStyle(.pressable)
                }
            }
        }
        .contentMargins(.horizontal, 0)
    }

    private func row(_ event: AuditEvent) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: event.action.symbol)
                .font(.system(size: 13))
                .foregroundStyle(event.action.isSecurity ? Theme.accent : Theme.textSecondary)
                .frame(width: 32, height: 32)
                .background(Theme.surfaceElevated, in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(event.action.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)

                if !event.object.isEmpty {
                    Text(event.object)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !event.details.isEmpty {
                    Text(event.details)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("\(event.actorName) · \(event.actorRole.title)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
            }

            Spacer(minLength: 6)

            Text(Formatters.historyDate(event.date))
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.vertical, 10)
    }

    private var retentionNote: some View {
        Button {
            isShowingRetention = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textTertiary)
                Text(L10n.t("Senesni nei \(store.settings.auditRetentionDays) d. įrašai šalinami automatiškai", "Records older than \(store.settings.auditRetentionDays) days are deleted automatically", "Записи старше \(store.settings.auditRetentionDays) дней удаляются автоматически"))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Text(L10n.t("keisti", "change", "изменить"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
        }
        .buttonStyle(.pressable)
        .disabled(!store.can(.dataPurge))
    }
}
