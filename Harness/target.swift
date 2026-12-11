// A window to move around in tests, that nobody sees: fully transparent, deaf to the mouse.
// usage: target [normal|wide|fixed]
import AppKit

let kind = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "normal"
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
var style: NSWindow.StyleMask = [.titled, .closable, .resizable]
if kind == "fixed" { style.remove(.resizable) }
let window = NSWindow(contentRect: NSRect(x: 220, y: 260, width: 640, height: 420), styleMask: style, backing: .buffered, defer: false)
window.title = "Fractions test window (\(kind))"
window.alphaValue = 0
window.hasShadow = false
window.ignoresMouseEvents = true
window.isReleasedWhenClosed = false
window.collectionBehavior = [.transient, .ignoresCycle]
window.minSize = kind == "wide" ? NSSize(width: 900, height: 500) : NSSize(width: 120, height: 120)
window.orderFrontRegardless()
DispatchQueue.main.asyncAfter(deadline: .now() + 120) { exit(0) }
app.run()
