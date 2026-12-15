import SwiftUI

/// Team → Staff and access. Only the manager gets here: adding a
/// colleague, changing a role, closing access and issuing a new starting
/// password. Nothing here ever shows or recovers an existing password.
struct StaffManagementView: View {
    @Environment(AppStore.self) private var store

    @State private var isAddingStaff: Bool = false
    @State private var roleCandidate: StaffMember?
    @State private var deactivateCandidate: StaffMember?
    @State private var resetCandidate: StaffMember?
    @State private var errorMessage: String?

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 14) {
                    if let errorMessage {
                        InlineErrorBanner(message: errorMessage)
                    }

                    summaryCard
                    activeCard

                    if !store.formerStaff.isEmpty {
                        formerCard
                    }

                    explanationCard
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                // 16, not 100: the action bar below is a safe-area inset, so SwiftUI
                // already reserves its height. The old hand-added 100 stacked on top
                // of that and left a dead band under the last card.
                .padding(.bottom, 16)
                .scrollPageWidth(720)
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryActionButton(title: L10n.t("Pridėti darbuotoją", "Add staff member", "Добавить сотрудника"), systemImage: "person.badge.plus") {
                    isAddingStaff = true
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 10)
                .padding(.bottom, 8)
                .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(L10n.t("Darbuotojai ir prieiga", "Staff and access", "Сотрудники и доступ"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $isAddingStaff) {
            AddStaffSheet()
        }
        .sheet(item: $resetCandidate) { member in
            ResetPasswordSheet(member: member)
        }
        .confirmationDialog(
            L10n.t("Darbuotojo rolė", "Staff role", "Роль сотрудника"),
            isPresented: Binding(
                get: { roleCandidate != nil },
                set: { if !$0 { roleCandidate = nil } }
            ),
            titleVisibility: .visible
        ) {
            ForEach(StaffRole.allCases, id: \.self) { role in
                Button(role.title) {
                    if let member = roleCandidate {
                        apply { try store.updateStaffRole(id: member.id, role: role) }
                    }
                    roleCandidate = nil
                }
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { roleCandidate = nil }
        } message: {
            Text(roleCandidate?.fullName ?? "")
        }
        .confirmationDialog(
            L10n.t("Uždaryti prieigą darbuotojui?", "Close this staff member's access?", "Закрыть доступ сотруднику?"),
            isPresented: Binding(
                get: { deactivateCandidate != nil },
                set: { if !$0 { deactivateCandidate = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(L10n.t("Uždaryti prieigą", "Close access", "Закрыть доступ"), role: .destructive) {
                if let member = deactivateCandidate {
                    apply { try store.deactivateStaff(id: member.id) }
                }
                deactivateCandidate = nil
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { deactivateCandidate = nil }
        } message: {
            Text(L10n.t("\(deactivateCandidate?.fullName ?? "") nebegalės prisijungti. Jo užsakymai, pamainos ir žurnalo įrašai išliks — tai studijos dokumentai.", "\(deactivateCandidate?.fullName ?? "") will no longer be able to sign in. Their orders, shifts and journal records remain — they are studio documents.", "\(deactivateCandidate?.fullName ?? "") больше не сможет войти. Его заказы, смены и записи в журнале останутся — это документы студии."))
        }
    }

    // MARK: - Cards

    private var summaryCard: some View {
        HStack(spacing: 0) {
            StatBlock(caption: L10n.t("Dirba", "Active", "Работают"), value: "\(store.activeStaff.count)", tint: Theme.accent)
            Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                .padding(.horizontal, 12)
            StatBlock(
                caption: L10n.t("Vadovų", "Managers", "Руководителей"),
                value: "\(store.activeStaff.filter { $0.role == .manager }.count)"
            )
        }
        .brandCard(padding: 16)
    }

    private var activeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Dirba dabar", "Working now", "Работают сейчас"))

            VStack(spacing: 0) {
                ForEach(Array(store.activeStaff.enumerated()), id: \.element.id) { index, member in
                    staffRow(member)
                    if index < store.activeStaff.count - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .brandCard()
    }

    private func staffRow(_ member: StaffMember) -> some View {
        let isSelf = member.id == store.account?.id

        return HStack(spacing: 12) {
            Text(member.initials)
                .font(.app(size: 13, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 40, height: 40)
                .background(Theme.surfaceElevated, in: Circle())
                .overlay {
                    Circle().strokeBorder(
                        isSelf ? Theme.accent : Theme.divider,
                        lineWidth: isSelf ? 1.5 : 1
                    )
                }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(member.fullName)
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    if isSelf {
                        Text(L10n.t("jūs", "you", "вы"))
                            .font(.app(size: 10, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.accent, in: Capsule())
                    }
                }
                Text("\(member.role.title) · \(member.email)")
                    .font(.app(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Menu {
                Button {
                    roleCandidate = member
                } label: {
                    Label(L10n.t("Keisti rolę", "Change role", "Сменить роль"), systemImage: "person.2.badge.gearshape")
                }
                Button {
                    resetCandidate = member
                } label: {
                    Label(L10n.t("Išduoti naują slaptažodį", "Issue new password", "Выдать новый пароль"), systemImage: "key.horizontal")
                }
                Divider()
                Button(role: .destructive) {
                    deactivateCandidate = member
                } label: {
                    Label(L10n.t("Uždaryti prieigą", "Close access", "Закрыть доступ"), systemImage: "person.badge.minus")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.app(size: 18))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel(L10n.t("Darbuotojo veiksmai", "Staff member actions", "Действия с сотрудником"))
        }
        .padding(.vertical, 9)
    }

    private var formerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Nebedirba", "No longer working", "Больше не работают"), trailing: "\(store.formerStaff.count)")

            ForEach(store.formerStaff) { member in
                HStack(spacing: 12) {
                    Image(systemName: "person.badge.minus")
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 40, height: 40)
                        .background(Theme.surfaceElevated, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.fullName)
                            .font(.app(size: 14, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                        Text(L10n.t("Prieiga uždaryta · \(member.role.title)", "Access closed · \(member.role.title)", "Доступ закрыт · \(member.role.title)"))
                            .font(.app(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    Spacer()
                }
                .padding(.vertical, 7)
            }
        }
        .brandCard()
    }

    private var explanationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "lock.shield")
                    .font(.app(size: 12))
                Text(L10n.t("Kaip veikia slaptažodžiai", "How passwords work", "Как устроены пароли"))
                    .font(.app(size: 12, weight: .bold))
            }
            .foregroundStyle(Theme.textSecondary)

            Text(L10n.t("Darbuotojui nustatote tik pradinį slaptažodį. Pirmą kartą prisijungęs jis privalo pakeisti jį savuoju — po to slaptažodį žino tik jis.\n\nSlaptažodžiai saugomi apsaugotoje įrenginio saugykloje ir negali būti perskaityti atgal: nei jūs, nei mes negalime sužinoti svetimo slaptažodžio. Pamiršto slaptažodžio neatkuriame — išduodamas naujas pradinis.", "You only set a starting password for a staff member. At first sign-in they must replace it with their own — from then on only they know it.\n\nPasswords are kept in the device's protected storage and cannot be read back: neither you nor we can learn someone else's password. A forgotten password is not recovered; a new starting one is issued.", "Вы задаёте сотруднику только стартовый пароль. При первом входе он обязан заменить его на свой — после этого пароль знает только он.\n\nПароли хранятся в защищённом хранилище устройства и не читаются обратно: ни вы, ни мы не можем узнать чужой пароль. Забытый пароль не восстанавливают, а выдают новый стартовый."))
            .font(.app(size: 12))
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard(padding: 14)
    }

    private func apply(_ action: () throws -> Void) {
        do {
            try action()
            errorMessage = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}
