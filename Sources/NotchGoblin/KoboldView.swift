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

/// Pixel-art kobold hangs from the horizontal lower lip of the notch while a file is dragged.
@MainActor
final class KoboldPeekView: NSView {
    weak var delegate: KoboldDropDelegate?
    private(set) var draggingFile = false
    private var hasPhysicalNotch = false
    private var edgeY: CGFloat = 148
    private var centerX: CGFloat = 270
    private var peek: CGFloat = 0
    private var pull: CGFloat = 0
    private var animationTimer: Timer?
    private var message: String?
    private var isGrabbing = false
    private var isReaching = false
    private var isLooking = false
    private var lastDragPoint: NSPoint = .zero
    private let spriteSize = NSSize(width: 144, height: 128)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setNotch(centerX: CGFloat, safeTop: CGFloat, physicalNotch: Bool) {
        hasPhysicalNotch = physicalNotch
        self.centerX = min(max(spriteSize.width / 2 + 4, centerX), bounds.maxX - spriteSize.width / 2 - 4)
        // safeAreaInsets.top is the physical notch's lower boundary; the art is placed entirely below it.
        edgeY = bounds.maxY - (physicalNotch ? safeTop : 42)
        needsDisplay = true
    }

    private var spriteRect: NSRect {
        NSRect(x: centerX - spriteSize.width / 2,
               y: edgeY - spriteSize.height,
               width: spriteSize.width, height: spriteSize.height)
    }

    /// Target spans the sprite's maximum reveal, including the hands at the notch lip.
    /// Elsewhere the transparent panel remains click-through.
    func acceptsPoint(_ point: NSPoint) -> Bool {
        NSRect(x: spriteRect.minX - 10, y: edgeY - spriteSize.height - 10,
               width: spriteRect.width + 20, height: spriteSize.height + 20).contains(point)
    }

    func refreshPose(at screenPoint: NSPoint) {
        guard let window else { return }
        let windowPoint = window.convertPoint(fromScreen: screenPoint)
        lastDragPoint = convert(windowPoint, from: nil)
        needsDisplay = true
    }

    override func hitTest(_ point: NSPoint) -> NSView? { acceptsPoint(point) ? self : nil }

    func setDraggingFile(_ dragging: Bool) {
        guard draggingFile != dragging else { return }
        draggingFile = dragging
        if dragging { animatePeek(to: 1) }
        else { isGrabbing = false; isReaching = false; isLooking = false }
    }

    func hideAfterDrop() { animatePeek(to: 0) }

    func setMessage(_ message: String?) {
        self.message = message
        needsDisplay = true
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        lastDragPoint = convert(sender.draggingLocation, from: nil)
        isReaching = true; isGrabbing = false; isLooking = false
        guard hasFileURLs(sender.draggingPasteboard) else { return [] }
        needsDisplay = true
        return acceptedOperation(from: sender.draggingSourceOperationMask)
    }

