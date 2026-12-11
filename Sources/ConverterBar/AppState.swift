import AppKit
import ConverterCore
import ServiceManagement
import SwiftUI

enum CopyTarget: Equatable {
    case unit(LengthUnit)
    case inchAlternate
}

/// The line under the inch field: the nearest fraction when the inch field
/// shows a decimal, or the decimal when you typed a fraction.
struct InchAlternate: Equatable {
    var label: String     // "≈ 63/64″"
    var copyValue: String // "63/64"
    var note: String?     // "+0.003 mm"
    var help: String
}

@MainActor
final class AppState: ObservableObject {
    // MARK: Converter

    /// The field you last typed in; the other fields are computed from it.
    @Published var sourceUnit: LengthUnit
    /// Exactly what you typed in that field.
    @Published var sourceText: String

    @Published private(set) var history: [HistoryEntry]
    @Published private(set) var copied: CopyTarget?
    /// Bumped whenever the popover opens so the view can focus the input.
    @Published private(set) var focusRequest = 0

    // MARK: Settings

    @Published var fractionDenominator: Int {
        didSet { defaults.set(fractionDenominator, forKey: Keys.fractionDenominator) }
    }
    @Published private(set) var shortcut: Shortcut
    @Published private(set) var hotkeyEnabled: Bool
    @Published private(set) var hotkeyRegistered = false
    @Published private(set) var isRecordingShortcut = false
    @Published private(set) var launchAtLogin = false

    /// Set by the app delegate.
    var onHotkey: (() -> Void)?
    var closePopover: (() -> Void)?

    static let maxHistory = 8

    private let defaults: UserDefaults
    private var recordMonitor: Any?
    private var copyResetTask: Task<Void, Never>?

    private enum Keys {
        static let sourceUnit = "sourceUnit"
        static let sourceText = "sourceText"
        static let history = "history"
        static let fractionDenominator = "fractionDenominator"
        static let shortcut = "shortcut"
        static let hotkeyEnabled = "hotkeyEnabled"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        sourceUnit = LengthUnit(rawValue: defaults.string(forKey: Keys.sourceUnit) ?? "") ?? .mm
        sourceText = defaults.string(forKey: Keys.sourceText) ?? ""
        history = defaults.data(forKey: Keys.history)
            .flatMap { try? JSONDecoder().decode([HistoryEntry].self, from: $0) } ?? []
        let denominator = defaults.integer(forKey: Keys.fractionDenominator)
        fractionDenominator = [16, 32, 64].contains(denominator) ? denominator : 64
        shortcut = defaults.data(forKey: Keys.shortcut)
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .default
        hotkeyEnabled = defaults.object(forKey: Keys.hotkeyEnabled) as? Bool ?? true
    }

    // MARK: Values

    /// The typed value in `sourceUnit`, or nil if the field is empty or invalid.
    var value: Double? { InputParser.parse(sourceText) }

    var hasInvalidInput: Bool {
        !sourceText.trimmingCharacters(in: .whitespaces).isEmpty && value == nil
    }

    func displayText(for unit: LengthUnit) -> String {
        if unit == sourceUnit { return sourceText }
        guard let value else { return "" }
        return Length.format(Length.convert(value, from: sourceUnit, to: unit), decimals: unit.displayDecimals)
    }

    /// Typing in any field makes it the source; the others follow it.
    func binding(for unit: LengthUnit) -> Binding<String> {
        Binding(
            get: { self.displayText(for: unit) },
            set: { newValue in
                // Ignore no-op writes (e.g. focus moving through a computed
                // field) so a rounded value never becomes the new source.
                if unit != self.sourceUnit, newValue == self.displayText(for: unit) { return }
                self.sourceUnit = unit
                self.sourceText = newValue
            }
        )
    }

    var inchAlternate: InchAlternate? {
        guard let value else { return nil }
        let inches = Length.convert(value, from: sourceUnit, to: .inch)

        if sourceUnit == .inch, sourceText.contains("/") {
            let decimal = Length.format(inches, decimals: 4)
            return InchAlternate(label: "= \(decimal)″", copyValue: decimal, note: nil, help: "Decimal inches. Click to copy.")
        }

        guard let fraction = InchFraction.nearest(to: inches, maxDenominator: fractionDenominator) else { return nil }
        let differenceMM = (fraction.value - inches) * 25.4
        let exact = abs(differenceMM) < 0.0005
        var note: String?
        var help = "Exact fraction. Click to copy."
        if !exact {
            let amount = Length.format(abs(differenceMM), decimals: 3)
            note = (differenceMM > 0 ? "+" : "−") + amount + " mm"
            help = "Nearest 1/\(fractionDenominator)″. It is \(amount) mm \(differenceMM > 0 ? "larger" : "smaller") than the exact size. Click to copy."
        }
        return InchAlternate(
            label: "\(exact ? "=" : "≈") \(fraction.display)″",
            copyValue: fraction.display,
            note: note,
            help: help
        )
    }

