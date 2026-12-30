import AppKit
import Observation

/// Rings when a timer ends or a reminder's time comes, until the user stops it.
@MainActor @Observable
final class Alarm {
    struct Ring: Identifiable, Equatable {
        /// The timer's id, or the jot's for a reminder.
        let id: UUID
        let ideaID: UUID
        let title: String
        let detail: String
    }

    static let shared = Alarm()

    private(set) var ringing: [Ring] = [] {
        didSet { if ringing != oldValue { onChange?() } }
    }
    /// Shows, resizes or hides the alarm panel.
    @ObservationIgnored var onChange: (() -> Void)?

    @ObservationIgnored private var wait: Task<Void, Never>?
    /// Reminders due before this have been handled; starts at launch so old jots never ring.
    @ObservationIgnored private var checkedUntil = Date.now
    @ObservationIgnored private var silence: Task<Void, Never>?
    @ObservationIgnored private let sound: NSSound? = {
        let sound = NSSound(named: "Glass")
        sound?.loops = true
        return sound
    }()

    /// Rings whatever is due, drops rings whose jot or timer is gone, then sleeps until the next one.
    /// Called on every change to the jots.
    func update(_ ideas: [Idea]) {
        wait?.cancel()
        let now = Date.now
        var next = Date.distantFuture
        var timerIDs = Set<UUID>()
        var due: [(ring: Ring, date: Date)] = []

        for idea in ideas {
            for timer in idea.timers ?? [] {
                timerIDs.insert(timer.id)
                if timer.endsAt > now { next = min(next, timer.endsAt); continue }
                due.append((Ring(id: timer.id, ideaID: idea.id, title: timer.label, detail: "Timer: \(timer.length), ended \(Self.time(timer.endsAt))"), timer.endsAt))
            }
            if let date = idea.remindAt, idea.remindAllDay != true {
                if date > now { next = min(next, date); continue }
                guard date > checkedUntil else { continue }
                due.append((Ring(id: idea.id, ideaID: idea.id, title: idea.title, detail: "Reminder for \(Self.time(date))"), date))
            }
        }
        checkedUntil = now

        let ideaIDs = Set(ideas.map(\.id))
        let new = due.filter { item in !ringing.contains { $0.id == item.ring.id } }
        ringing = ringing.filter { timerIDs.contains($0.id) || ideaIDs.contains($0.id) } + new.map(\.ring)
        new.forEach { Notifier.shared.cancel($0.ring.id) }
        // One that ended while the Mac slept or Jot was closed only shows the panel.
        if new.contains(where: { now.timeIntervalSince($0.date) < 60 }) { play() }
        if ringing.isEmpty { mute() }

        guard next < .distantFuture else { return }
        // The continuous clock keeps counting while the Mac sleeps.
        wait = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(next.timeIntervalSinceNow, 0) + 0.01), tolerance: .zero, clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.update(ideas)
        }
    }

    /// Stops a reminder's ring. Timers stop when the store removes them.
    func dismiss(_ id: UUID) {
        ringing.removeAll { $0.id == id }
        if ringing.isEmpty { mute() }
    }

    /// Loops for a minute at most; the panel stays until stopped.
    private func play() {
        sound?.play()
        silence?.cancel()
        silence = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            if !Task.isCancelled { self?.sound?.stop() }
        }
    }

    private func mute() {
        silence?.cancel()
        sound?.stop()
    }

    private static func time(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}
