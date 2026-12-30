import Foundation
import FoundationModels

/// Apple's on-device model via the Foundation Models framework. Free, offline, ~4K token context.
enum AppleModel {
    @Generable
    struct Countdown {
        @Guide(description: "What the timer is for, 1 to 4 words")
        var label: String
        @Guide(description: "How long the note says to wait; min means minutes", .pattern(/\d{1,4} (minutes|seconds|hours)/))
        var length: String
    }

    /// List lengths are capped: without a limit the model can keep adding entries for minutes.
    @Generable
    struct Plan {
        @Guide(description: "Short title, at most 8 words")
        var title: String
        @Guide(description: "3 to 8 concrete actions, each starting with a verb, or the note's own list", .count(1...30))
        var items: [String]
        // The on-device model writes dates its own way (e.g. 29-10-2026) unless the format is enforced.
        @Guide(description: "Reminder time as yyyy-MM-dd HH:mm, the day as yyyy-MM-dd, or empty", .pattern(/(\d{4}-\d{2}-\d{2}( \d{2}:\d{2})?)?/))
        var remindAt: String
        @Guide(description: "One per duration the note says to wait, such as tea 4 min. Empty for plans, workouts, lists, clock times and days", .maximumCount(5))
        var timers: [Countdown]
    }

    /// nil when ready, otherwise why it can't run.
    static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.deviceNotEligible): "This Mac doesn't support Apple Intelligence."
        case .unavailable(.appleIntelligenceNotEnabled): "Turn on Apple Intelligence in System Settings."
        case .unavailable(.modelNotReady): "The model is still downloading."
        case .unavailable: "Apple Intelligence is unavailable."
        }
    }

    static func expand(_ note: String, prompt: String) async throws -> Expansion {
        if let reason = unavailableReason { throw AIError.unavailable(reason) }
        let session = LanguageModelSession(instructions: prompt)
        let plan = try await session.respond(to: note, generating: Plan.self).content
        let timers = plan.timers.compactMap { timer($0, in: note) }
        // It always gives a step; next to a timer, a single one only repeats the timer.
        let items = !timers.isEmpty && plan.remindAt.isEmpty && plan.items.count == 1 ? [] : plan.items
        return Expansion(title: plan.title, items: items, remindAt: plan.remindAt, timers: timers)
    }

    /// The on-device model invents timers for plans and lists, so one counts only if the note has a time unit
    /// and the timer's amount (or no digits at all, as in "half an hour").
    private static func timer(_ countdown: Countdown, in note: String) -> Expansion.Timer? {
        let parts = countdown.length.split(separator: " ")
        guard parts.count == 2, let amount = Int(parts[0]), let unit = Expansion.Timer.Unit(rawValue: String(parts[1])) else { return nil }
        let numbers = note.matches(of: /\d+/).compactMap { Int($0.output) }
        guard note.contains(/(?i)\b\d*\s*(sec|min|hour|hr)|\d\s*[smh]\b/), numbers.isEmpty || numbers.contains(amount) else { return nil }
        return Expansion.Timer(label: countdown.label, amount: amount, unit: unit)
    }
}
