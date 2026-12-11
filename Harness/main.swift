// Checks of the app against the real system, with the app's own sources: windows are moved
// through the accessibility API, a global shortcut is pressed, the interface is drawn to
// PNG files. See run.sh. Nothing shows on screen: the windows moved are transparent ones
// made for the purpose (target.swift), and the user's own are never touched.
//
// The process that runs this needs the Accessibility permission (a terminal that has it
// passes it on).
import AppKit
import Carbon.HIToolbox
import SwiftUI

setvbuf(stdout, nil, _IONBF, 0)
let arguments = CommandLine.arguments
let mode = arguments.count > 1 ? arguments[1] : ""
let suite = "com.sebastian.FractionsHarness"
UserDefaults.standard.removePersistentDomain(forName: suite)
let defaults = UserDefaults(suiteName: suite)!

var checks = 0
var failures = 0
var short = 0

func expect(_ label: String, _ window: AXWindow, _ expected: CGRect) {
    checks += 1
    var actual = window.frame
    if actual != expected { usleep(200_000); actual = window.frame }
    guard actual != expected else { return }
    // Above a Dock, a window that grows in place stops a point short: the limit is the
    // app's own, and it's the same whoever asks.
    if let actual, actual.origin == expected.origin, actual.width == expected.width, actual.height == expected.height - 1 {
        short += 1
        return
    }
    failures += 1
    print("FAIL \(label): expected \(expected), got \(actual.map { "\($0)" } ?? "nil")")
}

func spawn(_ kind: String) -> (Process, AXWindow) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: arguments[2])
    process.arguments = [kind]
    try! process.run()
    for _ in 0..<50 {
        usleep(100_000)
        if let window = AXWindow.all(in: process.processIdentifier).first, window.frame != nil { return (process, window) }
    }
    print("no window for \(kind)"); exit(2)
}

