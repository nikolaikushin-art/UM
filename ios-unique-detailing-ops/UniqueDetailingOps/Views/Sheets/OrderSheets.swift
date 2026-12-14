import SwiftUI
import PhotosUI

/// Check-in performed by the front desk when the car arrives: photos around
/// the car, mileage, damages, service confirmation and the client's finger
/// signature. Three short steps, then the car is automatically "in studio".
struct CheckInSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID

    @State private var mileageText: String = ""
    @State private var damageNotes: String = ""
    @State private var servicesConfirmed: Bool = false
    @State private var signature: Data?
    @State private var isShowingCamera: Bool = false
    @State private var photoItem: PhotosPickerItem?

    private var job: Job? { store.job(id: jobID) }
    private var checkInPhotos: [JobPhoto] {
        job?.photos.filter { $0.stage == .before } ?? []
    }

    private var canSubmit: Bool {
        servicesConfirmed && signature != nil
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        photosCard
                        infoCard
                        confirmCard
                        signatureCard
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Priimti automobilį", "Check in car", "Принять авто"), systemImage: "car.front.waves.up", isEnabled: canSubmit) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Automobilio priėmimas", "Car check-in", "Приёмка авто"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Atšaukti", "Cancel", "Отмена")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .sheet(isPresented: $isShowingCamera) {
                CameraCaptureView { data in
                    store.addPhoto(jobID: jobID, stage: .before, data: data)
                }
                .ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, newValue in
                guard let newValue else { return }
                Task {
                    if let data = try? await newValue.loadTransferable(type: Data.self) {
                        store.addPhoto(jobID: jobID, stage: .before, data: data)
                    }
                    photoItem = nil
                }
            }
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
        .onAppear {
            if let existing = job?.checkIn {
                mileageText = existing.mileage > 0 ? "\(existing.mileage)" : ""
                damageNotes = existing.damageNotes
            }
        }
    }

    // MARK: - Cards

    private var photosCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Nuotraukos aplink", "Photos all round", "Фото по кругу"), trailing: L10n.t("\(checkInPhotos.count) nuotr.", "\(checkInPhotos.count) photos", "\(checkInPhotos.count) фото"))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(checkInPhotos) { photo in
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

                    Button {
                        isShowingCamera = true
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "camera.fill")
                                .font(.system(size: 16, weight: .semibold))
                            Text(L10n.t("Fotografuoti", "Shoot", "Снять"))
                                .font(.system(size: 11))
                        }
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 104, height: 84)
                        .background(Theme.surfaceElevated, in: .rect(cornerRadius: 10))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(Theme.divider, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }
                    }
                    .buttonStyle(.pressable)

                    PhotosPicker(selection: $photoItem, matching: .images) {
                        VStack(spacing: 5) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 15, weight: .semibold))
                            Text(L10n.t("Galerija", "Gallery", "Галерея"))
                                .font(.system(size: 11))
                        }
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 104, height: 84)
                        .background(Theme.surfaceElevated, in: .rect(cornerRadius: 10))
                    }
                }
            }
            .contentMargins(.horizontal, 0)
        }
        .brandCard()
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Rida ir pažeidimai", "Mileage and damage", "Пробег и повреждения"))

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Rida", "Mileage", "Пробег"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                HStack(spacing: 8) {
                    TextField("45 900", text: $mileageText)
                        .keyboardType(.numberPad)
                        .font(.system(size: 17, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text(L10n.t("km", "km", "км"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Pažeidimai (įbrėžimai, skilimai…)", "Damage (scratches, chips…)", "Повреждения (царапины, сколы…)"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                TextField(L10n.t("Pavyzdžiui: skilimas ant vairuotojo durelių", "For example: chip on the driver's door", "Например: скол на водительской двери"), text: $damageNotes, axis: .vertical)
                    .lineLimit(2...4)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            }
        }
        .brandCard()
    }

    private var confirmCard: some View {
        Button {
            servicesConfirmed.toggle()
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: servicesConfirmed ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20))
                    .foregroundStyle(servicesConfirmed ? Theme.accent : Theme.textTertiary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("Klientas patvirtino paslaugas", "Services confirmed by the client", "Услуги подтверждены клиентом"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(job.map { "\($0.service) · \($0.timeRangeText)" } ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
            .brandCard()
        }
        .buttonStyle(.pressable)
    }

    private var signatureCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: L10n.t("Kliento parašas", "Client signature", "Подпись клиента"))
                if signature != nil {
                    Button {
                        signature = nil
                    } label: {
                        Text(L10n.t("Išvalyti", "Clear", "Очистить"))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.pressable)
                }
            }

            SignaturePad(signature: $signature)
        }
        .brandCard()
    }

    // MARK: - Save

    private func save() {
        guard canSubmit else { return }
        store.checkInVehicle(
            jobID: jobID,
            mileage: Int(mileageText.filter(\.isNumber)) ?? 0,
            damageNotes: damageNotes.trimmingCharacters(in: .whitespacesAndNewlines),
            signature: signature,
            by: store.account?.fullName ?? ""
        )
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

/// Finger-signature canvas. The drawn strokes are rendered to PNG data on
/// demand and stored on the check-in record.
struct SignaturePad: View {
    @Binding var signature: Data?

    @State private var strokes: [[CGPoint]] = []
    @State private var currentStroke: [CGPoint] = []

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white)

                signatureLine

                signatureCanvas

                if strokes.isEmpty && currentStroke.isEmpty {
                    Text(L10n.t("Pasirašykite pirštu", "Sign with your finger", "Распишитесь пальцем"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color(Theme.textTertiary))
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 170)
            .clipShape(.rect(cornerRadius: 12))
        }
        .onAppear(perform: loadExisting)
        .onChange(of: signature) { _, newValue in
            // External reset ("Clear") wipes the pad too.
            if newValue == nil {
                strokes = []
                currentStroke = []
            }
        }
    }

    private var signatureLine: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(Color(Theme.textTertiary).opacity(0.35))
                .frame(height: 1)
                .position(x: proxy.size.width / 2, y: proxy.size.height * 0.72)
        }
        .allowsHitTesting(false)
    }

    private var signatureCanvas: some View {
        Canvas { context, _ in
            for stroke in strokes + [currentStroke] {
                guard stroke.count > 1 else { continue }
                var path = Path()
                path.move(to: stroke[0])
                for point in stroke.dropFirst() {
                    path.addLine(to: point)
                }
                context.stroke(
                    path,
                    with: .color(.black),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    currentStroke.append(value.location)
                }
                .onEnded { _ in
                    if currentStroke.count > 1 {
                        strokes.append(currentStroke)
                    }
                    currentStroke = []
                }
        )
        .onChange(of: strokes) { _, _ in
            render()
        }
    }

    private func loadExisting() {
        guard signature != nil, strokes.isEmpty else { return }
        // A signature from a previous session cannot be edited — show a placeholder mark.
        strokes = []
    }

    private func render() {
        guard !strokes.isEmpty else {
            signature = nil
            return
        }
        let renderer = ImageRenderer(content: SignatureImage(strokes: strokes))
        renderer.scale = 2
        signature = renderer.uiImage?.pngData()
    }
}

