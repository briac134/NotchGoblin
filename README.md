# Notch Kobold

A tiny menu-bar-only macOS 14+ companion drawn entirely in AppKit. A code-drawn kobold peeks around the right vertical edge of a MacBook notch only while a file is being dragged; displays without a notch use a centered top-edge fallback. On a successful drop, the kobold pulls the file behind the notch. No image assets are used.

## Build

On macOS with Xcode Command Line Tools / Swift 5.9 or newer:

```sh
./build-app.sh
# Optional: build, bundle, and launch
./build-app.sh --run
```

The script builds the release executable, assembles `NotchGoblin.app`, and ad-hoc signs it. Dropped files are moved to the macOS Trash using `FileManager.trashItem`, never permanently deleted. The menu bar item's Restore command restores the latest file to its original directory; if that name is occupied it uses `name 2.ext`, `name 3.ext`, and so on. Missing parent directories are recreated. A failed restore keeps its record so it can be retried.

## Interaction

Drop regular files onto the kobold. Folders, app bundles/packages, and symlinks to directories are refused. Multiple eligible files are handled individually; skipped paths and failures are reported. The kobold appears only during file drags. The nonactivating transparent panel passes clicks outside the drawn kobold through to the underlying app and does not request Accessibility permission.

## Tests

`swift test` runs the Foundation-only core tests on a Swift-capable host. The AppKit executable must be built and tested on macOS.
