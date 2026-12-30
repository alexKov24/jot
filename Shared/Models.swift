import Foundation

struct ChecklistItem: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var text: String
    var done = false
}

/// A countdown the model started for a jot. It's removed once stopped or cancelled.
struct JotTimer: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var label: String
    var seconds: Int
    var endsAt: Date

    /// "4 min", "1 min, 30 sec"
    var length: String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
    }

    /// Counts down to 0:00 and stays there.
    var countdown: ClosedRange<Date> { endsAt.addingTimeInterval(-Double(seconds))...endsAt }
}

struct Idea: Codable, Identifiable, Hashable, Sendable {
    enum Status: String, Codable, Sendable { case expanding, ready, failed }

    var id = UUID()
    var note: String
    var title: String
    var items: [ChecklistItem] = []
    var status: Status = .expanding
    var error: String?
    var createdAt = Date()
    var remindAt: Date?
    /// The reminder is for the day of `remindAt`, with no time.
    var remindAllDay: Bool?
    /// Apple Reminders calendar item identifier.
    var reminderID: String?
    /// Running or ringing timers; nil in jots saved before timers existed.
    var timers: [JotTimer]?
    /// Set when the jot is deleted; it's purged for good 30 days later.
    var deletedAt: Date?

    var openItems: [ChecklistItem] { items.filter { !$0.done } }

    /// Nothing left to do: every step is ticked and every timer is over.
    /// A jot with no steps also waits for its reminder.
    var isFinished: Bool {
        guard openItems.isEmpty, (timers ?? []).isEmpty else { return false }
        return !items.isEmpty || (dueBy ?? .distantPast) <= .now
    }

    /// When the reminder time has passed: the end of the day for all-day reminders.
    var dueBy: Date? {
        guard let remindAt else { return nil }
        guard remindAllDay == true else { return remindAt }
        return Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: remindAt))
    }

    /// Its time has passed, so it moves to the backlog.
    func isBacklog(at now: Date = .now) -> Bool { dueBy.map { $0 <= now } ?? false }
}