func moveTests() {
    guard Accessibility.isTrusted else { print("not trusted for accessibility"); exit(2) }
    let settings = AppSettings(defaults: defaults)
    let manager = WindowManager(settings: settings)
    manager.givesFeedback = false
    var changes = 0
    manager.onChange = { changes += 1 }
    let displays = Displays.all
    print("displays:", displays.map { "\($0.name) \($0.area)" })

    let (process, window) = spawn("normal")
    defer { process.terminate() }

    for display in displays {
        let area = display.area
        let name = display.name
        settings.setTarget(display)

        for count in 2...6 {
            manager.perform(.divide(count), on: window)
            precondition(settings.division(for: display) == count)
            for index in 1...count {
                manager.perform(.column(index), on: window)
                expect("\(name): column \(index) of \(count)", window, Geometry.frame(.column(index - 1, of: count), in: area))
            }
            if count < 6 {
                let before = window.frame!
                manager.perform(.column(count + 1), on: window)
                expect("\(name): column \(count + 1) of \(count) is refused", window, before)
                manager.perform(.extend(count + 1), on: window)
                expect("\(name): stretch to \(count + 1) of \(count) is refused", window, before)
            }
        }
        for count in 3...6 {
            for index in 1...count {
                manager.perform(.part(index, of: count), on: window)
                expect("\(name): part \(index) of \(count)", window, Geometry.frame(.column(index - 1, of: count), in: area))
            }
        }
        manager.perform(.leftHalf, on: window)
        expect("\(name): left half", window, Geometry.frame(.column(0, of: 2), in: area))
        manager.perform(.rightHalf, on: window)
        expect("\(name): right half", window, Geometry.frame(.column(1, of: 2), in: area))
        manager.perform(.centerHalf, on: window)
        expect("\(name): center half", window, Geometry.frame(Span(1, 2, of: 4), in: area))
        manager.perform(.maximize, on: window)
        expect("\(name): maximize", window, area)

        // Stretching and halving the height build on where the window is.
        settings.setDivision(5, for: display)
        manager.perform(.column(2), on: window)
        manager.perform(.extend(4), on: window)
        expect("\(name): column 2 stretched to 4", window, Geometry.frame(Span(1, 3, of: 5), in: area))
        manager.perform(.extend(1), on: window)
        expect("\(name): then stretched to 1", window, Geometry.frame(Span(0, 3, of: 5), in: area))
        manager.perform(.extend(2), on: window)
        expect("\(name): stretching to a column it has changes nothing", window, Geometry.frame(Span(0, 3, of: 5), in: area))
        manager.perform(.column(3), on: window)
        manager.perform(.topHalf, on: window)
        expect("\(name): top of column 3", window, Geometry.frame(.column(2, of: 5), .top, in: area))
        manager.perform(.bottomHalf, on: window)
        expect("\(name): bottom of column 3", window, Geometry.frame(.column(2, of: 5), .bottom, in: area))
        manager.perform(.extend(4), on: window)
        expect("\(name): bottom of columns 3-4", window, Geometry.frame(Span(2, 3, of: 5), .bottom, in: area))
        manager.perform(.column(5), on: window)
        expect("\(name): a column is full height again", window, Geometry.frame(.column(4, of: 5), in: area))
        manager.perform(.leftHalf, on: window)
        manager.perform(.topHalf, on: window)
        expect("\(name): top left quarter", window, Geometry.frame(.column(0, of: 2), .top, in: area))
        manager.perform(.rightHalf, on: window)
        manager.perform(.bottomHalf, on: window)
        expect("\(name): bottom right quarter", window, Geometry.frame(.column(1, of: 2), .bottom, in: area))
        manager.perform(.part(2, of: 3), on: window)
        manager.perform(.topHalf, on: window)
        expect("\(name): top center sixth", window, Geometry.frame(.column(1, of: 3), .top, in: area))
        manager.perform(.maximize, on: window)
        manager.perform(.topHalf, on: window)
        expect("\(name): top half of the display", window, Geometry.frame(.whole, .top, in: area))
        window.setFrame(CGRect(x: area.minX + 137, y: area.minY + 91, width: 700, height: 500), keepingInside: area)
        expect("\(name): placed freely", window, CGRect(x: area.minX + 137, y: area.minY + 91, width: 700, height: 500))
        manager.perform(.bottomHalf, on: window)
        expect("\(name): bottom half from a free window", window, Geometry.frame(.whole, .bottom, in: area))
        manager.perform(.centerHalf, on: window)
        manager.perform(.topHalf, on: window)
        expect("\(name): top of the center half", window, Geometry.frame(Span(1, 2, of: 4), .top, in: area))
    }

    if displays.count > 1 {
        let a = displays[0], b = displays[1]
        settings.setDivision(4, for: a)
        settings.setDivision(4, for: b)
        settings.setTarget(a)
        manager.perform(.column(2), on: window)
        settings.setTarget(nil)
        manager.perform(.nextDisplay, on: window)
        expect("next display keeps the share", window, Geometry.frame(.column(1, of: 4), in: b.area))
        manager.perform(.column(3), on: window)
        expect("with no display chosen the window stays on its own", window, Geometry.frame(.column(2, of: 4), in: b.area))
        manager.perform(.topHalf, on: window)
        manager.perform(.previousDisplay, on: window)
        expect("previous display keeps the share", window, Geometry.frame(.column(2, of: 4), .top, in: a.area))
        if displays.count == 2 {
            manager.perform(.previousDisplay, on: window)
            expect("previous display wraps around", window, Geometry.frame(.column(2, of: 4), .top, in: b.area))
        }
        // The window is on b; a is chosen.
        settings.setTarget(b)
        manager.perform(.column(2), on: window)
        settings.setTarget(a)
        manager.perform(.extend(3), on: window)
        expect("stretching from another display is just the column", window, Geometry.frame(.column(2, of: 4), in: a.area))
        settings.setTarget(b)
        manager.perform(.column(2), on: window)
        settings.setTarget(a)
        manager.perform(.bottomHalf, on: window)
        expect("bottom half from another display is the whole width", window, Geometry.frame(.whole, .bottom, in: a.area))
        // A chosen display that isn't connected is ignored.
        settings.setTarget(Display(id: "gone", name: "Gone", area: .zero, bounds: .zero, screenArea: .zero))
        manager.perform(.column(1), on: window)
        expect("a display that isn't connected is ignored", window, Geometry.frame(.column(0, of: 4), in: a.area))
    }

    // A window that can't get as narrow as a column.
    let (wideProcess, wide) = spawn("wide")
    defer { wideProcess.terminate() }
    for display in displays {
        let area = display.area
        settings.setTarget(display)
        settings.setDivision(6, for: display)
        let column = Geometry.frame(.column(5, of: 6), in: area)
        let width = max(900, column.width)
        manager.perform(.column(6), on: wide)
        expect("\(display.name): too wide for the last column", wide, CGRect(x: area.maxX - width, y: area.minY, width: width, height: area.height))
        manager.perform(.column(1), on: wide)
        expect("\(display.name): too wide for the first column", wide, CGRect(x: area.minX, y: area.minY, width: width, height: area.height))
    }

    // A window that can't be resized at all.
    let (fixedProcess, fixed) = spawn("fixed")
    defer { fixedProcess.terminate() }
    let size = fixed.frame!.size
    for display in displays {
        let area = display.area
        settings.setTarget(display)
        settings.setDivision(6, for: display)
        manager.perform(.column(2), on: fixed)
        expect("\(display.name): fixed size, column 2", fixed, CGRect(origin: Geometry.frame(.column(1, of: 6), in: area).origin, size: size))
        manager.perform(.column(6), on: fixed)
        let last = Geometry.frame(.column(5, of: 6), in: area)
        expect("\(display.name): fixed size, last column", fixed, CGRect(x: min(last.minX, area.maxX - size.width), y: area.minY, width: size.width, height: size.height))
    }

    print("onChange calls:", changes)
    print("a point short above the Dock:", short)
    print(failures == 0 ? "PASS \(checks) checks" : "FAILED \(failures) of \(checks) checks")
    exit(failures == 0 ? 0 : 1)
}

