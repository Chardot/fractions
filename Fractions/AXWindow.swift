import AppKit
import ApplicationServices

/// Another app's window, reached through the accessibility API.
struct AXWindow {
    let element: AXUIElement
    let application: AXUIElement

    /// The window the user is working in: the focused one of the app in front.
    /// `timeout` is how long to wait for an app that isn't answering.
    static func focused(timeout: Float = 1) -> AXWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        return focused(in: app.processIdentifier, timeout: timeout)
    }

    static func focused(in pid: pid_t, timeout: Float = 1) -> AXWindow? {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, timeout)
        for attribute in [kAXFocusedWindowAttribute, kAXMainWindowAttribute] {
            if let element = application.element(attribute) {
                return AXWindow(element: element, application: application)
            }
        }
        return nil
    }

    /// Every window of an app, front to back.
    static func all(in pid: pid_t) -> [AXWindow] {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 1)
        guard let windows = application.value(kAXWindowsAttribute) as? [AXUIElement] else { return [] }
        return windows.map { AXWindow(element: $0, application: application) }
    }

    /// Where the window is, in top-left-origin coordinates.
    var frame: CGRect? {
        guard let origin = element.point(kAXPositionAttribute),
              let size = element.size(kAXSizeAttribute) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    var isFullScreen: Bool {
        element.bool("AXFullScreen") ?? false
    }

    /// Moves and resizes the window to `target`, and returns where it ended up. A window
    /// that can't get that small or isn't resizable is kept inside `area` instead.
    /// `changingDisplay` says the window is on another display than the one `target` is on.
    @discardableResult
    func setFrame(_ target: CGRect, keepingInside area: CGRect, changingDisplay: Bool = false) -> CGRect? {
        // Apps that turn this on for assistive software (Chrome and Firefox do, once a tool
        // like this has asked them for it) animate every change of frame, which makes a move
        // followed by a resize land in the wrong place. Off while we work, then back.
        let enhanced = "AXEnhancedUserInterface"
        let wasEnhanced = application.bool(enhanced) ?? false
        if wasEnhanced { application.set(enhanced, kCFBooleanFalse) }
        defer { if wasEnhanced { application.set(enhanced, kCFBooleanTrue) } }

        // Size, position, size: the first resize is limited by the display the window is
        // still on, and the move may be limited by the size it had; the second resize
        // settles it once it's where it's going.
        setSize(target.size)
        setOrigin(target.origin)
        setSize(target.size)

        // An app goes on limiting a window to the display it was on for a moment after the
        // window has left it (measured: under 10 ms), so a window that should now be wider
        // or taller than that display allowed comes out cut short. Ask again until it takes.
        if changingDisplay {
            for milliseconds in [10, 20, 40, 80] as [UInt32] {
                guard let size = frame?.size, size != target.size else { break }
                usleep(milliseconds * 1000)
                setSize(target.size)
            }
        }

        guard let result = frame else { return nil }
        let kept = Geometry.kept(result, inside: area)
        if kept.origin != result.origin {
            setOrigin(kept.origin)
            return frame
        }
        return result
    }

    private func setOrigin(_ origin: CGPoint) {
        var origin = origin
        if let value = AXValueCreate(.cgPoint, &origin) {
            element.set(kAXPositionAttribute, value)
        }
    }

    private func setSize(_ size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) {
            element.set(kAXSizeAttribute, value)
        }
    }
}

private extension AXUIElement {
    func value(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func element(_ attribute: String) -> AXUIElement? {
        guard let value = value(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    func bool(_ attribute: String) -> Bool? {
        value(attribute) as? Bool
    }

    func point(_ attribute: String) -> CGPoint? {
        guard let value = value(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    func size(_ attribute: String) -> CGSize? {
        guard let value = value(attribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }

    @discardableResult
    func set(_ attribute: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(self, attribute as CFString, value) == .success
    }
}
