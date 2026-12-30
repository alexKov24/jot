import EventKit
import KeyboardShortcuts
import ServiceManagement
import SwiftUI
import UserNotifications

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") { GeneralSettings() }
            Tab("Models", systemImage: "sparkles") { ModelSettings() }
        }
        .frame(width: 560)
        .scenePadding()
    }
}

private struct GeneralSettings: View {
    @Environment(IdeaStore.self) private var store
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var remindersStatus = Reminders.status
    @State private var notifications: UNAuthorizationStatus?

    var body: some View {
        Form {
            Section("Shortcuts") {
                KeyboardShortcuts.Recorder("New idea", name: .capture)
                KeyboardShortcuts.Recorder("Show ideas", name: .list)
            }
            Section {
                LabeledContent("Folder") {
                    Text(store.folder == nil ? "Not chosen (app container)" : store.folderPath)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Spacer()
                    Button("Show in Finder") { store.revealFolder() }
                    Button("Choose…") { store.chooseFolder() }
                }
                if let error = store.lastError {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            } header: {
                Text("Storage")
            } footer: {
                Text("Ideas are saved as jot.json. Jot only has access to the folder you choose.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Reminders") {
                    switch remindersStatus {
                    case .fullAccess:
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    case .notDetermined:
                        Button("Allow…") {
                            Task {
                                _ = await Reminders.requestAccess()
                                remindersStatus = Reminders.status
                            }
                        }
                    default:
                        Button("Open System Settings…") { NSWorkspace.shared.open(Reminders.settingsURL) }
                    }
                }
                LabeledContent("Jot notifications") {
                    switch notifications {
                    case .authorized, .provisional:
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    case .notDetermined:
                        Button("Allow…") {
                            Task {
                                await Notifier.shared.requestAccess()
                                notifications = await Notifier.shared.status()
                            }
                        }
                    case nil:
                        EmptyView()
                    default:
                        Button("Open System Settings…") {
                            NSWorkspace.shared.open(Notifier.settingsURL(Bundle.main.bundleIdentifier!))
                        }
                    }
                }
                // macOS doesn't say whether another app's notifications are on, so there's no status here.
                LabeledContent("Calendar reminder notifications") {
                    Button("Open System Settings…") { NSWorkspace.shared.open(Notifier.settingsURL("com.apple.reminders")) }
                }
            } header: {
                Text("Permissions")
            } footer: {
                Text("Jot adds a reminder when a note asks for one, like \"remind me at 16:00\". It shows in Calendar, and the Reminders app sends the notification and syncs it to your iPhone.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                remindersStatus = Reminders.status
                Task { notifications = await Notifier.shared.status() }
            }
            .task { notifications = await Notifier.shared.status() }
            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                if let loginError {
                    Text(loginError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}
