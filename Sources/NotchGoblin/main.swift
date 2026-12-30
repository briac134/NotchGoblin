import AppKit

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    let dragPeekController = DragPeekController()
    withExtendedLifetime((delegate, dragPeekController)) {
        application.run()
    }
}
