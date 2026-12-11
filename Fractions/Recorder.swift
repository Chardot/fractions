import AppKit
import Carbon.HIToolbox

/// Listens for the next key combination and gives it to an action: what's behind the
/// shortcut buttons in the settings.
final class Recorder: ObservableObject {
    /// The action waiting for its shortcut, if any.
    @Published private(set) var target: Action?
    /// A line telling the user what just happened, when it isn't obvious.
    @Published private(set) var notice: String?

    /// Called when recording starts (true) and ends (false). While it lasts, the global
    /// shortcuts have to be off, or pressing one would trigger it instead of recording it.
    var onActiveChange: ((Bool) -> Void)?

    private let shortcuts: ShortcutStore
    private var monitor: Any?
    private var noticeExpiry: DispatchWorkItem?

    init(shortcuts: ShortcutStore) {
        self.shortcuts = shortcuts
    }

    func start(_ action: Action) {
        let wasActive = target != nil
        target = action
        say(nil)
        if monitor == nil {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handle(event) == true ? nil : event
            }
        }
        if !wasActive { onActiveChange?(true) }
    }

    func stop() {
        guard target != nil else { return }
        target = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        onActiveChange?(false)
    }

    /// Whether the key press was taken.
    private func handle(_ event: NSEvent) -> Bool {
        guard let action = target else { return false }
        let key = Int(event.keyCode)
        let modifiers = event.modifierFlags.intersection(Shortcut.relevant)

        if modifiers.isEmpty, key == kVK_Escape {
            stop()
            return true
        }
        if modifiers.isEmpty, key == kVK_Delete || key == kVK_ForwardDelete {
            shortcuts.set(nil, for: action)
            stop()
            return true
        }

        let shortcut = Shortcut(keyCode: key, modifiers: modifiers)
        guard shortcut.isUsable else {
            NSSound.beep()
            say("A shortcut needs ⌘ or ⌃. Press Esc to cancel.")
            return true
        }
        let previous = shortcuts.action(using: shortcut)
        shortcuts.set(shortcut, for: action)
        stop()
        if let previous, previous != action {
            say("\(shortcut) was “\(previous.title)”. It's now “\(action.title)”.")
        }
        return true
    }

    private func say(_ text: String?) {
        noticeExpiry?.cancel()
        notice = text
        guard text != nil else { return }
        let expiry = DispatchWorkItem { [weak self] in self?.notice = nil }
        noticeExpiry = expiry
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: expiry)
    }
}
