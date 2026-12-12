import AppKit
import Observation
import PrismWheelCore
import SwiftUI

@MainActor
@Observable
final class HotkeyRecorderState {
    var isRecording: Bool = false
    private var monitor: Any?

    func toggleRecording(onRecorded: @escaping @MainActor (UInt16, UInt64) -> Void) {
        if isRecording {
            stop()
            return
        }
        isRecording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isRecording else { return event }
            // Esc cancels recording without modifying shortcut
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                self.stop()
                return nil
            }
            var mask: UInt64 = 0
            if event.modifierFlags.contains(.command) { mask |= ModifierMask.command }
            if event.modifierFlags.contains(.option) { mask |= ModifierMask.option }
            if event.modifierFlags.contains(.control) { mask |= ModifierMask.control }
            if event.modifierFlags.contains(.shift) { mask |= ModifierMask.shift }

            let code = event.keyCode
            self.stop()
            onRecorded(code, mask)
            return nil
        }
    }

    func stop() {
        isRecording = false
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

/// Interactive press-to-record macOS shortcut widget (zero `@State` macro usage for full CLT compatibility).
struct HotkeyRecorderButton: View {
    let keyCode: UInt16
    let modifiers: UInt64
    let recorder: HotkeyRecorderState
    let onRecord: @MainActor (UInt16, UInt64) -> Void

    var body: some View {
        Button {
            recorder.toggleRecording(onRecorded: onRecord)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: recorder.isRecording ? "record.circle.fill" : "keyboard")
                    .foregroundStyle(recorder.isRecording ? Color.red : Color.accentColor)
                Text(
                    recorder.isRecording
                        ? "请直接按下快捷键... (Esc 取消)"
                        : KeyCodeMapper.shortcutDisplay(keyCode: keyCode, modifiers: modifiers)
                )
                .font(.system(.body, design: .monospaced).weight(.semibold))
                Spacer()
                if !recorder.isRecording {
                    Text("点击录制")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(recorder.isRecording ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(recorder.isRecording ? Color.accentColor : Color.primary.opacity(0.15), lineWidth: recorder.isRecording ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .onDisappear {
            recorder.stop()
        }
    }
}
