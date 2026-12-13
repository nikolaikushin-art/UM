import Foundation
import UIKit

/// Builds the studio's printable and shareable documents.
///
/// Everything is produced on the device: an invoice PDF, an order act, and
/// spreadsheet exports. No document ever leaves the app by itself — the person
/// chooses where it goes through the system share sheet, which is also what
/// keeps this honest under App Review: documents are never uploaded anywhere.
enum DocumentExport {
    /// A4 at 72 dpi, the European paper size.
    private static let pageSize = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    private static let margin: CGFloat = 46

    // MARK: - Invoice

    /// Renders the invoice / receipt for one order.
    /// Returns a file URL in the temporary directory, ready for `ShareLink`.
    static func invoicePDF(
        job: Job,
        paid: Int,
        due: Int,
        invoice: InvoiceRecord?,
        profile: StudioProfile
    ) throws -> URL {
        let title = invoice.map { L10n.t("Sąskaita Nr. \($0.number)", "Invoice No. \($0.number)", "Счёт № \($0.number)") } ?? L10n.t("Sąskaita", "Invoice", "Счёт")
        let renderer = UIGraphicsPDFRenderer(bounds: pageSize, format: documentFormat(title: title))

        let data = renderer.pdfData { context in
            context.beginPage()
            var y = margin

            y = drawHeader(
                title: invoice.map { L10n.t("SĄSKAITA FAKTŪRA Nr. \($0.number)", "INVOICE No. \($0.number)", "СЧЁТ № \($0.number)") } ?? L10n.t("SĄSKAITA FAKTŪRA", "INVOICE", "СЧЁТ"),
                date: invoice?.issuedAt ?? Date(),
                profile: profile,
                at: y
            )

            y = drawSectionTitle(L10n.t("Klientas ir automobilis", "Client and car", "Клиент и автомобиль"), at: y)
            y = drawRow(L10n.t("Klientas", "Client", "Клиент"), job.customerName, at: y)
            if !job.customerPhone.isEmpty {
                y = drawRow(L10n.t("Telefonas", "Phone", "Телефон"), job.customerPhone, at: y)
            }
            y = drawRow(L10n.t("Automobilis", "Car", "Автомобиль"), job.vehicle, at: y)
            y = drawRow(L10n.t("Valst. numeris", "Plate", "Госномер"), job.plate.isEmpty ? "—" : job.plate, at: y)
            if let checkIn = job.checkIn, checkIn.mileage > 0 {
                y = drawRow(L10n.t("Rida priėmimo metu", "Mileage at check-in", "Пробег при приёмке"), Formatters.mileage(checkIn.mileage), at: y)
            }

            y += 10
            y = drawSectionTitle(L10n.t("Darbai", "Work", "Работы"), at: y)
            y = drawRow(job.service, Formatters.money(job.price), at: y, isEmphasised: true)

            // Completed checklist steps are the itemised proof of what was done.
            let done = job.steps.filter(\.isDone)
            for step in done.prefix(14) {
                y = drawBullet(step.title, at: y)
            }

            y += 10
            y = drawDivider(at: y)
            if job.discount > 0 {
                y = drawRow(L10n.t("Nuolaida", "Discount", "Скидка") + (job.offerName.map { " (\($0))" } ?? ""), "− " + Formatters.money(job.discount), at: y)
            }
            y = drawRow(L10n.t("Iš viso", "Total", "Итого"), Formatters.money(job.total), at: y, isEmphasised: true)
            if !profile.ogrn.isEmpty {
                // A VAT payer's invoice states the VAT contained in the total.
                y = drawRow(
                    L10n.t("Iš jų PVM \(Formatters.vatRatePercent) %", "Incl. VAT \(Formatters.vatRatePercent)%", "В т. ч. НДС \(Formatters.vatRatePercent) %"),
                    Formatters.money(Formatters.vatIncluded(in: job.total)),
                    at: y
                )
            }
            y = drawRow(L10n.t("Apmokėta", "Paid", "Оплачено"), Formatters.money(paid), at: y)
            y = drawRow(L10n.t("Liko mokėti", "Balance due", "Остаток к оплате"), Formatters.money(due), at: y, isEmphasised: true)
            y = drawDivider(at: y)

            if due == 0 {
                y += 6
                y = drawNote(L10n.t("Apmokėta pilnai. Dokumentas patvirtina apmokėjimą.", "Paid in full. This document confirms payment.", "Оплачено полностью. Документ служит подтверждением оплаты."), at: y)
            }

            if let handover = job.handover {
                y += 6
                y = drawRow(L10n.t("Atiduota", "Handed over", "Выдано"), Formatters.invoiceDate(handover.handedAt), at: y)
                if !handover.receivedBy.isEmpty {
                    y = drawRow(L10n.t("Automobilį priėmė", "Car received by", "Принял автомобиль"), handover.receivedBy, at: y)
                }
            }

            drawFooter(profile: profile)
        }

        return try write(data, name: fileName(prefix: "Schet", job: job), ext: "pdf")
    }

