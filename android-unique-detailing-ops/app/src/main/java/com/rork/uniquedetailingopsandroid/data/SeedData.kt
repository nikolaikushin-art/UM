package com.rork.uniquedetailingopsandroid.data

/**
 * Demo dataset used on first launch. Once anything is edited the state is
 * persisted locally and the seed is no longer applied. A production build never
 * loads it — a real studio must not find invented clients in its books.
 */
object SeedData {

    /** Fixed identifiers so orders, payments and clients link up across collections. */
    private fun fixedID(prefix: String, n: Int): String =
        ("$prefix" + "0000-0000-0000-0000-" + n.toString().padStart(12, '0')).lowercase()

    fun jobID(n: Int): String = fixedID("E100", n)

    private fun steps(
        titles: List<String>,
        doneCount: Int = 0,
        runningIndex: Int? = null,
        minutes: List<Int> = emptyList(),
    ): List<ChecklistStep> = titles.mapIndexed { index, title ->
        ChecklistStep(
            title = title,
            isDone = index < doneCount,
            elapsedSeconds = if (index < minutes.size) minutes[index] * 60 else 0,
            startedAt = if (runningIndex == index) System.currentTimeMillis() - 360_000 else null,
        )
    }

    /* ---------------------------------------------------------------------- */
    /* Staff                                                                  */
    /* ---------------------------------------------------------------------- */

    /** Demo accounts get this password, so the path matches production exactly. */
    const val DEMO_PASSWORD = "unique2026"

    val demoStaff: List<StaffMember> = listOf(
        StaffMember(fixedID("5100", 1), "Mantas Jonaitis", "mantas@uniquemotorworks.lt", StaffRole.MANAGER, "MJ"),
        StaffMember(fixedID("5100", 2), "Rūta Petrauskienė", "ruta@uniquemotorworks.lt", StaffRole.RECEPTION, "RP"),
        StaffMember(fixedID("5100", 3), "Tomas Kazlauskas", "tomas@uniquemotorworks.lt", StaffRole.MASTER, "TK"),
        StaffMember(fixedID("5100", 4), "Eglė Vaitkutė", "egle@uniquemotorworks.lt", StaffRole.MASTER, "EV"),
        StaffMember(fixedID("5100", 5), "Darius Stankevičius", "darius@uniquemotorworks.lt", StaffRole.MASTER, "DS"),
    )

    /* ---------------------------------------------------------------------- */
    /* Clients & vehicles                                                     */
    /* ---------------------------------------------------------------------- */

    val petrov = Customer(
        fixedID("C100", 1), "Jonas Petraitis", "+370 621 24011", "jonas.petraitis@gmail.com",
        "Nuolatinis klientas, mieliau skambina.", Fmt.at(10, 0, -210),
    )
    val smirnova = Customer(
        fixedID("C100", 2), "Agnė Kazlauskienė", "+370 621 11842", "agne.kazlauskiene@gmail.com",
        createdAt = Fmt.at(11, 0, -140),
    )
    val orlov = Customer(fixedID("C100", 3), "Lukas Jankauskas", "+370 681 77163", createdAt = Fmt.at(12, 0, -96))
    val kuznetsova = Customer(fixedID("C100", 4), "Ieva Paulauskienė", "+370 611 30477", createdAt = Fmt.at(9, 30, -60))
    val romanov = Customer(
        fixedID("C100", 5), "Paulius Žukauskas", "+370 621 22090",
        note = "Keramika kartą per metus, priminti vasarį.", createdAt = Fmt.at(16, 0, -380),
    )
    val kirillov = Customer(fixedID("C100", 6), "Mindaugas Butkus", "+370 603 55508", createdAt = Fmt.at(13, 0, -45))
    val belova = Customer(fixedID("C100", 7), "Greta Urbonaitė", "+370 621 44119", createdAt = Fmt.at(9, 0, -30))
    val litvinova = Customer(
        fixedID("C100", 8), "Laura Vasiliauskaitė", "+370 696 70031", "laura.v@inbox.lt",
        createdAt = Fmt.at(14, 0, -12),
    )
    val ershov = Customer(fixedID("C100", 9), "Karolis Navickas", "+370 600 81223", createdAt = Fmt.at(15, 0, -5))

