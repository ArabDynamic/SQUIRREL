import AppKit
import SwiftUI
import XCTest

@testable import SquirrelApp

/// A popover belongs next to the button that opened it.
final class PopoverTests: XCTestCase {
    @MainActor func testPopoversOpenAtTheirButtons() throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: root.lastPathComponent))
        defer {
            defaults.removePersistentDomain(forName: root.lastPathComponent)
            try? FileManager.default.removeItem(at: root)
        }
        let ws = SquirrelWorkspaceState(
            defaults: defaults, drafts: DraftStore(folder: root.appendingPathComponent("drafts")))
        ws.autoSaveEnabled = false
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let frame = NSRect(x: screen.midX - 450, y: screen.midY - 300, width: 900, height: 600)
        let window = SquirrelSingleWindow(
            contentRect: frame, styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        let view = SquirrelNativeWindowView(workspace: ws, frame: NSRect(origin: .zero, size: frame.size))
        view.autoresizingMask = [.width, .height]
        window.contentView = view
        window.alphaValue = 0
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        view.layoutSubtreeIfNeeded()
        print("POPOVER os=\(ProcessInfo.processInfo.operatingSystemVersionString) screen=\(screen) window=\(window.frame)")

        func wait(_ seconds: TimeInterval) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
        func button(_ action: Selector, in parent: NSView) -> NSControl? {
            for child in parent.subviews {
                if let control = child as? NSControl, control.action == action { return control }
                if let found = button(action, in: child) { return found }
            }
            return nil
        }
        func popoverWindow() -> NSWindow? {
            NSApp.windows.first { $0 !== window && $0.isVisible && $0.className.contains("Popover") }
        }

        let cases: [(String, Selector, Bool)] = [
            ("font", #selector(SquirrelNativeWindowView.onFontClicked), true),
            ("search", #selector(SquirrelNativeWindowView.onSearchClicked), true),
            ("about", #selector(SquirrelNativeWindowView.onAboutLogoClicked), true),
            ("settings", #selector(SquirrelNativeWindowView.onSettingsClicked), true),
            ("language", #selector(SquirrelNativeWindowView.onLanguageSelectorClicked), false),
        ]
        for language in [AppUILanguage.en, .ar] {
            ws.uiLanguage = language
            view.refreshAllUI()
            view.layoutSubtreeIfNeeded()
            for (name, action, opensBelow) in cases {
                let control = try XCTUnwrap(button(action, in: view), name)
                let anchor = window.convertToScreen(control.convert(control.bounds, to: nil))
                view.perform(action)
                var samples = [String]()
                for delay in [0.0, 0.1, 0.4, 0.6] {
                    wait(delay)
                    samples.append(popoverWindow().map { "\($0.frame)" } ?? "none")
                }
                let popover = try XCTUnwrap(popoverWindow(), name)
                let gap = opensBelow ? anchor.minY - popover.frame.maxY : popover.frame.minY - anchor.maxY
                print("POPOVER \(language.rawValue) \(name) anchor=\(anchor) gap=\(gap) samples=\(samples)")
                XCTAssertLessThan(abs(gap), 30, "\(name) opens \(gap) pt away from its button")
                XCTAssertTrue(
                    (popover.frame.minX...popover.frame.maxX).contains(anchor.midX),
                    "\(name) is not under its button")
                view.perform(action)
                wait(0.5)
                XCTAssertNil(popoverWindow(), name)

                // Probe: the same content with the size set before the popover opens.
                let probe = NSPopover()
                probe.behavior = .transient
                let host = NSHostingController(
                    rootView: PopoverSurface(workspace: ws, content: FontSizePopoverView(state: ws)))
                let size = host.sizeThatFits(in: NSSize(width: 4000, height: 4000))
                probe.contentViewController = host
                probe.contentSize = size
                probe.show(relativeTo: control.bounds, of: control, preferredEdge: opensBelow ? .minY : .maxY)
                wait(0.7)
                if let shown = popoverWindow() {
                    let probeGap = opensBelow ? anchor.minY - shown.frame.maxY : shown.frame.minY - anchor.maxY
                    print("POPOVER probe \(name) size=\(size) gap=\(probeGap) frame=\(shown.frame)")
                }
                probe.close()
                wait(0.4)
            }
        }
    }
}
