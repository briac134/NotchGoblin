import AppKit

@MainActor
final class DragPeekController: NSObject {
    private let pasteboard = NSPasteboard(name: .drag)
    private var lastChangeCount: Int
    private var wasFileDrag = false
    private var graceDeadline: Date?
    private var pollTimer: Timer?
    private var launchObserver: NSObjectProtocol?

    override init() {
        lastChangeCount = pasteboard.changeCount
        super.init()

        launchObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: NSApp,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.hideGoblin()
            }
        }

        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollDragState()
            }
        }
        pollTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private var goblinPanel: GoblinPanel? {
        NSApp.windows.first { $0 is GoblinPanel } as? GoblinPanel
    }

    private func pollDragState() {
        let leftButtonDown = NSEvent.pressedMouseButtons & 1 != 0
        let panel = goblinPanel
        let now = Date()

        guard leftButtonDown else {
            // Rebase only while the button is up, before the next drag starts.
            lastChangeCount = pasteboard.changeCount
            if wasFileDrag {
                wasFileDrag = false
                if let panel, panel.frame.insetBy(dx: -40, dy: -40).contains(NSEvent.mouseLocation) {
                    graceDeadline = now.addingTimeInterval(5)
                } else {
                    graceDeadline = nil
                }
            }

            if let deadline = graceDeadline, now < deadline {
                panel?.orderFrontRegardless()
            } else {
                graceDeadline = nil
                panel?.orderOut(nil)
            }
            return
        }

        if wasFileDrag {
            graceDeadline = nil
            panel?.orderFrontRegardless()
            return
        }

        if pasteboard.changeCount != lastChangeCount, hasFileURLs(on: pasteboard) {
            wasFileDrag = true
            graceDeadline = nil
            panel?.orderFrontRegardless()
        } else {
            // Also correct any unrelated code that may have ordered the panel front.
            panel?.orderOut(nil)
        }
    }

    private func hasFileURLs(on pasteboard: NSPasteboard) -> Bool {
        pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        )?.isEmpty == false
    }

    private func hideGoblin() {
        goblinPanel?.orderOut(nil)
    }
}