    val customers: List<Customer> = listOf(
        petrov, smirnova, orlov, kuznetsova, romanov, kirillov, belova, litvinova, ershov,
    )

    val vehicles: List<Vehicle> = listOf(
        Vehicle(fixedID("A100", 1), petrov.id, "BMW X5", "KLM 123", "2021", "Juoda", "bmw"),
        Vehicle(fixedID("A100", 2), smirnova.id, "Mercedes C-Class", "EVA 777", "2019", "Sidabrinė", "mercedes"),
        Vehicle(fixedID("A100", 3), orlov.id, "Audi Q7", "JNK 500", "2020", "Mėlyna", "audi"),
        Vehicle(fixedID("A100", 4), kuznetsova.id, "Toyota Camry", "MTR 789", "2022", "Balta", "toyota"),
        Vehicle(fixedID("A100", 5), romanov.id, "Porsche Cayenne", "UMW 300", "2023", "Grafitinė", "porsche"),
        Vehicle(fixedID("A100", 6), kirillov.id, "Mercedes-Benz GLE", "KRP 440", "2020", "Tamsiai pilka", "mercedes"),
        Vehicle(fixedID("A100", 7), belova.id, "Porsche Macan", "HEV 808", "2021", "Juoda", "porsche"),
        Vehicle(fixedID("A100", 8), litvinova.id, "Toyota RAV4", "LAS 119", "2024", "Balta", "toyota"),
        Vehicle(fixedID("A100", 9), ershov.id, "Audi A6", "ROT 202", "2022", "Pilka", "audi"),
    )

    /* ---------------------------------------------------------------------- */
    /* Price list — ships in every build, not demo data                       */
    /* ---------------------------------------------------------------------- */

