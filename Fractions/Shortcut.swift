import AppKit
import Carbon.HIToolbox

/// A key with its modifiers.
struct Shortcut: Hashable, CustomStringConvertible {
    /// The modifiers a shortcut is made of; anything else (caps lock, fn) is ignored.
    static let relevant: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    /// A virtual key code: a position on the keyboard, not a character.
    var keyCode: Int
    private var flags: UInt

    init(keyCode: Int, modifiers: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        self.flags = modifiers.intersection(Self.relevant).rawValue
    }

    var modifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: flags)
    }

    /// The modifiers as the hot key API wants them.
    var carbonModifiers: UInt32 {
        var result = 0
        if modifiers.contains(.control) { result |= controlKey }
        if modifiers.contains(.option) { result |= optionKey }
        if modifiers.contains(.shift) { result |= shiftKey }
        if modifiers.contains(.command) { result |= cmdKey }
        return UInt32(result)
    }

    /// As menus write it: ⌃⌥⇧⌘ and the key.
    var description: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + KeyNames.name(for: keyCode)
    }

    /// The key as a menu item's key equivalent, for keys a menu can show.
    var menuKeyEquivalent: String? {
        KeyNames.menuKeyEquivalent(for: keyCode)
    }

    /// Whether the system can deliver it as a global shortcut without getting in the way of
    /// typing: it needs ⌘ or ⌃, or to be a function key. (Since macOS 15, ⌥ alone or with ⇧
    /// isn't accepted either.)
    var isUsable: Bool {
        modifiers.contains(.command) || modifiers.contains(.control) || KeyNames.isFunctionKey(keyCode)
    }

    // MARK: Storage

    var stored: [String: Int] {
        ["keyCode": keyCode, "modifiers": Int(flags)]
    }

    init?(stored: [String: Int]) {
        guard let keyCode = stored["keyCode"], let modifiers = stored["modifiers"] else { return nil }
        self.init(keyCode: keyCode, modifiers: NSEvent.ModifierFlags(rawValue: UInt(modifiers)))
    }
}

enum KeyNames {
    private static let functionKeys: [Int] = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
    ]

    private static let special: [Int: String] = [
        kVK_Return: "↩", kVK_ANSI_KeypadEnter: "⌤", kVK_Tab: "⇥", kVK_Space: "Space",
        kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
    ]

    static func isFunctionKey(_ keyCode: Int) -> Bool {
        functionKeys.contains(keyCode)
    }

    static func name(for keyCode: Int) -> String {
        if let name = special[keyCode] { return name }
        if let index = functionKeys.firstIndex(of: keyCode) { return "F\(index + 1)" }
        if let character = character(for: keyCode) { return character.uppercased() }
        return "Key \(keyCode)"
    }

    static func menuKeyEquivalent(for keyCode: Int) -> String? {
        func scalar(_ value: Int) -> String { String(UnicodeScalar(UInt32(value)).map(Character.init) ?? " ") }
        switch keyCode {
        case kVK_LeftArrow: return scalar(NSLeftArrowFunctionKey)
        case kVK_RightArrow: return scalar(NSRightArrowFunctionKey)
        case kVK_UpArrow: return scalar(NSUpArrowFunctionKey)
        case kVK_DownArrow: return scalar(NSDownArrowFunctionKey)
        case kVK_Return: return "\r"
        case kVK_Tab: return "\t"
        case kVK_Space: return " "
        case kVK_Delete: return scalar(NSBackspaceCharacter)
        case kVK_ForwardDelete: return scalar(NSDeleteFunctionKey)
        case kVK_Escape: return scalar(0x1B)
        case kVK_Home: return scalar(NSHomeFunctionKey)
        case kVK_End: return scalar(NSEndFunctionKey)
        case kVK_PageUp: return scalar(NSPageUpFunctionKey)
        case kVK_PageDown: return scalar(NSPageDownFunctionKey)
        default:
            if let index = functionKeys.firstIndex(of: keyCode) { return scalar(NSF1FunctionKey + index) }
            return character(for: keyCode)?.lowercased()
        }
    }

    /// What the key types on the current keyboard layout, without modifiers.
    private static func character(for keyCode: Int) -> String? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let layout = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes { bytes -> OSStatus in
            guard let pointer = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return OSStatus(paramErr) }
            return UCKeyTranslate(
                pointer, UInt16(keyCode), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                OptionBits(1 << kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters)
        }
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: characters, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}
