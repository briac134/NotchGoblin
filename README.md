# Notch Goblin

A tiny menu-bar-only macOS 14+ goblin who peeks out at the top of your screen and snacks on dropped files by sending them to the macOS Trash. Built with SwiftUI, AppKit, and a pure-Foundation `GoblinCore` library.

## Build

On macOS with Xcode Command Line Tools / Swift 5.9 or newer:

```sh
./build-app.sh
# Optional: build, bundle, and launch
./build-app.sh --run
```

The script builds the release executable, assembles `NotchGoblin.app`, and ad-hoc signs it. It does not permanently delete files. The menu bar item's Regurgitate command restores the latest snack to its original directory; if that name is occupied it uses `name 2.ext`, `name 3.ext`, and so on. Missing parent directories are recreated. A failed restore keeps its record so it can be retried.

## Interaction

Drag regular files onto the goblin. Folders, app bundles/packages, and symlinks to directories are refused. Multiple eligible files are handled individually; any skipped paths or failures are reported in the speech bubble. Eaten items use `FileManager.trashItem`, never permanent deletion. The menu bar item offers Regurgitate (disabled when empty) and Quit.

The goblin blinks, tracks the pointer, and sleeps after 120 seconds without mouse activity. A small timer polls pointer position as a fallback; animations honor Reduce Motion where applicable. The nonactivating panel is click-through except for the goblin/bubble hit area and temporarily listens for file drags. It requests no Accessibility permission.

## Tests

`swift test` runs the Foundation-only GoblinCore tests on a Swift-capable host. The executable target uses AppKit and SwiftUI and therefore must be built on macOS.