    /** The studio's price list, as published on uniquemotorworks.lt. 0 = price agreed per car. */
    val services: List<ServiceItem> = listOf(
        ServiceItem(
            fixedID("5e10", 1), "Detalus automobilio valymas", 11_000, 3.0,
            listOf("Detalus kėbulo plovimas", "Sausas salono valymas", "Ilgalaikis vaškavimas", "Dugno plovimas"),
            "bmw",
        ),
        ServiceItem(
            fixedID("5e10", 2), "Apsauginės kėbulo dangos padengimas", 25_000, 5.0,
            listOf("Detalus kėbulo plovimas", "Vieno etapo kėbulo poliravimas", "Hidrofobinė NANO danga"),
            "mercedes", 12,
        ),
        ServiceItem(
            fixedID("5e10", 3), "Cheminis salono valymas", 17_000, 4.0,
            listOf("Kėbulo plovimas", "Salono cheminis valymas", "Plastmasių atnaujinimas", "Salono ozonavimas"),
            "audi",
        ),
        ServiceItem(
            fixedID("5e10", 4), "Kėbulo priežiūra", 41_140, 6.0,
            listOf("Detalus kėbulo plovimas", "2 etapų poliravimas", "Ilgalaikio vaško padengimas"),
            "mercedes",
        ),
        ServiceItem(
            fixedID("5e10", 5), "Kėbulo priežiūra TOP", 48_400, 8.0,
            listOf("Detalus kėbulo plovimas", "Spalvos atnaujinimas", "Nano langai + kėbulas"),
            "porsche", 12,
        ),
        ServiceItem(
            fixedID("5e10", 6), "Apsauginės PPF plėvelės klijavimas", 0, 12.0,
            listOf("Kėbulo paruošimas", "Plėvelės iškirpimas", "Klijavimas", "Kaitinimas ir sutraukimas", "Kokybės kontrolė"),
            "porsche", 24,
        ),
        ServiceItem(
            fixedID("5e10", 7), "Automobilių spalvos keitimas", 0, 12.0,
            listOf("Kėbulo plovimas ir nuriebalinimas", "Detalių išmontavimas", "Plėvelės klijavimas", "Detalių sumontavimas", "Kokybės kontrolė"),
            "porsche",
        ),
        ServiceItem(
            fixedID("5e10", 8), "Detalus automobilio plovimas", 0, 2.0,
            listOf("Kėbulo plovimas", "Ratlankių valymas", "Džiovinimas", "Galutinė apžiūra"),
            "toyota",
        ),
        ServiceItem(
            fixedID("5e10", 9), "Interjero priežiūra TOP", 21_780, 4.0,
            listOf("Išorės plovimas", "Detalus salono valymas", "Odinių paviršių impregnavimas"),
            "audi",
        ),
        ServiceItem(
            fixedID("5e10", 10), "Automobilių salono ozonavimas", 0, 1.0,
            listOf("Salono paruošimas", "Ozonavimas", "Vėdinimas", "Galutinė apžiūra"),
            "audi",
        ),
        ServiceItem(
            fixedID("5e10", 11), "Automobilių salono restauravimas", 0, 6.0,
            listOf("Pažeidimų įvertinimas", "Odos valymas", "Odos atkūrimas ir dažymas", "Impregnavimas", "Kokybės kontrolė"),
            "mercedes",
        ),
        ServiceItem(
            fixedID("5e10", 12), "Ratlankių restauravimas", 0, 6.0,
            listOf("Ratų nuėmimas", "Šlifavimas ir paruošimas", "Dažymas", "Lakavimas", "Ratų sumontavimas"),
            "bmw",
        ),
        ServiceItem(
            fixedID("5e10", 13), "Žibintų priežiūra", 18_150, 1.5,
            listOf("Žibintų poliravimas", "Žibintų apklijavimas"),
            "mercedes",
        ),
        ServiceItem(
            fixedID("5e10", 14), "Automobilių kėbulo poliravimas", 0, 6.0,
            listOf("Detalus kėbulo plovimas", "Kėbulo poliravimas", "Ilgalaikis vaškavimas", "Kokybės kontrolė"),
            "mercedes",
        ),
        ServiceItem(
            fixedID("5e10", 15), "Keramikinių NANO dangų dengimas", 0, 8.0,
            listOf("Detalus kėbulo plovimas", "Spalvos atnaujinimas (poliravimas)", "NANO danga kėbului", "NANO danga stiklams", "Kokybės kontrolė"),
            "porsche", 12,
        ),
        ServiceItem(
            fixedID("5e10", 16), "Salono cheminis / sausas valymas", 0, 4.0,
            listOf("Salono siurbimas", "Cheminis / sausas valymas", "Plastmasių valymas", "Galutinė apžiūra"),
            "audi",
        ),
        ServiceItem(
            fixedID("5e10", 17), "Konsultacija (spalvos keitimas, Unique Wheels)", 0, 0.5,
            listOf("Poreikių aptarimas", "Variantų ir kainos pasiūlymas"),
            "toyota",
        ),
    )

    /* ---------------------------------------------------------------------- */
    /* Leads                                                                  */
    /* ---------------------------------------------------------------------- */

    val leads: List<Lead> = listOf(
        Lead(
            fixedID("11AD", 1), "Vytautas Kairys", "+370 621 55501", "Porsche Macan",
            "Keramikinių NANO dangų dengimas", LeadSource.SOCIAL, Fmt.at(14, 0),
            "Klausė apie dangos garantiją.", Fmt.at(9, 15),
        ),
        Lead(
            fixedID("11AD", 2), "Simona Balčiūnaitė", "+370 621 33384", "Kia Sportage",
            "Automobilių kėbulo poliravimas", LeadSource.SITE, Fmt.at(18, 30, 1), createdAt = Fmt.at(10, 5),
        ),
        Lead(
            fixedID("11AD", 3), "Andrius Rimkus", "+370 611 90255", "Volkswagen Tiguan",
            "Cheminis salono valymas", LeadSource.REFERRAL, null,
            "Rekomendavo Karolis Navickas.", Fmt.at(11, 40),
        ),
    )

