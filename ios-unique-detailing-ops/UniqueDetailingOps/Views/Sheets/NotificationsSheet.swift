import SwiftUI

/// Operational alert centre: job assignments, low stock and shift events.
struct NotificationsSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                if store.notifications.isEmpty {
                    EmptyStateView(
                        systemImage: "bell.slash",
                        title: L10n.t("Pranešimų nėra", "No notifications", "Уведомлений нет"),
                        message: L10n.t("Čia atsiras naujos užduotys, sandėlio likučiai ir pamainos įvykiai.", "New tasks, stock levels and shift events will appear here.", "Здесь появятся новые задачи, остатки склада и события смены.")
                    )
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(store.notifications) { notification in
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: notification.kind.symbol)
                                        .font(.system(size: 14))
                                        .foregroundStyle(notification.isRead ? Theme.textTertiary : Theme.accent)
                                        .frame(width: 36, height: 36)
                                        .background(Theme.surfaceElevated, in: Circle())

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(notification.title)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(Theme.textPrimary)
                                        Text(notification.message)
                                            .font(.system(size: 13))
                                            .foregroundStyle(Theme.textSecondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text(Formatters.time(notification.date))
                                            .font(.system(size: 11))
                                            .monospacedDigit()
                                            .foregroundStyle(Theme.textTertiary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .brandCard()
                            }
                        }
                        .padding(Theme.gutter)
                    }
                }
            }
            .navigationTitle(L10n.t("Pranešimai", "Notifications", "Уведомления"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Išvalyti", "Clear", "Очистить")) { store.clearNotifications() }
                        .foregroundStyle(Theme.accent)
                        .disabled(store.notifications.isEmpty)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .onAppear { store.markNotificationsRead() }
    }
}
