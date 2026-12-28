import AppKit
import XCTest

@testable import SquirrelApp

/// The scroll view must reach everything TextKit lays out, with word wrap on or off.
final class LayoutTests: XCTestCase {
    @MainActor func testLongLinesStayReachableAcrossWrapChanges() throws {
        _ = NSApplication.shared
        var lines = [String]()
        for i in 0..<600 {
            lines.append(
                i % 40 == 0
                    ? "let wide\(i) = \"" + String(repeating: "wide code line ", count: 40) + "\" // نهاية"
                    : "    func item\(i)() -> Int { return \(i) } // تعليق")
        }
        let code = lines.joined(separator: "\n") + "\n"

        for startsWrapped in [true, false] {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let defaults = try XCTUnwrap(UserDefaults(suiteName: root.lastPathComponent))
            defer {
                defaults.removePersistentDomain(forName: root.lastPathComponent)
                try? FileManager.default.removeItem(at: root)
            }
            defaults.set(startsWrapped, forKey: "sq.wordWrap")
            let ws = SquirrelWorkspaceState(
                defaults: defaults, drafts: DraftStore(folder: root.appendingPathComponent("drafts")))
            ws.autoSaveEnabled = false
            let bounds = NSRect(x: 0, y: 0, width: 900, height: 700)
            let window = SquirrelSingleWindow(
                contentRect: bounds, styleMask: [.borderless, .resizable], backing: .buffered,
                defer: false)
            let view = SquirrelNativeWindowView(workspace: ws, frame: bounds)
            view.autoresizingMask = [.width, .height]
            window.contentView = view
            let tv = view.editorHostView.textView
            let sv = view.editorHostView.scrollView
            let manager = try XCTUnwrap(tv.layoutManager)
            let container = try XCTUnwrap(tv.textContainer)
            let url = root.appendingPathComponent("Wide.swift")
            try Data(code.utf8).write(to: url)
            ws.openFile(url)

            // Width TextKit needs, width of the document view and width the user can see.
            func widths() -> (needed: CGFloat, document: CGFloat, visible: CGFloat) {
                RunLoop.current.run(until: Date().addingTimeInterval(0.15))
                view.layoutSubtreeIfNeeded()
                manager.ensureLayout(for: container)
                RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                let needed = manager.usedRect(for: container).maxX + tv.textContainerInset.width * 2
                return (needed, tv.frame.width, sv.contentView.bounds.width)
            }
            func checkUnwrapped(_ step: String) {
                let w = widths()
                XCTAssertGreaterThan(w.needed, w.visible * 2, step)
                XCTAssertGreaterThanOrEqual(w.document, w.needed - 1, step)
                XCTAssertTrue(sv.hasHorizontalScroller, step)
            }
            func checkWrapped(_ step: String) {
                let w = widths()
                XCTAssertLessThanOrEqual(w.needed, w.visible + 1, step)
                XCTAssertEqual(w.document, w.visible, accuracy: 1, step)
                XCTAssertFalse(sv.hasHorizontalScroller, step)
            }

            if startsWrapped { checkWrapped("first open") } else { checkUnwrapped("first open") }
            ws.wordWrap = false
            checkUnwrapped("wrap off")
            window.setContentSize(NSSize(width: 640, height: 480))
            checkUnwrapped("narrow window")
            window.setContentSize(NSSize(width: 1100, height: 760))
            checkUnwrapped("wide window")
            ws.wordWrap = true
            checkWrapped("wrap on again")
            window.setContentSize(NSSize(width: 700, height: 520))
            checkWrapped("wrapped and resized")
            XCTAssertEqual(tv.string, code)
            // Neither the view nor its container may stop at the factory's 10,000,000 points.
            XCTAssertGreaterThan(tv.maxSize.height, 1e9)
            XCTAssertGreaterThan(container.size.height, 1e9)
        }
    }
}