    /* ---------------------------------------------------------------------- */
    /* Warehouse                                                              */
    /* ---------------------------------------------------------------------- */

    val inventory: List<InventoryItem> = listOf(
        InventoryItem(fixedID("17E0", 1), "Vaškas Carbon Wax", "Apsauginis vaškas, premium", InventoryCategory.CHEMICALS, "l", 1.2, 2.0, 0.5, 4_500),
        InventoryItem(fixedID("17E0", 2), "Poliravimo pasta 3M", "Abrazyvinė pasta", InventoryCategory.POLISH, "ml", 400.0, 2000.0, 500.0, 3),
        InventoryItem(fixedID("17E0", 3), "Mikropluošto šluostės", "Premium, 400 g/m²", InventoryCategory.CONSUMABLES, "vnt.", 60.0, 80.0, 20.0, 250),
        InventoryItem(fixedID("17E0", 4), "Kėbulo šampūnas", "pH neutralus", InventoryCategory.CHEMICALS, "l", 3.5, 5.0, 1.0, 1_200),
        InventoryItem(fixedID("17E0", 5), "Poliravimo padai", "Įvairaus kietumo", InventoryCategory.EQUIPMENT, "vnt.", 8.0, 40.0, 10.0, 900),
        InventoryItem(fixedID("17E0", 6), "Salono valiklis", "Audiniams ir plastikui", InventoryCategory.CHEMICALS, "l", 2.4, 4.0, 1.0, 1_100),
        InventoryItem(fixedID("17E0", 7), "Keramika Ceramic Pro", "9H apsauginė danga", InventoryCategory.CHEMICALS, "ml", 120.0, 600.0, 150.0, 120),
        InventoryItem(fixedID("17E0", 8), "Nuriebalintojas", "Izopropilo pagrindu", InventoryCategory.CHEMICALS, "l", 4.0, 5.0, 1.0, 800),
        InventoryItem(fixedID("17E0", 9), "Aplikatoriai", "Poroloniniai, vidutiniai", InventoryCategory.CONSUMABLES, "vnt.", 45.0, 100.0, 20.0, 150),
        InventoryItem(fixedID("17E0", 10), "Abrazyvinis molis", "Lako valymui", InventoryCategory.CONSUMABLES, "vnt.", 6.0, 20.0, 8.0, 1_500),
    )

    /* ---------------------------------------------------------------------- */
    /* Orders                                                                 */
    /* ---------------------------------------------------------------------- */

