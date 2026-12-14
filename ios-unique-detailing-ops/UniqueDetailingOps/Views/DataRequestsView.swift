import SwiftUI

/// Data subject requests (GDPR). A client asks for a copy, a correction, deletion
/// or withdraws consent — the studio must answer within one month and prove it did.
/// This screen is that proof.
struct DataRequestsView: View {
    @Environment(AppStore.self) private var store

    @State private var isAddingRequest: Bool = false
    @State private var selected: DataRequest?

    var body: some View {
        Group {
            ScrollView {
                VStack(spacing: 12) {
                    if store.dataRequests.isEmpty {
                        EmptyStateView(
                            systemImage: "envelope.badge.shield.half.filled",
                            title: L10n.t("Prašymų nėra", "No requests", "Обращений нет"),
                            message: L10n.t(
                                "Čia atsiras klientų prašymai pateikti, ištaisyti ar ištrinti jų duomenis.", "Client requests to provide, correct or delete their data will appear here.", "Здесь появятся просьбы клиентов выдать, исправить или удалить их данные."
                            )
                        )
                    } else {
                        ForEach(store.sortedDataRequests) { request in
                            Button {
                                selected = request
                            } label: {
                                requestRow(request)
                            }
                            .buttonStyle(.pressable)
                        }
                    }

                    deadlineNote
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .readablePageWidth(720)
            }
            .safeAreaInset(edge: .bottom) {
                if store.can(.dataRequestsManage) {
                    PrimaryActionButton(
                        title: L10n.t("Užregistruoti prašymą", "Log a request", "Принять обращение"),
                        systemImage: "plus"
                    ) {
                        isAddingRequest = true
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
        }
        .background(Theme.canvas.ignoresSafeArea())
        .navigationTitle(L10n.t("Prašymai", "Requests", "Обращения"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $isAddingRequest) { NewDataRequestSheet() }
        .sheet(item: $selected) { request in
            DataRequestDetailSheet(request: request)
        }
    }

    private func requestRow(_ request: DataRequest) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: request.kind.symbol)
                .font(.system(size: 15))
                .foregroundStyle(request.isOverdue ? Theme.accent : Theme.textSecondary)
                .frame(width: 38, height: 38)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 4) {
                Text(request.kind.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(request.subjectName)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                Text(statusLine(request))
                    .font(.system(size: 11))
                    .foregroundStyle(request.isOverdue ? Theme.accent : Theme.textTertiary)
            }

            Spacer(minLength: 6)

            Text(request.status.title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(request.status.isOpen ? Theme.warning : Theme.success)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    (request.status.isOpen ? Theme.warning : Theme.success).opacity(0.15),
                    in: Capsule()
                )
        }
        .brandCard(padding: 12)
    }

    private func statusLine(_ request: DataRequest) -> String {
        if request.isOverdue {
            return L10n.t("Pavėluota — atsakykite nedelsiant", "Overdue — answer immediately", "Просрочено — ответьте немедленно")
        }
        if !request.status.isOpen {
            return L10n.t(
                "Uždaryta \(Formatters.historyDate(request.resolvedAt ?? request.createdAt))", "Closed \(Formatters.historyDate(request.resolvedAt ?? request.createdAt))", "Закрыто \(Formatters.historyDate(request.resolvedAt ?? request.createdAt))"
            )
        }
        return L10n.t(
            "Gauta \(Formatters.historyDate(request.createdAt)) · liko \(request.daysRemaining) d.", "Received \(Formatters.historyDate(request.createdAt)) · \(request.daysRemaining) days left", "Принято \(Formatters.historyDate(request.createdAt)) · осталось \(request.daysRemaining) дн."
        )
    }

    private var deadlineNote: some View {
        Text(L10n.t(
            "Atsakymo į prašymą terminas — \(DataRequest.responseWindowDays) d. nuo gavimo dienos (BDAR 12 str.). Prieš pateikiant duomenis tikrinama prašytojo tapatybė.", "The response window is \(DataRequest.responseWindowDays) days from receipt (GDPR Art. 12). Verify the requester's identity before releasing data.", "Срок ответа на обращение — \(DataRequest.responseWindowDays) дней с даты получения (ст. 12 GDPR). Личность заявителя проверяется до выдачи данных."
        ))
        .font(.system(size: 11))
        .foregroundStyle(Theme.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 6)
        .padding(.horizontal, 4)
    }
}

// MARK: - New request

struct NewDataRequestSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var kind: DataRequestKind = .access
    @State private var subjectName: String = ""
    @State private var linkedClientID: UUID?
    @State private var note: String = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        kindCard
                        subjectCard
                        noteCard

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(
                        title: L10n.t("Užregistruoti prašymą", "Log request", "Принять обращение"),
                        systemImage: "checkmark",
                        isEnabled: !subjectName.trimmingCharacters(in: .whitespaces).isEmpty
                    ) {
                        submit()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Naujas prašymas", "New request", "Новое обращение"))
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
    }

    private var kindCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Ko prašo klientas", "What the client asks for", "Что просит клиент"))

            VStack(spacing: 0) {
                ForEach(Array(DataRequestKind.allCases.enumerated()), id: \.element) { index, item in
                    Button {
                        kind = item
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: kind == item ? "largecircle.fill.circle" : "circle")
                                .font(.system(size: 17))
                                .foregroundStyle(kind == item ? Theme.accent : Theme.textTertiary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(item.explanation)
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.pressable)

                    if index < DataRequestKind.allCases.count - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }
        }
        .brandCard(padding: 16)
    }

    private var subjectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Prašytojas", "Requester", "Заявитель"))

