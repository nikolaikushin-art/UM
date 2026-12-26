import Foundation

// Senis scenarios on the real iOS engine (AssistantEngine.swift + SenisCore.swift),
// mirroring the Android engine test and the web e2e-senis suite.

var fails = 0, passes = 0
func ok(_ name: String, _ cond: Bool, _ info: String = "") {
    if cond { passes += 1; print("PASS \(name)") } else { fails += 1; print("FAIL \(name)  \(info)") }
}
extension AssistantReply {
    var all: String { ([text] + items.map { "\($0.title) \($0.detail)" } + actions.map(\.label)).joined(separator: " | ") }
}

@main enum Main { static func main() {
    L10n.setLanguage(.lt)
    let s = AppStore()
    let mantas = StaffMember(fullName: "Mantas Jonaitis", email: "mantas@uniquemotorworks.lt", role: .manager, initials: "MJ")
    let tomas = StaffMember(fullName: "Tomas Kazlauskas", email: "tomas@uniquemotorworks.lt", role: .master, initials: "TK")
    s.staff = [mantas, tomas]
    s.account = mantas
    s.services = [ServiceItem(name: "Automobilių kėbulo poliravimas", price: 30000, hours: 4, steps: ["Plovimas", "Poliravimas"]),
                  ServiceItem(name: "Keramikinių NANO dangų dengimas", price: 60000, hours: 6, steps: ["Paruošimas", "Dengimas"])]
    s.inventory = [InventoryItem(name: "Koch Chemie Gsf", subtitle: "", category: .chemicals, unit: "l", quantity: 1, capacity: 10, lowThreshold: 3, pricePerUnit: 900, supplier: "UAB Koch", supplierEmail: "koch@example.lt")]
    let cal = Calendar.current
    let now = Date()
    let jonas = s.findOrCreateCustomer(name: "Jonas Petraitis", phone: "+37061234567")
    func job(_ plate: String, _ vehicle: String, _ status: JobStatus, start: Date, hours: Double, master: String, client: Customer?, steps: [ChecklistStep]) -> Job {
        var j = Job(vehicle: vehicle, plate: plate, customerName: client?.fullName ?? "Ona", customerPhone: client?.phone ?? "+37061111111",
                    service: "Automobilių kėbulo poliravimas", bay: 1, start: start, end: start.addingTimeInterval(hours * 3600), price: 30000,
                    status: status, assetName: "", assignedTo: master, steps: steps, clientID: client?.id)
        j.history = [JobEvent(date: start, title: "Užsakymas sukurtas", detail: "", actor: "Mantas Jonaitis")]
        return j
    }
    let late = cal.date(byAdding: .hour, value: -6, to: now)!
    s.addJob(job("ABC123", "BMW X5", .inProgress, start: late, hours: 2, master: "Tomas Kazlauskas", client: jonas, steps: [ChecklistStep(title: "Plovimas", isDone: true), ChecklistStep(title: "Poliravimas")]))
    s.addJob(job("LRT555", "Audi Q7", .inProgress, start: now, hours: 3, master: "", client: nil, steps: [ChecklistStep(title: "Dengimas")]))
    var opened: UUID?
    var nav = ""
    let session = AssistantSession()
    func ctx() -> AssistantContext { AssistantContext(store: s, session: session, openJob: { opened = $0 }, navigate: { nav = $0; return true }, copy: { _ in }) }
    func say(_ q: String) -> AssistantReply { AssistantEngine.answer(ctx(), q) }
    func confirm(_ r: AssistantReply) -> AssistantReply? { r.actions.first { $0.kind == .confirm }?.run() }

