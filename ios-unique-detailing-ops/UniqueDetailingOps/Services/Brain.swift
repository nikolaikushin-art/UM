import Foundation

/// Senis' big brain: when the on-device engine doesn't understand, ask the
/// studio's sync server (POST /assistant), which answers from the studio's
/// synced data with a language model. Read-only; returns nil when offline,
/// not linked, rate-limited or the server has no AI — the device reply stays.
nonisolated enum Brain {
    struct Turn: Sendable {
        let fromMe: Bool
        let text: String
    }

    private struct Body: Encodable {
        struct Line: Encodable { let from: String; let text: String }
        let question: String
        let lang: String
        let now: String
        let role: String
        let name: String
        let history: [Line]
    }

    private struct Answer: Decodable { let text: String? }

    static func ask(config: SyncConfig?, question: String, history: [Turn], role: String, name: String) async -> String? {
        guard let config, config.isValid else { return nil }
        let base = config.url.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: base + "/assistant") else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let lang: String
        switch AssistantEngine.replyLanguage(question, current: L10n.language) {
        case .en: lang = "en"
        case .ru: lang = "ru"
        default: lang = "lt"
        }
        let body = Body(
            question: question,
            lang: lang,
            now: "\(formatter.string(from: Date())) (\(TimeZone.current.identifier))",
            role: role,
            name: name,
            history: history.suffix(6).map { Body.Line(from: $0.fromMe ? "me" : "senis", text: $0.text) }
        )
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue(config.anonKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "apikey")
        request.setValue(config.studioKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "x-studio-key")
        // The server then uses the signed-in person's real role, not what the app says.
        if let session = SecureStore.shared.load(SyncEngine.UserSession.self, key: SyncEngine.userSessionKey) {
            request.setValue(session.token, forHTTPHeaderField: "x-user-token")
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let data = try? JSONEncoder().encode(body) else { return nil }
        request.httpBody = data
        guard let (reply, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let answer = try? JSONDecoder().decode(Answer.self, from: reply),
              let text = answer.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
        else { return nil }
        return text
    }

    /// Splits the AI answer into the text to show and the "DO: …" commands for the device engine.
    static func splitCommands(_ answer: String) -> (text: String, commands: [String]) {
        var commands: [String] = []
        var kept: [String] = []
        for line in answer.components(separatedBy: .newlines) {
            var t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("-") || t.hasPrefix("•") { t = String(t.dropFirst()).trimmingCharacters(in: .whitespaces) }
            if t.uppercased().hasPrefix("DO:") {
                let command = String(t.dropFirst(3)).trimmingCharacters(in: CharacterSet(charactersIn: " \"„“”"))
                if commands.count < 3, !command.isEmpty { commands.append(command) }
            } else {
                kept.append(line)
            }
        }
        return (kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines), commands)
    }
}