// Kept alive past the function: a centre that goes away takes its hot keys with it.
let center = HotKeyCenter()

func hotKeyTest() {
    var fired: [Action] = []
    center.onPress = { fired.append($0) }
    // A combination nothing else answers to.
    let shortcut = Shortcut(keyCode: kVK_F20, modifiers: [.control, .option, .shift, .command])
    center.register([(.maximize, shortcut)])
    print("shortcut:", shortcut, "| refused:", center.failed.map(\.id))
    func press() {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_F20), keyDown: down)
            event?.flags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
            event?.post(tap: .cghidEventTap)
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { press() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
        let ok = fired == [.maximize]
        print(ok ? "PASS the hot key reached its action once" : "FAIL fired: \(fired.map(\.id))")
        guard ok else { exit(1) }
        // Registering again with the same shortcut on another action replaces the first.
        center.register([(.leftHalf, shortcut)])
        press()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
        let ok = fired == [.maximize, .leftHalf]
        print(ok ? "PASS registering again replaces what was there" : "FAIL fired: \(fired.map(\.id))")
        exit(ok ? 0 : 1)
    }
}

func describe(_ menu: NSMenu, indent: String = "") {
    for item in menu.items {
        if item.isSeparatorItem { print(indent + "────"); continue }
        var line = indent + (item.state == .on ? "✓ " : "  ") + item.title
        if !item.keyEquivalent.isEmpty {
            let shortcutText = item.keyEquivalentModifierMask.intersection(Shortcut.relevant)
            var mods = ""
            if shortcutText.contains(.control) { mods += "⌃" }
            if shortcutText.contains(.option) { mods += "⌥" }
            if shortcutText.contains(.shift) { mods += "⇧" }
            if shortcutText.contains(.command) { mods += "⌘" }
            let key = item.keyEquivalent.unicodeScalars.first!.value
            let names: [UInt32: String] = [0xF700: "↑", 0xF701: "↓", 0xF702: "←", 0xF703: "→"]
            line += "   [" + mods + (names[key] ?? item.keyEquivalent.uppercased()) + "]"
        }
        if !item.isEnabled { line += "   (disabled)" }
        if item.image != nil { line += "   ◧" }
        print(line)
        if let submenu = item.submenu { describe(submenu, indent: indent + "      ") }
    }
}

func dumpMenu() {
    let settings = AppSettings(defaults: defaults)
    let shortcuts = ShortcutStore(defaults: defaults)
    let manager = WindowManager(settings: settings)
    let statusMenu = StatusMenu(settings: settings, shortcuts: shortcuts, manager: manager, login: LoginItem(), openSettings: {})
    let menu = NSMenu()
    statusMenu.menuNeedsUpdate(menu)
    describe(menu)
    exit(0)
}

func write(_ rep: NSBitmapImageRep, _ name: String) {
    let url = URL(fileURLWithPath: arguments[2]).appendingPathComponent(name)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
    print("wrote", url.path)
}

func snapshot<V: View>(_ view: V, size: NSSize, name: String, dark: Bool = false) {
    let host = NSHostingView(rootView: view)
    let window = NSWindow(contentRect: NSRect(x: 120, y: 120, width: size.width, height: size.height), styleMask: [.titled], backing: .buffered, defer: false)
    window.alphaValue = 0
    window.ignoresMouseEvents = true
    window.hasShadow = false
    window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.contentView = host
    window.orderFrontRegardless()
    RunLoop.current.run(until: Date().addingTimeInterval(0.8))
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    write(rep, name)
    window.orderOut(nil)
}

