import SwiftUI
import PhotosUI

/// The order workspace — the single card that carries a car from booking to
/// handover: check-in with signature, checklist with per-step timers, materials
/// taken from the warehouse, before/after photos, payments, invoice and the
/// full history of who did what.
struct JobDetailView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID
    /// True when shown as the right-hand panel of the tablet split layout,
    /// where the screen already has navigation chrome from the list side.
    var isEmbedded: Bool = false

    @State private var isAddingMaterial: Bool = false
    @State private var isEditingNotes: Bool = false
    @State private var confirmDelete = false
    @State private var deleteRefused = false
    @State private var photoStage: PhotoStage = .before
    @State private var photoItem: PhotosPickerItem?
    @State private var isShowingCamera: Bool = false
    @State private var previewPhoto: JobPhoto?
    @State private var isConfirmingComplete: Bool = false
    @State private var isShowingCheckIn: Bool = false
    @State private var isShowingHandover: Bool = false
    @State private var isShowingPayment: Bool = false
    @State private var isShowingDiscount: Bool = false
    @State private var isShowingInvoice: Bool = false
    @State private var refundCandidate: Payment?
    @State private var paymentError: String?
    /// Generated document waiting for the system share / print sheet.
    @State private var document: ShareableDocument?

    private var job: Job? { store.job(id: jobID) }

    private var canSeeMoney: Bool { store.role.canSeeMoney }
    private var isFrontDesk: Bool { store.role.runsFrontDesk }

    var body: some View {
        Group {
            if let job {
                ScrollView {
                    VStack(spacing: 14) {
                        header(job)

                        if job.status == .scheduled && isFrontDesk {
                            checkInCard
                        }

                        if job.status.isInStudio || job.status == .done {
                            checklistCard(job)
                            materialsCard(job)
                            photosCard(job)
                        }

                        // Report page and warranty certificate for the client.
                        if (job.status == .ready || job.status == .done || !job.photos.isEmpty), PublicLinks.available(store.sync) {
                            ClientLinksCard(job: job)
                        }

                        if canSeeMoney {
                            moneyCard(job)
                        }

                        if job.status == .ready && isFrontDesk {
                            handoverCard
                        }

                        notesCard(job)
                        customerCard(job)
                        historyCard(job)
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, isEmbedded ? 12 : 0)
                    // The action bar below is a safe-area inset and reserves its
                    // own height; the old 110 stacked on top and left a dead band.
                    .padding(.bottom, 16)
                    .scrollPageWidth()
                }
                .safeAreaInset(edge: .bottom) {
                    if let action = bottomAction(job) {
                        action
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: job.status)
            } else {
                EmptyStateView(
                    systemImage: "questionmark.folder",
                    title: L10n.t("Užsakymas nerastas", "Order not found", "Заказ не найден"),
                    message: L10n.t("Galbūt jis buvo pašalintas.", "It may have been deleted.", "Возможно, он был удалён.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            L10n.t("Pašalinti užsakymą? To atšaukti nebus galima.", "Delete the order? This cannot be undone.", "Удалить заказ? Отменить будет нельзя."),
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button(L10n.t("Pašalinti", "Delete", "Удалить"), role: .destructive) {
                if store.deleteJob(id: jobID) == nil {
                    if !isEmbedded { dismiss() }
                } else {
                    deleteRefused = true
                }
            }
        }
        .alert(L10n.t("Ištrinti negalima", "Can't delete", "Удалить нельзя"), isPresented: $deleteRefused) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(L10n.t("Užsakymas turi mokėjimą arba sąskaitą — pagal apskaitos taisykles jo ištrinti negalima. Jei mokėjimas klaidingas, pirmiau jį grąžinkite; išrašytos sąskaitos lieka visada.", "This order has a payment or an invoice, so accounting rules don't allow deleting it. If the payment was a mistake, refund it first; issued invoices always stay.", "У заказа есть оплата или счёт — по правилам бухучёта его удалить нельзя. Если оплата ошибочная, сначала оформите возврат; выписанные счета остаются всегда."))
        }
        .toolbar {
            if !isEmbedded {
                ToolbarItem(placement: .topBarTrailing) {
                    if job != nil {
                        jobMenu
                    }
                }
            }
        }
        .toolbarBackground(Theme.canvas, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $isAddingMaterial) {
            AddMaterialSheet(jobID: jobID)
        }
        .sheet(isPresented: $isEditingNotes) {
            NotesEditorSheet(jobID: jobID)
        }
        .sheet(isPresented: $isShowingCamera) {
            CameraCaptureView { data in
                store.addPhoto(jobID: jobID, stage: photoStage, data: data)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $isShowingCheckIn) {
            CheckInSheet(jobID: jobID)
        }
        .sheet(isPresented: $isShowingHandover) {
            HandoverSheet(jobID: jobID)
        }
        .sheet(isPresented: $isShowingPayment) {
            PaymentSheet(jobID: jobID)
        }
        .sheet(isPresented: $isShowingDiscount) {
            DiscountSheet(jobID: jobID)
        }
        .sheet(isPresented: $isShowingInvoice) {
            InvoiceSheet(jobID: jobID)
        }
        .documentShare($document)
        .sheet(item: $previewPhoto) { photo in
            PhotoPreviewSheet(url: store.photoURL(photo), stage: photo.stage) {
                store.removePhoto(jobID: jobID, photoID: photo.id)
                previewPhoto = nil
            }
        }
        .onChange(of: photoItem) { _, newValue in
            guard let newValue else { return }
            Task {
                if let data = try? await newValue.loadTransferable(type: Data.self) {
                    store.addPhoto(jobID: jobID, stage: photoStage, data: data)
                }
                photoItem = nil
            }
        }
        .confirmationDialog(
            L10n.t("Baigti darbą?", "Finish the work?", "Завершить работу?"),
            isPresented: $isConfirmingComplete,
            titleVisibility: .visible
        ) {
            Button(L10n.t("Baigti darbą", "Finish work", "Завершить работу")) {
                store.completeWork(jobID: jobID)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) {}
        } message: {
            Text(L10n.t("Visi etapai bus pažymėti kaip atlikti, laikmačiai sustabdyti. Automobilis pereis į „Paruoštas atiduoti“.", "All steps will be marked done and timers stopped. The car moves to “Ready for handover”.", "Все этапы будут отмечены выполненными, таймеры остановлены. Машина перейдёт в «Готова к выдаче»."))
        }
        .confirmationDialog(
            L10n.t("Grąžinti mokėjimą?", "Refund the payment?", "Вернуть оплату?"),
            isPresented: Binding(
                get: { refundCandidate != nil },
                set: { if !$0 { refundCandidate = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button(L10n.t("Grąžinti klientui", "Refund to client", "Вернуть клиенту"), role: .destructive) {
                performRefund()
            }
            Button(L10n.t("Atšaukti", "Cancel", "Отмена"), role: .cancel) { refundCandidate = nil }
        } message: {
            Text(refundCandidate.map {
                L10n.t("\(Formatters.money($0.amount)) · \($0.method.title). Pradinis mokėjimas liks istorijoje, grąžinimas bus atskiras įrašas.", "\(Formatters.money($0.amount)) · \($0.method.title). The original payment stays in the history; the refund is a separate record.", "\(Formatters.money($0.amount)) · \($0.method.title). Исходный платёж останется в истории, возврат будет отдельной записью.")
            } ?? "")
        }
    }

    // MARK: - Documents

    /// Renders the invoice and hands it to the system sheet, where the person
    /// picks AirPrint, Files or Mail. The app never sends it anywhere itself.
    private func exportInvoice(_ job: Job) {
        do {
            let url = try DocumentExport.invoicePDF(
                job: job,
                paid: store.paidAmount(job),
                due: store.dueAmount(job),
                invoice: job.invoice,
                profile: store.studioProfile
            )
            document = ShareableDocument(url: url)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            showDocumentError()
        }
    }

    private func exportAct(_ job: Job) {
        do {
            let url = try DocumentExport.orderActPDF(
                job: job,
                payments: store.payments(for: job.id),
                paid: store.paidAmount(job),
                due: store.dueAmount(job),
                profile: store.studioProfile
            )
            document = ShareableDocument(url: url)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            showDocumentError()
        }
    }

    private func showDocumentError() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            paymentError = L10n.t("Nepavyko paruošti dokumento. Bandykite dar kartą.", "Could not prepare the document. Please try again.", "Не удалось подготовить документ. Попробуйте ещё раз.")
        }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }

    private func performRefund() {
        guard let payment = refundCandidate else { return }
        refundCandidate = nil
        do {
            try store.refundPayment(paymentID: payment.id, reason: L10n.t("Grąžinimas vadovo sprendimu", "Refund by manager's decision", "Возврат по решению руководителя"))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                paymentError = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }

    // MARK: - Actions menu

    @ViewBuilder
    private var jobMenu: some View {
        if let job {
            Menu {
                // "Ready" and "handed over" come from the order's own flow.
                if Rules.directStatuses.contains(job.status) {
                    Picker(L10n.t("Būsena", "Status", "Статус"), selection: Binding(
                        get: { job.status },
                        set: { store.setStatus(jobID: jobID, status: $0) }
                    )) {
                        ForEach(Rules.directStatuses) { status in
                            Text(status.title).tag(status)
                        }
                    }
                }
                Button {
                    isEditingNotes = true
                } label: {
                    Label(L10n.t("Redaguoti pastabas", "Edit notes", "Изменить заметки"), systemImage: "square.and.pencil")
                }
                if canSeeMoney {
                    Button {
                        exportInvoice(job)
                    } label: {
                        Label(L10n.t("Sąskaita PDF", "Invoice PDF", "Счёт в PDF"), systemImage: "doc.richtext")
                    }
                    Button {
                        exportAct(job)
                    } label: {
                        Label(L10n.t("Atliktų darbų aktas", "Certificate of completed work", "Акт выполненных работ"), systemImage: "doc.text")
                    }
                }
                // Orders with money or an invoice are bookkeeping and are never deleted.
                if store.can(.ordersDelete), Rules.deleteJobBlock(job, payments: store.payments) == nil {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(L10n.t("Pašalinti užsakymą", "Delete order", "Удалить заказ"), systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 34, height: 34)
                    .background(Theme.surface, in: Circle())
                    // The disc stays 34pt for the look; the tappable area is padded
                    // out to Apple's 44pt minimum so the control is comfortable.
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel(L10n.t("Daugiau veiksmų", "More actions", "Ещё действия"))
        }
    }

    // MARK: - Header

    private func header(_ job: Job) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Color(Theme.surfaceElevated)
                .frame(height: 190)
                .overlay {
                    if UIImage(named: job.assetName) != nil {
                        Image(job.assetName)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .allowsHitTesting(false)
                    }
                }
                .overlay {
                    LinearGradient(
                        colors: [.clear, Theme.canvas.opacity(0.25), Theme.canvas.opacity(0.92)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)
                }
                .clipShape(.rect(cornerRadius: Theme.cardRadius))
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(job.vehicle) · \(job.customerName)")
                            .font(.app(size: 22, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        HStack(spacing: 8) {
                            Text(store.placeLabel(job))
                                .font(.app(size: 13, weight: .medium))
                                .foregroundStyle(Theme.textSecondary)
                            Text("·")
                                .foregroundStyle(Theme.textTertiary)
                            Text(job.plate.isEmpty ? L10n.t("be numerio", "no plate", "без номера") : job.plate)
                                .font(.app(size: 13, weight: .medium))
                                .monospaced()
                                .foregroundStyle(Theme.textSecondary)
                            StatusBadge(status: job.status, compact: true)
                        }
                    }
                    .padding(14)
                }

            HStack(spacing: 0) {
                detailStat(L10n.t("Paslauga", "Service", "Услуга"), job.service)
                Rectangle().fill(Theme.divider).frame(width: 1, height: 28)
                detailStat(L10n.t("Laikas", "Time", "Время"), job.timeRangeText)
                Rectangle().fill(Theme.divider).frame(width: 1, height: 28)
                if canSeeMoney {
                    detailStat(L10n.t("Iš viso", "Total", "Итого"), Formatters.money(job.total))
                } else {
                    detailStat(L10n.t("Eiga", "Progress", "Прогресс"), "\(Int(job.progress * 100))%")
                }
            }
            .padding(.top, 14)
        }
    }

    private func detailStat(_ caption: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(caption)
                .font(.app(size: 11))
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.app(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
    }

    // MARK: - Check-in / handover action cards

    /// Prompt above the checklist while the car is booked: the front desk
    /// accepts it with photos, mileage and signature.
    private var checkInCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "car.front.waves.up")
                    .font(.app(size: 15))
                    .foregroundStyle(Theme.accent)
                Text(L10n.t("Klientas užregistruotas", "Client booked", "Клиент записан"))
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            Text(L10n.t("Priimkite automobilį: nuotraukos aplink, rida, pažeidimai ir kliento parašas.", "Check the car in: photos all round, mileage, damage and the client's signature.", "Примите авто: фото по кругу, пробег, повреждения и подпись клиента."))
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)

            PrimaryActionButton(title: L10n.t("Priimti automobilį", "Check in car", "Принять авто"), systemImage: "car.front.waves.up") {
                isShowingCheckIn = true
            }
        }
        .brandCard(padding: 16)
    }

    /// Prompt when the work is finished: inspect, collect payment, hand over.
    private var handoverCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.app(size: 15))
                    .foregroundStyle(Theme.success)
                Text(L10n.t("Darbas baigtas — automobilis paruoštas", "Work finished — the car is ready", "Работа завершена — машина готова"))
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            Text(L10n.t("Atlikite galutinę apžiūrą, priimkite likusį mokėjimą ir atiduokite automobilį.", "Do the final inspection, take the remaining payment and hand the car over.", "Проведите финальный осмотр, примите остаток оплаты и выдайте авто."))
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)

            PrimaryActionButton(title: L10n.t("Atiduoti automobilį", "Hand over car", "Выдать авто"), systemImage: "car.front.waves.down") {
                isShowingHandover = true
            }
        }
        .brandCard(padding: 16)
    }

    // MARK: - Money

    private func moneyCard(_ job: Job) -> some View {
        let paid = store.paidAmount(job)
        let due = store.dueAmount(job)
        let jobPayments = store.payments(for: job.id)

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: L10n.t("Mokėjimas", "Payment", "Оплата"),
                trailing: job.invoice.map { L10n.t("Sąskaita Nr. \($0.number)", "Invoice No. \($0.number)", "Счёт № \($0.number)") }
            )

            HStack(spacing: 0) {
                moneyStat(L10n.t("Iš viso", "Total", "Итого"), Formatters.money(job.total))
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                    .padding(.horizontal, 12)
                moneyStat(L10n.t("Apmokėta", "Paid", "Оплачено"), Formatters.money(paid))
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                    .padding(.horizontal, 12)
                moneyStat(L10n.t("Likutis", "Balance", "Остаток"), Formatters.money(due), tint: due > 0 ? Theme.warning : Theme.success)
            }

            if job.discount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "percent")
                    Text(L10n.t("Nuolaida", "Discount", "Скидка") + ((job.offerName ?? job.discountReason).map { " · \($0)" } ?? ""))
                        .lineLimit(1)
                    Spacer()
                    Text("−\(Formatters.money(job.discount)) (\(Pricing.discountPercent(price: job.price, discount: job.discount)) %)")
                        .monospacedDigit()
                }
                .font(.app(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            }

            // Paid more than the order now costs (price lowered after payment).
            if paid - job.total > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                    Text(L10n.t("Permoka \(Formatters.money(paid - job.total)) — grąžinkite klientui", "Overpaid \(Formatters.money(paid - job.total)) — refund the client", "Переплата \(Formatters.money(paid - job.total)) — верните клиенту"))
                }
                .font(.app(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
            }

            if due > 0 && isFrontDesk {
                PrimaryActionButton(title: L10n.t("Priimti mokėjimą", "Take payment", "Принять оплату"), systemImage: "eurosign.circle.fill") {
                    isShowingPayment = true
                }
            } else if due <= 0 && !jobPayments.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.success)
                    Text(L10n.t("Apmokėta pilnai", "Paid in full", "Оплачено полностью"))
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.success)
                }
            }

            if isFrontDesk, let role = store.account?.role, Pricing.canChangeDiscount(job: job, role: role) {
                Button {
                    isShowingDiscount = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "percent")
                            .font(.app(size: 13, weight: .semibold))
                        Text(job.discount > 0 ? L10n.t("Keisti nuolaidą", "Change discount", "Изменить скидку") : L10n.t("Taikyti nuolaidą", "Apply discount", "Применить скидку"))
                            .font(.app(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 23))
                }
                .buttonStyle(.pressable)
            }

            if isFrontDesk {
                Button {
                    isShowingInvoice = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "paperplane.fill")
                            .font(.app(size: 13, weight: .semibold))
                        Text(job.invoice == nil ? L10n.t("Sugeneruoti ir išsiųsti sąskaitą", "Generate and send invoice", "Сформировать и отправить счёт") : L10n.t("Atidaryti sąskaitą", "Open invoice", "Открыть счёт"))
                            .font(.app(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: 23))
                }
                .buttonStyle(.pressable)
            }

            if let paymentError {
                InlineErrorBanner(message: paymentError)
            }

            if !jobPayments.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(jobPayments.enumerated()), id: \.element.id) { index, payment in
                        paymentRow(payment)
                        if index < jobPayments.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
        }
        .brandCard()
    }

    /// One money line. The manager can return a payment from its context menu;
    /// the refund is added as a separate linked record, never an edit.
    private func paymentRow(_ payment: Payment) -> some View {
        let isRefund = payment.isRefund
        let isRefunded = payment.status == .refunded || store.payments.contains { $0.refundOf == payment.id }

        return HStack(spacing: 12) {
            Image(systemName: isRefund ? "arrow.uturn.backward.circle" : payment.method.symbol)
                .font(.app(size: 13))
                .foregroundStyle(isRefund ? Theme.warning : Theme.textTertiary)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(isRefund
                     ? L10n.t("Grąžinimas · \(payment.note.isEmpty ? payment.method.title : payment.note)", "Refund · \(payment.note.isEmpty ? payment.method.title : payment.note)", "Возврат · \(payment.note.isEmpty ? payment.method.title : payment.note)")
                     : "\(payment.method.title) · \(payment.note.isEmpty ? L10n.t("mokėjimas", "payment", "оплата") : payment.note)")
                    .font(.app(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 5) {
                    Text("\(Formatters.historyDate(payment.date)) · \(payment.receivedBy)")
                    if isRefunded {
                        Text(L10n.t("· grąžintas", "· refunded", "· возвращён"))
                            .foregroundStyle(Theme.warning)
                    }
                }
                .font(.app(size: 11))
                .foregroundStyle(Theme.textTertiary)
                .lineLimit(1)
            }

            Spacer()

            Text(Formatters.money(payment.amount))
                .font(.app(size: 14, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(isRefund ? Theme.warning : (isRefunded ? Theme.textTertiary : Theme.success))
        }
        .padding(.vertical, 8)
        .contentShape(.rect)
        .contextMenu {
            if store.can(.paymentsRefund), !isRefund, !isRefunded {
                Button(role: .destructive) {
                    refundCandidate = payment
                } label: {
                    Label(L10n.t("Grąžinti \(Formatters.money(payment.amount))", "Refund \(Formatters.money(payment.amount))", "Вернуть \(Formatters.money(payment.amount))"), systemImage: "arrow.uturn.backward")
                }
            }
            if !payment.externalID.isEmpty {
                Text(L10n.t("Operacija \(payment.externalID)", "Transaction \(payment.externalID)", "Операция \(payment.externalID)"))
            }
        }
    }

    private func moneyStat(_ caption: String, _ value: String, tint: Color = Theme.textPrimary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(caption)
                .font(.app(size: 11))
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(.app(size: 16, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Checklist

    private func checklistCard(_ job: Job) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: L10n.t("Darbų etapai", "Work steps", "Этапы работ"),
                trailing: L10n.t("Baigta \(job.completedStepCount) iš \(job.steps.count)", "\(job.completedStepCount) of \(job.steps.count) done", "\(job.completedStepCount) из \(job.steps.count) завершено")
            )

            HStack(spacing: 10) {
                BrandProgressBar(value: job.progress, height: 7)
                Text("\(Int(job.progress * 100))%")
                    .font(.app(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 40, alignment: .trailing)
            }

            VStack(spacing: 0) {
                ForEach(Array(job.steps.enumerated()), id: \.element.id) { index, step in
                    StepRow(
                        step: step,
                        now: store.tick,
                        onToggleDone: {
                            store.toggleStep(jobID: jobID, stepID: step.id)
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        },
                        onToggleTimer: {
                            store.toggleStepTimer(jobID: jobID, stepID: step.id)
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    )
                    if index < job.steps.count - 1 {
                        Divider().background(Theme.divider)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "timer")
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textTertiary)
                Text(L10n.t("Iš viso darbe: \(Formatters.duration(seconds: job.loggedSeconds))", "Total working time: \(Formatters.duration(seconds: job.loggedSeconds))", "Всего в работе: \(Formatters.duration(seconds: job.loggedSeconds))"))
                    .font(.app(size: 12, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .brandCard()
    }

    // MARK: - Materials

    private func materialsCard(_ job: Job) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: L10n.t("Panaudotos medžiagos", "Materials used", "Использованные материалы"))
                Button {
                    isAddingMaterial = true
                } label: {
                    Text(L10n.t("Pridėti", "Add", "Добавить"))
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Theme.surfaceElevated, in: Capsule())
                }
                .buttonStyle(.pressable)
            }

            if job.materials.isEmpty {
                Text(L10n.t("Medžiagos dar nenurašytos. Nurašymas sumažina sandėlio likutį.", "No materials written off yet. A write-off reduces stock.", "Материалы ещё не списаны. Списание уменьшает остаток на складе."))
                    .font(.app(size: 13))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(job.materials.enumerated()), id: \.element.id) { index, material in
                        HStack(spacing: 12) {
                            Image(systemName: "drop.fill")
                                .font(.app(size: 12))
                                .foregroundStyle(Theme.accent)
                                .frame(width: 30, height: 30)
                                .background(Theme.surfaceElevated, in: .rect(cornerRadius: 8))
                            Text(material.name)
                                .font(.app(size: 14, weight: .medium))
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text(material.displayQuantity)
                                .font(.app(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.textSecondary)
                            Button {
                                store.removeMaterial(jobID: jobID, materialID: material.id)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.app(size: 15))
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(L10n.t("Pašalinti \(material.name)", "Remove \(material.name)", "Убрать \(material.name)"))
                        }
                        .padding(.vertical, 9)
                        if index < job.materials.count - 1 {
                            Divider().background(Theme.divider)
                        }
                    }
                }
            }
        }
        .brandCard()
    }

    // MARK: - Photos

    private func photosCard(_ job: Job) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Nuotraukos prieš / po", "Before / after photos", "Фото до / после"), trailing: L10n.t("\(job.photos.count) nuotr.", "\(job.photos.count) photos", "\(job.photos.count) фото"))

            ForEach(PhotoStage.allCases, id: \.self) { stage in
                let photos = job.photos.filter { $0.stage == stage }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(stage.title)
                            .font(.app(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                        Rectangle()
                            .fill(Theme.divider)
                            .frame(height: 1)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(photos) { photo in
                                Button {
                                    previewPhoto = photo
                                } label: {
                                    Color(Theme.surfaceElevated)
                                        .frame(width: 104, height: 84)
                                        .overlay {
                                            AsyncImage(url: store.photoURL(photo)) { image in
                                                image.resizable().aspectRatio(contentMode: .fill)
                                            } placeholder: {
                                                ProgressView().tint(Theme.textTertiary)
                                            }
                                            .allowsHitTesting(false)
                                        }
                                        .clipShape(.rect(cornerRadius: 10))
                                }
                                .buttonStyle(.pressable)
                            }

                            Menu {
                                Button {
                                    photoStage = stage
                                    isShowingCamera = true
                                } label: {
                                    Label(L10n.t("Kamera", "Camera", "Камера"), systemImage: "camera.fill")
                                }
                                Button {
                                    photoStage = stage
                                } label: {
                                    Label(L10n.t("Iš galerijos", "From gallery", "Из галереи"), systemImage: "photo.on.rectangle")
                                }
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: "plus")
                                        .font(.app(size: 16, weight: .semibold))
                                    Text(L10n.t("Pridėti", "Add", "Добавить"))
                                        .font(.app(size: 11))
                                }
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 104, height: 84)
                                .background(Theme.surfaceElevated, in: .rect(cornerRadius: 10))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10)
                                        .strokeBorder(
                                            Theme.divider,
                                            style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                                        )
                                }
                            }
                            .simultaneousGesture(TapGesture().onEnded { photoStage = stage })

                            PhotosPicker(selection: $photoItem, matching: .images) {
                                VStack(spacing: 5) {
                                    Image(systemName: "photo.on.rectangle")
                                        .font(.app(size: 15, weight: .semibold))
                                    Text(L10n.t("Galerija", "Gallery", "Галерея"))
                                        .font(.app(size: 11))
                                }
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 104, height: 84)
                                .background(Theme.surfaceElevated, in: .rect(cornerRadius: 10))
                            }
                            .simultaneousGesture(TapGesture().onEnded { photoStage = stage })
                        }
                    }
                }
            }
        }
        .brandCard()
    }

    // MARK: - Notes & customer

    private func notesCard(_ job: Job) -> some View {
        Button {
            isEditingNotes = true
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(title: L10n.t("Pastabos", "Notes", "Заметки"))
                    Image(systemName: "square.and.pencil")
                        .font(.app(size: 14))
                        .foregroundStyle(Theme.textTertiary)
                }
                Text(job.notes.isEmpty ? L10n.t("Įrašykite kliento pageidavimus ar pastabas apie kėbulą.", "Add the client's wishes or notes about the body.", "Добавьте пожелания клиента или замечания по кузову.") : job.notes)
                    .font(.app(size: 14))
                    .foregroundStyle(job.notes.isEmpty ? Theme.textTertiary : Theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
            }
            .brandCard()
        }
        .buttonStyle(.pressable)
    }

    private func customerCard(_ job: Job) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Klientas ir meistras", "Client and technician", "Клиент и мастер"))
            infoRow(symbol: "person", title: L10n.t("Klientas", "Client", "Клиент"), value: job.customerName)
            Divider().background(Theme.divider)
            Link(destination: URL(string: "tel://\(job.customerPhone.filter { $0.isNumber || $0 == "+" })")!) {
                HStack(spacing: 12) {
                    Image(systemName: "phone.fill")
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 22)
                    Text(L10n.t("Telefonas", "Phone", "Телефон"))
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(job.customerPhone)
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .padding(.vertical, 4)
            }
            // Message the client from here: "car ready" once the work is done,
            // "booking confirmed" before it starts.
            ContactActions(
                name: job.customerName,
                phone: job.customerPhone,
                vehicle: job.vehicle,
                start: job.start,
                suggested: job.status == .ready || job.status == .done
                    ? [.carReady, .blank, .reminder]
                    : [.bookingConfirmed, .blank]
            )
            .padding(.vertical, 4)
            Divider().background(Theme.divider)
            infoRow(symbol: "wrench.adjustable", title: L10n.t("Meistras", "Technician", "Мастер"), value: job.assignedTo)

            if let checkIn = job.checkIn {
                Divider().background(Theme.divider)
                infoRow(symbol: "gauge", title: L10n.t("Rida priėmimo metu", "Mileage at check-in", "Пробег при приёмке"), value: Formatters.mileage(checkIn.mileage))
                if !checkIn.damageNotes.isEmpty {
                    Divider().background(Theme.divider)
                    infoRow(symbol: "exclamationmark.triangle", title: L10n.t("Pažeidimai", "Damage", "Повреждения"), value: checkIn.damageNotes)
                }
                infoSpacer()
                HStack(spacing: 12) {
                    Image(systemName: "signature")
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textTertiary)
                        .frame(width: 22)
                    Text(L10n.t("Kliento parašas", "Client signature", "Подпись клиента"))
                        .font(.app(size: 13))
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    if let signature = checkIn.signature, let image = UIImage(data: signature) {
                        Image(uiImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(height: 30)
                            .frame(maxWidth: 90)
                    } else {
                        Text(checkIn.receivedBy.isEmpty ? L10n.t("Yra", "Yes", "Есть") : checkIn.receivedBy)
                            .font(.app(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .brandCard()
    }

    private func infoSpacer() -> some View {
        Divider().background(Theme.divider)
    }

    private func infoRow(symbol: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 22)
            Text(title)
                .font(.app(size: 13))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.app(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 4)
    }

    // MARK: - History

    @ViewBuilder
    private func historyCard(_ job: Job) -> some View {
        if !job.history.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: L10n.t("Užsakymo istorija", "Order history", "История заказа"))

                VStack(spacing: 0) {
                    ForEach(Array(job.history.reversed().enumerated()), id: \.element.id) { index, event in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(spacing: 0) {
                                Circle()
                                    .fill(Theme.accent.opacity(0.7))
                                    .frame(width: 8, height: 8)
                                    .padding(.top, 5)
                                if index < job.history.count - 1 {
                                    Rectangle()
                                        .fill(Theme.divider)
                                        .frame(width: 1)
                                        .frame(minHeight: 18)
                                }
                            }

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(store.role.canSeeMoney ? event.title : Formatters.hideMoney(event.title))
                                        .font(.app(size: 14, weight: .semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                    Text(Formatters.historyDate(event.date))
                                        .font(.app(size: 11))
                                        .monospacedDigit()
                                        .foregroundStyle(Theme.textTertiary)
                                }
                                if !event.detail.isEmpty {
                                    Text(store.role.canSeeMoney ? event.detail : Formatters.hideMoney(event.detail))
                                        .font(.app(size: 12))
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                if !event.actor.isEmpty {
                                    Text(event.actor)
                                        .font(.app(size: 11))
                                        .foregroundStyle(Theme.textTertiary)
                                }
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
            .brandCard()
        }
    }

    // MARK: - Bottom action

    /// The lifecycle action pinned to the bottom edge; nil means no action.
    private func bottomAction(_ job: Job) -> AnyView? {
        switch job.status {
        case .scheduled:
            return isFrontDesk
                ? AnyView(actionButton(title: L10n.t("Priimti automobilį", "Check in car", "Принять авто"), systemImage: "car.front.waves.up", tint: Theme.accent) {
                    isShowingCheckIn = true
                })
                : AnyView(hintLabel(L10n.t("Laukia priėmimo prie stalo", "Waiting for check-in at the desk", "Ожидает приёмки на стойке")))
        case .checkedIn, .pending, .inProgress:
            return AnyView(actionButton(title: L10n.t("Baigti darbą", "Finish work", "Завершить работу"), systemImage: "checkmark.circle.fill", tint: Theme.accent) {
                isConfirmingComplete = true
            })
        case .ready:
            return isFrontDesk
                ? AnyView(actionButton(title: L10n.t("Atiduoti automobilį", "Hand over car", "Выдать авто"), systemImage: "car.front.waves.down", tint: Theme.success) {
                    isShowingHandover = true
                })
                : AnyView(hintLabel(L10n.t("Automobilis paruoštas — laukia atidavimo", "Car ready — waiting for handover", "Машина готова — ждёт выдачи")))
        case .done:
            guard store.role == .manager else { return nil }
            return AnyView(actionButton(title: L10n.t("Grąžinti į darbą", "Reopen", "Вернуть в работу"), systemImage: "arrow.uturn.backward", tint: Theme.surfaceElevated) {
                store.reopenJob(jobID: jobID)
            })
        }
    }

    private func actionButton(title: String, systemImage: String, tint: Color, action: @escaping () -> Void) -> some View {
        PrimaryActionButton(title: title, systemImage: systemImage, tint: tint, action: action)
    }

    private func hintLabel(_ text: String) -> some View {
        Text(text)
            .font(.app(size: 13, weight: .medium))
            .foregroundStyle(Theme.textTertiary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(Theme.canvas)
    }
}

/// One checklist row with a completion toggle and a start/pause work timer.
private struct StepRow: View {
    let step: ChecklistStep
    let now: Date
    let onToggleDone: () -> Void
    let onToggleTimer: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onToggleDone) {
                ZStack {
                    Circle()
                        .strokeBorder(step.isDone ? Theme.accent : Theme.textTertiary, lineWidth: 2)
                        .frame(width: 24, height: 24)

                    if step.isDone {
                        Circle().fill(Theme.accent).frame(width: 24, height: 24)
                        Image(systemName: "checkmark")
                            .font(.app(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                    } else if step.isRunning {
                        Circle().fill(Theme.accent.opacity(0.25)).frame(width: 14, height: 14)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step.isDone ? L10n.t("Atšaukti etapą \(step.title)", "Undo step \(step.title)", "Отменить этап \(step.title)") : L10n.t("Baigti etapą \(step.title)", "Complete step \(step.title)", "Завершить этап \(step.title)"))

            Text(step.title)
                .font(.app(size: 15, weight: .medium))
                .foregroundStyle(step.isDone ? Theme.textSecondary : Theme.textPrimary)
                .strikethrough(step.isDone, color: Theme.textTertiary)

            Spacer(minLength: 6)

            if step.isRunning {
                Text(Formatters.duration(seconds: step.liveSeconds(now: now)))
                    .font(.app(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
            } else if step.elapsedSeconds > 0 {
                Text(Formatters.duration(seconds: step.elapsedSeconds))
                    .font(.app(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }

            if !step.isDone {
                Button(action: onToggleTimer) {
                    Image(systemName: step.isRunning ? "pause.fill" : "play.fill")
                        .font(.app(size: 11, weight: .bold))
                        .foregroundStyle(step.isRunning ? .white : Theme.textPrimary)
                        .frame(width: 30, height: 30)
                        .background(step.isRunning ? Theme.accent : Theme.surfaceElevated, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(step.isRunning ? L10n.t("Pauzė", "Pause", "Пауза") : L10n.t("Pradėti", "Start", "Старт"))
            }
        }
        .padding(.vertical, 10)
    }
}
