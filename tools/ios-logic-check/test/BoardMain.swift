import Foundation

// Workshop board (Apžvalga): same rule as web zones.test.ts "workshop board".
@main enum Main { static func main() {
    var failures = 0
    func check(_ ok: Bool, _ what: String) { if !ok { failures += 1; print("FAIL board: \(what)") } }
    func car(_ bayID: String?, _ number: Int, _ status: JobStatus, _ name: String, minutes: Double = 0) -> Job {
        Job(vehicle: name, plate: "AAA111", customerName: "T", customerPhone: "+37060000000", service: "S",
            bay: number, bayId: bayID, start: Date().addingTimeInterval(minutes * 60), end: Date().addingTimeInterval(3600),
            price: 1000, status: status, assetName: "", assignedTo: "", steps: [])
    }
    var board = Zones.workshopBoard(zones: Zones.defaultZones(), bays: Zones.defaultBays(), jobs: [])
    check(board.map(\.zone.name) == ["Plovykla", "Detailingas", "Klijavimas"], "zones in order")
    check(board.map { $0.bays.count } == [2, 3, 2], "bay counts")
    let jobs = [car("bay-plovykla-1", 1, .checkedIn, "Audi A6"), car(nil, 2, .ready, "Old", minutes: -60), car(nil, 2, .inProgress, "Tesla 3"),
                car("bay-klijavimas-1", 1, .scheduled, "Booked"), car("bay-klijavimas-2", 2, .done, "Gone")]
    board = Zones.workshopBoard(zones: Zones.defaultZones(), bays: Zones.defaultBays(), jobs: jobs)
    check(board[0].bays[0].job?.vehicle == "Audi A6", "checked-in car in Plovykla 1")
    check(board[1].bays[1].job?.vehicle == "Tesla 3" && board[1].bays[1].more == 1, "work in progress first, +1")
    check(board.map(\.occupied) == [1, 1, 0], "booked / handed over do not occupy")
    var zones = Zones.defaultZones(); zones.append(Zone(id: "z4", name: "Poliravimas", order: 4))
    var bays = Zones.defaultBays(); for i in 1...6 { bays.append(Bay(id: "p\(i)", zoneId: "z4", name: "Boksas \(i)", order: i)) }
    bays.append(Bay(id: "off", zoneId: "z4", name: "Off", order: 9, active: false))
    board = Zones.workshopBoard(zones: zones, bays: bays, jobs: [car("p6", 0, .pending, "X")])
    check(board.last?.zone.name == "Poliravimas" && board.last?.bays.count == 6 && board.last?.occupied == 1, "new zone and bays appear")
    let today = [car("bay-klijavimas-1", 1, .scheduled, "Later", minutes: 120), car("bay-klijavimas-2", 2, .scheduled, "Sooner", minutes: 60), car("bay-plovykla-1", 1, .scheduled, "Other zone", minutes: 30)]
    let queue = Zones.zoneQueue(zoneID: "zone-klijavimas", bays: Zones.defaultBays(), jobs: today)
    check(queue.map(\.vehicle) == ["Sooner", "Later"], "zone queue: only this zone, earliest first")
    check(Zones.nextBooking(bayID: "bay-klijavimas-1", jobs: today)?.vehicle == "Later", "next booking in a bay")
    // Services are linked to a physical zone.
    func svc(_ name: String, _ zoneId: String? = nil) -> ServiceItem { ServiceItem(name: name, price: 0, hours: 1, steps: [], zoneId: zoneId) }
    let dz = Zones.defaultZones()
    check(Zones.serviceZoneID(svc("Išorės plovimas"), zones: dz) == "zone-plovykla", "wash → Plovykla")
    check(Zones.serviceZoneID(svc("PPF apsauginė plėvelė"), zones: dz) == "zone-klijavimas", "PPF → Klijavimas")
    check(Zones.serviceZoneID(svc("Keraminė danga"), zones: dz) == "zone-detailingas", "rest → Detailingas")
    check(Zones.serviceZoneID(svc("Išorės plovimas", "zone-detailingas"), zones: dz) == "zone-detailingas", "chosen zone wins")
    check(Zones.serviceZoneID(svc("Keraminė danga", "zone-gone"), zones: dz) == "zone-detailingas", "removed zone → name")
    let list = [svc("Plovimas"), svc("Poliravimas"), svc("Spalvos keitimas plėvele")]
    check(Zones.services(list, inZone: "zone-plovykla", zones: dz).map(\.name) == ["Plovimas"], "Plovykla services")
    check(Zones.services(list, inZone: "zone-klijavimas", zones: dz).map(\.name) == ["Spalvos keitimas plėvele"], "Klijavimas services")
    print(failures == 0 ? "SWIFT BOARD: ALL PASS" : "SWIFT BOARD: \(failures) FAILED")
} }