    fun jobs(inventory: List<InventoryItem>): List<Job> {
        fun itemID(name: String): String = inventory.firstOrNull { it.name == name }?.id ?: newId()
        fun vehicleID(model: String): String =
            vehicles.firstOrNull { it.model == model }?.id ?: newId()

        val lexus = Job(
            id = jobID(6), vehicle = "Mercedes-Benz GLE", plate = "KRP 440",
            customerName = "Mindaugas Butkus", customerPhone = kirillov.phone,
            service = "Žibintų priežiūra", bay = 2,
            start = Fmt.at(13, 0), end = Fmt.at(14, 15), price = 15_000,
            status = JobStatus.DONE, assetName = "mercedes", assignedTo = "Eglė Vaitkutė",
            steps = steps(listOf("Maskavimas", "Šlifavimas", "Poliravimas", "Apsauginis lakas"), 4, minutes = listOf(8, 22, 18, 10)),
            completedAt = Fmt.at(14, 10), clientID = kirillov.id, vehicleID = vehicleID("Mercedes-Benz GLE"),
            checkIn = CheckInRecord(64_300, checkedAt = Fmt.at(12, 50), receivedBy = "Rūta Petrauskienė"),
            handover = HandoverRecord(handedAt = Fmt.at(14, 10), receivedBy = "Rūta Petrauskienė"),
            invoice = InvoiceRecord(4098, Fmt.at(14, 12), kirillov.phone),
            history = listOf(
                JobEvent(date = Fmt.at(9, 10), title = "Užsakymas sukurtas", detail = "Žibintų priežiūra, boksas 2", actor = "Rūta Petrauskienė"),
                JobEvent(date = Fmt.at(12, 50), title = "Automobilis priimtas", detail = "Rida 64 300 km", actor = "Rūta Petrauskienė"),
                JobEvent(date = Fmt.at(14, 10), title = "Automobilis atiduotas", detail = "Apmokėta pilnai", actor = "Rūta Petrauskienė"),
            ),
        )

        val rover = Job(
            id = jobID(7), vehicle = "Porsche Macan", plate = "HEV 808",
            customerName = "Greta Urbonaitė", customerPhone = belova.phone,
            service = "Detalus automobilio plovimas", bay = 1,
            start = Fmt.at(9, 0), end = Fmt.at(10, 30), price = 7_000,
            status = JobStatus.DONE, assetName = "porsche", assignedTo = "Tomas Kazlauskas",
            steps = steps(listOf("Kėbulo plovimas", "Džiovinimas", "Ratlankių valymas", "Galutinė apžiūra"), 4, minutes = listOf(14, 9, 16, 6)),
            completedAt = Fmt.at(10, 25), clientID = belova.id, vehicleID = vehicleID("Porsche Macan"),
            checkIn = CheckInRecord(31_700, "Skilimas ant vairuotojo durelių", checkedAt = Fmt.at(8, 55), receivedBy = "Rūta Petrauskienė"),
            handover = HandoverRecord(handedAt = Fmt.at(10, 25), receivedBy = "Rūta Petrauskienė"),
            history = listOf(
                JobEvent(date = Fmt.at(8, 40), title = "Užsakymas sukurtas", detail = "Detalus automobilio plovimas, boksas 1", actor = "Rūta Petrauskienė"),
                JobEvent(date = Fmt.at(8, 55), title = "Automobilis priimtas", detail = "Rida 31 700 km · skilimas ant durelių", actor = "Rūta Petrauskienė"),
                JobEvent(date = Fmt.at(10, 25), title = "Automobilis atiduotas", detail = "Likutis 70 € neapmokėtas", actor = "Rūta Petrauskienė"),
            ),
        )

        val bmw = Job(
            id = jobID(1), vehicle = "BMW X5", plate = "KLM 123",
            customerName = "Jonas Petraitis", customerPhone = petrov.phone,
            service = "Detalus automobilio valymas", bay = 2,
            start = Fmt.at(9, 30), end = Fmt.at(12, 0), price = 9_000,
            status = JobStatus.IN_PROGRESS, assetName = "bmw", assignedTo = "Tomas Kazlauskas",
            steps = steps(
                listOf("Kėbulo plovimas", "Cheminis salono valymas", "Poliravimas", "Ilgalaikio vaško dengimas", "Galutinė apžiūra"),
                doneCount = 2, runningIndex = 2, minutes = listOf(12, 25),
            ),
            materials = listOf(
                MaterialUse(itemID = itemID("Vaškas Carbon Wax"), name = "Vaškas Carbon Wax", quantity = 200.0, unit = "ml"),
                MaterialUse(itemID = itemID("Poliravimo pasta 3M"), name = "Poliravimo pasta 3M", quantity = 150.0, unit = "ml"),
                MaterialUse(itemID = itemID("Mikropluošto šluostės"), name = "Mikropluošto šluostės", quantity = 4.0, unit = "vnt."),
            ),
            notes = "Klientas prašė ypatingą dėmesį skirti ratlankiams. Naudoti apsauginę dangą.",
            clientID = petrov.id, vehicleID = vehicleID("BMW X5"),
            checkIn = CheckInRecord(45_900, checkedAt = Fmt.at(9, 20), receivedBy = "Rūta Petrauskienė"),
            history = listOf(
                JobEvent(date = Fmt.at(8, 30), title = "Užsakymas sukurtas", detail = "Detalus automobilio valymas, boksas 2", actor = "Rūta Petrauskienė"),
                JobEvent(date = Fmt.at(9, 20), title = "Automobilis priimtas", detail = "Rida 45 900 km", actor = "Rūta Petrauskienė"),
                JobEvent(date = Fmt.at(9, 25), title = "Mokėjimas 50 €", detail = "Avansas · grynieji", actor = "Rūta Petrauskienė"),
            ),
        )

        val mercedes = Job(
            id = jobID(2), vehicle = "Mercedes C-Class", plate = "EVA 777",
            customerName = "Agnė Kazlauskienė", customerPhone = smirnova.phone,
            service = "Automobilių kėbulo poliravimas", bay = 1,
            start = Fmt.at(11, 0), end = Fmt.at(12, 30), price = 34_000,
            status = JobStatus.CHECKED_IN, assetName = "mercedes", assignedTo = "Eglė Vaitkutė",
            steps = steps(listOf("Kėbulo paruošimas", "Abrazyvinis poliravimas", "Apsauginė priemonė", "Kokybės kontrolė")),
            clientID = smirnova.id, vehicleID = vehicleID("Mercedes C-Class"),
            checkIn = CheckInRecord(58_200, "Smulkūs įbrėžimai ant variklio dangčio", checkedAt = Fmt.at(10, 40), receivedBy = "Rūta Petrauskienė"),
            history = listOf(
                JobEvent(date = Fmt.at(10, 0), title = "Užsakymas sukurtas", detail = "Automobilių kėbulo poliravimas, boksas 1", actor = "Rūta Petrauskienė"),
                JobEvent(date = Fmt.at(10, 40), title = "Automobilis priimtas", detail = "Rida 58 200 km · įbrėžimai ant dangčio", actor = "Rūta Petrauskienė"),
            ),
        )

        val audi = Job(
            id = jobID(3), vehicle = "Audi Q7", plate = "JNK 500",
            customerName = "Lukas Jankauskas", customerPhone = orlov.phone,
            service = "Cheminis salono valymas", bay = 3,
            start = Fmt.at(13, 15), end = Fmt.at(15, 0), price = 18_000,
            status = JobStatus.SCHEDULED, assetName = "audi", assignedTo = "Darius Stankevičius",
            steps = steps(listOf(
                "Salono siurbimas", "Lubų valymas", "Sėdynių valymas",
                "Plastiko valymas", "Odos impregnavimas", "Galutinė apžiūra",
            )),
            clientID = orlov.id, vehicleID = vehicleID("Audi Q7"),
        )

        val toyota = Job(
            id = jobID(4), vehicle = "Toyota Camry", plate = "MTR 789",
            customerName = "Ieva Paulauskienė", customerPhone = kuznetsova.phone,
            service = "Automobilių salono ozonavimas", bay = 1,
            start = Fmt.at(15, 30), end = Fmt.at(17, 0), price = 4_500,
            status = JobStatus.SCHEDULED, assetName = "toyota", assignedTo = "Tomas Kazlauskas",
            steps = steps(listOf("Kėbulo plovimas", "Džiovinimas", "Stiklų apdorojimas", "Žibintų priežiūra", "Galutinė apžiūra")),
            clientID = kuznetsova.id, vehicleID = vehicleID("Toyota Camry"),
        )

        val porsche = Job(
            id = jobID(5), vehicle = "Porsche Cayenne", plate = "UMW 300",
            customerName = "Paulius Žukauskas", customerPhone = romanov.phone,
            service = "Keramikinių NANO dangų dengimas", bay = 3,
            start = Fmt.at(16, 0), end = Fmt.at(18, 30), price = 55_000,
            status = JobStatus.SCHEDULED, assetName = "porsche", assignedTo = "Darius Stankevičius",
            steps = steps(listOf(
                "Plovimas ir nuriebalinimas", "Abrazyvinis poliravimas",
                "Keramikos dengimas", "Polimerizacija", "Kokybės kontrolė",
            )),
            clientID = romanov.id, vehicleID = vehicleID("Porsche Cayenne"),
        )

        val tesla = Job(
            id = jobID(8), vehicle = "Toyota RAV4", plate = "LAS 119",
            customerName = "Laura Vasiliauskaitė", customerPhone = litvinova.phone,
            service = "Apsauginės PPF plėvelės klijavimas", bay = 2,
            start = Fmt.at(10, 0, 1), end = Fmt.at(13, 0, 1), price = 180_000,
            status = JobStatus.SCHEDULED, assetName = "toyota", assignedTo = "Darius Stankevičius",
            steps = steps(listOf("Kėbulo paruošimas", "Plėvelės iškirpimas", "Klijavimas", "Kaitinimas ir sutraukimas", "Kokybės kontrolė")),
            clientID = litvinova.id, vehicleID = vehicleID("Toyota RAV4"),
        )

        val volvo = Job(
            id = jobID(9), vehicle = "Audi A6", plate = "ROT 202",
            customerName = "Karolis Navickas", customerPhone = ershov.phone,
            service = "Cheminis salono valymas", bay = 3,
            start = Fmt.at(14, 0, 1), end = Fmt.at(16, 30, 1), price = 19_000,
            status = JobStatus.SCHEDULED, assetName = "audi", assignedTo = "Eglė Vaitkutė",
            steps = steps(listOf("Salono siurbimas", "Sėdynių valymas", "Plastiko valymas", "Galutinė apžiūra")),
            clientID = ershov.id, vehicleID = vehicleID("Audi A6"),
        )

        return listOf(bmw, mercedes, audi, toyota, porsche, lexus, rover, tesla, volvo)
    }

