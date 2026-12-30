import AppKit

@MainActor
final class GoblinPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }

    func acceptsPoint(_ panelPoint: NSPoint) -> Bool {
        // Approximate the goblin's painted body plus speech-bubble area; all other pixels pass through.
        let body = NSRect(x: frame.width / 2 - 88, y: 5, width: 176, height: 132)
        let bubble = NSRect(x: frame.width / 2 - 102, y: frame.height - 42, width: 204, height: 40)
        return body.contains(panelPoint) || bubble.contains(panelPoint)
    }
}
