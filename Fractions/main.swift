import AppKit

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
// A menu bar app: no Dock icon, never in front unless its settings are open.
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