    val payments: List<Payment> = listOf(
        Payment(
            id = fixedID("9A10", 1), jobID = jobID(6), amount = 15_000, method = PaymentMethod.CARD,
            note = "Pilnas apmokėjimas atidavimo metu", date = Fmt.at(14, 12), receivedBy = "Rūta Petrauskienė",
            provider = "cashdesk",
        ),
        Payment(
            id = fixedID("9A10", 2), jobID = jobID(1), amount = 5_000, method = PaymentMethod.CASH,
            note = "Avansas", date = Fmt.at(9, 25), receivedBy = "Rūta Petrauskienė",
            provider = "cashdesk",
        ),
    )

    fun shifts(staff: List<StaffMember>): List<ShiftRecord> {
        fun byName(name: String): StaffMember? = staff.firstOrNull { it.fullName == name }
        val records = mutableListOf<ShiftRecord>()

        // Yesterday, for the week totals.
        byName("Eglė Vaitkutė")?.let {
            records += ShiftRecord(staffID = it.id, start = Fmt.at(9, 0, -1), end = Fmt.at(19, 0, -1))
        }
        byName("Tomas Kazlauskas")?.let {
            records += ShiftRecord(staffID = it.id, start = Fmt.at(9, 0, -1), end = Fmt.at(21, 0, -1))
        }
        // Today: everyone already clocked in, masters mid-shift.
        for (name in listOf("Tomas Kazlauskas", "Eglė Vaitkutė", "Darius Stankevičius", "Rūta Petrauskienė")) {
            byName(name)?.let { records += ShiftRecord(staffID = it.id, start = Fmt.at(9, 0)) }
        }
        byName("Mantas Jonaitis")?.let { records += ShiftRecord(staffID = it.id, start = Fmt.at(9, 30)) }
        return records
    }

    val notifications: List<AppNotification> = listOf(
        AppNotification(
            kind = NotificationKind.INVENTORY, title = "Medžiaga baigiasi",
            message = "Poliravimo pasta 3M — liko 400 ml iš 2000 ml.", date = Fmt.at(8, 45),
        ),
        AppNotification(
            kind = NotificationKind.ORDERS, title = "Nauja rezervacija",
            message = "Porsche Cayenne — keramikinių NANO dangų dengimas, boksas 3, 16:00.", date = Fmt.at(9, 5),
        ),
        AppNotification(
            kind = NotificationKind.MONEY, title = "Užsakymas neapmokėtas",
            message = "Porsche Macan — likutis 70 € po atidavimo.", date = Fmt.at(10, 30),
        ),
    )
}