    // MARK: - Order act

    /// The full order card as a document: check-in condition, work performed,
    /// materials and money. This is what settles a dispute with a client.
    static func orderActPDF(
        job: Job,
        payments: [Payment],
        paid: Int,
        due: Int,
        profile: StudioProfile
    ) throws -> URL {
        let renderer = UIGraphicsPDFRenderer(bounds: pageSize, format: documentFormat(title: L10n.t("Užsakymo aktas", "Order act", "Акт по заказу")))

        let data = renderer.pdfData { context in
            context.beginPage()
            var y = margin

            y = drawHeader(
                title: L10n.t("ATLIKTŲ DARBŲ AKTAS", "CERTIFICATE OF COMPLETED WORK", "АКТ ВЫПОЛНЕННЫХ РАБОТ"),
                date: job.completedAt ?? Date(),
                profile: profile,
                at: y
            )

            y = drawSectionTitle(L10n.t("Užsakymas", "Order", "Заказ"), at: y)
            y = drawRow(L10n.t("Klientas", "Client", "Клиент"), job.customerName, at: y)
            y = drawRow(L10n.t("Automobilis", "Car", "Автомобиль"), "\(job.vehicle) · \(job.plate.isEmpty ? L10n.t("be numerio", "no plate", "без номера") : job.plate)", at: y)
            y = drawRow(L10n.t("Paslauga", "Service", "Услуга"), job.service, at: y)
            y = drawRow(L10n.t("Meistras", "Technician", "Мастер"), job.assignedTo.isEmpty ? "—" : job.assignedTo, at: y)
            y = drawRow(L10n.t("Būsena", "Status", "Статус"), job.status.title, at: y)

            if let checkIn = job.checkIn {
                y += 10
                y = drawSectionTitle(L10n.t("Priėmimas", "Check-in", "Приёмка"), at: y)
                y = drawRow(L10n.t("Priimta", "Received", "Принято"), Formatters.invoiceDate(checkIn.checkedAt), at: y)
                if checkIn.mileage > 0 {
                    y = drawRow(L10n.t("Rida", "Mileage", "Пробег"), Formatters.mileage(checkIn.mileage), at: y)
                }
                if !checkIn.damageNotes.isEmpty {
                    y = drawWrapped(L10n.t("Pažymėti pažeidimai: \(checkIn.damageNotes)", "Noted damage: \(checkIn.damageNotes)", "Отмеченные повреждения: \(checkIn.damageNotes)"), at: y)
                }
                y = drawRow(
                    L10n.t("Kliento parašas", "Client signature", "Подпись клиента"),
                    checkIn.signature == nil ? L10n.t("negautas", "not received", "не получена") : L10n.t("gautas priėmimo metu", "received at check-in", "получена при приёмке"),
                    at: y
                )
            }

            let done = job.steps.filter(\.isDone)
            if !done.isEmpty {
                y += 10
                y = drawSectionTitle(L10n.t("Atlikti etapai", "Completed steps", "Выполненные этапы"), at: y)
                for step in done.prefix(16) {
                    y = drawBullet(step.title, at: y)
                }
            }

            if !job.materials.isEmpty {
                y += 10
                y = drawSectionTitle(L10n.t("Panaudotos medžiagos", "Materials used", "Использованные материалы"), at: y)
                for material in job.materials.prefix(12) {
                    y = drawBullet("\(material.name) — \(material.displayQuantity)", at: y)
                }
            }

            y += 10
            y = drawSectionTitle(L10n.t("Atsiskaitymas", "Settlement", "Расчёт"), at: y)
            y = drawDivider(at: y)
            y = drawRow(L10n.t("Iš viso", "Total", "Итого"), Formatters.money(job.total), at: y, isEmphasised: true)
            for payment in payments.prefix(10) {
                let label = payment.isRefund ? L10n.t("Grąžinimas", "Refund", "Возврат") : L10n.t("Mokėjimas (\(payment.method.title))", "Payment (\(payment.method.title))", "Оплата (\(payment.method.title))")
                y = drawRow("\(label), \(Formatters.historyDate(payment.date))", Formatters.money(payment.amount), at: y)
            }
            y = drawRow(L10n.t("Apmokėta", "Paid", "Оплачено"), Formatters.money(paid), at: y)
            y = drawRow(L10n.t("Likutis", "Balance", "Остаток"), Formatters.money(due), at: y, isEmphasised: true)
            y = drawDivider(at: y)

            y += 18
            drawSignatureLines(at: y)

            drawFooter(profile: profile)
        }

        return try write(data, name: fileName(prefix: "Akt", job: job), ext: "pdf")
    }

