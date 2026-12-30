import AppKit
import SwiftUI
import GoblinCore

@MainActor
final class GoblinModel: ObservableObject {
    @Published var awake = true
    @Published var chewing = false
    @Published var dragHover = false
    @Published var bubble: String?
    @Published var records: [EatenRecord] = []
}

@MainActor
protocol GoblinDropDelegate: AnyObject {
    func acceptDrop(_ info: NSDraggingInfo) -> Bool
}

@MainActor
final class GoblinDropView: NSView {
    weak var delegate: GoblinDropDelegate?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard acceptsPoint(point) else { return nil }
        return self
    }

    func acceptsPoint(_ point: NSPoint) -> Bool {
        // Coordinates in this view: the goblin occupies its lower central area.
        let body = NSRect(x: bounds.midX - 76, y: 4, width: 152, height: 112)
        let bubble = NSRect(x: bounds.midX - 100, y: bounds.maxY - 44, width: 200, height: 42)
        return body.insetBy(dx: -9, dy: -8).contains(point) || bubble.contains(point)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let mask = sender.draggingSourceOperationMask
        guard let objects = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]), !objects.isEmpty else { return [] }
        if mask.contains(.move) { return .move }
        if mask.contains(.copy) { return .copy }
        if mask.contains(.generic) { return .generic }
        if mask.contains(.delete) { return .delete }
        return []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation { draggingEntered(sender) }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { delegate?.acceptDrop(sender) ?? false }
}


@MainActor
struct GoblinRootView: View {
    @ObservedObject var model: GoblinModel
    @ObservedObject private var animation = GoblinAnimationState.shared
    private var pupilOffset: CGSize {
        get { animation.pupilOffset }
        nonmutating set { animation.pupilOffset = newValue }
    }
    private var blink: Bool {
        get { animation.blink }
        nonmutating set { animation.blink = newValue }
    }
    private var blinkTimer: Timer? {
        get { animation.blinkTimer }
        nonmutating set { animation.blinkTimer = newValue }
    }
    private var activityTimer: Timer? {
        get { animation.activityTimer }
        nonmutating set { animation.activityTimer = newValue }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            if let bubble = model.bubble {
                Text(bubble)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(red: 0.15, green: 0.13, blue: 0.16))
                    .padding(.horizontal, 11).padding(.vertical, 8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 13))
                    .overlay(alignment: .bottom) {
                        Triangle().fill(.regularMaterial).frame(width: 12, height: 7).offset(y: 5)
                    }
                    .frame(maxWidth: 198)
                    .offset(y: 2)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .zIndex(3)
            }
            GoblinFigure(pupilOffset: pupilOffset, blink: blink, asleep: !model.awake, chewing: model.chewing, hover: model.dragHover)
                .frame(width: 178, height: 127)
                .offset(y: 26)
                .zIndex(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { scheduleBlink() }
        .onDisappear { blinkTimer?.invalidate(); activityTimer?.invalidate() }
        .onChange(of: model.awake) { _, awake in
            if awake { scheduleBlink() } else { blinkTimer?.invalidate(); blink = false }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.7), value: model.awake)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: model.chewing)
        .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.6), value: model.dragHover)
        .onReceive(Timer.publish(every: 0.09, on: .main, in: .common).autoconnect()) { _ in updatePupils() }
    }

    private func updatePupils() {
        guard model.awake else { return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) else { return }
        let dx = (mouse.x - screen.frame.midX) / screen.frame.width
        let dy = (mouse.y - screen.frame.maxY) / screen.frame.height
        pupilOffset = CGSize(width: max(-3.8, min(3.8, dx * 20)), height: max(-2.6, min(2.6, -dy * 15)))
    }

    private func scheduleBlink() {
        blinkTimer?.invalidate()
        guard model.awake else { return }
        let delay = Double.random(in: 2.3...6.8)
        blinkTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            MainActor.assumeIsolated {
                withAnimation(.easeInOut(duration: 0.1)) { blink = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                    MainActor.assumeIsolated {
                        blink = false
                        scheduleBlink()
                    }
                }
            }
        }
    }
}

private struct GoblinFigure: View {
    var pupilOffset: CGSize
    var blink: Bool
    var asleep: Bool
    var chewing: Bool
    var hover: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                // Hood and ears peek from below the screen's top edge.
                Ellipse().fill(Color(red: 0.18, green: 0.34, blue: 0.24))
                    .frame(width: w * (hover ? 0.82 : 0.77), height: h * (hover ? 1.02 : 0.95)).offset(y: h * 0.05)
                Ear().fill(Color(red: 0.22, green: 0.42, blue: 0.29))
                    .frame(width: 43, height: 64).rotationEffect(.degrees(-28)).offset(x: -61, y: 7)
                Ear().fill(Color(red: 0.22, green: 0.42, blue: 0.29))
                    .frame(width: 43, height: 64).rotationEffect(.degrees(28)).offset(x: 61, y: 7).scaleEffect(x: -1)
                Ellipse().fill(Color(red: 0.73, green: 0.76, blue: 0.47))
                    .frame(width: w * 0.64, height: h * 0.73).offset(y: h * 0.14)
                HStack(spacing: 31) {
                    eye
                    eye
                }
                .offset(y: -6)
                mouth
                    .offset(y: 34)
                if asleep {
                    Text("Zzz").font(.system(size: 17, weight: .black, design: .rounded)).foregroundStyle(.white)
                        .rotationEffect(.degrees(13)).offset(x: 70, y: -39)
                        .transition(.opacity)
                }
                if chewing {
                    Circle().fill(Color(red: 0.24, green: 0.08, blue: 0.08)).frame(width: 24, height: 19)
                        .offset(y: 39).transition(.scale)
                }
            }
            .frame(width: w, height: h)
            .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
        }
    }

    private var eye: some View {
        ZStack {
            Ellipse().fill(Color.white).frame(width: 28, height: blink ? 3 : 23)
            if !blink {
                Circle().fill(Color(red: 0.11, green: 0.12, blue: 0.10)).frame(width: 10, height: 12).offset(pupilOffset)
                Circle().fill(Color.white.opacity(0.85)).frame(width: 3, height: 3).offset(x: pupilOffset.width - 2, y: pupilOffset.height - 3)
            }
        }
        .overlay(Ellipse().stroke(Color(red: 0.10, green: 0.22, blue: 0.15), lineWidth: 2).frame(width: 29, height: blink ? 3 : 24))
    }

    private var mouth: some View {
        ZStack {
            Ellipse().fill(Color(red: 0.20, green: 0.08, blue: 0.07)).frame(width: chewing ? 31 : 22, height: chewing ? 23 : 7)
            if chewing { RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 17, height: 4).offset(y: -6) }
        }
    }
}

private struct Ear: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.maxX * 0.97, y: rect.height * 0.52))
            p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.height * 0.78))
            p.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: CGPoint(x: rect.width * 0.05, y: rect.height * 0.42))
        }
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.closeSubpath()
        }
    }
}
