# Converter Bar

A tiny native macOS menu bar app for mm ⇄ cm ⇄ in conversions, made for 3D printing.
Apple Silicon, macOS 14 or later. Follows light and dark mode.

> [!WARNING]
> **No support. Use at your own risk.**
> I built this for myself and I'm sharing it as-is. I don't take bug reports,
> feature requests or pull requests, and I won't answer questions about it
> (Issues are turned off). If you want it to work differently, fork it and change
> it: [CLAUDE.md](CLAUDE.md) gives Claude Code everything it needs to pick up the
> project. MIT licensed, no warranty. See [LICENSE](LICENSE).

## Install

**Build it yourself (recommended, no Gatekeeper prompts).** Needs Xcode or the
Xcode command line tools:

```bash
git clone https://github.com/karmaturtle/ConverterBar.git && cd ConverterBar
./build.sh install      # builds, copies to ~/Applications, launches
```

**Or use the prebuilt app** from the Releases page: unzip it and move
`Converter Bar.app` to Applications. It isn't signed with an Apple developer
certificate, so macOS blocks the first launch. Clear that once with:

```bash
xattr -dr com.apple.quarantine "/Applications/Converter Bar.app"
```

(Or try to open it, then go to System Settings → Privacy & Security → **Open Anyway**.)

## Use it

- Click the ruler icon in the menu bar, or press **⌃⌥M** anywhere.
- Type in any field (mm, cm or in). The other two update as you type.
- Inches accept fractions: `3/8`, `1 3/8`, `1-3/8`, `1 3/8"`. Under the inch field
  you get the nearest fraction (with how far off it is in mm), or the decimal if
  you typed a fraction. Click it to copy.
- **⌘1 / ⌘2 / ⌘3** (or the copy buttons) copy mm / cm / in. Return saves to Recent.
- **Esc** closes. Click a Recent row to load it again.
- Gear menu: Launch at Login, global shortcut on/off, Change Shortcut…, fraction
  precision (1/16, 1/32, 1/64), Clear Recent, Quit.

## Develop

```bash
swift test              # conversion/parsing unit tests
./build.sh              # build into ./build
./build.sh zip          # build and zip into ./dist (for a GitHub Release)
```

The code layout and gotchas are in [CLAUDE.md](CLAUDE.md). To add a unit, add a
`LengthUnit` case (plus its mm factor) in `Sources/ConverterCore/Length.swift`.

After a rebuild, toggle Launch at Login off and on if it stops working (ad-hoc
signatures change with every build).