    // MARK: - Spreadsheets

    /// Builds a spreadsheet file. Excel with a Lithuanian locale expects a semicolon separator and
    /// a UTF-8 BOM, otherwise Cyrillic arrives as mojibake and every column lands
    /// in one cell — so both are written deliberately.
    static func spreadsheet(name: String, headers: [String], rows: [[String]]) throws -> URL {
        var text = headers.map(escapeCSV).joined(separator: ";") + "\r\n"
        for row in rows {
            text += row.map(escapeCSV).joined(separator: ";") + "\r\n"
        }

        var data = Data([0xEF, 0xBB, 0xBF]) // UTF-8 BOM for Excel
        data.append(Data(text.utf8))
        return try write(data, name: name, ext: "csv")
    }

    nonisolated private static func escapeCSV(_ value: String) -> String {
        let cleaned = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(cleaned)\""
    }

    // MARK: - File plumbing

    private static func write(_ data: Data, name: String, ext: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Documents", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("\(name).\(ext)")
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func fileName(prefix: String, job: Job) -> String {
        let plate = job.plate.isEmpty ? "bez-nomera" : job.plate
        let safe = plate.components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "-")
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return "\(prefix)-\(safe)-\(formatter.string(from: Date()))"
    }

    private static func documentFormat(title: String) -> UIGraphicsPDFRendererFormat {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: title,
            kCGPDFContextCreator as String: "UNIQUE Operations",
        ]
        return format
    }

    // MARK: - Drawing helpers

    private static var contentWidth: CGFloat { pageSize.width - margin * 2 }

    private static func drawHeader(
        title: String,
        date: Date,
        profile: StudioProfile,
        at y: CGFloat
    ) -> CGFloat {
        let brand = profile.displayName.uppercased()
        brand.draw(
            at: CGPoint(x: margin, y: y),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 19, weight: .heavy),
                .foregroundColor: UIColor.black,
                .kern: 1.4,
            ]
        )

        profile.tagline.draw(
            at: CGPoint(x: margin, y: y + 24),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 9.5),
                .foregroundColor: UIColor.darkGray,
            ]
        )

        // Contacts sit under the tagline only when the studio filled them in:
        // a document never prints an empty label.
        let contacts = profile.documentContacts
        if !contacts.isEmpty {
            contacts.draw(
                at: CGPoint(x: margin, y: y + 37),
                withAttributes: [
                    .font: UIFont.systemFont(ofSize: 8.5),
                    .foregroundColor: UIColor.gray,
                ]
            )
        }

        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 13, weight: .bold),
            .foregroundColor: UIColor.black,
        ]
        let titleSize = title.size(withAttributes: titleAttributes)
        title.draw(
            at: CGPoint(x: pageSize.width - margin - titleSize.width, y: y),
            withAttributes: titleAttributes
        )

        let dateText = Formatters.invoiceDate(date)
        let dateAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10),
            .foregroundColor: UIColor.darkGray,
        ]
        let dateSize = dateText.size(withAttributes: dateAttributes)
        dateText.draw(
            at: CGPoint(x: pageSize.width - margin - dateSize.width, y: y + 20),
            withAttributes: dateAttributes
        )

        // Crimson rule from the studio wordmark.
        let rule = UIBezierPath(rect: CGRect(x: margin, y: y + 44, width: contentWidth, height: 2))
        UIColor(red: 0.89, green: 0.11, blue: 0.24, alpha: 1).setFill()
        rule.fill()

        return y + 62
    }

    private static func drawSectionTitle(_ text: String, at y: CGFloat) -> CGFloat {
        text.uppercased().draw(
            at: CGPoint(x: margin, y: y),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 9, weight: .bold),
                .foregroundColor: UIColor.gray,
                .kern: 0.8,
            ]
        )
        return y + 17
    }

    private static func drawRow(
        _ label: String,
        _ value: String,
        at y: CGFloat,
        isEmphasised: Bool = false
    ) -> CGFloat {
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10.5, weight: isEmphasised ? .semibold : .regular),
            .foregroundColor: isEmphasised ? UIColor.black : UIColor.darkGray,
        ]
        label.draw(at: CGPoint(x: margin, y: y), withAttributes: labelAttributes)

        let valueAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: isEmphasised ? .bold : .regular),
            .foregroundColor: UIColor.black,
        ]
        let size = value.size(withAttributes: valueAttributes)
        value.draw(
            at: CGPoint(x: pageSize.width - margin - size.width, y: y),
            withAttributes: valueAttributes
        )
        return y + 16
    }

    private static func drawBullet(_ text: String, at y: CGFloat) -> CGFloat {
        "•  \(text)".draw(
            in: CGRect(x: margin + 6, y: y, width: contentWidth - 6, height: 14),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 10),
                .foregroundColor: UIColor.darkGray,
            ]
        )
        return y + 14
    }

    private static func drawWrapped(_ text: String, at y: CGFloat) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10),
            .foregroundColor: UIColor.darkGray,
        ]
        let bounding = text.boundingRect(
            with: CGSize(width: contentWidth, height: 90),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes,
            context: nil
        )
        text.draw(
            with: CGRect(x: margin, y: y, width: contentWidth, height: bounding.height),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes,
            context: nil
        )
        return y + bounding.height + 6
    }

    private static func drawNote(_ text: String, at y: CGFloat) -> CGFloat {
        text.draw(
            at: CGPoint(x: margin, y: y),
            withAttributes: [
                .font: UIFont.systemFont(ofSize: 9.5, weight: .semibold),
                .foregroundColor: UIColor(red: 0.11, green: 0.49, blue: 0.27, alpha: 1),
            ]
        )
        return y + 16
    }

    private static func drawDivider(at y: CGFloat) -> CGFloat {
        let path = UIBezierPath(rect: CGRect(x: margin, y: y, width: contentWidth, height: 0.6))
        UIColor.lightGray.setFill()
        path.fill()
        return y + 10
    }

    private static func drawSignatureLines(at y: CGFloat) {
        let width = (contentWidth - 40) / 2
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 9),
            .foregroundColor: UIColor.darkGray,
        ]

        for (index, caption) in [L10n.t("Studija", "Studio", "Студия"), L10n.t("Klientas", "Client", "Клиент")].enumerated() {
            let x = margin + CGFloat(index) * (width + 40)
            let line = UIBezierPath(rect: CGRect(x: x, y: y, width: width, height: 0.6))
            UIColor.gray.setFill()
            line.fill()
            caption.draw(at: CGPoint(x: x, y: y + 5), withAttributes: attributes)
        }
    }

    private static func drawFooter(profile: StudioProfile) {
        // Legal requisites print above the standard notice when the studio has
        // entered them — an invoice from a real business needs them.
        let requisites = profile.documentRequisites
        if !requisites.isEmpty {
            requisites.draw(
                with: CGRect(x: margin, y: pageSize.height - margin - 40, width: contentWidth, height: 16),
                options: [.usesLineFragmentOrigin],
                attributes: [
                    .font: UIFont.systemFont(ofSize: 8),
                    .foregroundColor: UIColor.darkGray,
                ],
                context: nil
            )
        }

        let text = L10n.t("Dokumentas sugeneruotas studijos programėle. Asmens duomenys tvarkomi pagal studijos privatumo politiką ir BDAR.", "Document generated by the studio app. Personal data is processed under the studio privacy policy and the GDPR.", "Документ сформирован приложением студии. Персональные данные обрабатываются согласно политике конфиденциальности студии и GDPR.")
        text.draw(
            with: CGRect(x: margin, y: pageSize.height - margin - 22, width: contentWidth, height: 26),
            options: [.usesLineFragmentOrigin],
            attributes: [
                .font: UIFont.systemFont(ofSize: 7.5),
                .foregroundColor: UIColor.lightGray,
            ],
            context: nil
        )
    }
}
