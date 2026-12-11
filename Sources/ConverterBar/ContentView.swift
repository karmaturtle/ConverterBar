import ConverterCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var state: AppState
    @FocusState private var focused: LengthUnit?

    var body: some View {
        Group {
            if state.isRecordingShortcut {
                ShortcutRecorderView()
            } else {
                converter
            }
        }
        .frame(width: 300)
        .onExitCommand { state.closePopover?() }
    }

    // MARK: Converter

    private var converter: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(LengthUnit.allCases.enumerated()), id: \.element) { index, unit in
                    row(unit, number: index + 1)
                    if unit == .inch, let alternate = state.inchAlternate {
                        alternateRow(alternate)
                    }
                }
            }

            if !state.history.isEmpty {
                Divider()
                historySection
            }

            Divider()
            footer
        }
        .padding(14)
        .onAppear(perform: focusSource)
        .onChange(of: state.focusRequest) { focusSource() }
    }

    private func row(_ unit: LengthUnit, number: Int) -> some View {
        let isSource = state.sourceUnit == unit
        let labelColor: Color = isSource && state.hasInvalidInput ? .red : (isSource ? .primary : .secondary)

        return HStack(spacing: 8) {
            Text(unit.symbol)
                .font(.system(size: 13, weight: isSource ? .semibold : .regular, design: .rounded))
                .foregroundStyle(labelColor)
                .frame(width: 24, alignment: .leading)

            TextField(unit.name, text: state.binding(for: unit))
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 15).monospacedDigit())
                .focused($focused, equals: unit)
                .onSubmit { state.commitToHistory() }

            Button {
                state.copy(unit)
            } label: {
                Image(systemName: state.copied == .unit(unit) ? "checkmark" : "doc.on.doc")
                    .frame(width: 18, height: 18)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(KeyEquivalent(Character(String(number))), modifiers: .command)
            .help("Copy \(unit.name.lowercased()) (⌘\(number))")
            .disabled(state.value == nil)
        }
    }

    private func alternateRow(_ alternate: InchAlternate) -> some View {
        HStack(spacing: 6) {
            Button {
                state.copyInchAlternate()
            } label: {
                HStack(spacing: 4) {
                    Text(alternate.label)
                        .font(.system(size: 13).monospacedDigit())
                    if state.copied == .inchAlternate {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .semibold))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)

            if let note = alternate.note {
                Text(note)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 38)
        .help(alternate.help)
    }

    // MARK: History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("Recent")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 6)
                .padding(.bottom, 3)
            ForEach(state.history) { entry in
                let summary = state.summary(for: entry)
                HistoryRow(source: summary.source, others: summary.others) {
                    state.restore(entry)
                }
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack {
            if state.hotkeyEnabled {
                Text(state.hotkeyRegistered ? state.shortcut.display : "\(state.shortcut.display) unavailable")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .help(state.hotkeyRegistered
                        ? "Press \(state.shortcut.display) anywhere to open Converter Bar"
                        : "macOS would not register this shortcut. Pick another from the gear menu.")
            }
            Spacer()
            settingsMenu
        }
    }

    private var settingsMenu: some View {
        Menu {
            Toggle("Launch at Login", isOn: Binding(
                get: { state.launchAtLogin },
                set: { state.setLaunchAtLogin($0) }
            ))
            Toggle("Global Shortcut (\(state.shortcut.display))", isOn: Binding(
                get: { state.hotkeyEnabled },
                set: { state.setHotkeyEnabled($0) }
            ))
            Button("Change Shortcut…") { state.startRecordingShortcut() }

            Picker("Inch Fractions", selection: $state.fractionDenominator) {
                Text("Nearest 1/16″").tag(16)
                Text("Nearest 1/32″").tag(32)
                Text("Nearest 1/64″").tag(64)
            }

            Divider()
            Button("Clear Recent") { state.clearHistory() }
                .disabled(state.history.isEmpty)
            Divider()
            Button("Quit Converter Bar") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(systemName: "gearshape")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Settings")
    }

    // MARK: Focus

    private func focusSource() {
        guard !state.isRecordingShortcut else { return }
        focused = state.sourceUnit
        // Select the whole value so you can just start typing a new one.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
        }
    }
}

private struct HistoryRow: View {
    let source: String
    let others: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(source)
                    .fontWeight(.medium)
                Image(systemName: "arrow.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                Text(others)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .font(.system(size: 12).monospacedDigit())
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(hovering ? Color.primary.opacity(0.08) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Load this conversion")
    }
}

private struct ShortcutRecorderView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "keyboard")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("Type a new shortcut")
                .font(.headline)
            Text("Use ⌘, ⌥ or ⌃ with a key. Esc cancels.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Cancel") { state.cancelRecording() }
                .padding(.top, 4)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
    }
}
