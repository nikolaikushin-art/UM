import Foundation
@main enum Main { static func main() {
    // A record exactly as the web/Android app writes it to the wire.
    let wire = #"{"id":"chat-1fa7fc86-c8e9-4669-9ce3-8745c6250f08-2026-12-09","kind":"chat","text":"10:31|me|labas","createdAt":"2026-12-09T06:31:02.123Z","createdBy":"Mantas Jonaitis","createdByID":"1fa7fc86-c8e9-4669-9ce3-8745c6250f08","assignee":"","dueAt":null,"closedAt":null,"priority":"normal","status":"open","jobID":null,"plate":"","customerID":null}"#
    let task = #"{"id":"6a1b2c3d-0000-4000-8000-000000000001","kind":"task","text":"Patikrinti","createdAt":"2026-12-09T06:31:02Z","createdBy":"M","createdByID":"x","assignee":"Tomas Kazlauskas","dueAt":"2026-12-12T16:00:00.000Z","closedAt":null,"priority":"high","status":"open","jobID":"1fa7fc86-c8e9-4669-9ce3-8745c6250f08","plate":"ABC123","customerID":null}"#
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { d in
        let text = try d.singleValueContainer().decode(String.self)
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f.date(from: text) { return date }
        if let date = ISO8601DateFormatter().date(from: text) { return date }
        throw DecodingError.dataCorruptedError(in: try d.singleValueContainer(), debugDescription: text)
    }
    var ok = true
    for json in [wire, task] {
        do { let r = try decoder.decode(SenisRecord.self, from: Data(json.utf8)); print("decoded", r.kind, r.id, r.dueAt as Any) }
        catch { ok = false; print("FAIL", error) }
    }
    let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
    let out = String(data: try! encoder.encode(SenisRecord(kind: "note", text: "x")), encoding: .utf8)!
    print(out)
    print(ok && out.contains("\"kind\":\"note\"") ? "WIRE: PASS" : "WIRE: FAIL")
} }
