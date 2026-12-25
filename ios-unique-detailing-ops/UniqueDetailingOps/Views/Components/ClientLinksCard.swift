import SwiftUI

/// Order → "For the client": the photo report page and the warranty
/// certificate, each published by the server from the stored order and sent in
/// one tap (WhatsApp, or any app through the share sheet).
struct ClientLinksCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    let job: Job

    @State private var report: String?
    @State private var certificate: (url: String, number: String)?
    @State private var product: PublicLinks.Product = .ceramic
    @State private var years = 3
    @State private var busy: String?
    @State private var error: String?
    @State private var loaded = false

    private var firstName: String { job.customerName.split(separator: " ").first.map(String.init) ?? "" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: L10n.t("Klientui", "For the client", "Клиенту"))
            if let error {
                InlineErrorBanner(message: error)
            }

            row(
                symbol: "sparkles",
                title: L10n.t("Foto ataskaita", "Photo report", "Фотоотчёт"),
                detail: job.photos.contains { $0.stage == .after }
                    ? L10n.t("Nuotraukos prieš ir po, atlikti darbai ir atsiliepimo mygtukas.", "Before/after photos, the work done and a review button.", "Фото до/после, список работ и кнопка отзыва.")
                    : L10n.t("Pridėkite nuotraukų „po“ — ataskaita atrodys geriausiai.", "Add “after” photos — the report looks best with them.", "Добавьте фото «после» — с ними отчёт лучше.")
            )
            if let report {
                actions(url: report, text: PublicLinks.reportMessage(firstName: firstName, vehicle: job.vehicle, url: report), refresh: makeReport)
            } else {
                makeButton(L10n.t("Sukurti ataskaitą", "Create report", "Создать отчёт"), key: "report", action: makeReport)
            }

            Divider().background(Theme.divider)

            row(
                symbol: "checkmark.seal",
                title: L10n.t("Garantijos sertifikatas", "Warranty certificate", "Гарантийный сертификат") + (certificate.map { "  \($0.number)" } ?? ""),
                detail: L10n.t("Su numeriu ir QR patikra, klientas atsisiunčia PDF.", "Numbered, verifiable by QR; the client downloads a PDF.", "С номером и QR-проверкой, клиент скачивает PDF.")
            )
            HStack(spacing: 8) {
                Picker(L10n.t("Produktas", "Product", "Продукт"), selection: $product) {
                    ForEach(PublicLinks.Product.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onChange(of: product) { _, next in years = next.defaultYears }
                Picker(L10n.t("Metai", "Years", "Лет"), selection: $years) {
                    ForEach([1, 2, 3, 4, 5, 7, 10], id: \.self) { value in
                        Text(L10n.t("\(value) m.", "\(value) yr", "\(value) г.")).tag(value)
                    }
                }
                .pickerStyle(.menu)
                .tint(Theme.textPrimary)
                .fixedSize()
            }
            if let certificate {
                actions(
                    url: certificate.url,
                    text: PublicLinks.certificateMessage(firstName: firstName, vehicle: job.vehicle, url: certificate.url),
                    refreshLabel: L10n.t("Išduoti iš naujo su pasirinktu produktu ir terminu", "Re-issue with the chosen product and term", "Выдать заново с выбранным продуктом и сроком"),
                    refresh: makeCertificate
                )
            } else {
                makeButton(L10n.t("Išduoti sertifikatą", "Issue certificate", "Выдать сертификат"), key: "certificate", action: makeCertificate)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .brandCard()
        .task(id: job.id) {
            product = .guess(from: job.service)
            years = product.defaultYears
            guard !loaded else { return }
            loaded = true
            let existing = await PublicLinks.existing(store.sync, jobID: job.id)
            report = existing.report
            certificate = existing.certificate
        }
    }

    private func row(symbol: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.app(size: 15, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34)
                .background(Theme.accent.opacity(0.12), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.app(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func makeButton(_ title: String, key: String, action: @escaping () async -> Void) -> some View {
        Button {
            Task { await action() }
        } label: {
            HStack(spacing: 8) {
                if busy == key { ProgressView().tint(Theme.textPrimary) }
                Text(busy == key ? L10n.t("Ruošiama…", "Preparing…", "Готовим…") : title)
                    .font(.app(size: 15, weight: .semibold))
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
        }
        .buttonStyle(.pressable)
        .disabled(busy != nil)
    }

    private func actions(url: String, text: String, refreshLabel: String? = nil, refresh: @escaping () async -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let whatsApp = PublicLinks.whatsApp(phone: job.customerPhone, text: text) {
                    Button { openURL(whatsApp) } label: {
                        Label("WhatsApp", systemImage: "message.fill")
                            .font(.app(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(Color(red: 0.145, green: 0.827, blue: 0.4), in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.pressable)
                }
                ShareLink(item: text) {
                    Label(L10n.t("Siųsti", "Send", "Отправить"), systemImage: "square.and.arrow.up")
                        .font(.app(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
                }
                if let link = URL(string: url) {
                    Button { openURL(link) } label: {
                        Image(systemName: "safari")
                            .font(.app(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 46, height: 42)
                            .background(Theme.surfaceElevated, in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(L10n.t("Atidaryti", "Open", "Открыть"))
                }
            }
            Button {
                Task { await refresh() }
            } label: {
                Text(busy != nil ? L10n.t("Atnaujinama…", "Updating…", "Обновляем…") : refreshLabel ?? L10n.t("Atnaujinti su naujausiomis nuotraukomis", "Update with the latest photos", "Обновить с последними фото"))
                    .font(.app(size: 12))
                    .foregroundStyle(Theme.textTertiary)
            }
            .disabled(busy != nil)
        }
    }

    private func makeReport() async {
        busy = "report"
        error = nil
        defer { busy = nil }
        do {
            report = try await PublicLinks.publishReport(store.sync, jobID: job.id)
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {
            self.error = PublicLinks.Failure(status: 0).message
        }
    }

    private func makeCertificate() async {
        busy = "certificate"
        error = nil
        defer { busy = nil }
        do {
            certificate = try await PublicLinks.publishCertificate(store.sync, jobID: job.id, product: product, years: years)
        } catch let failure as PublicLinks.Failure {
            error = failure.message
        } catch {
            self.error = PublicLinks.Failure(status: 0).message
        }
    }
}
