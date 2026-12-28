import AppKit
import SwiftUI
import XCTest

@testable import SquirrelApp

/// Test the real editor and optionally refresh the README images from isolated example files.
final class DocumentationTests: XCTestCase {
    /// VERSION is the source. The places that repeat it by hand must agree with it.
    func testVersionIsTheSameEverywhere() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        func read(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        }
        let version = try read("VERSION").trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = version.split(separator: "-", maxSplits: 1).map(String.init)
        XCTAssertNotNil(
            parts[0].range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression), version)
        let spoken =
            parts.count == 1
            ? parts[0] : parts[0] + " " + parts[1].replacingOccurrences(of: ".", with: " ")
        XCTAssertTrue(try read("Sources/SquirrelCLI/SquirrelCLI.swift").contains("SQUIRREL \(spoken) "))
        XCTAssertTrue(try read("CHANGELOG.md").contains("\n## \(spoken)\n"))
        let readme = try read("README.md")
        XCTAssertTrue(readme.contains("· &nbsp; \(spoken)</p>"))
        XCTAssertTrue(readme.contains("/v\(version)/SQUIRREL-\(version)-macOS-arm64.zip"))
    }

    @MainActor
    func testCloseButtonKeepsItsRightInset() throws {
        _ = NSApplication.shared
        for title in ["sky.json", "السماء.txt", String(repeating: "Long name ", count: 10)] {
            for dirty in [false, true] {
                var tab = EditorTabDocument(title: title)
                tab.isDirty = dirty
                var closed: UUID?
                let pill = SquirrelTabPillView(
                    tab: tab, isSelected: dirty, theme: .charcoalBlack, closeTooltip: "Close",
                    onSelect: { _ in XCTFail("Close must not select the tab") },
                    onClose: { closed = $0 })
                pill.translatesAutoresizingMaskIntoConstraints = true
                for width: CGFloat in [105, 144, 210] {
                    pill.frame = NSRect(x: 0, y: 0, width: width, height: 26)
                    pill.layoutSubtreeIfNeeded()
                    let button = pill.closeButton.frame
                    XCTAssertEqual(width - button.maxX, 3, accuracy: 0.5)
                    XCTAssertEqual(button.midY, 13, accuracy: 0.5)
                    XCTAssertEqual(button.width, 20, accuracy: 0.5)
                }
                pill.closeButton.performClick(nil)
                XCTAssertEqual(closed, tab.id)
            }
        }
    }

    @MainActor
    func testBilingualWorkspace() throws {
        _ = NSApplication.shared
        let fm = FileManager.default
        let suite = "com.squirrel.docs." + UUID().uuidString
        let root = fm.temporaryDirectory.appendingPathComponent(suite)
        let folder = root.appendingPathComponent("NightSky")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? fm.removeItem(at: root)
        }
        let workspace = SquirrelWorkspaceState(
            defaults: defaults, drafts: DraftStore(folder: root.appendingPathComponent("Drafts")))
        workspace.autoSaveEnabled = false
        workspace.fontSize = 17
        workspace.syntaxColoringEnabled = true
        let swift = #"""
            import Foundation

            struct Star {
                let name: String
                let arabic: String
                let magnitude: Double

                var label: String { "\(name) · \(arabic)" }
            }

            let sky = [
                Star(name: "Vega", arabic: "النسر الواقع", magnitude: 0.03),
                Star(name: "Altair", arabic: "النسر الطائر", magnitude: 0.77),
                Star(name: "Deneb", arabic: "ذنب الدجاجة", magnitude: 1.25)
            ]

            for star in sky where star.magnitude < 1 {
                print(star.label)
            }
            """#
        let notes = """
            دفتر السماء  ·  مثلث الصيف

            بعد الغروب بقليل، أطفأنا مصابيح المخيّم وانتظرنا أن تعتاد أعيننا الظلام.
            كان النسر الواقع أول ما رأيناه. لمع فوقنا كنقطة بيضاء على ورق أزرق.

            Summer Triangle  /  Field notes

            ثلاثة نجوم تصل بينها خطوط نتخيّلها، وكلّ نجم منها في كوكبة مختلفة.

            النسر الواقع  ·  ألمع نجوم كوكبة القيثارة
            النسر الطائر  ·  تحيط به نجمتان أخفت منه
            ذنب الدجاجة  ·  يقع على امتداد درب التبانة

            Vega   →   Altair   →   Deneb

            رسمنا المثلث في الدفتر، وتركنا مساحة في الهامش.
            في الليلة القادمة سنرصد السماء من المكان نفسه ونقارن الرسمين.
            """
        let files = [("Stars.swift", swift), ("السماء.txt", notes), ("sky.json", #"{"season":"summer"}"#)]
        for (name, contents) in files {
            let url = folder.appendingPathComponent(name)
            try Data(contents.utf8).write(to: url)
            workspace.openFile(url)
        }
        XCTAssertEqual(workspace.tabs.count, files.count)
        workspace.openURLs([folder])
        let size = NSSize(width: 1024, height: 592)
        let bounds = NSRect(origin: .zero, size: size)
        let window = SquirrelSingleWindow(
            contentRect: bounds, styleMask: [.borderless, .resizable, .miniaturizable],
            backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        let editor = SquirrelNativeWindowView(workspace: workspace, frame: bounds)
        window.contentView = editor
        window.makeFirstResponder(editor.editorHostView.textView)
        // SwiftUI starts the folder listing task when the host enters a visible window.
        window.alphaValue = 0
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        func render(_ view: NSView, as name: String) throws {
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
            view.layoutSubtreeIfNeeded()
            view.displayIfNeeded()
            guard let path = ProcessInfo.processInfo.environment["SQUIRREL_SCREENSHOTS"] else { return }
            let directory = URL(fileURLWithPath: path, isDirectory: true)
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try png.write(to: directory.appendingPathComponent(name + ".png"), options: .atomic)
        }

        workspace.uiLanguage = .en
        workspace.theme = .tokyoNight
        window.appearance = NSAppearance(named: .darkAqua)
        workspace.selectTab(try XCTUnwrap(workspace.tabs.first?.id))
        editor.refreshAllUI()
        try render(editor, as: "swift")
        XCTAssertEqual(editor.editorHostView.textView.string, swift)
        XCTAssertFalse(editor.editorHostView.isRTLGutter)

        workspace.folderURL = nil
        workspace.uiLanguage = .ar
        workspace.theme = .purePaper
        workspace.fontSize = 19
        window.appearance = NSAppearance(named: .aqua)
        workspace.selectTab(try XCTUnwrap(workspace.tabs.dropFirst().first?.id))
        editor.refreshAllUI()
        try render(editor, as: "arabic")
        XCTAssertEqual(editor.editorHostView.textView.string, notes)
        XCTAssertTrue(editor.editorHostView.isRTLGutter)
        let grammar = try XCTUnwrap(workspace.activeTab?.grammarFamily)
        XCTAssertTrue(SquirrelNativeBridge.lexVisibleSlice(notes, grammar: grammar).isEmpty)
        let prefix = "Vega 2026 سماء 🌙 https://example.org/ "
        let spans = SquirrelNativeBridge.lexVisibleSlice(prefix + "`sky`", grammar: grammar)
        XCTAssertEqual(spans.count, 1)
        XCTAssertEqual(try XCTUnwrap(spans.first?.start), UInt32(prefix.utf16.count))

        workspace.findQuery = "السماء"
        workspace.replaceText = "الأفق"
        workspace.recomputeSearchMatches()
        XCTAssertEqual(workspace.searchMatches.count, 2)
        let search = NSHostingView(
            rootView: PopoverSurface(workspace: workspace, content: SearchPopoverView(state: workspace)))
        let panel = SquirrelSingleWindow(
            contentRect: NSRect(origin: .zero, size: search.fittingSize),
            styleMask: [.borderless], backing: .buffered, defer: false)
        panel.appearance = window.appearance
        panel.contentView = search
        try render(search, as: "search")
    }
}