    private func acceptedOperation(from mask: NSDragOperation) -> NSDragOperation {
        if mask.contains(.move) { return .move }
        if mask.contains(.copy) { return .copy }
        if mask.contains(.generic) { return .generic }
        return []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        lastDragPoint = convert(sender.draggingLocation, from: nil)
        needsDisplay = true
        return draggingEntered(sender)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) { needsDisplay = true }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        hasFileURLs(sender.draggingPasteboard) && acceptedOperation(from: sender.draggingSourceOperationMask) != []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let accepted = delegate?.acceptDrop(sender) ?? false
        if accepted { isGrabbing = true; isReaching = false; animatePull() }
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
                let t = min(1, (Date.timeIntervalSinceReferenceDate - started) / 0.48)
                self.pull = CGFloat(t)
                self.peek = CGFloat(1 - t * 0.45)
                self.needsDisplay = true
                if t >= 1 {
                    self.pull = 0; self.peek = 0
                    timer.invalidate(); self.animationTimer = nil; self.needsDisplay = true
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
                update(t); self.needsDisplay = true
                if t >= 1 { timer.invalidate(); self.animationTimer = nil }
            }
        }
        animationTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func drawFallbackNotch() {
        let notch = NSBezierPath(roundedRect: NSRect(x: centerX - 74, y: bounds.maxY - 42, width: 148, height: 42), xRadius: 13, yRadius: 13)
        NSColor(calibratedWhite: 0.025, alpha: 1).setFill(); notch.fill()
    }

    private func drawSprite(named name: String, in rect: NSRect, alpha: CGFloat = 1) {
        // SwiftPM's generated Bundle.module accessor may point outside a hand-assembled .app.
        // Prefer the explicitly copied resource bundle inside Contents/Resources, then fall back.
        let bundleURL = Bundle.main.resourceURL?.appendingPathComponent("NotchGoblin_NotchGoblin.bundle")
        let resourceBundle = bundleURL.flatMap { Bundle(url: $0) } ?? Bundle.module
        guard let imageURL = resourceBundle.url(forResource: name, withExtension: "png"),
              let image = NSImage(contentsOf: imageURL) else { return }
        NSGraphicsContext.current?.imageInterpolation = .none
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: false, hints: [.interpolation: NSImageInterpolation.none])
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if !hasPhysicalNotch { drawFallbackNotch() }
        guard draggingFile || peek > 0 || pull > 0 else { return }

        let mousePoint: NSPoint
        if let window { mousePoint = convert(window.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil) }
        else { mousePoint = lastDragPoint }
        let close = acceptsPoint(mousePoint)
        let blink = Int(Date.timeIntervalSinceReferenceDate * 2.5) % 17 == 0
        isLooking = draggingFile && mousePoint.x < centerX
        let state: String
        if isGrabbing || pull > 0.03 { state = "kobold-grabbing" }
        else if isReaching || close { state = "kobold-reaching" }
        else if blink { state = "kobold-blink" }
        else if isLooking { state = "kobold-looking" }
        else { state = "kobold-idle" }

        var rect = spriteRect
        rect.origin.y = edgeY - spriteSize.height * peek + pull * 28
        // The source alpha is preserved; nearest-neighbor interpolation keeps pixel edges crisp.
        drawSprite(named: state, in: rect)
        if pull > 0.03 {
            let fileAlpha = min(1, pull * 2)
            let fileRect = NSRect(x: centerX - 12, y: edgeY - 25 + pull * 14, width: 24, height: 31)
            NSColor(calibratedWhite: 0.96, alpha: fileAlpha).setFill()
            NSBezierPath(roundedRect: fileRect, xRadius: 2, yRadius: 2).fill()
            NSColor(calibratedRed: 0.34, green: 0.42, blue: 0.33, alpha: fileAlpha).setStroke()
            let line = NSBezierPath(); line.lineWidth = 1.2
            line.move(to: NSPoint(x: fileRect.minX + 5, y: fileRect.minY + 20)); line.line(to: NSPoint(x: fileRect.maxX - 5, y: fileRect.minY + 20))
            line.move(to: NSPoint(x: fileRect.minX + 5, y: fileRect.minY + 14)); line.line(to: NSPoint(x: fileRect.maxX - 5, y: fileRect.minY + 14)); line.stroke()
        }
        if let message, !message.isEmpty {
            let bubbleRect = NSRect(x: centerX - 104, y: bounds.maxY - 30, width: 208, height: 24)
            NSColor(calibratedWhite: 1, alpha: 0.95).setFill()
            NSBezierPath(roundedRect: bubbleRect, xRadius: 8, yRadius: 8).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1)]
            let text = message as NSString; let size = text.size(withAttributes: attrs)
            text.draw(at: NSPoint(x: bubbleRect.midX - size.width / 2, y: bubbleRect.midY - size.height / 2), withAttributes: attrs)
        }
    }

    deinit { animationTimer?.invalidate() }
}
