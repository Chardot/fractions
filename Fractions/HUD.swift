import AppKit
import SwiftUI

/// A brief panel in the middle of a display saying how many columns it has now. The number
/// of columns is otherwise invisible, and it decides what the column shortcuts do.
final class HUD {
    private static let size = NSSize(width: 320, height: 148)
    private var panel: NSPanel?
    private var dismissal: DispatchWorkItem?

    func show(columns: Int, on display: Display) {
        let panel = self.panel ?? makePanel()
        self.panel = panel

        let content = NSHostingView(rootView: HUDView(columns: columns, displayName: display.name))
        content.frame = NSRect(origin: .zero, size: Self.size)
        content.autoresizingMask = [.width, .height]
        panel.contentView?.subviews.forEach { $0.removeFromSuperview() }
        panel.contentView?.addSubview(content)

        let area = display.screenArea
        panel.setFrame(
            NSRect(
                x: (area.midX - Self.size.width / 2).rounded(),
                y: (area.midY - Self.size.height / 2).rounded(),
                width: Self.size.width, height: Self.size.height),
            display: true)
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        dismissal?.cancel()
        let dismissal = DispatchWorkItem { [weak panel] in
            guard let panel else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                panel.animator().alphaValue = 0
            }, completionHandler: {
                // Shown again in the meantime: leave it.
                if panel.alphaValue == 0 { panel.orderOut(nil) }
            })
        }
        self.dismissal = dismissal
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1, execute: dismissal)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.appearance = NSAppearance(named: .vibrantDark)

        let background = NSVisualEffectView(frame: NSRect(origin: .zero, size: Self.size))
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.maskImage = Self.roundedMask(radius: 22)
        panel.contentView = background
        return panel
    }

    /// A stretchable rounded rectangle, the way a visual effect view wants its corners cut.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { bounds in
            NSColor.black.set()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

struct HUDView: View {
    let columns: Int
    let displayName: String

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(1...columns, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(.white.opacity(0.16))
                        .overlay {
                            Text("\(index)")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                }
            }
            .frame(height: 62)
            VStack(spacing: 2) {
                Text("\(columns) Columns")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                Text(displayName)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
