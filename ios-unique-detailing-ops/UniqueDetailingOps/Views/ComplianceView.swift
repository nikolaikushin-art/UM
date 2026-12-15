import SwiftUI

/// Studio → Security → Compliance. The manager's one-glance answer to
/// «is the studio in order?»: which document version people agreed to, how many
/// requests are open, how long the journal is kept, what the app depends on.
///
/// Deliberately a report, not a control panel — nothing here changes data.
struct ComplianceView: View {
    @Environment(AppStore.self) private var store

    private var summary: AppStore.ComplianceSummary { store.complianceSummary }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                headlineCard
                requestsCard
                consentCard
                retentionCard
                dependenciesCard
                checklistCard
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 8)
            .padding(.bottom, 32)
            .scrollPageWidth(720)
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(L10n.t("Atitiktis", "Compliance", "Соответствие"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    // MARK: - Headline

    private var headlineCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(
                title: L10n.t("Būsena", "Status", "Состояние"),
                trailing: summary.environment.title
            )

            HStack(spacing: 12) {
                StatBlock(
                    caption: L10n.t("Atvirų prašymų", "Open requests", "Обращений открыто"),
                    value: "\(summary.openRequests)",
                    tint: summary.openRequests > 0 ? Theme.warning : Theme.textPrimary
                )
                StatBlock(
                    caption: L10n.t("Pavėluota", "Overdue", "Просрочено"),
                    value: "\(summary.overdueRequests)",
                    tint: summary.overdueRequests > 0 ? Theme.accent : Theme.success
                )
            }

            HStack(spacing: 12) {
                StatBlock(
                    caption: L10n.t("Įrašų žurnale", "Journal entries", "Записей в журнале"),
                    value: "\(summary.auditEntries)"
                )
                StatBlock(
                    caption: L10n.t("Trečiųjų šalių paslaugų", "Third-party services", "Сторонних сервисов"),
                    value: "\(summary.thirdPartyServices)",
                    tint: summary.thirdPartyServices == 0 ? Theme.success : Theme.warning
                )
            }

            Divider().background(Theme.divider)

            Text(summary.dataResidency)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 16)
    }

    // MARK: - Requests

    private var requestsCard: some View {
        NavigationLink {
            DataRequestsView()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 17))
                    .foregroundStyle(summary.overdueRequests > 0 ? Theme.accent : Theme.textSecondary)
                    .frame(width: 44, height: 44)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.t("Duomenų prašymai", "Data subject requests", "Обращения по данным"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(requestsSubtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
            .brandCard(padding: 12)
        }
        .buttonStyle(.pressable)
    }

    private var requestsSubtitle: String {
        if summary.overdueRequests > 0 {
            return L10n.t(
                "Pavėluota: \(summary.overdueRequests) — atsakykite šiandien", "\(summary.overdueRequests) overdue — answer today", "\(summary.overdueRequests) просрочено — ответьте сегодня"
            )
        }
        if summary.openRequests > 0 {
            return L10n.t("Vykdoma: \(summary.openRequests)", "\(summary.openRequests) in progress", "\(summary.openRequests) в работе")
        }
        return L10n.t("Atvirų prašymų nėra", "No open requests", "Открытых обращений нет")
    }

    // MARK: - Consent

    private var consentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: L10n.t("Sutikimai", "Consents", "Согласия"),
                trailing: L10n.t("red. \(summary.policyVersion)", "v\(summary.policyVersion)", "ред. \(summary.policyVersion)")
            )

            InfoRow(
                symbol: "checkmark.seal",
                title: L10n.t("Galiojančių", "Active", "Действующих"),
                value: "\(summary.consentsGranted)",
                tint: Theme.success
            )
            InfoRow(
                symbol: "xmark.seal",
                title: L10n.t("Atšauktų", "Revoked", "Отозванных"),
                value: "\(summary.consentsRevoked)"
            )
            InfoRow(
                symbol: "person.badge.key",
                title: L10n.t("Aktyvių sesijų", "Active sessions", "Активных сессий"),
                value: "\(summary.activeSessions)"
            )
            InfoRow(
                symbol: "exclamationmark.shield",
                title: L10n.t("Nepavykusių prisijungimų", "Failed sign-ins", "Неудачных входов"),
                value: "\(summary.failedSignIns)",
                tint: summary.failedSignIns > 0 ? Theme.warning : Theme.textPrimary
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 16)
    }

    // MARK: - Retention

    private var retentionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Saugojimo terminai", "Retention", "Сроки хранения"))

            retentionRow(
                L10n.t("Veiksmų žurnalas", "Action journal", "Журнал действий"),
                L10n.t("\(summary.retentionDays) d.", "\(summary.retentionDays) days", "\(summary.retentionDays) дней")
            )
            Divider().background(Theme.divider)
            retentionRow(
                L10n.t("Užsakymai ir mokėjimai", "Orders and payments", "Заказы и платежи"),
                L10n.t("10 metų — buhalterinė apskaita", "10 years — accounting records", "10 лет — бухгалтерский учёт")
            )
            Divider().background(Theme.divider)
            retentionRow(
                L10n.t("Nuotraukos ir parašai", "Photos and signatures", "Фото и подписи"),
                L10n.t("iki užsakymo pašalinimo", "until the order is deleted", "до удаления заказа")
            )
            Divider().background(Theme.divider)
            retentionRow(
                L10n.t("Pranešimai", "Notifications", "Уведомления"),
                L10n.t("paskutinės 40", "last 40", "последние 40")
            )
            Divider().background(Theme.divider)
            retentionRow(
                L10n.t("Sutikimai", "Consents", "Согласия"),
                L10n.t("visa istorija", "full history", "вся история")
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 16)
    }

    private func retentionRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Dependencies

    private var dependenciesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Priklausomybės", "Dependencies", "Зависимости"))

            Text(L10n.t(
                "Programėlė nenaudoja trečiųjų šalių SDK; vienintelis tinklo ryšys — studijos sinchronizavimas su studijos serveriu.", "The app links no third-party SDK; its only network traffic is studio sync with the studio's own server.", "Приложение не подключает сторонние SDK; единственный сетевой трафик — синхронизация с сервером студии."
            ))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            Divider().background(Theme.divider)

            InfoRow(symbol: "internaldrive", title: L10n.t("Saugykla", "Storage", "Хранилище"), value: store.backend.displayName)
            InfoRow(
                symbol: "creditcard",
                title: L10n.t("Mokėjimų priėmimas", "Take payments", "Приём оплат"),
                value: store.paymentProvider.displayName
            )
            InfoRow(
                symbol: "message",
                title: "SMS",
                value: store.smsService.activeProvider?.displayName ?? L10n.t("nesukonfigūruota", "not configured", "не настроен")
            )
            InfoRow(symbol: "bell", title: L10n.t("Pranešimai", "Notifications", "Уведомления"), value: store.pushService.displayName)
            InfoRow(
                symbol: "chart.bar",
                title: L10n.t("Analitika", "Analytics", "Аналитика"),
                value: store.analyticsSink.displayName
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 16)
    }

    // MARK: - Operator checklist

    private var checklistCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Duomenų valdytojo kontrolinis sąrašas", "Data controller checklist", "Чек-лист контролёра данных"))

            Text(L10n.t(
                "Techninius punktus įgyvendina programėlė. Organizacinius užduotis studija užbaigia kartu su teisininku.", "Technical items are handled by the app. Organisational items are closed by the studio and its lawyer.", "Технические пункты выполнены приложением. Отмеченные как организационные закрывает студия вместе с юристом."
            ))
            .font(.system(size: 12))
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(Array(Self.checklist.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: item.isTechnical ? "checkmark.circle.fill" : "circle.dashed")
                            .font(.system(size: 14))
                            .foregroundStyle(item.isTechnical ? Theme.success : Theme.warning)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(item.isTechnical
                                 ? L10n.t("Įgyvendinta programėlėje", "Implemented in the app", "Реализовано в приложении")
                                 : L10n.t("Studijos organizacinė užduotis", "Studio's organisational task", "Организационная задача студии"))
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    if index < Self.checklist.count - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 16)
    }

    private struct ChecklistItem {
        let title: String
        let isTechnical: Bool
    }

    /// Mirrors the GDPR readiness list in `PRIVACY_ARCHITECTURE.md`. Honest by
    /// design: everything the app cannot do itself is marked as the studio's job.
    private static var checklist: [ChecklistItem] {
        [
            ChecklistItem(
                title: L10n.t("Apibrėžtos duomenų kategorijos ir tvarkymo tikslai", "Data categories and purposes defined", "Определены категории данных и цели обработки"),
                isTechnical: true
            ),
            ChecklistItem(
                title: L10n.t("Sutikimai renkami atskirai ir versijuojami", "Consents collected separately and versioned", "Согласия собираются отдельно и версионируются"),
                isTechnical: true
            ),
            ChecklistItem(
                title: L10n.t("Nustatyti saugojimo terminai ir automatinis valymas", "Retention periods and auto-purge in place", "Определены сроки хранения и автоочистка"),
                isTechnical: true
            ),
            ChecklistItem(
                title: L10n.t("Įgyvendinti eksportas, nuasmeninimas ir ištrynimas", "Export, anonymisation and deletion implemented", "Реализованы выгрузка, обезличивание и удаление"),
                isTechnical: true
            ),
            ChecklistItem(
                title: L10n.t("Veiksmai fiksuojami žurnale", "Actions recorded in the journal", "Действия фиксируются в журнале"),
                isTechnical: true
            ),
            ChecklistItem(
                title: L10n.t("Nustatytas asmens duomenų valdytojas", "Personal data controller designated", "Определён контролёр персональных данных"),
                isTechnical: false
            ),
            ChecklistItem(
                title: L10n.t("Dokumentus patikrino teisininkas", "Documents reviewed by a lawyer", "Документы проверены юристом"),
                isTechnical: false
            ),
            ChecklistItem(
                title: L10n.t("Parengtas duomenų tvarkymo veiklos įrašų registras (BDAR 30 str.)", "Record of processing activities prepared (GDPR Art. 30)", "Подготовлен реестр операций обработки (ст. 30 GDPR)"),
                isTechnical: false
            ),
            ChecklistItem(
                title: L10n.t("Paskirtas atsakingas už asmens duomenų tvarkymą asmuo", "Person responsible for processing appointed", "Назначен ответственный за обработку ПДн"),
                isTechnical: false
            ),
        ]
    }
}
