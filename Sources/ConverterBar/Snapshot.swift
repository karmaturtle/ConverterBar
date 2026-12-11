import AppKit
import ConverterCore
import SwiftUI

/// `ConverterBar --snapshot <dir>` renders the popover in light and dark mode
/// to PNGs and quits. Used to check the layout without clicking around. It
/// uses a throwaway settings domain, so your real history is untouched.
@MainActor
enum Snapshot {
    static func render(to directory: URL) {
        let suite = "local.converterbar.snapshot"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let scenarios: [(name: String, appearance: NSAppearance.Name, typeInto: LengthUnit, text: String)] = [
            ("light", .aqua, .mm, "25"),
            ("dark", .darkAqua, .mm, "25"),
            ("inch-fraction", .aqua, .inch, "1 3/8"),
        ]

        for scenario in scenarios {
            let (name, appearanceName) = (scenario.name, scenario.appearance)
            UserDefaults.standard.removePersistentDomain(forName: suite)
            guard let defaults = UserDefaults(suiteName: suite) else { continue }
            let state = AppState(defaults: defaults)

            for (unit, text) in [(LengthUnit.inch, "3/8"), (.mm, "200"), (.inch, "1 1/4")] {
                state.sourceUnit = unit
                state.sourceText = text
                state.commitToHistory()
            }
            // Type through the field's binding, exactly as the TextField does.
            state.binding(for: scenario.typeInto).wrappedValue = scenario.text
            // A no-op write to a computed field must not steal the source.
            let other = LengthUnit.allCases.first { $0 != scenario.typeInto }!
            state.binding(for: other).wrappedValue = state.displayText(for: other)
            print("\(name): source=\(state.sourceUnit.symbol) "
                + LengthUnit.allCases.map { "\($0.symbol)=\(state.displayText(for: $0))" }.joined(separator: " ")
                + " alt=\(state.inchAlternate?.label ?? "-")")

            let appearance = NSAppearance(named: appearanceName)
            let root = ContentView()
                .environmentObject(state)
                .background(Color(nsColor: .windowBackgroundColor))
            let host = NSHostingView(rootView: root)
            host.appearance = appearance
            host.frame = NSRect(origin: .zero, size: host.fittingSize)

            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = appearance
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.4))

            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
            host.cacheDisplay(in: host.bounds, to: rep)
            let url = directory.appendingPathComponent("popover-\(name).png")
            try? rep.representation(using: .png, properties: [:])?.write(to: url)
            print("Wrote \(url.path)")
        }
    }
}