/// White bitmap of the collected strokes, used only for rendering.
private struct SignatureImage: View {
    let strokes: [[CGPoint]]

    var body: some View {
        Canvas { context, _ in
            for stroke in strokes {
                guard stroke.count > 1 else { continue }
                var path = Path()
                path.move(to: stroke[0])
                for point in stroke.dropFirst() {
                    path.addLine(to: point)
                }
                context.stroke(
                    path,
                    with: .color(.black),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                )
            }
        }
        .frame(width: 340, height: 180)
        .background(Color.white)
    }
}

// MARK: - Handover

/// Handover performed when the car leaves: quick final inspection, remaining
/// payment collected on the spot, then the order closes.
struct HandoverSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID

    @State private var inspection: [String: Bool] = [
        L10n.t("Kėbulas švarus", "Body clean", "Кузов чист"): true,
        L10n.t("Salonas švarus", "Interior clean", "Салон чист"): true,
        L10n.t("Stiklai švarūs", "Glass clean", "Стёкола чисты"): true,
        L10n.t("Ratlankiai švarūs", "Wheels clean", "Диски чисты"): true,
    ]
    @State private var paymentText: String = ""
    @State private var method: PaymentMethod = .card
    @State private var note: String = ""
    @State private var errorMessage: String?

    private var job: Job? { store.job(id: jobID) }
    private var due: Int { job.map { store.dueAmount($0) } ?? 0 }

    private var inspectionDone: Bool {
        inspection.values.allSatisfy(\.self)
    }

    private var paymentAmount: Int {
        Formatters.parseMoney(paymentText) ?? 0
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        inspectionCard
                        paymentCard
                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(
                        title: L10n.t("Atiduoti automobilį", "Hand over car", "Выдать авто"),
                        systemImage: "car.front.waves.down",
                        isEnabled: inspectionDone
                    ) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Automobilio atidavimas", "Car handover", "Выдача авто"))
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
        .presentationContentInteraction(.scrolls)
        .onAppear {
            paymentText = due > 0 ? Formatters.moneyInput(due) : ""
        }
    }

    private var inspectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Galutinė apžiūra", "Final inspection", "Финальный осмотр"), trailing: inspectionDone ? L10n.t("Viskas paruošta", "All set", "Всё готово") : L10n.t("Patikrinkite viską", "Check everything", "Проверьте всё"))

            ForEach(inspection.keys.sorted(), id: \.self) { key in
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                        inspection[key]?.toggle()
                    }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: inspection[key] == true ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20))
                            .foregroundStyle(inspection[key] == true ? Theme.success : Theme.textTertiary)
                        Text(key)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.pressable)
            }
        }
        .brandCard()
    }

    private var paymentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Mokėjimas", "Payment", "Оплата"), trailing: L10n.t("Likutis: \(Formatters.money(due))", "Balance due: \(Formatters.money(due))", "Остаток: \(Formatters.money(due))"))

            if due <= 0 && paymentAmount <= 0 {
                Text(L10n.t("Užsakymas apmokėtas pilnai — galima atiduoti.", "The order is paid in full — ready to hand over.", "Заказ оплачен полностью — можно выдавать."))
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.success)
            } else {
                HStack(spacing: 8) {
                    TextField(Formatters.moneyInput(due), text: $paymentText)
                        .keyboardType(.decimalPad)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                    Text(Formatters.currencySymbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 14)
                .frame(height: 52)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))

                Picker(L10n.t("Būdas", "Method", "Способ"), selection: $method) {
                    ForEach(PaymentMethod.allCases, id: \.self) { option in
                        Text(option.title).tag(option)
                    }
                }
                .pickerStyle(.segmented)
                .tint(Theme.surfaceElevated)

                TextField(L10n.t("Komentaras (neprivaloma)", "Comment (optional)", "Комментарий (необязательно)"), text: $note)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            }
        }
        .brandCard()
    }

    private func save() {
        guard inspectionDone else { return }
        if paymentAmount > 0 {
            do {
                try store.addPayment(
                    jobID: jobID,
                    amount: paymentAmount,
                    method: method,
                    note: note.trimmingCharacters(in: .whitespaces)
                )
            } catch {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    errorMessage = error.localizedDescription
                }
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                return
            }
        }
        store.handOver(jobID: jobID, receivedBy: store.account?.fullName ?? "")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}

