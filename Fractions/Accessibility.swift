import AppKit
import ApplicationServices

/// The permission to move other apps' windows: Privacy & Security › Accessibility.
enum Accessibility {
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Shows the system's own dialog asking for access, with its button to System Settings.
    /// The system shows it once; after that, only `openSettings` gets the user there.
    static func prompt() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}

/// Whether access has been granted, kept up to date for the interface.
final class AccessibilityStatus: ObservableObject {
    @Published private(set) var isTrusted = Accessibility.isTrusted
    private var timer: Timer?

    /// Called when access is granted or taken away.
    var onChange: (() -> Void)?

    init() {
        // There's no notification for this. Checking is cheap, and the grant usually comes
        // a few seconds after launch, while the user is in System Settings.
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.check()
        }
        timer?.tolerance = 0.5
    }

    func check() {
        let trusted = Accessibility.isTrusted
        guard trusted != isTrusted else { return }
        isTrusted = trusted
        onChange?()
    }
}
