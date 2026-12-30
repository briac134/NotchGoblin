import AppKit
import GoblinCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: KoboldPanel!
    private var model = KoboldModel()
    private var monitors: [Any] = []
    private var pollTimer: Timer?
    private var isFileDrag = false
    private var mouseDownPasteboardChangeCount: Int?
    private var mouseDownPoint: NSPoint?
    private var dismissAfter: Date?
    private var koboldView: KoboldPeekView?
    private var screenObserver: NSObjectProtocol?
    private var selectedScreen: NSScreen?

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
        panel.orderOut(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func makeStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "🐉"
            button.toolTip = "Notch Kobold"
            button.target = self
            button.action = #selector(showMenu(_:))
        }
    }

    @objc private func showMenu(_ sender: Any?) {
        let menu = NSMenu()
        let title = model.records.last.map { "Restore \($0.filename)" } ?? "Restore last file"
        let restore = NSMenuItem(title: title, action: #selector(restoreLastFile(_:)), keyEquivalent: "")
        restore.target = self
        restore.isEnabled = !model.records.isEmpty
        menu.addItem(restore)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Notch Kobold", action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func quit(_ sender: Any?) { NSApp.terminate(nil) }

    @objc private func restoreLastFile(_ sender: Any?) {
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
                    koboldView?.setMessage("Safely back where you left it.")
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
            koboldView?.setMessage("Couldn't restore that file.")
        }
    }

    private func makePanel() {
        panel = KoboldPanel(contentRect: NSRect(x: 0, y: 0, width: 540, height: 250), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        let kobold = KoboldPeekView(frame: panel.contentView?.bounds ?? NSRect(x: 0, y: 0, width: 540, height: 250))
        kobold.delegate = self
        panel.contentView = kobold
        koboldView = kobold
    }

    private func positionPanel(on requestedScreen: NSScreen? = nil) {
        let mouse = NSEvent.mouseLocation
        let screens = NSScreen.screens
        let mouseScreen = screens.first(where: { $0.frame.contains(mouse) })
        let screen = requestedScreen ?? mouseScreen ?? screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? screens.first
        guard let screen else { return }
        selectedScreen = screen
        let frame = panel.frame
        let left = screen.auxiliaryTopLeftArea ?? .zero
        let right = screen.auxiliaryTopRightArea ?? .zero
        let physicalNotch = screen.safeAreaInsets.top > 0 && !left.isEmpty && !right.isEmpty && right.minX > left.maxX
        let notchCenter = physicalNotch ? (left.maxX + right.minX) / 2 : screen.frame.midX
        let originX = notchCenter - frame.width / 2
        panel.setFrameOrigin(NSPoint(x: originX, y: screen.frame.maxY - frame.height))
        koboldView?.setNotch(centerX: physicalNotch ? (left.maxX + right.minX) / 2 - originX : frame.width / 2,
                             safeTop: screen.safeAreaInsets.top,
                             physicalNotch: physicalNotch)
    }

    private func installMonitors() {
        let relevant: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .rightMouseDown, .rightMouseUp, .mouseMoved]
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: relevant, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handleGlobalEvent(event) }
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: relevant, handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handleGlobalEvent(event) }
            return event
        }) { monitors.append(monitor) }
    }

    private func handleGlobalEvent(_ event: NSEvent) {
        let board = NSPasteboard(name: .drag)
        if event.type == .leftMouseDown {
            // The drag pasteboard may retain stale URLs or change on activation;
            // anchor freshness to this exact mouse-down, never to app launch.
            isFileDrag = false
            dismissAfter = nil
            mouseDownPasteboardChangeCount = board.changeCount
            mouseDownPoint = NSEvent.mouseLocation
            koboldView?.setDraggingFile(false)
            panel.ignoresMouseEvents = true
            panel.orderOut(nil)
        } else if event.type == .leftMouseUp || event.type == .rightMouseUp {
            mouseDownPasteboardChangeCount = nil
            mouseDownPoint = nil
            endFileDrag(grace: 0.62)
        }
        if event.type == .leftMouseDragged { considerStartingDrag(board: board) }
        updateMouseReception()
    }

    private func considerStartingDrag(board: NSPasteboard) {
        guard let baseline = mouseDownPasteboardChangeCount, let origin = mouseDownPoint else { return }
        let point = NSEvent.mouseLocation
        let dx = point.x - origin.x, dy = point.y - origin.y
        let distance = (dx * dx + dy * dy).squareRoot()
        let shouldShow = FileDragGate.shouldShow(
            leftButtonHeld: NSEvent.pressedMouseButtons & 1 != 0,
            pasteboardChangedSinceMouseDown: board.changeCount != baseline,
            containsFileURLs: !fileURLs(from: board).isEmpty, distance: Double(distance))
        if shouldShow { beginFileDrag() }
    }

    private func pollCursor() {
        let point = NSEvent.mouseLocation
        if isFileDrag { koboldView?.refreshPose(at: point) }
        if isFileDrag, let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }), screen != selectedScreen {
            positionPanel(on: screen)
            panel.orderFrontRegardless()
        }
        let board = NSPasteboard(name: .drag)
        let leftButtonDown = NSEvent.pressedMouseButtons & 1 != 0
        if leftButtonDown {
            considerStartingDrag(board: board)
        } else {
            if isFileDrag && dismissAfter == nil { endFileDrag(grace: 0.62) }
            if let deadline = dismissAfter, Date() >= deadline {
                dismissAfter = nil
                isFileDrag = false
                mouseDownPasteboardChangeCount = nil
                mouseDownPoint = nil
                koboldView?.setDraggingFile(false)
                koboldView?.hideAfterDrop()
                panel.ignoresMouseEvents = true
                panel.orderOut(nil)
            }
        }
        updateMouseReception()
    }

    private func beginFileDrag() {
        guard !isFileDrag else { return }
        dismissAfter = nil
        let point = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) { positionPanel(on: screen) }
        isFileDrag = true
        koboldView?.setDraggingFile(true)
        // The view registered .fileURL before the drag began. Order the destination in front
        // as soon as the pasteboard reveals a file drag, before the cursor reaches its frame.
        panel.orderFrontRegardless()
    }

    private func endFileDrag(grace: TimeInterval) {
        guard isFileDrag, dismissAfter == nil else { return }
        // Do not disable the registered NSView on mouse-up: AppKit may still be delivering
        // performDragOperation. Leave the window receptive for a short drop-completion grace.
        dismissAfter = Date().addingTimeInterval(grace)
        mouseDownPasteboardChangeCount = nil
        mouseDownPoint = nil
    }

    private func updateMouseReception() {
        guard isFileDrag else { panel.ignoresMouseEvents = true; return }
        // Window stays active as a drag destination; custom hitTest returns nil elsewhere.
        // The view's hitTest returns nil outside the drawn region; keeping the window receptive
        // while a file is dragged lets the registered NSView actually receive drag operations.
        panel.ignoresMouseEvents = false
    }

    private func fileURLs(from pasteboard: NSPasteboard) -> [URL] {
        (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    @discardableResult
    fileprivate func tuckAway(_ urls: [URL]) -> Bool {
        guard !urls.isEmpty else { return false }
        let fileManager = FileManager.default
        var successCount = 0
        var refusals: [String] = []

        for url in urls {
            guard url.isFileURL else { refusals.append("Not a file URL"); continue }
            do {
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey])
                let attributes = try fileManager.attributesOfItem(atPath: url.path)
                let isSymbolicLink = values.isSymbolicLink == true || (attributes[.type] as? FileAttributeType) == .typeSymbolicLink
                if isSymbolicLink {
                    let raw = try fileManager.destinationOfSymbolicLink(atPath: url.path)
                    let target = raw.hasPrefix("/")
                        ? URL(fileURLWithPath: raw)
                        : url.deletingLastPathComponent().appendingPathComponent(raw)
                    if (try? target.resolvingSymlinksInPath().resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                        refusals.append("\(url.lastPathComponent): symlink to folder")
                        continue
                    }
                } else if values.isDirectory == true || values.isPackage == true || url.pathExtension.lowercased() == "app" {
                    refusals.append("\(url.lastPathComponent): folders and apps stay put")
                    continue
                }

                var resultingURL: NSURL?
                try fileManager.trashItem(at: url, resultingItemURL: &resultingURL)
                guard let trashedURL = resultingURL as URL? else {
                    refusals.append("\(url.lastPathComponent): Trash did not return a location")
                    continue
                }
                let category = FileCategory.classify(filename: url.lastPathComponent)
                model.records.append(StashedFileRecord(originalURL: url, trashedURL: trashedURL))
                koboldView?.setMessage(category.quips(filename: url.lastPathComponent).randomElement() ?? "Safely tucked away.")
                successCount += 1
            } catch {
                refusals.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        if !refusals.isEmpty {
            koboldView?.setMessage("Some files need to stay put.")
        } else if successCount > 1 {
            koboldView?.setMessage("All tucked safely behind the notch.")
        }
        return successCount > 0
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

extension AppDelegate: KoboldDropDelegate {
    func acceptDrop(_ info: NSDraggingInfo) -> Bool {
        let urls = fileURLs(fromDragging: info)
        return tuckAway(urls)
    }
}
