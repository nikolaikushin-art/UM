import Foundation

/// Demo dataset used on first launch. Once the user edits anything the state is
/// persisted locally and the seed is no longer applied.
nonisolated enum SeedData {
    static func time(_ hour: Int, _ minute: Int, dayOffset: Int = 0) -> Date {
        let calendar = Calendar(identifier: .gregorian)
        let base = calendar.startOfDay(for: Date())
        let day = calendar.date(byAdding: .day, value: dayOffset, to: base) ?? base
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    static func steps(_ titles: [String], doneCount: Int = 0, runningIndex: Int? = nil, minutes: [Int] = []) -> [ChecklistStep] {
        titles.enumerated().map { index, title in
            var step = ChecklistStep(title: title)
            step.isDone = index < doneCount
            if index < minutes.count {
                step.elapsedSeconds = minutes[index] * 60
            }
            if let runningIndex, runningIndex == index {
                step.startedAt = Date().addingTimeInterval(-360)
            }
            return step
        }
    }

    // MARK: - Clients (fixed identities so vehicles, orders and payments link up)

    static let petrov = Customer(
        fullName: "Jonas Petraitis",
        phone: "+370 621 24011",
        email: "jonas.petraitis@gmail.com",
        note: "Nuolatinis klientas, mieliau skambina.",
        createdAt: time(10, 0, dayOffset: -210)
    )
    static let smirnova = Customer(
        fullName: "Agnė Kazlauskienė",
        phone: "+370 621 11842",
        email: "agne.kazlauskiene@gmail.com",
        createdAt: time(11, 0, dayOffset: -140)
    )
    static let orlov = Customer(
        fullName: "Lukas Jankauskas",
        phone: "+370 681 77163",
        createdAt: time(12, 0, dayOffset: -96)
    )
    static let kuznetsova = Customer(
        fullName: "Ieva Paulauskienė",
        phone: "+370 611 30477",
        createdAt: time(9, 30, dayOffset: -60)
    )
    static let romanov = Customer(
        fullName: "Paulius Žukauskas",
        phone: "+370 621 22090",
        note: "Keramika kartą per metus, priminti vasarį.",
        createdAt: time(16, 0, dayOffset: -380)
    )
    static let kirillov = Customer(
        fullName: "Mindaugas Butkus",
        phone: "+370 603 55508",
        createdAt: time(13, 0, dayOffset: -45)
    )
    static let belova = Customer(
        fullName: "Greta Urbonaitė",
        phone: "+370 621 44119",
        createdAt: time(9, 0, dayOffset: -30)
    )
    static let litvinova = Customer(
        fullName: "Laura Vasiliauskaitė",
        phone: "+370 696 70031",
        email: "laura.v@inbox.lt",
        createdAt: time(14, 0, dayOffset: -12)
    )
    static let ershov = Customer(
        fullName: "Karolis Navickas",
        phone: "+370 600 81223",
        createdAt: time(15, 0, dayOffset: -5)
    )

    static let customers: [Customer] = [
        petrov, smirnova, orlov, kuznetsova, romanov, kirillov, belova, litvinova, ershov,
    ]

    // MARK: - Vehicles

    static let vehicles: [Vehicle] = [
            Vehicle(customerID: petrov.id, model: "BMW X5", plate: "KLM 123", year: "2021", color: "Juoda", assetName: "bmw_x5_detailing_studio"),
            Vehicle(customerID: smirnova.id, model: "Mercedes C-Class", plate: "EVA 777", year: "2019", color: "Sidabrinė", assetName: "mercedes_benz_c_class_sedan"),
            Vehicle(customerID: orlov.id, model: "Audi Q7", plate: "JNK 500", year: "2020", color: "Mėlyna", assetName: "audi_q7_detailing_studio"),
            Vehicle(customerID: kuznetsova.id, model: "Toyota Camry", plate: "MTR 789", year: "2022", color: "Balta", assetName: "toyota_camry_detailing"),
            Vehicle(customerID: romanov.id, model: "Porsche Cayenne", plate: "UMW 300", year: "2023", color: "Grafitinė", assetName: "porsche_cayenne_detailing_bay"),
            Vehicle(customerID: kirillov.id, model: "Mercedes-Benz GLE", plate: "KRP 440", year: "2020", color: "Tamsiai pilka", assetName: "mercedes_benz_c_class_sedan"),
            Vehicle(customerID: belova.id, model: "Porsche Macan", plate: "HEV 808", year: "2021", color: "Juoda", assetName: "porsche_cayenne_detailing_bay"),
            Vehicle(customerID: litvinova.id, model: "Toyota RAV4", plate: "LAS 119", year: "2024", color: "Balta", assetName: "toyota_camry_detailing"),
        Vehicle(customerID: ershov.id, model: "Audi A6", plate: "ROT 202", year: "2022", color: "Pilka", assetName: "audi_q7_detailing_studio"),
    ]

    // MARK: - Service catalog

    /// The studio's price list, as published on uniquemotorworks.lt. Fixed IDs
    /// (identical on iOS, Android and desktop) so devices that sync never end up
    /// with the catalogue twice. A price of 0 means "agreed per car" — the
    /// manager fills it in under Studio → Price list.
    static let services: [ServiceItem] = [
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000001")!,
            name: "Detalus automobilio valymas",
            price: 11_000,
            hours: 3.0,
            steps: ["Detalus kėbulo plovimas", "Sausas salono valymas", "Ilgalaikis vaškavimas", "Dugno plovimas"],
            assetName: "bmw_x5_detailing_studio"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000002")!,
            name: "Apsauginės kėbulo dangos padengimas",
            price: 25_000,
            hours: 5.0,
            steps: ["Detalus kėbulo plovimas", "Vieno etapo kėbulo poliravimas", "Hidrofobinė NANO danga"],
            assetName: "mercedes_benz_c_class_sedan",
            repeatMonths: 12
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000003")!,
            name: "Cheminis salono valymas",
            price: 17_000,
            hours: 4.0,
            steps: ["Kėbulo plovimas", "Salono cheminis valymas", "Plastmasių atnaujinimas", "Salono ozonavimas"],
            assetName: "audi_q7_detailing_studio"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000004")!,
            name: "Kėbulo priežiūra",
            price: 41_140,
            hours: 6.0,
            steps: ["Detalus kėbulo plovimas", "2 etapų poliravimas", "Ilgalaikio vaško padengimas"],
            assetName: "mercedes_benz_c_class_sedan"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000005")!,
            name: "Kėbulo priežiūra TOP",
            price: 48_400,
            hours: 8.0,
            steps: ["Detalus kėbulo plovimas", "Spalvos atnaujinimas", "Nano langai + kėbulas"],
            assetName: "porsche_cayenne_detailing_bay",
            repeatMonths: 12
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000006")!,
            name: "Apsauginės PPF plėvelės klijavimas",
            price: 0,
            hours: 12.0,
            steps: ["Kėbulo paruošimas", "Plėvelės iškirpimas", "Klijavimas", "Kaitinimas ir sutraukimas", "Kokybės kontrolė"],
            assetName: "porsche_cayenne_detailing_bay",
            repeatMonths: 24
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000007")!,
            name: "Automobilių spalvos keitimas",
            price: 0,
            hours: 12.0,
            steps: ["Kėbulo plovimas ir nuriebalinimas", "Detalių išmontavimas", "Plėvelės klijavimas", "Detalių sumontavimas", "Kokybės kontrolė"],
            assetName: "porsche_cayenne_detailing_bay"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000008")!,
            name: "Detalus automobilio plovimas",
            price: 0,
            hours: 2.0,
            steps: ["Kėbulo plovimas", "Ratlankių valymas", "Džiovinimas", "Galutinė apžiūra"],
            assetName: "toyota_camry_detailing"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000009")!,
            name: "Interjero priežiūra TOP",
            price: 21_780,
            hours: 4.0,
            steps: ["Išorės plovimas", "Detalus salono valymas", "Odinių paviršių impregnavimas"],
            assetName: "audi_q7_detailing_studio"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000010")!,
            name: "Automobilių salono ozonavimas",
            price: 0,
            hours: 1.0,
            steps: ["Salono paruošimas", "Ozonavimas", "Vėdinimas", "Galutinė apžiūra"],
            assetName: "audi_q7_detailing_studio"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000011")!,
            name: "Automobilių salono restauravimas",
            price: 0,
            hours: 6.0,
            steps: ["Pažeidimų įvertinimas", "Odos valymas", "Odos atkūrimas ir dažymas", "Impregnavimas", "Kokybės kontrolė"],
            assetName: "mercedes_benz_c_class_sedan"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000012")!,
            name: "Ratlankių restauravimas",
            price: 0,
            hours: 6.0,
            steps: ["Ratų nuėmimas", "Šlifavimas ir paruošimas", "Dažymas", "Lakavimas", "Ratų sumontavimas"],
            assetName: "bmw_x5_detailing_studio"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000013")!,
            name: "Žibintų priežiūra",
            price: 18_150,
            hours: 1.5,
            steps: ["Žibintų poliravimas", "Žibintų apklijavimas"],
            assetName: "mercedes_benz_c_class_sedan"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000014")!,
            name: "Automobilių kėbulo poliravimas",
            price: 0,
            hours: 6.0,
            steps: ["Detalus kėbulo plovimas", "Kėbulo poliravimas", "Ilgalaikis vaškavimas", "Kokybės kontrolė"],
            assetName: "mercedes_benz_c_class_sedan"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000015")!,
            name: "Keramikinių NANO dangų dengimas",
            price: 0,
            hours: 8.0,
            steps: ["Detalus kėbulo plovimas", "Spalvos atnaujinimas (poliravimas)", "NANO danga kėbului", "NANO danga stiklams", "Kokybės kontrolė"],
            assetName: "porsche_cayenne_detailing_bay",
            repeatMonths: 12
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000016")!,
            name: "Salono cheminis / sausas valymas",
            price: 0,
            hours: 4.0,
            steps: ["Salono siurbimas", "Cheminis / sausas valymas", "Plastmasių valymas", "Galutinė apžiūra"],
            assetName: "audi_q7_detailing_studio"
        ),
        ServiceItem(
            id: UUID(uuidString: "5e100000-0000-0000-0000-000000000017")!,
            name: "Konsultacija (spalvos keitimas, Unique Wheels)",
            price: 0,
            hours: 0.5,
            steps: ["Poreikių aptarimas", "Variantų ir kainos pasiūlymas"],
            assetName: "toyota_camry_detailing"
        ),
    ]

    // MARK: - Leads

    static let leads: [Lead] = [
            Lead(
                fullName: "Vytautas Kairys",
                phone: "+370 621 55501",
                vehicleModel: "Porsche Macan",
                serviceName: "Keramikinių NANO dangų dengimas",
                source: .instagram,
                callbackAt: time(14, 0),
                note: "Klausė apie dangos garantiją."
            ),
            Lead(
                fullName: "Simona Balčiūnaitė",
                phone: "+370 621 33384",
                vehicleModel: "Kia Sportage",
                serviceName: "Automobilių kėbulo poliravimas",
                source: .site,
                callbackAt: time(18, 30, dayOffset: 1)
            ),
        Lead(
            fullName: "Andrius Rimkus",
            phone: "+370 611 90255",
            vehicleModel: "Volkswagen Tiguan",
            serviceName: "Cheminis salono valymas",
            source: .referral,
            note: "Rekomendavo Karolis Navickas."
        ),
    ]

    // MARK: - Inventory

    static let inventory: [InventoryItem] = [
        InventoryItem(
            name: "Vaškas Carbon Wax",
            subtitle: "Apsauginis vaškas, premium",
            category: .chemicals,
            unit: "l",
            quantity: 1.2,
            capacity: 2.0,
            lowThreshold: 0.5,
            pricePerUnit: 4_500
        ),
        InventoryItem(
            name: "Poliravimo pasta 3M",
            subtitle: "Abrazyvinė pasta",
            category: .polish,
            unit: "ml",
            quantity: 400,
            capacity: 2000,
            lowThreshold: 500,
            pricePerUnit: 3,
        ),
        InventoryItem(
            name: "Mikropluošto šluostės",
            subtitle: "Premium, 400 g/m²",
            category: .consumables,
            unit: "vnt.",
            quantity: 60,
            capacity: 80,
            lowThreshold: 20,
            pricePerUnit: 250
        ),
        InventoryItem(
            name: "Kėbulo šampūnas",
            subtitle: "pH neutralus",
            category: .chemicals,
            unit: "l",
            quantity: 3.5,
            capacity: 5.0,
            lowThreshold: 1.0,
            pricePerUnit: 1_200
        ),
        InventoryItem(
            name: "Poliravimo padai",
            subtitle: "Įvairaus kietumo",
            category: .equipment,
            unit: "vnt.",
            quantity: 8,
            capacity: 40,
            lowThreshold: 10,
            pricePerUnit: 900
        ),
        InventoryItem(
            name: "Salono valiklis",
            subtitle: "Audiniams ir plastikui",
            category: .chemicals,
            unit: "l",
            quantity: 2.4,
            capacity: 4.0,
            lowThreshold: 1.0,
            pricePerUnit: 1_100
        ),
        InventoryItem(
            name: "Keramika Ceramic Pro",
            subtitle: "9H apsauginė danga",
            category: .chemicals,
            unit: "ml",
            quantity: 120,
            capacity: 600,
            lowThreshold: 150,
            pricePerUnit: 120
        ),
        InventoryItem(
            name: "Nuriebalintojas",
            subtitle: "Izopropilo pagrindu",
            category: .chemicals,
            unit: "l",
            quantity: 4.0,
            capacity: 5.0,
            lowThreshold: 1.0,
            pricePerUnit: 800
        ),
        InventoryItem(
            name: "Aplikatoriai",
            subtitle: "Poroloniniai, vidutiniai",
            category: .consumables,
            unit: "vnt.",
            quantity: 45,
            capacity: 100,
            lowThreshold: 20,
            pricePerUnit: 150
        ),
        InventoryItem(
            name: "Abrazyvinis molis",
            subtitle: "Lako valymui",
            category: .consumables,
            unit: "vnt.",
            quantity: 6,
            capacity: 20,
            lowThreshold: 8,
            pricePerUnit: 1_500
        ),
    ]

    // MARK: - Orders

    /// Fixed identifiers so orders, payments and clients link up across seed
    /// collections no matter how many times they are computed.
    static func jobID(_ n: Int) -> UUID {
        UUID(uuidString: "E1000000-0000-0000-0000-" + String(format: "%012d", n))!
    }

    static func jobs(inventory: [InventoryItem]) -> [Job] {
        func itemID(_ name: String) -> UUID {
            inventory.first { $0.name == name }?.id ?? UUID()
        }
        func vehicle(_ customer: Customer, model: String) -> Vehicle {
            vehicles.first { $0.customerID == customer.id && $0.model == model }
                ?? Vehicle(customerID: customer.id, model: model, plate: "")
        }

        let petrovBMW = vehicle(petrov, model: "BMW X5")
        let smirnovaMercedes = vehicle(smirnova, model: "Mercedes C-Class")
        let orlovAudi = vehicle(orlov, model: "Audi Q7")
        let kuznetsovaToyota = vehicle(kuznetsova, model: "Toyota Camry")
        let romanovPorsche = vehicle(romanov, model: "Porsche Cayenne")
        let kirillovLexus = vehicle(kirillov, model: "Mercedes-Benz GLE")
        let belovaRover = vehicle(belova, model: "Porsche Macan")
        let litvinovaTesla = vehicle(litvinova, model: "Toyota RAV4")
        let ershovVolvo = vehicle(ershov, model: "Audi A6")

        var lexusJob = Job(
            id: jobID(6),
            vehicle: "Mercedes-Benz GLE",
            plate: "KRP 440",
            customerName: "Mindaugas Butkus",
            customerPhone: kirillov.phone,
            service: "Žibintų priežiūra",
            bay: 2,
            start: time(13, 0),
            end: time(14, 15),
            price: 15_000,
            status: .done,
            assetName: "mercedes_benz_c_class_sedan",
            assignedTo: "Eglė Vaitkutė",
            steps: steps(["Maskavimas", "Šlifavimas", "Poliravimas", "Apsauginis lakas"], doneCount: 4, minutes: [8, 22, 18, 10]),
            clientID: kirillov.id,
            vehicleID: kirillovLexus.id,
            history: [
                JobEvent(date: time(9, 10), title: "Užsakymas sukurtas", detail: "Žibintų priežiūra, boksas 2", actor: "Rūta Petrauskienė"),
                JobEvent(date: time(12, 50), title: "Automobilis priimtas", detail: "Rida 64 300 km", actor: "Rūta Petrauskienė"),
                JobEvent(date: time(14, 10), title: "Automobilis atiduotas", detail: "Apmokėta pilnai", actor: "Rūta Petrauskienė"),
            ]
        )
        lexusJob.completedAt = time(14, 10)
        lexusJob.checkIn = CheckInRecord(mileage: 64_300, checkedAt: time(12, 50), receivedBy: "Rūta Petrauskienė")
        lexusJob.handover = HandoverRecord(handedAt: time(14, 10), receivedBy: "Rūta Petrauskienė")
        lexusJob.invoice = InvoiceRecord(number: 4098, issuedAt: time(14, 12), sentTo: kirillov.phone)

        var roverJob = Job(
            id: jobID(7),
            vehicle: "Porsche Macan",
            plate: "HEV 808",
            customerName: "Greta Urbonaitė",
            customerPhone: belova.phone,
            service: "Detalus automobilio plovimas",
            bay: 1,
            start: time(9, 0),
            end: time(10, 30),
            price: 7_000,
            status: .done,
            assetName: "porsche_cayenne_detailing_bay",
            assignedTo: "Tomas Kazlauskas",
            steps: steps(["Kėbulo plovimas", "Džiovinimas", "Ratlankių valymas", "Galutinė apžiūra"], doneCount: 4, minutes: [14, 9, 16, 6]),
            clientID: belova.id,
            vehicleID: belovaRover.id,
            history: [
                JobEvent(date: time(8, 40), title: "Užsakymas sukurtas", detail: "Detalus automobilio plovimas, boksas 1", actor: "Rūta Petrauskienė"),
                JobEvent(date: time(8, 55), title: "Automobilis priimtas", detail: "Rida 31 700 km · skilimas ant durelių", actor: "Rūta Petrauskienė"),
                JobEvent(date: time(10, 25), title: "Automobilis atiduotas", detail: "Likutis 70 € neapmokėtas", actor: "Rūta Petrauskienė"),
            ]
        )
        roverJob.completedAt = time(10, 25)
        roverJob.checkIn = CheckInRecord(mileage: 31_700, damageNotes: "Skilimas ant vairuotojo durelių", checkedAt: time(8, 55), receivedBy: "Rūta Petrauskienė")
        roverJob.handover = HandoverRecord(handedAt: time(10, 25), receivedBy: "Rūta Petrauskienė")

        var bmwJob = Job(
            id: jobID(1),
            vehicle: "BMW X5",
            plate: "KLM 123",
            customerName: "Jonas Petraitis",
            customerPhone: petrov.phone,
            service: "Detalus automobilio valymas",
            bay: 2,
            start: time(9, 30),
            end: time(12, 0),
            price: 9_000,
            status: .inProgress,
            assetName: "bmw_x5_detailing_studio",
            assignedTo: "Tomas Kazlauskas",
            steps: steps(
                ["Kėbulo plovimas", "Cheminis salono valymas", "Poliravimas", "Ilgalaikio vaško dengimas", "Galutinė apžiūra"],
                doneCount: 2,
                runningIndex: 2,
                minutes: [12, 25]
            ),
            materials: [
                MaterialUse(itemID: itemID("Vaškas Carbon Wax"), name: "Vaškas Carbon Wax", quantity: 200, unit: "ml"),
                MaterialUse(itemID: itemID("Poliravimo pasta 3M"), name: "Poliravimo pasta 3M", quantity: 150, unit: "ml"),
                MaterialUse(itemID: itemID("Mikropluošto šluostės"), name: "Mikropluošto šluostės", quantity: 4, unit: "vnt."),
            ],
            notes: "Klientas prašė ypatingą dėmesį skirti ratlankiams. Naudoti apsauginę dangą.",
            clientID: petrov.id,
            vehicleID: petrovBMW.id,
            history: [
                JobEvent(date: time(8, 30), title: "Užsakymas sukurtas", detail: "Detalus automobilio valymas, boksas 2", actor: "Rūta Petrauskienė"),
                JobEvent(date: time(9, 20), title: "Automobilis priimtas", detail: "Rida 45 900 km", actor: "Rūta Petrauskienė"),
                JobEvent(date: time(9, 25), title: "Mokėjimas 50 €", detail: "Avansas · grynieji", actor: "Rūta Petrauskienė"),
            ]
        )
        bmwJob.checkIn = CheckInRecord(mileage: 45_900, checkedAt: time(9, 20), receivedBy: "Rūta Petrauskienė")

        let mercedesJob = Job(
            id: jobID(2),
            vehicle: "Mercedes C-Class",
            plate: "EVA 777",
            customerName: "Agnė Kazlauskienė",
            customerPhone: smirnova.phone,
            service: "Automobilių kėbulo poliravimas",
            bay: 1,
            start: time(11, 0),
            end: time(12, 30),
            price: 34_000,
            status: .checkedIn,
            assetName: "mercedes_benz_c_class_sedan",
            assignedTo: "Eglė Vaitkutė",
            steps: steps(["Kėbulo paruošimas", "Abrazyvinis poliravimas", "Apsauginė priemonė", "Kokybės kontrolė"]),
            clientID: smirnova.id,
            vehicleID: smirnovaMercedes.id,
            checkIn: CheckInRecord(mileage: 58_200, damageNotes: "Smulkūs įbrėžimai ant variklio dangčio", checkedAt: time(10, 40), receivedBy: "Rūta Petrauskienė"),
            history: [
                JobEvent(date: time(10, 0), title: "Užsakymas sukurtas", detail: "Automobilių kėbulo poliravimas, boksas 1", actor: "Rūta Petrauskienė"),
                JobEvent(date: time(10, 40), title: "Automobilis priimtas", detail: "Rida 58 200 km · įbrėžimai ant dangčio", actor: "Rūta Petrauskienė"),
            ]
        )

        let audiJob = Job(
            id: jobID(3),
            vehicle: "Audi Q7",
            plate: "JNK 500",
            customerName: "Lukas Jankauskas",
            customerPhone: orlov.phone,
            service: "Cheminis salono valymas",
            bay: 3,
            start: time(13, 15),
            end: time(15, 0),
            price: 18_000,
            status: .scheduled,
            assetName: "audi_q7_detailing_studio",
            assignedTo: "Darius Stankevičius",
            steps: steps([
                "Salono siurbimas", "Lubų valymas", "Sėdynių valymas",
                "Plastiko valymas", "Odos impregnavimas", "Galutinė apžiūra",
            ]),
            clientID: orlov.id,
            vehicleID: orlovAudi.id
        )

        let toyotaJob = Job(
            id: jobID(4),
            vehicle: "Toyota Camry",
            plate: "MTR 789",
            customerName: "Ieva Paulauskienė",
            customerPhone: kuznetsova.phone,
            service: "Automobilių salono ozonavimas",
            bay: 1,
            start: time(15, 30),
            end: time(17, 0),
            price: 4_500,
            status: .scheduled,
            assetName: "toyota_camry_detailing",
            assignedTo: "Tomas Kazlauskas",
            steps: steps(["Kėbulo plovimas", "Džiovinimas", "Stiklų apdorojimas", "Žibintų priežiūra", "Galutinė apžiūra"]),
            clientID: kuznetsova.id,
            vehicleID: kuznetsovaToyota.id
        )

        let porscheJob = Job(
            id: jobID(5),
            vehicle: "Porsche Cayenne",
            plate: "UMW 300",
            customerName: "Paulius Žukauskas",
            customerPhone: romanov.phone,
            service: "Keramikinių NANO dangų dengimas",
            bay: 3,
            start: time(16, 0),
            end: time(18, 30),
            price: 55_000,
            status: .scheduled,
            assetName: "porsche_cayenne_detailing_bay",
            assignedTo: "Darius Stankevičius",
            steps: steps([
                "Plovimas ir nuriebalinimas", "Abrazyvinis poliravimas",
                "Keramikos dengimas", "Polimerizacija", "Kokybės kontrolė",
            ]),
            clientID: romanov.id,
            vehicleID: romanovPorsche.id
        )

        let teslaJob = Job(
            id: jobID(8),
            vehicle: "Toyota RAV4",
            plate: "LAS 119",
            customerName: "Laura Vasiliauskaitė",
            customerPhone: litvinova.phone,
            service: "Apsauginės PPF plėvelės klijavimas",
            bay: 2,
            start: time(10, 0, dayOffset: 1),
            end: time(13, 0, dayOffset: 1),
            price: 180_000,
            status: .scheduled,
            assetName: "toyota_camry_detailing",
            assignedTo: "Darius Stankevičius",
            steps: steps(["Kėbulo paruošimas", "Plėvelės iškirpimas", "Klijavimas", "Kaitinimas ir sutraukimas", "Kokybės kontrolė"]),
            clientID: litvinova.id,
            vehicleID: litvinovaTesla.id
        )

        let volvoJob = Job(
            id: jobID(9),
            vehicle: "Audi A6",
            plate: "ROT 202",
            customerName: "Karolis Navickas",
            customerPhone: ershov.phone,
            service: "Cheminis salono valymas",
            bay: 3,
            start: time(14, 0, dayOffset: 1),
            end: time(16, 30),
            price: 19_000,
            status: .scheduled,
            assetName: "audi_q7_detailing_studio",
            assignedTo: "Eglė Vaitkutė",
            steps: steps(["Salono siurbimas", "Sėdynių valymas", "Plastiko valymas", "Galutinė apžiūra"]),
            clientID: ershov.id,
            vehicleID: ershovVolvo.id
        )

        return [bmwJob, mercedesJob, audiJob, toyotaJob, porscheJob, lexusJob, roverJob, teslaJob, volvoJob]
    }

    // MARK: - Payments

    static let payments: [Payment] = [
        Payment(
            jobID: jobID(6),
            amount: 15_000,
            method: .card,
            note: "Pilnas apmokėjimas atidavimo metu",
            date: time(14, 12),
            receivedBy: "Rūta Petrauskienė"
        ),
        Payment(
            jobID: jobID(1),
            amount: 5_000,
            method: .cash,
            note: "Avansas",
            date: time(9, 25),
            receivedBy: "Rūta Petrauskienė"
        ),
    ]

    // MARK: - Shifts

    static func shifts(staff: [StaffMember]) -> [ShiftRecord] {
        func member(_ name: String) -> StaffMember? {
            staff.first { $0.fullName == name }
        }
        var records: [ShiftRecord] = []
        // Yesterday for the week totals.
        if let anna = member("Eglė Vaitkutė") {
            records.append(ShiftRecord(staffID: anna.id, start: time(9, 0, dayOffset: -1), end: time(19, 0, dayOffset: -1)))
        }
        if let sergey = member("Tomas Kazlauskas") {
            records.append(ShiftRecord(staffID: sergey.id, start: time(9, 0, dayOffset: -1), end: time(21, 0, dayOffset: -1)))
        }
        // Today: everyone already clocked in, masters mid-shift.
        for name in ["Tomas Kazlauskas", "Eglė Vaitkutė", "Darius Stankevičius"] {
            if let person = member(name) {
                records.append(ShiftRecord(staffID: person.id, start: time(9, 0)))
            }
        }
        if let marina = member("Rūta Petrauskienė") {
            records.append(ShiftRecord(staffID: marina.id, start: time(9, 0)))
        }
        if let igor = member("Mantas Jonaitis") {
            records.append(ShiftRecord(staffID: igor.id, start: time(9, 30)))
        }
        return records
    }
}
