import Foundation

/// Assistant language understanding — pure functions, no data access, no network.
///
/// Line-for-line the same algorithm as the web (assistantNlu.ts) and Android
/// (AssistantNlu.kt), reading the same generated vocabulary, so a sentence is
/// understood identically on every platform. The unit tests run
/// shared/assistant/cases.json through this file too.
nonisolated enum AssistantNlu {

    struct DataSet: Sendable {
        var services: [String]
        var staff: [String]
        var customers: [String]
        var items: [String]
    }

    struct Parsed: Sendable {
        var raw: String
        var tokens: [String]
        var intent: String?
        var intentScore: Int
        var ranking: [String]
        var plate: String?
        var phone: String?
        var amount: Double?
        var hour: Int?
        var minute: Int?
        var dayOffset: Int?
        var period: String?
        var method: String?
        var status: String?
        var verb: String?
        var section: String?
        var language: String?
        var theme: String?
        var question: Bool
        var pronoun: Bool
        var service: Int
        var staff: Int
        var customers: [Int]
        var item: Int
        /// "urgent" | "serious" | "casual" — nil is ordinary work talk.
        var tone: String?
        /// The person called Senis by name (seni, senuk, senukai).
        var wake: Bool
        /// "po 2 val." / "in 30 min" / "через час" in minutes.
        var inMinutes: Int?
    }

    typealias Group = [(String, [String])]

    // MARK: - Matching

    static func fold(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark: continue
            default: scalars.append(scalar)
            }
        }
        return String(scalars)
    }

    static func tokenize(_ text: String) -> [String] {
        let cleaned = String(fold(text).map { $0.isLetter || $0.isNumber || $0 == "+" ? $0 : " " })
        return cleaned.split(separator: " ").map(String.init)
    }

    /// Optimal string alignment distance (Levenshtein + adjacent swaps).
    static func osa(_ lhs: String, _ rhs: String) -> Int {
        let a = Array(lhs), b = Array(rhs)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var d = [[Int]](repeating: [Int](repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { d[i][0] = i }
        for j in 0...b.count { d[0][j] = j }
        for i in 1...a.count {
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                var value = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { value = min(value, d[i - 2][j - 2] + 1) }
                d[i][j] = value
            }
        }
        return d[a.count][b.count]
    }

    static func wordMatches(_ token: String, _ word: String) -> Bool {
        if word.hasSuffix("$") { return token == String(word.dropLast()) }
        if token.hasPrefix(word) { return true }
        let length = word.count
        if length >= 5, token.count >= length - 1 {
            for candidate in (length - 1)...(length + 1) where candidate <= token.count {
                if osa(String(token.prefix(candidate)), word) <= 1 { return true }
            }
        }
        return false
    }

    /// Weight of an entry when it matches the tokens, 0 when it doesn't.
    static func entryWeight(_ tokens: [String], _ entry: String) -> Int {
        let strong = entry.hasPrefix("!")
        let words = (strong ? String(entry.dropFirst()) : entry).split(separator: " ").map(String.init)
        guard !words.isEmpty, words.count <= tokens.count else { return 0 }
        for start in 0...(tokens.count - words.count) {
            var all = true
            for k in words.indices where !wordMatches(tokens[start + k], words[k]) {
                all = false
                break
            }
            if all { return (strong ? 2 : 1) + (words.count - 1) }
        }
        return 0
    }

    static func anyMatch(_ tokens: [String], _ entries: [String]) -> Bool {
        entries.contains { entryWeight(tokens, $0) > 0 }
    }

    /// Keys of a group ranked by score (ties keep the vocabulary's order).
    static func rank(_ tokens: [String], _ group: Group) -> [(key: String, score: Int)] {
        let scored = group.enumerated().map { order, row in
            (key: row.0, order: order, score: row.1.reduce(0) { $0 + entryWeight(tokens, $1) })
        }
        return scored.filter { $0.score > 0 }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
            .map { (key: $0.key, score: $0.score) }
    }

    static func firstKey(_ tokens: [String], _ group: Group) -> String? {
        group.first { anyMatch(tokens, $0.1) }?.0
    }

    // MARK: - Names

    static func nameStem(_ word: String) -> String {
        if word.count <= 3 { return word }
        if word.count <= 5 { return String(word.prefix(3)) }
        return String(word.prefix(max(4, word.count - 2)))
    }

    /// Lithuanian names change their ending (Tomas → Tomui, Tomo): compare stems.
    private static func nameWordHit(_ tokens: [String], _ word: String) -> Bool {
        tokens.contains { token in
            guard token.count >= 3 else { return false }
            if token == word { return true }
            guard token.count <= word.count + 3 else { return false }
            return token.hasPrefix(nameStem(word)) || (word.count >= 4 && token.count >= 4 && nameStem(token) == nameStem(word))
        }
    }

    /// Indices of the names with the most matching words (empty when none match).
    static func matchNames(_ tokens: [String], _ names: [String], minWord: Int = 3) -> [Int] {
        var best = 0
        var hits: [Int] = []
        for (index, name) in names.enumerated() {
            let words = tokenize(name).filter { $0.count >= minWord }
            let count = words.filter { nameWordHit(tokens, $0) }.count
            if count == 0 { continue }
            if count > best {
                best = count
                hits = [index]
            } else if count == best {
                hits.append(index)
            }
        }
        return hits
    }

    static func matchService(_ tokens: [String], _ services: [String]) -> Int {
        let targets = AssistantLexicon.serviceAliases.filter { entryWeight(tokens, $0.0) > 0 }.map(\.1)
        let longTokens = tokens.filter { $0.count >= 4 }
        var best = -1
        var bestScore = 0
        var bestRatio = 0.0
        for (index, name) in services.enumerated() {
            let folded = fold(name)
            let words = tokenize(name).filter { $0.count >= 4 }
            var score = words.filter { nameWordHit(longTokens, $0) }.count
            for target in targets where folded.contains(target) { score += 1 }
            if tokens.contains("top"), folded.contains("top") { score += 1 }
            if score == 0 { continue }
            let ratio = Double(score) / Double(max(1, words.count))
            if score > bestScore || (score == bestScore && ratio > bestRatio) {
                best = index
                bestScore = score
                bestRatio = ratio
            }
        }
        return best
    }

    // MARK: - Regular expressions

    struct Match {
        let groups: [String]
        var text: String { groups[0] }
    }

    private static func regex(_ pattern: String, _ options: NSRegularExpression.Options = []) -> NSRegularExpression {
        // The patterns are constants written here; a failure is a programming error.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern, options: options)
    }

    private static func matches(_ expression: NSRegularExpression, _ text: String) -> [Match] {
        let range = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: range).map { result in
            Match(groups: (0..<result.numberOfRanges).map { index in
                Range(result.range(at: index), in: text).map { String(text[$0]) } ?? ""
            })
        }
    }

    private static func first(_ expression: NSRegularExpression, _ text: String) -> Match? {
        matches(expression, text).first
    }

    private static func replacingFirst(_ text: String, _ target: String) -> String {
        guard !target.isEmpty, let range = text.range(of: target) else { return text }
        var copy = text
        copy.replaceSubrange(range, with: " ")
        return copy
    }

    nonisolated(unsafe) private static let plateRE = regex("(?<![A-Za-z])([A-Za-z]{3})([\\s-]?)(\\d{3})(?!\\d)")
    nonisolated(unsafe) private static let phoneRE = regex("\\+?\\d[\\d\\s-]{6,}\\d")
    nonisolated(unsafe) private static let clockRE = regex("(?<!\\d)([01]?\\d|2[0-3])[:.](\\d{2})(?!\\d)")
    nonisolated(unsafe) private static let hoursRE = regex("(?<!\\d)([01]?\\d|2[0-3])\\s?(?:val|valand|h|час)(?![\\p{L}])", .caseInsensitive)
    nonisolated(unsafe) private static let atHourRE = regex("(?:^|\\s)(?:at|nuo|в|к)\\s+([01]?\\d|2[0-3])(?![\\d:.])", .caseInsensitive)
    nonisolated(unsafe) private static let isoDateRE = regex("(?<!\\d)(20\\d{2})-(\\d{1,2})-(\\d{1,2})(?!\\d)")
    nonisolated(unsafe) private static let shortDateRE = regex("(?<!\\d)(\\d{1,2})-(\\d{1,2})(?!\\d)")
    nonisolated(unsafe) private static let numberRE = regex("(?<![\\d.,])(\\d+(?:[.,]\\d{1,2})?)(?!\\d)")
    nonisolated(unsafe) private static let inTimeRE = regex("(?:^|\\s)(?:po|in|через)\\s+(\\d{1,3})\\s*(min\\p{L}*|val\\p{L}*|h|hours?|час\\p{L}*|мин\\p{L}*)(?![\\p{L}])", .caseInsensitive)

    static func findPlate(_ raw: String) -> (plate: String, text: String)? {
        for match in matches(plateRE, raw) {
            let letters = match.groups[1]
            if match.groups[2] == " " && letters != letters.uppercased() { continue }
            return ((letters + match.groups[3]).uppercased(), match.text)
        }
        return nil
    }

    static func findPhone(_ raw: String) -> (phone: String, text: String)? {
        guard let match = first(phoneRE, raw) else { return nil }
        let digits = match.text.filter(\.isNumber)
        guard digits.count >= 8 else { return nil }
        let plus = match.text.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" : ""
        return (plus + digits, match.text)
    }

    private static func daysBetween(_ from: Date, _ to: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date? {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
    }

    // MARK: - Parse

    static func understand(_ raw: String, data: DataSet, now: Date = Date()) -> Parsed {
        let tokens = tokenize(raw)
        let ranking = rank(tokens, AssistantLexicon.intents)
        let calendar = Calendar.current

        var rest = raw
        let plate = findPlate(raw)
        if let plate { rest = replacingFirst(rest, plate.text) }
        let phone = findPhone(rest)
        if let phone { rest = replacingFirst(rest, phone.text) }

        var dayOffset: Int?
        if let iso = first(isoDateRE, rest), let y = Int(iso.groups[1]), let m = Int(iso.groups[2]), let d = Int(iso.groups[3]), let target = date(y, m, d) {
            dayOffset = daysBetween(now, target)
            rest = replacingFirst(rest, iso.text)
        } else if let short = first(shortDateRE, rest), let month = Int(short.groups[1]), let day = Int(short.groups[2]), (1...12).contains(month), (1...31).contains(day) {
            let year = calendar.component(.year, from: now)
            if var target = date(year, month, day) {
                if daysBetween(now, target) < -60, let next = date(year + 1, month, day) { target = next }
                dayOffset = daysBetween(now, target)
                rest = replacingFirst(rest, short.text)
            }
        }

        var inMinutes: Int?
        if let inTime = first(inTimeRE, rest), let count = Int(inTime.groups[1]) {
            let unit = fold(inTime.groups[2])
            inMinutes = count * (unit.hasPrefix("min") || unit.hasPrefix("мин") ? 1 : 60)
            rest = replacingFirst(rest, inTime.text)
        }

        var hour: Int?
        var minute: Int?
        if let clock = first(clockRE, rest) {
            hour = Int(clock.groups[1]); minute = Int(clock.groups[2])
            rest = replacingFirst(rest, clock.text)
        } else if let hours = first(hoursRE, rest) {
            hour = Int(hours.groups[1]); minute = 0
            rest = replacingFirst(rest, hours.text)
        } else if let atHour = first(atHourRE, rest) {
            hour = Int(atHour.groups[1]); minute = 0
            rest = replacingFirst(rest, atHour.text)
        }

        let amount = first(numberRE, rest).flatMap { Double($0.groups[1].replacingOccurrences(of: ",", with: ".")) }

        if dayOffset == nil {
            if let relative = firstKey(tokens, AssistantLexicon.relativeDays) {
                dayOffset = Int(relative)
            } else if let weekday = firstKey(tokens, AssistantLexicon.weekdays), let target = Int(weekday) {
                let today = (calendar.component(.weekday, from: now) + 5) % 7 // Monday = 0
                dayOffset = (target - today + 7) % 7
            }
        }

        let unit = firstKey(tokens, AssistantLexicon.periodUnits)
        let last = anyMatch(tokens, AssistantLexicon.last)
        let period: String?
        switch unit {
        case "week": period = last ? "lastWeek" : "week"
        case "month": period = last ? "lastMonth" : "month"
        case "year": period = last ? "lastYear" : "year"
        default: period = dayOffset == -1 ? "yesterday" : dayOffset == 0 ? "day" : nil
        }

        let staff = matchNames(tokens, data.staff)
        let items = matchNames(tokens, data.items, minWord: 4)

        return Parsed(
            raw: raw,
            tokens: tokens,
            intent: ranking.first?.key,
            intentScore: ranking.first?.score ?? 0,
            ranking: ranking.map(\.key),
            plate: plate?.plate,
            phone: phone?.phone,
            amount: amount,
            hour: hour,
            minute: minute,
            dayOffset: dayOffset,
            period: period,
            method: firstKey(tokens, AssistantLexicon.methods),
            status: firstKey(tokens, AssistantLexicon.statuses),
            verb: firstKey(tokens, AssistantLexicon.orderVerbs),
            section: rank(tokens, AssistantLexicon.sections).first?.key,
            language: firstKey(tokens, AssistantLexicon.languages),
            theme: firstKey(tokens, AssistantLexicon.themes),
            question: anyMatch(tokens, AssistantLexicon.questions) || raw.trimmingCharacters(in: .whitespaces).hasSuffix("?"),
            pronoun: anyMatch(tokens, AssistantLexicon.pronouns),
            service: matchService(tokens, data.services),
            staff: staff.count == 1 ? staff[0] : -1,
            customers: matchNames(tokens, data.customers),
            item: items.first ?? -1,
            tone: firstKey(tokens, AssistantLexicon.tones),
            wake: anyMatch(tokens, AssistantLexicon.wake),
            inMinutes: inMinutes
        )
    }

    // MARK: - Details

    nonisolated(unsafe) private static let nameRE = regex("^\\p{Lu}[\\p{L}'-]+$")
    nonisolated(unsafe) private static let edgesRE = regex("^[^\\p{L}\\p{N}+]+|[^\\p{L}\\p{N}]+$")
    nonisolated(unsafe) private static let longDigitsRE = regex("^\\+?\\d{6,}$")
    nonisolated(unsafe) private static let plateWordRE = regex("^[A-Za-z]{3}\\d{3}$")

    private static func whole(_ expression: NSRegularExpression, _ text: String) -> Bool {
        first(expression, text) != nil
    }

    private static func isNameCandidate(_ word: String, _ data: DataSet) -> Bool {
        guard whole(nameRE, word) else { return false }
        let folded = fold(word)
        if AssistantLexicon.stop.contains(folded) || AssistantLexicon.makes.contains(folded) { return false }
        let groups = AssistantLexicon.intents + AssistantLexicon.weekdays + AssistantLexicon.relativeDays + AssistantLexicon.sections
        for (_, entries) in groups {
            for entry in entries {
                let words = (entry.hasPrefix("!") ? String(entry.dropFirst()) : entry).split(separator: " ")
                let stem = words.first.map { String($0).replacingOccurrences(of: "$", with: "") } ?? ""
                if words.count == 1, stem.count >= 4, folded.hasPrefix(stem) { return false }
            }
        }
        if data.services.contains(where: { name in tokenize(name).contains { $0.count >= 4 && folded.hasPrefix(nameStem($0)) } }) { return false }
        return true
    }

    private static func cleanWord(_ word: String) -> String {
        let range = NSRange(word.startIndex..., in: word)
        return edgesRE.stringByReplacingMatches(in: word, range: range, withTemplate: "")
    }

    private static func words(_ raw: String) -> [String] {
        raw.split(whereSeparator: { $0.isWhitespace }).map { cleanWord(String($0)) }.filter { !$0.isEmpty }
    }

    /// Vehicle like "BMW X5" or "Land Rover Defender", by a known make.
    static func findVehicle(_ raw: String) -> String {
        let list = words(raw)
        guard let index = list.firstIndex(where: { AssistantLexicon.makes.contains(fold($0)) }) else { return "" }
        let take = ["land", "range", "alfa", "rolls", "mercedes"].contains(fold(list[index])) ? 2 : 1
        var parts = [list[index]]
        for k in 1...take {
            guard index + k < list.count else { break }
            let next = list[index + k]
            if whole(longDigitsRE, next) || next.count > 14 || AssistantLexicon.stop.contains(fold(next)) { break }
            if whole(plateWordRE, next) { break }
            parts.append(next)
        }
        return parts.joined(separator: " ")
    }

    /// A person's name: capitalised words that are not commands, cars or services.
    static func findPersonName(_ raw: String, data: DataSet) -> String {
        let vehicle = findVehicle(raw).split(separator: " ").map { fold(String($0)) }
        return words(raw).filter { !vehicle.contains(fold($0)) && isNameCandidate($0, data) }.prefix(2).joined(separator: " ")
    }

    /// Text after "pastaba:" / "note:" / the note word.
    static func findNoteText(_ raw: String) -> String {
        if let colon = raw.firstIndex(of: ":") {
            let after = raw[raw.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !(after.first?.isNumber ?? false) { return after }
        }
        let list = raw.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let noteEntries = AssistantLexicon.orderVerbs.first { $0.0 == "note" }?.1 ?? []
        guard let index = list.firstIndex(where: { anyMatch(tokenize($0), noteEntries) }) else { return "" }
        return list.dropFirst(index + 1).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Content of tasks, reminders and notes

    private static let filler: Set<String> = ["kad", "jog", "man", "sau", "prasau", "please", "pls", "nu", "that", "me", "мне", "что", "пожалуиста", "iki", "until", "до", "to"]
    nonisolated(unsafe) private static let trimRE = regex("^[\\s,.;:!?-]+|[\\s,;:-]+$")

    /// The free text of a task, reminder or note: the sentence without the command
    /// word, the name Senis is called by, dates and times, and filler words.
    static func findContent(_ raw: String, intent: String?, staffNames: [String] = []) -> String {
        var text = raw
        if let colon = text.firstIndex(of: ":") {
            let after = text[text.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            let before = text[..<colon].trimmingCharacters(in: .whitespaces)
            if !(after.first?.isNumber ?? false) && !(before.last?.isNumber ?? false) { text = String(text[text.index(after: colon)...]) }
        }
        for expression in [inTimeRE, isoDateRE, shortDateRE, clockRE, hoursRE, atHourRE] {
            if let match = first(expression, text) { text = replacingFirst(text, match.text) }
        }
        // Spelled out step by step: one long chained expression is too slow for
        // the Swift type checker.
        var entries: [String] = []
        if let group = AssistantLexicon.intents.first(where: { $0.0 == intent }) { entries = group.1 }
        var triggers: [String] = []
        for entry in entries {
            let phrase: String = entry.hasPrefix("!") ? String(entry.dropFirst()) : entry
            for part in phrase.split(separator: " ") {
                let word: String = String(part).replacingOccurrences(of: "$", with: "")
                if word.count >= 3 { triggers.append(String(word.prefix(max(4, word.count - 2)))) }
            }
        }
        var dateWords: [String] = []
        for group in AssistantLexicon.relativeDays + AssistantLexicon.weekdays {
            for word in group.1 where !word.contains(" ") { dateWords.append(word) }
        }
        var staffWords: [String] = []
        for name in staffNames {
            for token in tokenize(name) where token.count >= 3 { staffWords.append(token) }
        }
        let kept = text.split(whereSeparator: { $0.isWhitespace }).map(String.init).filter { word in
            guard let token = tokenize(word).first else { return false }
            if filler.contains(token) || anyMatch([token], AssistantLexicon.wake) { return false }
            if dateWords.contains(where: { wordMatches(token, $0) }) { return false }
            if triggers.contains(where: { token.hasPrefix($0) }) { return false }
            if staffWords.contains(where: { token == $0 || (token.count >= 4 && token.hasPrefix(nameStem($0))) }) { return false }
            return true
        }
        let joined = kept.joined(separator: " ")
        let range = NSRange(joined.startIndex..., in: joined)
        let cleaned = trimRE.stringByReplacingMatches(in: joined, range: range, withTemplate: "").trimmingCharacters(in: .whitespaces)
        guard let first = cleaned.first else { return "" }
        return first.uppercased() + cleaned.dropFirst()
    }
}
