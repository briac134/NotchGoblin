import AppKit
import GoblinCore

@MainActor
final class KoboldModel: NSObject {
    var records: [StashedFileRecord] = []
}

@MainActor
protocol KoboldDropDelegate: AnyObject {
    func acceptDrop(_ info: NSDraggingInfo) -> Bool
}

/// A transparent, code-drawn kobold peeking around the notch's right vertical edge.
@MainActor
final class KoboldPeekView: NSView {
    weak var delegate: KoboldDropDelegate?
    private(set) var draggingFile = false
    private var hasPhysicalNotch = false
    private var peek: CGFloat = 0
    private var pull: CGFloat = 0
    private var edgeX: CGFloat = 324
    private var animationTimer: Timer?
    private var message: String?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setNotchEdge(_ x: CGFloat, physicalNotch: Bool) {
        hasPhysicalNotch = physicalNotch
        edgeX = min(max(110, x), bounds.maxX - 175)
        needsDisplay = true
    }

    /// Keep mouse events and drops tightly bounded to the drawing; everything else passes through.
    func acceptsPoint(_ point: NSPoint) -> Bool {
        let y = bounds.maxY - 38
        let shape = NSRect(x: edgeX - 40, y: y - 134, width: 188, height: 140)
        return shape.contains(point)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        acceptsPoint(point) ? self : nil
    }

    func setDraggingFile(_ dragging: Bool) {
        guard draggingFile != dragging else { return }
        draggingFile = dragging
        if dragging { animatePeek(to: 1) }
    }

    func hideAfterDrop() { animatePeek(to: 0) }

    func setMessage(_ message: String?) {
        self.message = message
        needsDisplay = true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard hasFileURLs(sender.draggingPasteboard) else { return [] }
        return acceptedOperation(from: sender.draggingSourceOperationMask)
    }

    private func acceptedOperation(from mask: NSDragOperation) -> NSDragOperation {
        // Finder commonly offers only .move for local files. Trash is still performed
        // explicitly by the delegate; AppKit does not perform a second file operation.
        if mask.contains(.move) { return .move }
        if mask.contains(.copy) { return .copy }
        if mask.contains(.generic) { return .generic }
        return []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { draggingEntered(sender) }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        hasFileURLs(sender.draggingPasteboard) && acceptedOperation(from: sender.draggingSourceOperationMask) != []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let accepted = delegate?.acceptDrop(sender) ?? false
        if accepted { animatePull() }
        return accepted
    }

