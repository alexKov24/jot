import AppKit
import UserNotifications

/// Local notifications: one when a jot finishes expanding, plus a backup for each alarm.
/// While Jot runs, `Alarm` rings and cancels the backup; the banner only shows when Jot isn't running.
/// All-day reminders don't ring, so they always use the banner.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    private let center = UNUserNotificationCenter.current()
    /// Opens the ideas list when a notification is clicked.
    var onOpen: (() -> Void)?

    func start() {
        center.delegate = self
        Task { await requestAccess() }
    }

    /// Shows the system prompt the first time; afterwards only System Settings can change it.
    func requestAccess() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func status() async -> UNAuthorizationStatus { await center.notificationSettings().authorizationStatus }

    /// An app's page in System Settings › Notifications.
    static func settingsURL(_ bundleID: String) -> URL {
        URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleID)")!
    }

    /// Asks once, after the first reminder is saved. macOS doesn't let Jot read or change another app's setting.
    func askForReminderAlerts() {
        let key = "askedForReminderAlerts"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        // From the run loop, not a main-actor task, so timers still ring while the dialog is open.
        RunLoop.main.perform { MainActor.assumeIsolated { Self.showReminderAlertsDialog() } }
    }

    private static func showReminderAlertsDialog() {
        let alert = NSAlert()
        alert.messageText = "Turn on calendar reminder notifications?"
        alert.informativeText = "Jot added your first reminder. It shows in Calendar and Reminders, and the Reminders app sends the notification. Check that Allow Notifications is on for it."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(settingsURL("com.apple.reminders")) }
    }

    /// The jot finished expanding (or failed).
    func expanded(_ idea: Idea) {
        let content = UNMutableNotificationContent()
        if idea.status == .failed {
            content.title = "Couldn't expand jot"
            content.body = idea.note
        } else {
            content.title = idea.title
            let timers = (idea.timers ?? []).map { "Timer: \($0.label), \($0.length)" }
            content.body = (timers + idea.items.map { "• \($0.text)" }).joined(separator: "\n")
        }
        center.add(UNNotificationRequest(identifier: "ready-\(idea.id)", content: content, trigger: nil))
    }

    /// Schedules the jot's timers and reminder; all-day reminders fire at 9:00. Replaces any earlier ones.
    func schedule(_ idea: Idea) {
        for timer in idea.timers ?? [] where timer.endsAt > .now {
            let content = UNMutableNotificationContent()
            content.title = timer.label
            content.body = "Timer done: \(timer.length)"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: timer.endsAt.timeIntervalSinceNow + Self.backupDelay, repeats: false)
            center.add(UNNotificationRequest(identifier: Self.key(timer.id), content: content, trigger: trigger))
        }
        // Replaces the old one, but leaves a banner the user may have missed.
        center.removePendingNotificationRequests(withIdentifiers: [Self.key(idea.id)])
        guard var date = idea.remindAt else { return }
        if idea.remindAllDay == true {
            date = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
        } else {
            date += Self.backupDelay
        }
        guard date > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = idea.title
        content.body = idea.openItems.map { "• \($0.text)" }.joined(separator: "\n")
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.key(idea.id), content: content, trigger: trigger))
    }

    /// `id` is a jot's (its reminder) or a timer's.
    func cancel(_ id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [Self.key(id)])
        center.removeDeliveredNotifications(withIdentifiers: [Self.key(id)])
    }

    /// Gives a running Jot time to ring and cancel the banner first.
    private static let backupDelay: TimeInterval = 3
    private static func key(_ id: UUID) -> String { "remind-\(id)" }

    // Show banners even while a Jot panel is in front.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run { onOpen?() }
    }
}
