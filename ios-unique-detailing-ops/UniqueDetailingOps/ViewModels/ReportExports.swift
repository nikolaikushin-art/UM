import Foundation

/// Spreadsheet exports for the manager's reports.
///
/// Every export is permission-gated, rate-limited and written to the audit
/// journal, because a spreadsheet of clients and money leaving the device is
/// exactly the kind of event a data operator must be able to account for.
extension AppStore {
    nonisolated enum ReportKind: String, CaseIterable, Sendable, Hashable {
        case orders
        case payments
        case team
        case inventory
        case debts
        case clients

        var title: String {
            switch self {
            case .orders: return L10n.t("Mėnesio užsakymai", "Orders this month", "Заказы за месяц")
            case .payments: return L10n.t("Mokėjimai ir grąžinimai", "Payments and refunds", "Оплаты и возвраты")
            case .team: return L10n.t("Komandos našumas", "Team output", "Выработка команды")
            case .inventory: return L10n.t("Sandėlio likučiai", "Stock levels", "Остатки склада")
            case .debts: return L10n.t("Įsiskolinimai", "Outstanding debt", "Задолженность")
            case .clients: return L10n.t("Klientai", "Clients", "Клиенты")
            }
        }

        var symbol: String {
            switch self {
            case .orders: return "list.bullet.rectangle"
            case .payments: return "creditcard"
            case .team: return "person.3"
            case .inventory: return "shippingbox"
            case .debts: return "exclamationmark.triangle"
            case .clients: return "person.2"
            }
        }

        /// Personal data leaves the device in these two — they need the stricter
        /// export permission, not merely the report one.
        var carriesPersonalData: Bool {
            self == .clients || self == .debts
        }
    }

    /// Builds one report as an Excel-compatible file and records the fact.
    func exportReport(_ kind: ReportKind) throws -> URL {
        guard can(.reportsRead) else { throw OperationError.notAllowed }
        if kind.carriesPersonalData {
            guard can(.dataExport) else { throw OperationError.notAllowed }
        }

        let key = "report:\(account?.email ?? "")"
        guard rateLimiter.allow(key, rule: .dataExport) else {
            throw OperationError.tooManyRequests(rateLimiter.retryAfter(key, rule: .dataExport))
        }

        let url: URL
        switch kind {
        case .orders: url = try ordersSpreadsheet()
        case .payments: url = try paymentsSpreadsheet()
        case .team: url = try teamSpreadsheet()
        case .inventory: url = try inventorySpreadsheet()
        case .debts: url = try debtsSpreadsheet()
        case .clients: url = try clientsSpreadsheet()
        }

        logAudit(
            .dataExported,
            object: kind.title,
            details: L10n.t("Ataskaita eksportuota į lentelę", "Report exported as a spreadsheet", "Выгрузка отчёта в таблицу")
        )
        return url
    }

    // MARK: - Builders

    private func ordersSpreadsheet() throws -> URL {
        let calendar = Calendar.current
        let monthStart = calendar.dateInterval(of: .month, for: Date())?.start ?? Date()
        let orders = jobsCompleted(from: monthStart, to: Date().addingTimeInterval(86_400))

        let rows = orders.map { job -> [String] in
            [
                Formatters.invoiceDate(job.completedAt ?? job.end),
                job.plate.isEmpty ? "—" : job.plate,
                job.vehicle,
                job.customerName,
                job.service,
                job.assignedTo,
                job.status.title,
                Formatters.moneyExport(job.total),
                "\(paidAmount(job))",
                "\(dueAmount(job))",
            ]
        }

        return try DocumentExport.spreadsheet(
            name: "Zakazy-\(fileStamp())",
            headers: [L10n.t("Data", "Date", "Дата"), L10n.t("Valst. numeris", "Plate", "Госномер"), L10n.t("Automobilis", "Car", "Автомобиль"), L10n.t("Klientas", "Client", "Клиент"), L10n.t("Paslauga", "Service", "Услуга"), L10n.t("Meistras", "Technician", "Мастер"), L10n.t("Būsena", "Status", "Статус"), L10n.t("Iš viso", "Total", "Итого"), L10n.t("Apmokėta", "Paid", "Оплачено"), L10n.t("Likutis", "Balance", "Остаток")],
            rows: rows
        )
    }

    private func paymentsSpreadsheet() throws -> URL {
        let rows = payments.sorted { $0.date > $1.date }.map { payment -> [String] in
            let job = job(id: payment.jobID)
            return [
                Formatters.invoiceDate(payment.date),
                payment.isRefund ? L10n.t("Grąžinimas", "Refund", "Возврат") : L10n.t("Mokėjimas", "Payment", "Оплата"),
                payment.method.title,
                payment.status.title,
                job?.plate ?? "—",
                job?.customerName ?? "—",
                Formatters.moneyExport(payment.amount),
                payment.receivedBy,
                payment.note,
            ]
        }

        return try DocumentExport.spreadsheet(
            name: "Oplaty-\(fileStamp())",
            headers: [L10n.t("Data", "Date", "Дата"), L10n.t("Tipas", "Type", "Тип"), L10n.t("Būdas", "Method", "Способ"), L10n.t("Būsena", "Status", "Статус"), L10n.t("Valst. numeris", "Plate", "Госномер"), L10n.t("Klientas", "Client", "Клиент"), L10n.t("Suma", "Amount", "Сумма"), L10n.t("Priėmė", "Logged by", "Принял"), L10n.t("Komentaras", "Note", "Комментарий")],
            rows: rows
        )
    }