    private func hasFileURLs(_ pasteboard: NSPasteboard) -> Bool {
        pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])?.isEmpty == false
    }

    private func animatePeek(to target: CGFloat) {
        animationTimer?.invalidate()
        let start = peek
        animate(duration: 0.24) { [weak self] t in
            guard let self else { return }
            self.peek = start + (target - start) * CGFloat(1 - pow(1 - t, 3))
        }
    }

    private func animatePull() {
        animationTimer?.invalidate()
        let started = Date.timeIntervalSinceReferenceDate
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                let t = min(1, (Date.timeIntervalSinceReferenceDate - started) / 0.42)
                self.pull = CGFloat(1 - pow(1 - t, 3))
                self.needsDisplay = true
                if t >= 1 {
                    self.pull = 0
                    self.peek = 0
                    timer.invalidate()
                    self.animationTimer = nil
                    self.needsDisplay = true
                }
            }
        }
        animationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func animate(duration: TimeInterval, update: @escaping (Double) -> Void) {
        let started = Date.timeIntervalSinceReferenceDate
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { timer.invalidate(); return }
                let t = min(1, (Date.timeIntervalSinceReferenceDate - started) / duration)
                update(t)
                self.needsDisplay = true
                if t >= 1 { timer.invalidate(); self.animationTimer = nil }
            }
        }
        animationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let edgeY = bounds.maxY - 38
        if let message, !message.isEmpty {
            let bubbleRect = NSRect(x: edgeX - 210, y: bounds.maxY - 32, width: 196, height: 25)
            let bubble = NSBezierPath(roundedRect: bubbleRect, xRadius: 9, yRadius: 9)
            NSColor(calibratedWhite: 1, alpha: 0.94).setFill(); bubble.fill()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
                .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1)
            ]
            let text = (message as NSString)
            let measured = text.size(withAttributes: attributes)
            text.draw(at: NSPoint(x: bubbleRect.midX - measured.width / 2, y: bubbleRect.midY - measured.height / 2), withAttributes: attributes)
        }
        let notchRight = edgeX
        if !hasPhysicalNotch {
            let fallbackNotch = NSBezierPath(roundedRect: NSRect(x: notchRight - 108, y: bounds.maxY - 38, width: 108, height: 42), xRadius: 12, yRadius: 12)
            NSColor(calibratedWhite: 0.025, alpha: 1).setFill()
            fallbackNotch.fill()
        }

        // Face slides out from just behind the vertical notch edge.
        let slide = (1 - peek) * 42
        let retreat = pull * 48
        let x = notchRight + 16 + slide + retreat
        let y = edgeY - 61 - pull * 22
        let skin = NSColor(calibratedRed: 0.67, green: 0.73, blue: 0.42, alpha: 1)
        let hood = NSColor(calibratedRed: 0.17, green: 0.34, blue: 0.23, alpha: 1)
        let dark = NSColor(calibratedRed: 0.08, green: 0.12, blue: 0.09, alpha: 1)

        // Hood, pointed ears, face, alert eyes, and a small friendly grin.
        NSBezierPath(ovalIn: NSRect(x: x - 37, y: y - 38, width: 78, height: 78)).alsoFill(hood)
        for side in [CGFloat(-1), CGFloat(1)] {
            let ear = NSBezierPath()
            ear.move(to: NSPoint(x: x + side * 22, y: y + 18))
            ear.line(to: NSPoint(x: x + side * 47, y: y + 46))
            ear.curve(to: NSPoint(x: x + side * 10, y: y + 33), controlPoint1: NSPoint(x: x + side * 36, y: y + 43), controlPoint2: NSPoint(x: x + side * 18, y: y + 38))
            ear.close(); ear.alsoFill(hood)
        }
        NSBezierPath(ovalIn: NSRect(x: x - 28, y: y - 31, width: 59, height: 62)).alsoFill(skin)
        for side in [CGFloat(-1), CGFloat(1)] {
            NSBezierPath(ovalIn: NSRect(x: x + side * 12 - 4, y: y + 1, width: 8, height: 11)).alsoFill(dark)
            NSBezierPath(ovalIn: NSRect(x: x + side * 12 - 2, y: y + 7, width: 2.5, height: 2.5)).alsoFill(.white)
        }
        let smile = NSBezierPath(); smile.lineWidth = 2
        smile.move(to: NSPoint(x: x - 8, y: y - 16))
        smile.curve(to: NSPoint(x: x + 8, y: y - 16), controlPoint1: NSPoint(x: x - 2, y: y - 22), controlPoint2: NSPoint(x: x + 4, y: y - 22))
        dark.setStroke(); smile.stroke()

        // A little paper icon is pulled inward with the kobold after a successful drop.
        if pull > 0.02 {
            let fileRect = NSRect(x: notchRight + 9 + pull * 28, y: edgeY - 29 - pull * 24, width: 18, height: 23)
            NSBezierPath(roundedRect: fileRect, xRadius: 2, yRadius: 2).alsoFill(NSColor(calibratedWhite: 0.97, alpha: min(1, pull * 2)))
            let lines = NSBezierPath(); lines.lineWidth = 1
            lines.move(to: NSPoint(x: fileRect.minX + 4, y: fileRect.minY + 15)); lines.line(to: NSPoint(x: fileRect.maxX - 4, y: fileRect.minY + 15))
            lines.move(to: NSPoint(x: fileRect.minX + 4, y: fileRect.minY + 10)); lines.line(to: NSPoint(x: fileRect.maxX - 4, y: fileRect.minY + 10))
            dark.setStroke(); lines.stroke()
        }

        // A pair of hands grip the exposed screen-facing edge of the notch.
        for level in [CGFloat(0), CGFloat(1)] {
            let hy = edgeY - 30 - level * 34 - pull * 18
            let hx = notchRight + 2 + pull * 14
            let palm = NSBezierPath(ovalIn: NSRect(x: hx - 5, y: hy - 7, width: 18, height: 14))
            palm.alsoFill(skin); hood.setStroke(); palm.lineWidth = 1.2; palm.stroke()
            // Fingers curl back toward the notch edge; palm stays on the visible side.
            for finger in 0..<3 {
                let fy = hy - 4 + CGFloat(finger) * 4
                let path = NSBezierPath(); path.lineWidth = 3.2; path.lineCapStyle = .round
                path.move(to: NSPoint(x: hx + 2, y: fy))
                path.curve(to: NSPoint(x: notchRight - 5 + pull * 14, y: fy - 2),
                           controlPoint1: NSPoint(x: notchRight + 15 + pull * 14, y: fy + 2),
                           controlPoint2: NSPoint(x: notchRight + 7 + pull * 14, y: fy - 4))
                skin.setStroke(); path.stroke()
            }
        }
    }

    deinit { animationTimer?.invalidate() }
}

private extension NSBezierPath {
    func alsoFill(_ color: NSColor) { color.setFill(); fill() }
}