    // MARK: Copy

    func copy(_ unit: LengthUnit) {
        guard let value else { return }
        let text = unit == sourceUnit
            ? Length.format(value, decimals: 6) // normalises "1 3/8" → "1.375"
            : displayText(for: unit)
        writeToPasteboard(text, flash: .unit(unit))
    }

    func copyInchAlternate() {
        guard let alternate = inchAlternate else { return }
        writeToPasteboard(alternate.copyValue, flash: .inchAlternate)
    }

    private func writeToPasteboard(_ text: String, flash target: CopyTarget) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        commitToHistory()
        copied = target
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.copied = nil
        }
    }

    // MARK: History

    /// Saves the current input as a recent conversion (Return, copy, or
    /// closing the popover all call this).
    func commitToHistory() {
        defaults.set(sourceUnit.rawValue, forKey: Keys.sourceUnit)
        defaults.set(sourceText, forKey: Keys.sourceText)

        guard let value, value != 0 else { return }
        let text = sourceText.trimmingCharacters(in: .whitespaces)
        let isSame: (HistoryEntry) -> Bool = { $0.unit == self.sourceUnit && abs($0.value - value) < 1e-9 }
        if let first = history.first, isSame(first) { return }

        history.removeAll(where: isSame)
        history.insert(HistoryEntry(text: text, value: value, unit: sourceUnit), at: 0)
        if history.count > Self.maxHistory { history.removeLast(history.count - Self.maxHistory) }
        saveHistory()
    }

    func restore(_ entry: HistoryEntry) {
        sourceUnit = entry.unit
        sourceText = entry.text
        requestFocus()
    }

    func clearHistory() {
        history.removeAll()
        saveHistory()
    }

    /// "25 mm" and "2.5 cm · 0.984 in" for a history row.
    func summary(for entry: HistoryEntry) -> (source: String, others: String) {
        let others = LengthUnit.allCases
            .filter { $0 != entry.unit }
            .map { unit in
                Length.format(Length.convert(entry.value, from: entry.unit, to: unit), decimals: unit.displayDecimals)
                    + " " + unit.symbol
            }
            .joined(separator: " · ")
        return ("\(entry.text) \(entry.unit.symbol)", others)
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            defaults.set(data, forKey: Keys.history)
        }
    }

    // MARK: Focus

    func requestFocus() {
        focusRequest += 1
    }

    // MARK: Global shortcut

    func applyHotkey() {
        GlobalHotKey.onPress = { [weak self] in self?.onHotkey?() }
        if hotkeyEnabled, !isRecordingShortcut {
            hotkeyRegistered = GlobalHotKey.register(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        } else {
            GlobalHotKey.unregister()
            hotkeyRegistered = false
        }
    }

    func setHotkeyEnabled(_ enabled: Bool) {
        hotkeyEnabled = enabled
        defaults.set(enabled, forKey: Keys.hotkeyEnabled)
        applyHotkey()
    }

    func startRecordingShortcut() {
        guard !isRecordingShortcut else { return }
        isRecordingShortcut = true
        GlobalHotKey.unregister() // so the current combo can be re-recorded
        recordMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleRecording(event)
            }
            return nil
        }
    }

    func cancelRecording() {
        guard isRecordingShortcut else { return }
        stopRecording()
    }

    private func handleRecording(_ event: NSEvent) {
        if Int(event.keyCode) == 53 { // Esc
            stopRecording()
            return
        }
        guard let newShortcut = Shortcut(event: event) else {
            NSSound.beep()
            return
        }
        shortcut = newShortcut
        if let data = try? JSONEncoder().encode(newShortcut) {
            defaults.set(data, forKey: Keys.shortcut)
        }
        hotkeyEnabled = true
        defaults.set(true, forKey: Keys.hotkeyEnabled)
        stopRecording()
    }

    private func stopRecording() {
        if let monitor = recordMonitor {
            NSEvent.removeMonitor(monitor)
            recordMonitor = nil
        }
        isRecordingShortcut = false
        applyHotkey()
        requestFocus()
    }

    // MARK: Launch at login

    func refreshLaunchAtLogin() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("Converter Bar: launch at login change failed: \(error.localizedDescription)")
        }
        if SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
        refreshLaunchAtLogin()
    }
}