    private func teamSpreadsheet() throws -> URL {
        let weekStart = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()

        let rows = staff.filter(\.isActive).map { member -> [String] in
            let done = jobs.filter {
                $0.assignedTo == member.fullName
                    && $0.status == .done
                    && ($0.completedAt ?? $0.end) >= weekStart
            }
            let revenue = done.reduce(0) { $0 + $1.total }
            return [
                member.fullName,
                member.role.title,
                Formatters.duration(seconds: shiftSeconds(for: member.id, period: .week)),
                "\(done.count)",
                Formatters.moneyExport(revenue),
            ]
        }

        return try DocumentExport.spreadsheet(
            name: "Komanda-\(fileStamp())",
            headers: [L10n.t("Darbuotojas", "Staff member", "Сотрудник"), L10n.t("Rolė", "Role", "Роль"), L10n.t("Valandos per savaitę", "Hours this week", "Часы за неделю"), L10n.t("Atiduota užsakymų", "Orders handed over", "Заказов выдано"), L10n.t("Pajamos", "Revenue", "Выручка")],
            rows: rows
        )
    }

    private func inventorySpreadsheet() throws -> URL {
        let rows = inventory.map { item -> [String] in
            [
                item.name,
                item.subtitle,
                item.category.title,
                item.quantityText,
                "\(item.lowThreshold) \(item.unit)",
                item.isLow ? L10n.t("Baigiasi", "Running out", "Заканчивается") : L10n.t("Pakanka", "In stock", "В норме"),
                Formatters.moneyExport(item.pricePerUnit),
                Formatters.moneyExport(Int((item.quantity * Double(item.pricePerUnit)).rounded())),
            ]
        }

        return try DocumentExport.spreadsheet(
            name: "Sklad-\(fileStamp())",
            headers: [L10n.t("Pozicija", "Item", "Позиция"), L10n.t("Aprašymas", "Description", "Описание"), L10n.t("Kategorija", "Category", "Категория"), L10n.t("Likutis", "In stock", "Остаток"), L10n.t("Min. atsarga", "Min. stock", "Мин. запас"), L10n.t("Būsena", "Status", "Состояние"), L10n.t("Vieneto kaina", "Unit price", "Цена за ед."), L10n.t("Likučio vertė", "Stock value", "Стоимость остатка")],
            rows: rows
        )
    }

    private func debtsSpreadsheet() throws -> URL {
        let rows = debtJobs.map { job -> [String] in
            [
                Formatters.invoiceDate(job.completedAt ?? job.end),
                job.customerName,
                job.customerPhone,
                job.plate.isEmpty ? "—" : job.plate,
                job.service,
                Formatters.moneyExport(job.total),
                "\(paidAmount(job))",
                "\(dueAmount(job))",
            ]
        }

        return try DocumentExport.spreadsheet(
            name: "Dolgi-\(fileStamp())",
            headers: [L10n.t("Data", "Date", "Дата"), L10n.t("Klientas", "Client", "Клиент"), L10n.t("Telefonas", "Phone", "Телефон"), L10n.t("Valst. numeris", "Plate", "Госномер"), L10n.t("Paslauga", "Service", "Услуга"), L10n.t("Iš viso", "Total", "Итого"), L10n.t("Apmokėta", "Paid", "Оплачено"), L10n.t("Skola", "Debt", "Долг")],
            rows: rows
        )
    }

    private func clientsSpreadsheet() throws -> URL {
        let rows = customers.map { customer -> [String] in
            let history = jobs(forCustomer: customer.id)
            let spent = history.reduce(0) { $0 + paidAmount($1) }
            return [
                customer.fullName,
                customer.phone,
                vehicles(for: customer.id).map(\.plate).joined(separator: ", "),
                "\(history.count)",
                "\(spent)",
                "\(clientBalance(customer.id))",
                history.map { $0.completedAt ?? $0.end }.max().map(Formatters.invoiceDate) ?? "—",
            ]
        }

        return try DocumentExport.spreadsheet(
            name: "Klienty-\(fileStamp())",
            headers: [L10n.t("Klientas", "Client", "Клиент"), L10n.t("Telefonas", "Phone", "Телефон"), L10n.t("Automobiliai", "Cars", "Автомобили"), L10n.t("Užsakymų", "Orders", "Заказов"), L10n.t("Iš viso apmokėta", "Total paid", "Оплачено всего"), L10n.t("Balansas", "Balance", "Баланс"), L10n.t("Paskutinis vizitas", "Last visit", "Последний визит")],
            rows: rows
        )
    }

    private func fileStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date())
    }
}