// MARK: - Payment

/// Accepting money against an order: amount, method, comment.
struct PaymentSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID

    @State private var amountText: String = ""
    @State private var method: PaymentMethod = .card
    @State private var note: String = ""
    @State private var errorMessage: String?

    private var job: Job? { store.job(id: jobID) }
    private var due: Int { job.map { store.dueAmount($0) } ?? 0 }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(
                                title: L10n.t("Suma", "Amount", "Сумма"),
                                trailing: L10n.t("Likutis: \(Formatters.money(due))", "Balance due: \(Formatters.money(due))", "Остаток: \(Formatters.money(due))")
                            )

                            HStack(spacing: 8) {
                                TextField(Formatters.moneyInput(max(due, 0)), text: $amountText)
                                    .keyboardType(.decimalPad)
                                    .font(.system(size: 26, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.textPrimary)
                                Text(Formatters.currencySymbol)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .padding(.horizontal, 14)
                            .frame(height: 56)
                            .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))

                            if due > 0 {
                                Button {
                                    amountText = Formatters.moneyInput(due)
                                } label: {
                                    Text(L10n.t("Įvesti visą sumą", "Enter full amount", "Внести всю сумму"))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(Theme.accent)
                                }
                                .buttonStyle(.pressable)
                            }
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Būdas", "Method", "Способ"))
                            VStack(spacing: 0) {
                                ForEach(Array(PaymentMethod.allCases.enumerated()), id: \.element) { index, option in
                                    Button {
                                        method = option
                                        UISelectionFeedbackGenerator().selectionChanged()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: option.symbol)
                                                .font(.system(size: 14))
                                                .foregroundStyle(method == option ? Theme.accent : Theme.textTertiary)
                                                .frame(width: 24)
                                            Text(option.title)
                                                .font(.system(size: 15, weight: .medium))
                                                .foregroundStyle(Theme.textPrimary)
                                            Spacer()
                                            Image(systemName: method == option ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 18))
                                                .foregroundStyle(method == option ? Theme.accent : Theme.textTertiary)
                                        }
                                        .padding(.vertical, 10)
                                    }
                                    .buttonStyle(.pressable)
                                    if index < PaymentMethod.allCases.count - 1 {
                                        Divider().background(Theme.divider)
                                    }
                                }
                            }
                        }
                        .brandCard()

                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: L10n.t("Komentaras", "Note", "Комментарий"))
                            TextField(L10n.t("Neprivaloma", "Optional", "Необязательно"), text: $note)
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(height: 46)
                                .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
                        }
                        .brandCard()

                        if let errorMessage {
                            InlineErrorBanner(message: errorMessage)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .safeAreaInset(edge: .bottom) {
                    PrimaryActionButton(title: L10n.t("Priimti mokėjimą", "Take payment", "Принять оплату"), systemImage: "eurosign.circle.fill", isEnabled: (Formatters.parseMoney(amountText) ?? 0) > 0) {
                        save()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 8)
                    .padding(.top, 8)
                    .background(Theme.canvas.ignoresSafeArea(edges: .bottom))
                }
            }
            .navigationTitle(L10n.t("Mokėjimas", "Payment", "Оплата"))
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
        .presentationContentInteraction(.scrolls)
        .onAppear {
            amountText = due > 0 ? Formatters.moneyInput(due) : ""
        }
    }

    private func save() {
        let amount = Formatters.parseMoney(amountText) ?? 0
        guard amount > 0 else { return }
        do {
            try store.addPayment(
                jobID: jobID,
                amount: amount,
                method: method,
                note: note.trimmingCharacters(in: .whitespaces)
            )
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            dismiss()
        } catch {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                errorMessage = error.localizedDescription
            }
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
    }
}

