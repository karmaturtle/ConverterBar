# Converter Bar – notes for Claude

A small native macOS menu bar app (Apple Silicon, macOS 14+) for converting
lengths between mm, cm and inches, built for 3D-printing work. It is a plain
Swift package: no Xcode project, no third-party dependencies. It is shared as-is;
whoever has this copy owns their changes.

## Commands

```bash
swift test                 # unit tests for the conversion core (Swift Testing)
./build.sh                 # release build → build/Converter Bar.app (ad-hoc signed)
./build.sh install         # build, copy to ~/Applications, (re)launch
./build.sh zip             # build and zip the app into dist/ for sharing
.build/release/ConverterBar --snapshot <dir>   # render the popover to PNGs, then quit
```

## Layout

- `Sources/ConverterCore/Length.swift`: pure logic, fully unit-tested.
  `LengthUnit` (mm, cm, in: mm factor and display decimals), `Length.convert`,
  `Length.format`, `InputParser` (decimals, `3/8`, `1 3/8`, `1-3/8`, trailing `"`),
  `InchFraction` (nearest fraction), `HistoryEntry`.
- `Sources/ConverterBar/`: the app.
  - `main.swift`: starts NSApplication with the `.accessory` policy (no Dock icon).
  - `AppDelegate.swift`: NSStatusItem (SF Symbol `ruler`, template image), NSPopover
    hosting SwiftUI, hidden main menu, `--snapshot` entry point.
  - `AppState.swift`: ObservableObject with the converter state, history, copy,
    settings, global shortcut recording, Launch at Login (SMAppService).
  - `ContentView.swift`: SwiftUI popover with linked fields, an inch-fraction line,
    a Recent list and the gear menu.
  - `GlobalHotKey.swift`: Carbon `RegisterEventHotKey` (needs no Accessibility
    permission), plus the `Shortcut` model (default ⌃⌥M).
  - `Snapshot.swift`: offscreen render of the popover (light, dark, inch-fraction).
- `Resources/Info.plist` (`LSUIElement` = true, bundle id `local.converterbar`),
  `Resources/AppIcon.icns`; `Scripts/make-icon.swift` regenerates the icon.

## How the converter works

- One source of truth: `sourceUnit` and `sourceText` (exactly what was typed). Every other
  field is computed. `AppState.binding(for:)` makes whichever field you type in
  the source. It ignores writes that equal the field's computed text, so focus
  changes never turn a rounded value into the new source. Keep that guard.
- Display precision lives in `LengthUnit.displayDecimals` (mm 2, cm/in 3).
  `Length.format` rounds half-up through `Decimal` so 9.525 shows "9.53" and not
  "9.52". It always uses "." with no grouping, so values paste cleanly into slicers.
- Adding a unit: add a `LengthUnit` case with `millimeters` and `displayDecimals`.
  The UI iterates `LengthUnit.allCases`, and the ⌘1/⌘2/⌘3 copy shortcuts follow
  that order.

## Gotchas

- Menu-bar-only apps have no visible menu, but `AppDelegate.installMainMenu()`
  must keep the Edit menu, or ⌘C/⌘V/⌘A/⌘Z stop working in the text fields.
- A transient popover closes on mouse-down on the status item and then gets the
  click action. `lastClose` stops it from reopening right away.
- macOS rejects global shortcuts that use only ⌥ or ⌥⇧ as modifiers. The footer
  shows "unavailable" when registration fails.
- Ad-hoc signing changes the signature on every build. If Launch at Login stops
  working after a rebuild, toggle it off and on.
- Settings and history live in UserDefaults (domain `local.converterbar`).
  Snapshot mode uses a throwaway suite, so it never touches real data.

## Verifying UI changes

Screen-control tools usually can't see menu-bar-only (LSUIElement) apps. To check
UI changes, build, run `--snapshot` into a temp dir and look at the PNGs; extend
`Snapshot.swift` with a scenario for new states. Put new logic in `ConverterCore`
with tests in `Tests/ConverterCoreTests`. Ask the human to try anything that
needs real clicks or the global shortcut.
