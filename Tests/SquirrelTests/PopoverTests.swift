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
        for (name, action, opensBelow) in cases {
            let control = try XCTUnwrap(button(action, in: view), name)
            let anchor = window.convertToScreen(control.convert(control.bounds, to: nil))
            view.perform(action)
            wait(0.4)
            let popover = try XCTUnwrap(popoverWindow(), name).frame
            // The popover's edge, arrow included, meets the button's edge.
            let gap = opensBelow ? anchor.minY - popover.maxY : popover.minY - anchor.maxY
            XCTAssertLessThan(abs(gap), 12, "\(name) opens \(gap) pt away from its button")
            XCTAssertTrue((popover.minX...popover.maxX).contains(anchor.midX), "\(name) is not at its button")
            view.perform(action)
            for _ in 0..<20 where popoverWindow() != nil { wait(0.1) }
            XCTAssertNil(popoverWindow(), name)
        }
    }
}