// MARK: - Invoice

/// Invoice built from the order: number, date, client, car, services, total,
/// paid, remaining. Sent to the client's e-mail straight from the card; after
/// full payment the same document serves as a receipt.
struct InvoiceSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let jobID: UUID

    @State private var email: String = ""
    @State private var isSent: Bool = false

    private var job: Job? { store.job(id: jobID) }

    private var invoice: InvoiceRecord? { job?.invoice }
    private var due: Int { job.map { store.dueAmount($0) } ?? 0 }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 14) {
                        if let job {
                            invoicePreview(job)
                            sendCard(job)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle(L10n.t("Sąskaita", "Invoice", "Счёт"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Uždaryti", "Close", "Закрыть")) { dismiss() }
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
        .onAppear {
            if invoice == nil {
                email = job?.customerPhone.isEmpty == false ? "" : ""
            }
            if let existing = invoice, !existing.sentTo.isEmpty {
                email = existing.sentTo
                isSent = true
            }
        }
    }

    private func invoicePreview(_ job: Job) -> some View {
        let paid = store.paidAmount(job)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    BrandMark(height: 46)
                    Text(L10n.t("Tavo automobilio estetikos centras", "Your car's aesthetics centre", "Центр эстетики вашего автомобиля"))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)
                    // Seller requisites, as on Android and the desktop invoice.
                    if !store.studioProfile.documentRequisites.isEmpty {
                        Text(store.studioProfile.documentRequisites)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(invoice != nil ? L10n.t("SĄSKAITA Nr. \(invoice!.number)", "INVOICE No. \(invoice!.number)", "СЧЁТ № \(invoice!.number)") : L10n.t("SĄSKAITA FAKTŪRA", "INVOICE", "СЧЁТ"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(Formatters.invoiceDate(invoice?.issuedAt ?? Date()))
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textSecondary)
                }
            }

            Divider().background(Theme.divider)

            invoiceRow(L10n.t("Klientas", "Client", "Клиент"), job.customerName)
            invoiceRow(L10n.t("Automobilis", "Car", "Автомобиль"), "\(job.vehicle) · \(job.plate.isEmpty ? L10n.t("be numerio", "no plate", "без номера") : job.plate)")
            invoiceRow(L10n.t("Paslauga", "Service", "Услуга"), job.service)
            if let checkIn = job.checkIn, checkIn.mileage > 0 {
                invoiceRow(L10n.t("Rida", "Mileage", "Пробег"), Formatters.mileage(checkIn.mileage))
            }

            Divider().background(Theme.divider)

            invoiceRow(L10n.t("Iš viso", "Total", "Итого"), Formatters.money(job.total))
            if !store.studioProfile.ogrn.isEmpty {
                invoiceRow(
                    L10n.t("Iš jų PVM \(Formatters.vatRatePercent) %", "Incl. VAT \(Formatters.vatRatePercent)%", "В т. ч. НДС \(Formatters.vatRatePercent) %"),
                    Formatters.money(Formatters.vatIncluded(in: job.total))
                )
            }
            invoiceRow(L10n.t("Apmokėta", "Paid", "Оплачено"), Formatters.money(paid))
            invoiceRow(L10n.t("Likutis", "Balance", "Остаток"), Formatters.money(due))

            Divider().background(Theme.divider)

            Text(due > 0
                 ? L10n.t("Visiškai apmokėjus dokumentas taps kvitu.", "Once fully paid, the document becomes a receipt.", "Документ станет чеком после полной оплаты.")
                 : L10n.t("Apmokėta pilnai — dokumentas yra kvitas.", "Paid in full — this document is a receipt.", "Оплачено полностью — документ является чеком."))
                .font(.system(size: 11))
                .foregroundStyle(due > 0 ? Theme.textTertiary : Theme.success)
        }
        .padding(16)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius)
                .strokeBorder(Theme.divider, lineWidth: 1)
        }
    }

    private func invoiceRow(_ caption: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(caption)
                .font(.system(size: 13))
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.trailing)
        }
    }

    private func sendCard(_ job: Job) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: L10n.t("Siuntimas klientui", "Send to client", "Отправка клиенту"))

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("Kliento el. paštas", "Client e-mail", "E-mail клиента"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                TextField("klientas@gmail.com", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: 48)
                    .background(Theme.surfaceElevated, in: .rect(cornerRadius: Theme.controlRadius))
            }

            PrimaryActionButton(
                title: isSent ? L10n.t("Siųsti dar kartą", "Send again", "Отправить повторно") : L10n.t("Siųsti el. paštu", "Send by e-mail", "Отправить на e-mail"),
                systemImage: "paperplane.fill",
                isEnabled: email.contains("@") && email.contains(".")
            ) {
                send(to: job)
            }

            if let invoice {
                Text(L10n.t("Sąskaita Nr. \(invoice.number) sugeneruota \(Formatters.invoiceDate(invoice.issuedAt)).", "Invoice No. \(invoice.number) generated \(Formatters.invoiceDate(invoice.issuedAt)).", "Счёт № \(invoice.number) сформирован \(Formatters.invoiceDate(invoice.issuedAt))."))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }

            ShareLink(item: invoiceText(job)) {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                    Text(L10n.t("Bendrinti tekstą", "Share text", "Поделиться текстом"))
                        .font(.system(size: 14, weight: .semibold))
                }
                .foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Theme.surfaceElevated, in: .rect(cornerRadius: 24))
            }
            .buttonStyle(.pressable)
        }
        .brandCard()
    }

    private func send(to job: Job) {
        guard email.contains("@"), email.contains(".") else { return }
        store.issueInvoice(jobID: jobID, sentTo: email)
        isSent = true

        let subject = L10n.t("Sąskaita — \(job.vehicle) · \(job.service)", "Invoice — \(job.vehicle) · \(job.service)", "Счёт — \(job.vehicle) · \(job.service)")
        let body = invoiceText(job)
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body),
        ]
        if let url = components.url {
            UIApplication.shared.open(url)
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func invoiceText(_ job: Job) -> String {
        let paid = store.paidAmount(job)
        return L10n.t("Unique Motorworks\n\(invoice != nil ? L10n.t("Sąskaita Nr. \(invoice!.number)", "Invoice No. \(invoice!.number)", "Счёт № \(invoice!.number)") : L10n.t("Sąskaita", "Invoice", "Счёт")), \(Formatters.invoiceDate(invoice?.issuedAt ?? Date()))\n\nKlientas: \(job.customerName)\nAutomobilis: \(job.vehicle) · \(job.plate)\nPaslauga: \(job.service)\n\nIš viso: \(Formatters.money(job.total))\nApmokėta: \(Formatters.money(paid))\nLikutis: \(Formatters.money(due))", "Unique Motorworks\n\(invoice != nil ? L10n.t("Sąskaita Nr. \(invoice!.number)", "Invoice No. \(invoice!.number)", "Счёт № \(invoice!.number)") : L10n.t("Sąskaita", "Invoice", "Счёт")), \(Formatters.invoiceDate(invoice?.issuedAt ?? Date()))\n\nClient: \(job.customerName)\nCar: \(job.vehicle) · \(job.plate)\nService: \(job.service)\n\nTotal: \(Formatters.money(job.total))\nPaid: \(Formatters.money(paid))\nBalance: \(Formatters.money(due))", "Unique Motorworks\n\(invoice != nil ? L10n.t("Sąskaita Nr. \(invoice!.number)", "Invoice No. \(invoice!.number)", "Счёт № \(invoice!.number)") : L10n.t("Sąskaita", "Invoice", "Счёт")) от \(Formatters.invoiceDate(invoice?.issuedAt ?? Date()))\n\nКлиент: \(job.customerName)\nАвтомобиль: \(job.vehicle) · \(job.plate)\nУслуга: \(job.service)\n\nИтого: \(Formatters.money(job.total))\nОплачено: \(Formatters.money(paid))\nОстаток: \(Formatters.money(due))")
    }
}
