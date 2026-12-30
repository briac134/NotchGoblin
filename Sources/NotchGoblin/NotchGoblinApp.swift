import AppKit
import SwiftUI
import GoblinCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: GoblinPanel!
    private var model = GoblinModel()
    private var monitors: [Any] = []
    private var pollTimer: Timer?
    private var lastActivity = Date()
    private var lastMouse = NSEvent.mouseLocation
    private var dragStartChangeCount = -1
    private var isFileDrag = false
    private var selectedScreen: NSScreen?
    private var screenObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        makeStatusItem()
        makePanel()
        installMonitors()
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.positionPanel() }
        }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.18, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollCursor() }
        }
        positionPanel()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func makeStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "👺"
            button.toolTip = "Notch Goblin"
            button.target = self
            button.action = #selector(showMenu(_:))
        }
    }

    @objc private func showMenu(_ sender: Any?) {
        let menu = NSMenu()
        let title = model.records.last.map { "Regurgitate \($0.filename)" } ?? "Regurgitate"
        let restore = NSMenuItem(title: title, action: #selector(regurgitate(_:)), keyEquivalent: "")
        restore.target = self
        restore.isEnabled = !model.records.isEmpty
        menu.addItem(restore)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Notch Goblin", action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func quit(_ sender: Any?) { NSApp.terminate(nil) }

    @objc private func regurgitate(_ sender: Any?) {
        guard let record = model.records.last else { return }
        do {
            let parent = record.originalURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            var destination = RestoreName.availableURL(original: record.originalURL) { FileManager.default.fileExists(atPath: $0.path) }
            var attempts = 0
            while true {
                do {
                    try FileManager.default.moveItem(at: record.trashedURL, to: destination)
                    model.records.removeLast()
                    model.bubble = "Back where it belongs. Mostly."
                    break
                } catch {
                    if FileManager.default.fileExists(atPath: destination.path), attempts < 100 {
                        destination = RestoreName.availableURL(original: record.originalURL) { FileManager.default.fileExists(atPath: $0.path) }
                        attempts += 1
                        continue
                    }
                    throw error
                }
            }
        } catch {
            model.bubble = "Couldn't restore \(record.filename): \(error.localizedDescription)"
        }
    }

    private func makePanel() {
        panel = GoblinPanel(contentRect: NSRect(x: 0, y: 0, width: 210, height: 154), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        let root = GoblinRootView(model: model)
        let host = NSHostingView(rootView: root)
        host.frame = panel.contentView?.bounds ?? .zero
        host.autoresizingMask = [.width, .height]
        let drop = GoblinDropView(frame: host.bounds)
        drop.autoresizingMask = [.width, .height]
        drop.delegate = self
        drop.addSubview(host)
        host.frame = drop.bounds
        drop.wantsLayer = true
        drop.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = drop
        panel.orderFrontRegardless()
    }

    private func positionPanel() {
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens
        let mouseScreen = screens.first(where: { $0.frame.contains(mouse) })
        let screen = screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? mouseScreen ?? NSScreen.main ?? screens.first
        guard let screen else { return }
        selectedScreen = screen
        let frame = panel.frame
        let left = screen.auxiliaryTopLeftArea
        let right = screen.auxiliaryTopRightArea
        let notchCenter: CGFloat
        if screen.safeAreaInsets.top > 0, let left, let right, right.minX > left.maxX {
            notchCenter = (left.maxX + right.minX) / 2
        } else {
            notchCenter = screen.frame.midX
        }
        panel.setFrameOrigin(NSPoint(x: notchCenter - frame.width / 2, y: screen.frame.maxY - frame.height))
        panel.orderFrontRegardless()
    }

    private func installMonitors() {
        let relevant: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .mouseMoved]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: relevant, handler: { [weak self] event in
            DispatchQueue.main.async { self?.handleGlobalEvent(event) }
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: relevant, handler: { [weak self] event in
            self?.handleGlobalEvent(event)
            return event
        }) { monitors.append(monitor) }
    }

    private func handleGlobalEvent(_ event: NSEvent) {
        let point = NSEvent.mouseLocation
        if event.type == .leftMouseDown { dragStartChangeCount = NSPasteboard(name: .drag).changeCount; isFileDrag = false }
        if event.type == .leftMouseDragged {
            let board = NSPasteboard(name: .drag)
            if board.changeCount != dragStartChangeCount, !fileURLs(from: board).isEmpty { isFileDrag = true }
            if isFileDrag { lastActivity = Date(); model.awake = true }
        } else if event.type == .mouseMoved || event.type == .leftMouseDown || event.type == .rightMouseDown {
            lastActivity = Date()
            model.awake = true
        }
        updateMouseReception(at: point)
        if event.type == .leftMouseUp || event.type == .rightMouseUp {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self else { return }
                self.isFileDrag = false
                self.updateMouseReception(at: NSEvent.mouseLocation)
            }
        }
    }

    private func pollCursor() {
        let point = NSEvent.mouseLocation
        if hypot(point.x - lastMouse.x, point.y - lastMouse.y) > 1 {
            lastActivity = Date()
            model.awake = true
            lastMouse = point
        }
        if Date().timeIntervalSince(lastActivity) >= 120 { model.awake = false }
        let board = NSPasteboard(name: .drag)
        if board.changeCount != dragStartChangeCount, !fileURLs(from: board).isEmpty, NSEvent.pressedMouseButtons & 1 == 1 {
            isFileDrag = true
            model.awake = true
        }
        updateMouseReception(at: point)
    }

    private func updateMouseReception(at screenPoint: NSPoint) {
        let local = panel.convertPoint(fromScreen: screenPoint)
        let nearGoblin = panel.acceptsPoint(local)
        panel.ignoresMouseEvents = !nearGoblin
        model.dragHover = isFileDrag && nearGoblin
    }

    private func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    fileprivate func eat(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        lastActivity = Date(); model.awake = true
        let fs = FileManager.default
        var successCount = 0
        var refusals: [String] = []
        for url in urls {
            guard url.isFileURL else { refusals.append("Not a file URL"); continue }
            do {
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey])
                if values.isSymbolicLink == true {
                    let raw = try fs.destinationOfSymbolicLink(atPath: url.path)
                    let target = raw.hasPrefix("/") ? URL(fileURLWithPath: raw) : url.deletingLastPathComponent().appendingPathComponent(raw)
                    if (try? target.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                        refusals.append("\(url.lastPathComponent): symlink to folder"); continue
                    }
                } else if values.isDirectory == true || values.isPackage == true || url.pathExtension.lowercased() == "app" {
                    refusals.append("\(url.lastPathComponent): folders and apps aren't snacks"); continue
                }
                let category = FileCategory.classify(filename: url.lastPathComponent)
                let original = url
                DispatchQueue.global(qos: .utility).async { [weak self] in
                    var resulting: NSURL?
                    do {
                        try fs.trashItem(at: original, resultingItemURL: &resulting)
                        DispatchQueue.main.async {
                            guard let self, let trashed = resulting as URL? else { return }
                            self.model.records.append(EatenRecord(originalURL: original, trashedURL: trashed))
                            self.model.bubble = category.quips(filename: original.lastPathComponent).randomElement() ?? "Nom."
                        }
                    } catch {
                        DispatchQueue.main.async { self?.model.bubble = "Couldn't eat \(original.lastPathComponent): \(error.localizedDescription)" }
                    }
                }
                successCount += 1
            } catch { refusals.append("\(url.lastPathComponent): \(error.localizedDescription)") }
        }
        if !refusals.isEmpty { model.bubble = "Skipped: " + refusals.joined(separator: "; ") }
        else if successCount > 1 { model.bubble = "A whole buffet! Chew, chew." }
        model.chewing = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in self?.model.chewing = false }
    }

    deinit {
        monitors.forEach { NSEvent.removeMonitor($0) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        pollTimer?.invalidate()
    }
}

@MainActor
private extension AppDelegate {
    func fileURLs(fromDragging info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }
}

extension AppDelegate: GoblinDropDelegate {
    func acceptDrop(_ info: NSDraggingInfo) -> Bool {
        let urls = fileURLs(fromDragging: info)
        eat(urls)
        return !urls.isEmpty
    }
}
