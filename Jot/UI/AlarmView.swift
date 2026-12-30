import SwiftUI

/// The alarm panel: one row per ringing timer or reminder.
struct AlarmView: View {
    let rings: [Alarm.Ring]
    let stop: (Alarm.Ring) -> Void

    var body: some View {
        VStack(spacing: 14) {
            ForEach(rings) { ring in
                HStack(spacing: 12) {
                    Image(systemName: "bell.fill")
                        .font(.title2)
                        .foregroundStyle(Color.amber)
                        .symbolEffect(.wiggle, options: .repeat(.continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ring.title).font(.headline).lineLimit(2)
                        Text(ring.detail).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 12)
                    // Not .borderedProminent: that turns grey because the panel never becomes key.
                    Button { stop(ring) } label: {
                        Text("Stop")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.black.opacity(0.85))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .background(Color.amber, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(18)
        .frame(width: 380)
        .tint(.amber)
        .modifier(PanelChrome())
    }
}

/// Shows the alarm at the top of the screen without taking the keyboard from the app in front.
@MainActor
final class AlarmPanelController {
    private var panel: FloatingPanel?

    func show(_ rings: [Alarm.Ring], stop: @escaping (Alarm.Ring) -> Void) {
        panel?.close()
        panel = nil
        guard !rings.isEmpty else { return }
        let panel = FloatingPanel(closesOnResign: false, titled: false, takesKeyboard: false, content: AlarmView(rings: rings, stop: stop))
        panel.level = .statusBar
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.midX - panel.frame.width / 2, y: screen.maxY - panel.frame.height - 12))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }
}
