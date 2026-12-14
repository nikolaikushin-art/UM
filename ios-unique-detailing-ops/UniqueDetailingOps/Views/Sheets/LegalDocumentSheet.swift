import SwiftUI

/// The two legal documents shipped with the app. Structure follows what a
/// data controller has to disclose under the GDPR; the final wording must be
/// approved by the studio's lawyer before release.
nonisolated enum LegalDocument: String, Identifiable, CaseIterable, Sendable {
    case privacy
    case terms

    nonisolated var id: String { rawValue }

    var title: String {
        switch self {
        case .privacy: return L10n.t("Privatumo politika", "Privacy Policy", "Политика конфиденциальности")
        case .terms: return L10n.t("Naudojimo sąlygos", "Terms of Service", "Пользовательское соглашение")
        }
    }

    var symbol: String {
        switch self {
        case .privacy: return "hand.raised"
        case .terms: return "doc.text"
        }
    }

    var sections: [LegalSection] {
        switch self {
        case .privacy: return LegalDocument.privacySections
        case .terms: return LegalDocument.termsSections
        }
    }

    private static var privacySections: [LegalSection] { [
        LegalSection(
            title: L10n.t("1. Duomenų valdytojas", "1. Data controller", "1. Контролёр данных"),
            body: L10n.t("Asmens duomenų valdytojas yra automobilių estetikos centras „Unique Motorworks“ (Priestočio g. 9, LT-92228 Klaipėda, tel. +370 616 72999). Kontaktas duomenų tvarkymo klausimais: labas@uniquemotorworks.lt. Priežiūros institucija — Valstybinė duomenų apsaugos inspekcija.", "The personal data controller is the Unique Motorworks car aesthetics centre (Priestočio g. 9, LT-92228 Klaipėda, Lithuania; +370 616 72999). Contact for data processing questions: labas@uniquemotorworks.lt. Supervisory authority: the State Data Protection Inspectorate of Lithuania.", "Контролёром персональных данных является центр эстетики автомобилей Unique Motorworks (Priestočio g. 9, LT-92228 Клайпеда, Литва; +370 616 72999). Контакт по вопросам обработки данных: labas@uniquemotorworks.lt. Надзорный орган — Государственная инспекция по защите данных Литвы.")
        ),
        LegalSection(
            title: L10n.t("2. Kokie duomenys tvarkomi", "2. What data is processed", "2. Какие данные обрабатываются"),
            body: L10n.t("Darbuotojai: vardas, darbo el. paštas, rolė, pamainos pradžios ir pabaigos žymos.\nStudijos klientai: vardas, telefonas, el. paštas (jei nurodytas), automobilio markė, modelis ir valstybinis numeris, rida priėmimo metu, pažeidimų žymos, automobilio nuotraukos, parašas priėmimo metu, užsakymų ir mokėjimų istorija.", "Staff: name, work e-mail, role, shift start and end marks.\nStudio clients: name, phone, e-mail (if given), car make, model and plate number, mileage at check-in, damage marks, photos of the car, signature at check-in, order and payment history.", "Сотрудники: имя, рабочий e-mail, роль, отметки о начале и завершении смены.\nКлиенты студии: имя, телефон, e-mail (если указан), марка, модель и государственный номер автомобиля, пробег на момент приёмки, отметки о повреждениях, фотографии автомобиля, подпись при приёмке, история заказов и платежей.")
        ),
        LegalSection(
            title: L10n.t("3. Tvarkymo tikslai", "3. Purposes of processing", "3. Цели обработки"),
            body: L10n.t("Automobilių estetikos paslaugų teikimas: rezervacija, automobilio priėmimas, darbų atlikimas, atidavimas, atsiskaitymai su klientu, sąskaitų išrašymas, darbuotojų darbo laiko apskaita, ginčų sprendimas.", "Providing car aesthetics services: booking, check-in, carrying out the work, handover, settling with the client, issuing invoices, tracking staff working time, resolving disputes.", "Оказание услуг эстетики автомобиля: запись, приёмка автомобиля, выполнение работ, выдача, расчёты с клиентом, выставление счетов, учёт рабочего времени сотрудников, разбор спорных ситуаций.")
        ),
        LegalSection(
            title: L10n.t("4. Tvarkymo teisinis pagrindas", "4. Legal basis", "4. Правовые основания обработки"),
            body: L10n.t("Sutarties su klientu vykdymas (BDAR 6 str. 1 d. b p.), duomenų subjekto sutikimas (a p.), darbo santykiai su darbuotoju ir teisinės prievolės pagal buhalterinės apskaitos įstatymus (c p.).", "Performance of the contract with the client (GDPR Art. 6(1)(b)), consent of the data subject (Art. 6(1)(a)), the employment relationship and legal obligations under accounting law (Art. 6(1)(c)).", "Исполнение договора с клиентом (ст. 6(1)(b) GDPR), согласие субъекта данных (ст. 6(1)(a)), трудовые отношения с сотрудником и обязанности по законодательству о бухгалтерском учёте (ст. 6(1)(c)).")
        ),
        LegalSection(
            title: L10n.t("5. Kur saugomi duomenys", "5. Where the data is stored", "5. Где хранятся данные"),
            body: L10n.t("Duomenys saugomi studijos įrenginiuose, apsaugotoje operacinės sistemos saugykloje; prisijungimo duomenys — tik kaip druskos pridėtos PBKDF2 maišos. Jei studija įjungia „Sinchronizavimą“, studijos įrašai šifruotu ryšiu (HTTPS) perduodami į studijos serverį (Neon Postgres), kad visi studijos įrenginiai matytų tuos pačius duomenis. Kitiems tikslams duomenys neperduodami.", "Data is stored on the studio's devices in protected operating-system storage; passwords only as salted PBKDF2 hashes. If the studio turns on “Sync between devices”, studio records are sent over an encrypted connection (HTTPS) to the studio's own server (Neon Postgres) so every studio device sees the same data. Data is not transferred for any other purpose.", "Данные хранятся на устройствах студии в защищённом хранилище операционной системы; пароли — только в виде солёных хешей PBKDF2. Если студия включает «Синхронизацию», записи студии по зашифрованному соединению (HTTPS) передаются на собственный сервер студии (Neon Postgres), чтобы все устройства студии видели одни и те же данные. Для других целей данные не передаются.")
        ),
        LegalSection(
            title: L10n.t("6. Saugojimo terminai", "6. Retention periods", "6. Сроки хранения"),
            body: L10n.t("Užsakymų ir mokėjimų duomenys saugomi Lietuvos Respublikos buhalterinės apskaitos įstatymo nustatytą terminą (10 metų). Veiksmų žurnalas saugomas ribotą laiką (numatytai 180 dienų) ir šalinamas automatiškai. Kliento prašymu jo asmens duomenys nuasmeninami, o finansiniai įrašai išsaugomi.", "Order and payment data is kept for the period required by the Lithuanian Law on Accounting (10 years). The action journal is kept for a limited time (180 days by default) and deleted automatically. On the client's request their personal data is anonymised while financial records are kept.", "Данные заказов и платежей хранятся в течение срока, установленного Законом Литовской Республики о бухгалтерском учёте (10 лет). Журнал действий хранится ограниченное время (по умолчанию 180 дней) и удаляется автоматически. По обращению клиента его персональные данные обезличиваются, финансовые записи сохраняются.")
        ),
        LegalSection(
            title: L10n.t("7. Perdavimas tretiesiems asmenims", "7. Disclosure to third parties", "7. Передача третьим лицам"),
            body: L10n.t("Duomenys tretiesiems asmenims neperduodami, išskyrus įstatymo tiesiogiai numatytus atvejus. Sąskaita klientui siunčiama įrenginyje įdiegta pašto programa, tiesioginiu darbuotojo veiksmu.", "Data is not disclosed to third parties except where the law expressly requires it. The invoice is sent to the client with the mail app installed on the device, by direct action of a staff member.", "Данные не передаются третьим лицам, за исключением случаев, прямо предусмотренных законом. Счёт направляется клиенту средствами почтового приложения, установленного на устройстве, по прямому действию сотрудника.")
        ),
        LegalSection(
            title: L10n.t("8. Duomenų subjekto teisės", "8. Data subject rights", "8. Права субъекта данных"),
            body: L10n.t("Klientas turi teisę susipažinti su savo duomenimis, juos ištaisyti, gauti jų kopiją, prašyti ištrinti, apriboti tvarkymą, nesutikti su tvarkymu ir atšaukti sutikimą. Prašymai siunčiami adresu labas@uniquemotorworks.lt; atsakoma per 30 dienų. Klientas taip pat turi teisę pateikti skundą Valstybinei duomenų apsaugos inspekcijai.", "The client may access, correct and obtain a copy of their data, request erasure, restrict or object to processing and withdraw consent. Requests go to labas@uniquemotorworks.lt and are answered within 30 days. The client may also lodge a complaint with the State Data Protection Inspectorate.", "Клиент вправе получить доступ к своим данным, исправить их, получить копию, потребовать удаления, ограничить обработку, возразить против неё и отозвать согласие. Запросы направляются на labas@uniquemotorworks.lt, ответ — в течение 30 дней. Клиент также вправе подать жалобу в Государственную инспекцию по защите данных.")
        ),
        LegalSection(
            title: L10n.t("9. Apsaugos priemonės", "9. Security measures", "9. Меры защиты"),
            body: L10n.t("Prieigos ribojimas pagal roles, programėlės užraktas biometrija, duomenų šifravimas operacinės sistemos priemonėmis, svarbių veiksmų žurnalas, prisijungimo bandymų ribojimas.", "Role-based access, app lock with biometrics, data encryption by the operating system, logging of significant actions, limited sign-in attempts.", "Разграничение доступа по ролям, блокировка приложения биометрией, шифрование данных средствами операционной системы, журналирование значимых действий, ограничение попыток входа.")
        ),
        LegalSection(
            title: L10n.t("10. Pakeitimai", "10. Changes", "10. Изменения"),
            body: L10n.t("Pasikeitus dokumento redakcijai, programėlė iš naujo paprašo sutikimo. Kiekvieno sutikimo data ir versija išsaugomos.", "When the document revision changes, the app asks for consent again. The date and version of each consent are stored.", "При изменении редакции документа приложение повторно запрашивает согласие. Дата и версия каждого согласия сохраняются.")
        ),
    ] }

    private static var termsSections: [LegalSection] { [
        LegalSection(
            title: L10n.t("1. Paskirtis", "1. Purpose", "1. Назначение"),
            body: L10n.t("Programėlė yra vidinis automobilių estetikos centro „Unique Motorworks“ darbo įrankis, skirtas studijos darbuotojams.", "The app is an internal work tool of the Unique Motorworks car aesthetics centre, intended for its staff.", "Приложение является внутренним рабочим инструментом центра эстетики автомобилей Unique Motorworks и предназначено для сотрудников студии.")
        ),
        LegalSection(
            title: L10n.t("2. Prieiga", "2. Access", "2. Доступ"),
            body: L10n.t("Prieigą suteikia studijos vadovas. Perduoti paskyrą kitiems asmenims draudžiama. Prieigos apimtį lemia rolė: meistras, administratorius, vadovas.", "Access is granted by the studio manager. Sharing the account with others is not allowed. The scope of access depends on the role: technician, front desk, manager.", "Доступ предоставляется руководителем студии. Передача учётной записи другим лицам не допускается. Объём доступа определяется ролью: мастер, приёмка, руководитель.")
        ),
        LegalSection(
            title: L10n.t("3. Darbuotojo pareigos", "3. Staff obligations", "3. Обязанности сотрудника"),
            body: L10n.t("Įvesti teisingus duomenis, neatskleisti informacijos apie klientus, baigti sesiją svetimuose įrenginiuose, pranešti vadovui apie įtartiną veiklą.", "Enter accurate data, keep client information confidential, end the session on other people's devices, report suspicious activity to the manager.", "Вносить достоверные данные, не разглашать сведения о клиентах, завершать сессию на чужих устройствах, сообщать руководителю о подозрительной активности.")
        ),
        LegalSection(
            title: L10n.t("4. Atsiskaitymai su klientais", "4. Settlement with clients", "4. Расчёты с клиентами"),
            body: L10n.t("Programėlė fiksuoja studijoje priimto mokėjimo faktą. Pinigai priimami laikantis Lietuvos Respublikos teisės aktų ir vidaus studijos taisyklių. Grąžinimas įforminamas atskiru įrašu ir prieinamas vadovui.", "The app records the fact of a payment taken at the studio. Money is accepted in line with Lithuanian law and the studio's internal rules. A refund is recorded as a separate entry and is available to the manager.", "Приложение фиксирует факт оплаты, принятой в студии. Приём денежных средств осуществляется в соответствии с законодательством Литовской Республики и внутренними правилами студии. Возврат оформляется отдельной записью и доступен руководителю.")
        ),
        LegalSection(
            title: L10n.t("5. Atsakomybė", "5. Liability", "5. Ответственность"),
            body: L10n.t("Studija neatsako už pasekmes, kai darbuotojas įveda neteisingus duomenis. Veiksmų žurnalas naudojamas sprendžiant ginčus.", "The studio is not liable for the consequences of inaccurate data entered by a staff member. The action journal is used to resolve disputes.", "Студия не несёт ответственности за последствия внесения недостоверных данных сотрудником. Журнал действий используется при разборе спорных ситуаций.")
        ),
        LegalSection(
            title: L10n.t("6. Prieigos nutraukimas", "6. Ending access", "6. Прекращение доступа"),
            body: L10n.t("Prieiga nutraukiama pasibaigus darbo santykiams arba vadovo sprendimu. Darbuotojas gali pats ištrinti savo paskyrą iš įrenginio; studijos operacijų įrašai išsaugomi.", "Access ends when employment ends or by decision of the manager. A staff member may delete their own account from the device; the studio's operational records are kept.", "Доступ прекращается при завершении трудовых отношений либо по решению руководителя. Сотрудник может удалить свою учётную запись с устройства самостоятельно; операционные записи студии при этом сохраняются.")
        ),
        LegalSection(
            title: L10n.t("7. Taikytina teisė", "7. Governing law", "7. Применимое право"),
            body: L10n.t("Santykiams taikoma Lietuvos Respublikos teisė. Ginčai sprendžiami Lietuvos Respublikos teismuose pagal studijos buveinės vietą.", "These terms are governed by the law of the Republic of Lithuania. Disputes are settled by the courts of the Republic of Lithuania at the studio's registered seat.", "К отношениям применяется право Литовской Республики. Споры разрешаются судами Литовской Республики по месту нахождения студии.")
        ),
    ] }
}

nonisolated struct LegalSection: Identifiable, Sendable, Hashable {
    var id: String { title }
    let title: String
    let body: String
}

/// Reader for a legal document. Plain, calm typography — the compliance is
/// serious, the screen is not scary.
struct LegalDocumentSheet: View {
    @Environment(\.dismiss) private var dismiss

    let document: LegalDocument

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(document.title)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(Theme.textPrimary)
                            AccentRule(width: 34)
                            Text(L10n.t("Redakcija \(AppStore.policyVersion) · Lietuva", "Revision \(AppStore.policyVersion) · Lithuania", "Редакция \(AppStore.policyVersion) · Литва"))
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.textTertiary)
                        }

                        ForEach(document.sections) { section in
                            VStack(alignment: .leading, spacing: 7) {
                                Text(section.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text(section.body)
                                    .font(.system(size: 14))
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(Theme.gutter)
                    .padding(.bottom, 40)
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Atlikta", "Done", "Готово")) { dismiss() }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
            }
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .brandAppearance()
        .presentationContentInteraction(.scrolls)
    }
}
