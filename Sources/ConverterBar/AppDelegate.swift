import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let state = AppState()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var lastClose = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let index = CommandLine.arguments.firstIndex(of: "--snapshot") {
            let arguments = CommandLine.arguments
            let directory = index + 1 < arguments.count ? arguments[index + 1] : FileManager.default.currentDirectoryPath
            Snapshot.render(to: URL(fileURLWithPath: directory))
            NSApp.terminate(nil)
            return
        }

        installMainMenu()
        setUpStatusItem()
        setUpPopover()

        state.onHotkey = { [weak self] in self?.togglePopover() }
        state.closePopover = { [weak self] in self?.popover.performClose(nil) }
        state.applyHotkey()
        state.refreshLaunchAtLogin()
    }

    // MARK: Status item + popover

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        let image = NSImage(systemSymbolName: "ruler", accessibilityDescription: "Converter Bar")
        image?.isTemplate = true // follows the menu bar's light/dark appearance
        button.image = image
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "Converter Bar"
    }

    private func setUpPopover() {
        let host = NSHostingController(rootView: ContentView().environmentObject(state))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        togglePopover()
    }

    func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        // A click on the menu bar icon first closes the (transient) popover,
        // then fires this action; don't immediately reopen it.
        if Date().timeIntervalSince(lastClose) < 0.25 { return }
        showPopover()
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        button.highlight(true)
    }

    func popoverDidShow(_ notification: Notification) {
        state.refreshLaunchAtLogin()
        state.requestFocus()
    }

    func popoverWillClose(_ notification: Notification) {
        lastClose = Date()
        state.cancelRecording()
        state.commitToHistory()
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
    }

    // MARK: Menu

    /// Menu bar apps have no visible menu, but text fields still need an Edit
    /// menu for ⌘C / ⌘V / ⌘A / ⌘Z to work.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Converter Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }
}
