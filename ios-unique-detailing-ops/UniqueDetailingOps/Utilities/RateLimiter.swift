import Foundation

/// Sliding-window rate limiter used by every action that can be abused:
/// sign-in, OTP request, OTP verification, data export.
///
/// It lives on the device today and is mirrored by the API gateway once the
/// server exists — the rules are declared in one place so both sides agree.
final class RateLimiter {
    nonisolated struct Rule: Sendable, Hashable {
        let limit: Int
        let window: TimeInterval

        /// Five sign-in attempts per minute.
        static let signIn = Rule(limit: 5, window: 60)
        /// Three SMS codes per ten minutes for one number — SMS costs money.
        static let otpRequest = Rule(limit: 3, window: 600)
        /// Five verification attempts per code.
        static let otpVerify = Rule(limit: 5, window: 300)
        /// Exports are heavy and sensitive: three per hour.
        static let dataExport = Rule(limit: 3, window: 3_600)
    }

    private var hits: [String: [Date]] = [:]

    /// Records an attempt and reports whether it is allowed.
    func allow(_ key: String, rule: Rule, now: Date = Date()) -> Bool {
        let cutoff = now.addingTimeInterval(-rule.window)
        var recent = (hits[key] ?? []).filter { $0 > cutoff }
        guard recent.count < rule.limit else {
            hits[key] = recent
            return false
        }
        recent.append(now)
        hits[key] = recent
        return true
    }

    /// Seconds until the next attempt is permitted, zero when allowed now.
    func retryAfter(_ key: String, rule: Rule, now: Date = Date()) -> Int {
        let cutoff = now.addingTimeInterval(-rule.window)
        let recent = (hits[key] ?? []).filter { $0 > cutoff }
        guard recent.count >= rule.limit, let oldest = recent.min() else { return 0 }
        return max(Int(oldest.addingTimeInterval(rule.window).timeIntervalSince(now).rounded(.up)), 1)
    }

    func reset(_ key: String) {
        hits[key] = nil
    }

    func resetAll() {
        hits.removeAll()
    }
}