func render() {
    let settings = AppSettings(defaults: defaults)
    let shortcuts = ShortcutStore(defaults: defaults)
    let recorder = Recorder(shortcuts: shortcuts)
    let hotKeys = HotKeyCenter()
    let login = LoginItem()
    let access = AccessibilityStatus()
    if arguments.contains("--customized") {
        shortcuts.set(Shortcut(keyCode: kVK_ANSI_D, modifiers: [.control, .option]), for: .part(1, of: 3))
        shortcuts.set(nil, for: .column(6))
        shortcuts.set(Shortcut(keyCode: kVK_F5, modifiers: []), for: .extend(2))
        recorder.start(.divide(4))
    }
    for pane in SettingsPane.allCases {
        for dark in [false, true] {
            let view = SettingsPaneView(pane: pane)
                .environmentObject(settings).environmentObject(shortcuts).environmentObject(recorder)
                .environmentObject(hotKeys).environmentObject(login).environmentObject(access)
            snapshot(view, size: NSSize(width: SettingsPane.width, height: pane.height), name: "pane-\(pane.title.lowercased())\(dark ? "-dark" : "").png", dark: dark)
        }
    }
    recorder.stop()
    snapshot(HUDView(columns: 5, displayName: "PHL 499P9").background(Color(white: 0.16)), size: NSSize(width: 320, height: 148), name: "hud.png", dark: true)

    // Every picture at 1×, enlarged without smoothing to see the pixels.
    var pictures: [NSImage] = (2...6).map { Glyphs.statusIcon(columns: $0) }
    pictures += Action.all.map { Glyphs.picture(for: $0, columns: 5) }
    let zoom = 5, perRow = 9, cellWidth = 27, cellHeight = 19
    let rows = (pictures.count + perRow - 1) / perRow
    let small = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: perRow * cellWidth, pixelsHigh: rows * cellHeight, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: small)
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: small.pixelsWide, height: small.pixelsHigh).fill()
    for (index, picture) in pictures.enumerated() {
        let x = (index % perRow) * cellWidth + 1
        let y = (rows - 1 - index / perRow) * cellHeight + 2
        picture.draw(in: NSRect(x: CGFloat(x), y: CGFloat(y), width: picture.size.width, height: picture.size.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    let big = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: small.pixelsWide * zoom, pixelsHigh: small.pixelsHigh * zoom, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: big)!
    context.imageInterpolation = .none
    NSGraphicsContext.current = context
    small.draw(in: NSRect(x: 0, y: 0, width: big.pixelsWide, height: big.pixelsHigh), from: .zero, operation: .copy, fraction: 1, respectFlipped: false, hints: [.interpolation: NSImageInterpolation.none.rawValue])
    NSGraphicsContext.restoreGraphicsState()
    write(big, "glyphs.png")
    exit(0)
}

var keep: [Any] = []

/// The real settings window, never shown: transparent, and brought up without activating.
func settingsWindowShots() {
    let settings = AppSettings(defaults: defaults)
    let shortcuts = ShortcutStore(defaults: defaults)
    let recorder = Recorder(shortcuts: shortcuts)
    let controller = SettingsWindow(settings: settings, shortcuts: shortcuts, recorder: recorder, hotKeys: center, login: LoginItem(), access: AccessibilityStatus())
    keep.append(controller)
    guard let window = NSApp.windows.first(where: { $0.contentViewController is NSTabViewController }),
          let tabs = window.contentViewController as? NSTabViewController else { print("no settings window"); exit(2) }
    window.alphaValue = 0
    window.ignoresMouseEvents = true
    window.orderFrontRegardless()
    var index = 0
    func next() {
        guard index < tabs.tabViewItems.count else { exit(0) }
        tabs.selectedTabViewItemIndex = index
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let frameView = window.contentView!.superview!
            let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds)!
            frameView.cacheDisplay(in: frameView.bounds, to: rep)
            write(rep, "window-\(index).png")
            print("  title: \(window.title) | frame: \(window.frame.size) | content: \(window.contentView!.frame.size) | toolbar items: \(window.toolbar?.items.map(\.label) ?? [])")
            index += 1
            next()
        }
    }
    next()
}

final class Harness: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        switch mode {
        case "move": moveTests()
        case "hotkey": hotKeyTest()
        case "menu": dumpMenu()
        case "render": render()
        case "settings": settingsWindowShots()
        case "mcp": mcpTests()
        case "front":
            // Read only: what the shortcuts would act on right now.
            let window = AXWindow.focused()
            let manager = WindowManager(settings: AppSettings(defaults: defaults))
            print("app in front:", NSWorkspace.shared.frontmostApplication?.localizedName ?? "-")
            print("focused window:", window?.frame.map { "\($0)" } ?? "none", "| full screen:", window?.isFullScreen ?? false)
            print("lands on:", manager.destination(for: window?.frame)?.name ?? "-")
            exit(0)
        default: print("usage: harness move <target> | hotkey | front | menu | render <folder> [--customized] | settings <folder> | mcp <target> <fractions-mcp>"); exit(64)
        }
    }
}

let harness = Harness()
NSApplication.shared.delegate = harness
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