    var r = AssistantEngine.welcome(ctx())
    ok("greets with time of day + status", r.text.range(of: "(Labas|Laba) (rytas|diena|vakaras)", options: .regularExpression) != nil && r.text.contains("užs."), r.text)
    ok("greeting is plain (no opener)", r.plain)
    r = say("Labas, Seni! Ka tu Seni?!"); ok("ka tu seni", r.text.range(of: "dirbam|laikausi|Sėdžiu", options: .regularExpression) != nil, r.text)
    r = say("kas tu toks?"); ok("who are you", r.text.contains("Senis") && r.text.contains("be interneto"), r.text)
    r = say("Dienos santrauka"); ok("summary + nudge", r.all.contains("Studijoje dabar") && r.all.contains("Dar vienas dalykas"), r.all)
    r = say("Pateik šiuo metu aktyvių serviso užsakymų analizę"); ok("B professional (work mode, no opener)", r.text.hasPrefix("Aktyvių užsakymų: 2"), r.text)
    r = say("Turime rimtą kliento skundą dėl ABC123. Reikia nustatyti, kas įvyko."); ok("C serious: facts, plain", r.text.hasPrefix("Supratau.") && r.plain && r.all.contains("Jonas Petraitis"), r.all)
    if let done = confirm(r) { ok("C serious: issue logged (plain confirm)", done.text.contains("užregistruota") && s.senis.contains { $0.kind == "issue" && $0.plate == "ABC123" && $0.priority == "high" }, done.text) } else { ok("C confirm exists", false) }
    ok("issue jobID is lower-case wire id", s.senis.first { $0.kind == "issue" }?.jobID == s.jobs[0].id.uuidString.lowercased())
    r = say("Skubiai reikia patikrinti, kodėl sistema neleidžia užbaigti užsakymo LRT555"); ok("D urgent diagnostics", r.text.hasPrefix("LRT555:") && r.all.contains("Nebaigti darbai"), r.all)
    r = say("Nu, Seni, čia kažką rimtai prisidirbom su užsakymu LRT555"); ok("E informal but serious", r.text.hasPrefix("Supratau."), r.text)
    r = say("O ką mes vakar dėl šito sutarėm?"); ok("F honest recall", r.text.contains("Nerandu išsaugoto susitarimo"), r.text)
    r = say("haha seni, rodos kažkas pavogė raktus iš studijos"); ok("H joke about incident → serious", r.text.hasPrefix("Supratau"), r.text)
    r = say("sutarėm, kad PPF darom tik su avansu"); ok("decision saved", r.text.contains("PPF darom tik su avansu") && s.senis.contains { $0.kind == "decision" }, r.text)
    r = say("Ką šiandien sutarėm?"); ok("recall today", r.all.contains("PPF darom tik su avansu"), r.all)
    r = say("atsimink, kad Jonas Petraitis nori nuolaidos"); ok("note", r.text.contains("Užsirašiau"), r.text)
    r = say("ką atsimeni apie Petraitis?"); ok("recall client", r.all.contains("nuolaidos"), r.all)
    r = say("sukurk užduotį Tomui patikrinti BMW stabdžius iki penktadienio"); ok("task proposal", r.all.contains("Patikrinti BMW stabdžius") && r.all.contains("Tomas Kazlauskas"), r.all)
    _ = confirm(r); ok("task saved + notification to assignee", s.senis.contains { $0.kind == "task" && $0.assignee == "Tomas Kazlauskas" } && s.notifications.contains { $0.1.contains("Tomas") })
    r = say("visos užduotys"); ok("team tasks", r.all.contains("Patikrinti BMW stabdžius"), r.all)
    r = say("primink šiandien 08:00 paskambinti tiekėjui"); ok("reminder", r.text.contains("Paskambinti tiekėjui"), r.text)
    ok("reminder says system alerts are off (honest)", r.text.contains("Sistemos pranešimai išjungti"), r.text)
    let due = SenisCore.dueReminders(ctx(), now.addingTimeInterval(86_400 * 2), announced: [])
    ok("due reminder detected", due.contains { $0.text == "Paskambinti tiekėjui" })
    ok("announced reminder not repeated", SenisCore.dueReminders(ctx(), now.addingTimeInterval(86_400 * 2), announced: Set(due.map(\.id))).isEmpty)
    r = say("primink po 2 val. patikrinti džiovinimą"); ok("in 2 hours", r.text.contains("Patikrinti džiovinimą") && !r.text.contains("2:00"), r.text)
    r = say("mano priminimai"); ok("reminders list", r.all.contains("Paskambinti tiekėjui"), r.all)
    r = say("atlikta: paskambinti tiekėjui"); ok("reminder closed", r.text.contains("Uždaryta"), r.text)
    r = say("Kas paskutinį kartą tvarkė ABC123?"); ok("history", r.all.contains("Paskutinis tvarkė") && r.all.contains("Mantas Jonaitis"), r.all)
    r = say("Seni, pažiūrėk, kas su tuo BMW"); ok("make → single BMW", r.all.contains("ABC123"), r.all)
    s.addJob(job("BMW777", "BMW M5", .scheduled, start: now.addingTimeInterval(86_400), hours: 2, master: "Tomas Kazlauskas", client: nil, steps: []))
    session.lastJobID = nil
    r = say("Seni, pažiūrėk, kas su tuo BMW"); ok("make → two BMWs asks which", r.text.contains("kurį"), r.all)
    r = say("sutvarkyk tą reikalą"); ok("vague asks", r.text.contains("konkrečiai"), r.text)
    r = say("Kas negerai?"); ok("guard lists owner + fix", r.all.contains("Atsakingas") && r.all.contains("vėluoja"), r.all)
    r = say("Kokia didžiausia šios savaitės problema?"); ok("biggest problem what/why/who/fix", r.all.contains("Kodėl svarbu") && r.all.contains("Kas atsakingas") && r.all.contains("Ką daryti"), r.all)
    ok("attention count > 0", SenisCore.attentionCount(ctx(), now) > 0)
    r = say("Kuris darbuotojas turi daugiausiai nebaigtų užduočių?"); ok("workload", r.text.contains("Daugiausia darbo: Tomas"), r.text)
    r = say("ką patobulinti, ką kurti kitam etapui?"); ok("recommend", r.all.contains("1. "), r.all)
    r = say("Parodyk visus darbus, kuriems reikia vadovo patvirtinimo"); ok("approval honest", r.text.contains("patvirtinimų proceso sistemoje nėra"), r.text)
    r = say("Kiek išleidom atsarginėms dalims šį mėnesį?"); ok("expenses honest", r.text.contains("Atskiros išlaidų apskaitos"), r.text)
    r = say("kur prarandam laiką?"); ok("efficiency honest", r.text.contains("Per mažai"), r.text)
    r = say("Kas šiandien nebaigta?"); ok("unfinished", r.text.contains("Šiandien nebaigta"), r.text)
    r = say("Kas laukia detalių?"); ok("waiting", r.text.contains("Laukiančių") || r.text.contains("Laukia"), r.text)
    r = say("Seni, ką daryti dabar?"); ok("focus: ordered plan", r.text.contains("nuo ko pradėčiau") && (r.items.first?.title.hasPrefix("1. ") ?? false), r.all)
    r = say("Kas negerai ir kas vėluoja?"); ok("compound: two questions in one reply", (r.text.hasPrefix("Radau") || r.text.contains("Viskas savo vietose")) && r.all.range(of: "Vėluoja|Vėluojančių", options: .regularExpression) != nil, r.all)
    r = say("ABC123 pastaba: poliruoti tik rankiniu būdu ir priskirk Tomui"); ok("compound: note + assign for the same car", r.all.contains("poliruoti tik rankiniu") && r.all.contains("Priskirti") && r.actions.filter { $0.kind == .confirm }.count == 2, r.all)
    r = say("kiek uždirbom šią savaitę?"); ok("slang: kiek uždirbom → revenue", r.text.contains("Gauta mokėjimų šią savaitę"), r.text)
    r = say("ataskta?"); ok("typo → honest + did you mean", r.text.contains("Gal norėjai") && !r.suggestions.isEmpty, r.all + " " + r.suggestions.joined(separator: ","))
    session.nudged = []
    _ = say("Kas paruošta atsiimti?")
    r = say("Kas paruošta atsiimti?"); ok("watch: a critical issue is raised at most once", !r.all.contains("Dar vienas dalykas"), r.all)
    SenisCore.logChat(ctx(), [SenisCore.ChatLine(fromMe: true, text: "labas"), SenisCore.ChatLine(fromMe: false, text: "Labas!")])
    ok("chat logged (per person, per day)", s.senis.contains { $0.kind == "chat" && $0.text.contains("|me|labas") && $0.id.hasPrefix("chat-\(mantas.id.uuidString.lowercased())-") })
    ok("chat not in audit", !s.audit.contains("add chat"))
    ok("Senis actions audited", s.audit.contains("add issue") && s.audit.contains("add task"))
    // casual voice: some replies get an opener, never every one
    var openers = 0
    for _ in 0..<8 { if say("Seni, kas paruošta atsiimti?").text.range(of: "^(Va, radau|Žiūrim|Nu, štai|Aišku, pagaunu|Pažiūrėjau)", options: .regularExpression) != nil { openers += 1 } }
    ok("casual openers vary, not on every reply", openers > 0 && openers < 8, "\(openers)/8")
    L10n.setLanguage(.ru)
    r = say("что не так сегодня?"); ok("ru guard", r.text.contains("Нашёл") || r.text.contains("Всё на своих местах"), r.text)
    r = say("Сенис, кто ты?"); ok("ru who", r.text.contains("Сенис"), r.text)
    L10n.setLanguage(.en)
    r = say("what's wrong today?"); ok("en guard", r.text.contains("Found") || r.text.contains("All in order"), r.text)
    L10n.setLanguage(.lt)
    // A master: no money anywhere, own tasks only.
    s.account = tomas; session.lastJobID = nil
    r = say("Pajamos šį mėnesį"); ok("master: revenue denied (plain)", r.text.contains("neturi teisės") && r.plain, r.text)
    r = say("Kas negerai?"); ok("master: guard shows no money issues", !r.all.contains("neapmokėta") && !r.all.contains("€"), r.all)
    r = say("mano užduotys"); ok("master: sees own task", r.all.contains("Patikrinti BMW stabdžius"), r.all)
    r = say("Kiek išleidom šį mėnesį?"); ok("master: expenses denied", r.text.contains("neturi teisės"), r.text)
    // Speed: every answer computed on the device.
    s.account = mantas
    let qs = ["Dienos santrauka", "Kas negerai?", "ABC123", "Kokia didžiausia problema?", "Ką vakar sutarėm?", "mano užduotys", "Kiek turim aktyvių užsakymų?", "Seni, kas su tuo BMW?", "Turime rimtą skundą dėl ABC123", "ką kurti kitam etapui?"]
    var times: [Double] = []
    for _ in 0..<20 { for q in qs { let t0 = Date(); _ = say(q); times.append(Date().timeIntervalSince(t0) * 1000) } }
    times.sort()
    let median = times[times.count / 2], p95 = times[Int(Double(times.count) * 0.95)]
    print(String(format: "latency per answer (ms): median %.2f, p95 %.2f, max %.2f over %d answers", median, p95, times.last!, times.count))
    ok("split-second replies (p95 < 50 ms)", p95 < 50)
    _ = opened; _ = nav
    print(fails == 0 ? "SWIFT SENIS: ALL PASS (\(passes))" : "SWIFT SENIS: \(fails) FAILED of \(passes + fails)")
} }