            TextField("", text: $subjectName, prompt: Text(L10n.t("Kliento vardas", "Client name", "Имя клиента"))
                .foregroundStyle(Theme.textTertiary))
                .font(.system(size: 16))
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))

            if !store.customers.isEmpty {
                Text(L10n.t("Susieti su kliento kortele", "Link to a client card", "Связать с карточкой клиента"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(matchingClients) { customer in
                            Button {
                                linkedClientID = linkedClientID == customer.id ? nil : customer.id
                                if linkedClientID == customer.id {
                                    subjectName = customer.fullName
                                }
                            } label: {
                                Text(customer.fullName)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(linkedClientID == customer.id ? .white : Theme.textSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        linkedClientID == customer.id ? Theme.accent : Theme.surfaceElevated,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }
                .contentMargins(.horizontal, 0)
            }
        }
        .brandCard(padding: 16)
    }

    /// Narrow the picker as the name is typed, so a long client list stays usable.
    private var matchingClients: [Customer] {
        let query = subjectName.trimmingCharacters(in: .whitespaces)
        guard query.count >= 2 else { return Array(store.customers.prefix(8)) }
        return store.customers
            .filter { $0.fullName.localizedStandardContains(query) }
            .prefix(8)
            .map { $0 }
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Komentaras", "Note", "Комментарий"))

            TextEditor(text: $note)
                .font(.system(size: 15))
                .foregroundStyle(Theme.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(height: 100)
                .padding(10)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
        }
        .brandCard(padding: 16)
    }

    private func submit() {
        do {
            try store.openDataRequest(
                kind: kind,
                subjectName: subjectName,
                subjectID: linkedClientID,
                note: note
            )
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Request detail

struct DataRequestDetailSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let request: DataRequest

    @State private var exportPayload: ExportPayload?

    /// Re-read from the store so the sheet reflects a status change immediately.
    private var current: DataRequest {
        store.dataRequests.first { $0.id == request.id } ?? request
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        summaryCard
                        if let subjectID = current.subjectID, store.can(.dataExport) {
                            clientActionsCard(subjectID: subjectID)
                        }
                        if store.can(.dataRequestsManage), current.status.isOpen {
                            statusCard
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle(current.kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(item: $exportPayload) { payload in
                ExportPreviewSheet(payload: payload)
            }
        }
        .brandAppearance()
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: current.subjectName, trailing: current.status.title)

            InfoRow(
                symbol: "calendar",
                title: L10n.t("Priimta", "Received", "Принято"),
                value: Formatters.historyDate(current.createdAt)
            )
            InfoRow(
                symbol: "person",
                title: L10n.t("Priėmė", "Logged by", "Принял"),
                value: current.createdBy
            )
            InfoRow(
                symbol: "clock",
                title: L10n.t("Atsakyti iki", "Answer by", "Ответить до"),
                value: Formatters.historyDate(current.dueAt),
                tint: current.isOverdue ? Theme.accent : Theme.textPrimary
            )
            if let resolvedAt = current.resolvedAt {
                InfoRow(
                    symbol: "checkmark.circle",
                    title: L10n.t("Uždaryta", "Closed", "Закрыто"),
                    value: "\(Formatters.historyDate(resolvedAt)) · \(current.resolvedBy)",
                    tint: Theme.success
                )
            }

            if !current.note.isEmpty {
                Divider().background(Theme.divider)
                Text(current.note)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .brandCard(padding: 16)
    }

    private func clientActionsCard(subjectID: UUID) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Veiksmai su duomenimis", "Data actions", "Действия с данными"))

            Button {
                let json = store.exportClientJSON(customerID: subjectID)
                guard !json.isEmpty else { return }
                exportPayload = ExportPayload(
                    title: L10n.t("Kliento duomenys", "Client data", "Данные клиента"),
                    fileName: "client-\(subjectID.uuidString.prefix(8)).json",
                    text: json
                )
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 14))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Eksportuoti kliento duomenis", "Export client data", "Выгрузить данные клиента"))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(L10n.t("JSON: kontaktai, automobiliai, užsakymai, mokėjimai", "JSON: contacts, cars, orders, payments", "JSON: контакты, машины, заказы, платежи"))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    Spacer()
                }
                .padding(.vertical, 8)
            }
            .buttonStyle(.pressable)

            if current.kind == .deletion, store.can(.dataPurge) {
                Divider().background(Theme.divider)
                Button {
                    store.anonymizeCustomer(id: subjectID)
                    store.advanceDataRequest(id: current.id, to: .completed)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "person.crop.circle.badge.xmark")
                            .font(.system(size: 14))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L10n.t("Nuasmeninti ir uždaryti", "Anonymise and close", "Обезличить и закрыть"))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                            Text(L10n.t(
                                "Asmens duomenys ištrinami, finansiniai išsaugomi", "Personal data is erased, financial records are kept", "Персональные данные стираются, финансовые сохраняются"
                            ))
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.pressable)
            }
        }
        .brandCard(padding: 16)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Eiga", "Progress", "Ход обработки"))

            VStack(spacing: 0) {
                ForEach(Array(DataRequestStatus.allCases.enumerated()), id: \.element) { index, status in
                    // Only a manager may close a request; reception moves it along.
                    let isClosing = !status.isOpen
                    if !isClosing || store.can(.dataPurge) {
                        Button {
                            store.advanceDataRequest(id: current.id, to: status)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: current.status == status ? "largecircle.fill.circle" : "circle")
                                    .font(.system(size: 16))
                                    .foregroundStyle(current.status == status ? Theme.accent : Theme.textTertiary)
                                Text(status.title)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                            }
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.pressable)

                        if index < DataRequestStatus.allCases.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
        }
        .brandCard(padding: 16)
    }
}
