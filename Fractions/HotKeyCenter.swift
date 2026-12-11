import Carbon.HIToolbox
import Foundation

/// Registers shortcuts with the system so they work whatever app is in front.
///
/// This is the Carbon hot key API: old, but still the one way to get a global shortcut
/// that the app in front doesn't also receive, and it needs no permission.
final class HotKeyCenter: ObservableObject {
    /// Actions whose shortcut the system refused.
    @Published private(set) var failed: Set<Action> = []

    /// Called on the main thread when a registered shortcut is pressed.
    var onPress: ((Action) -> Void)?

    private static let signature: OSType = 0x4652_4354 // "FRCT"
    private var registered: [UInt32: (reference: EventHotKeyRef, action: Action)] = [:]
    private var handler: EventHandlerRef?

    init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetEventDispatcherTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var id = EventHotKeyID()
                let status = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                guard status == noErr, id.signature == HotKeyCenter.signature else { return OSStatus(eventNotHandledErr) }
                Unmanaged<HotKeyCenter>.fromOpaque(context).takeUnretainedValue().pressed(id.id)
                return noErr
            },
            1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    deinit {
        unregisterAll()
        if let handler { RemoveEventHandler(handler) }
    }

    /// Replaces everything registered with `bindings`.
    func register(_ bindings: [(Action, Shortcut)]) {
        unregisterAll()
        var refused: Set<Action> = []
        for (index, (action, shortcut)) in bindings.enumerated() {
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(index + 1))
            var reference: EventHotKeyRef?
            let status = RegisterEventHotKey(
                UInt32(shortcut.keyCode), shortcut.carbonModifiers, id, GetEventDispatcherTarget(), 0, &reference)
            if status == noErr, let reference {
                registered[id.id] = (reference, action)
            } else {
                refused.insert(action)
            }
        }
        if refused != failed { failed = refused }
    }

    func unregisterAll() {
        for (reference, _) in registered.values {
            UnregisterEventHotKey(reference)
        }
        registered = [:]
    }

    private func pressed(_ id: UInt32) {
        guard let action = registered[id]?.action else { return }
        onPress?(action)
    }
}
