# Notch Kobold

A menu-bar-only macOS 14+ companion that appears only while a file is being dragged. A transparent, nonactivating AppKit panel renders the kobold as crisp pixel art hanging from the lower lip of the physical notch; displays without a notch use a centered top-edge lip.

## Build

Requires macOS 14+ and Swift 5.9+ Command Line Tools. Run `./build-app.sh --run`. The script builds the Swift package, assembles and ad-hoc signs `NotchGoblin.app`, and explicitly copies the SwiftPM-generated resource bundle into `Contents/Resources` so the PNG sprites resolve in the hand-assembled app.

## Interaction and safety

Drop regular files onto the kobold. Files are moved only by `FileManager.trashItem`; they are never permanently deleted. Folders, app bundles/packages, and symlinks to directories are refused. Multiple eligible files are handled individually; skipped paths and failures are reported. The menu-bar item restores the latest file to its original directory, using a non-colliding name if needed and retaining the restore record if restoration fails. The panel passes mouse events outside the kobold's bounded area through to the underlying app and requests no Accessibility permission.

## Tests

`swift test` runs the Foundation-only core tests on a Swift-capable host. The AppKit executable and drag/drop behavior must be built and tested on macOS.
