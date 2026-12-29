import AppKit
import XCTest

@testable import SquirrelApp

/// Editing commands, autosave targets and the checks made before a file is opened.
final class EditingTests: XCTestCase {
    var root: URL!
    var defaults: UserDefaults!
    var store: DraftStore { DraftStore(folder: root.appendingPathComponent("drafts")) }
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: root.lastPathComponent)!
    }
    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: root.lastPathComponent)
        try FileManager.default.removeItem(at: root)
    }
    func file(_ name: String, _ text: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }
    func tick() { RunLoop.current.run(until: Date().addingTimeInterval(0.055)) }

    @MainActor func editor() -> (SquirrelWorkspaceState, SquirrelNativeWindowView, NSWindow) {
        _ = NSApplication.shared
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        ws.autoSaveEnabled = false
        let bounds = NSRect(x: 0, y: 0, width: 740, height: 540)
        let window = SquirrelSingleWindow(
            contentRect: bounds, styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        let view = SquirrelNativeWindowView(workspace: ws, frame: bounds)
        window.contentView = view
        window.makeFirstResponder(view.editorHostView.textView)
        return (ws, view, window)
    }

    @MainActor func testTabShiftsSelectedLines() throws {
        let (ws, view, window) = editor()
        _ = window
        let tv = view.editorHostView.textView
        let text = "one\n  two\n\nthree\nfour"
        tv.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        tick()
        let selection = NSRange(location: 1, length: 13)
        tv.setSelectedRange(selection)
        tv.insertTab(nil)
        let indented = "    one\n      two\n\n    three\nfour"
        XCTAssertEqual(tv.string, indented)
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 5, length: 21))
        XCTAssertEqual(view.editorHostView.gutterView.index.starts, [0, 8, 18, 19, 29])
        tick()
        tv.insertBacktab(nil)
        XCTAssertEqual(tv.string, text)
        XCTAssertEqual(tv.selectedRange(), selection)
        tick()
        ws.editorController.performUndo()
        tick()
        XCTAssertEqual(tv.string, indented)

        // A selection that ends at the start of a line leaves that line alone.
        tv.setSelectedRange(NSRange(location: 0, length: 8))
        tv.insertBacktab(nil)
        XCTAssertEqual(tv.string, "one\n      two\n\n    three\nfour")
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 0, length: 4))

        // Inside one line, Tab still types.
        tv.setSelectedRange(NSRange(location: 1, length: 1))
        tv.insertTab(nil)
        XCTAssertTrue(tv.string.hasPrefix("o    e\n"))
        tv.setSelectedRange(NSRange(location: 6, length: 0))
        tv.insertBacktab(nil)
        XCTAssertTrue(tv.string.hasPrefix("o    e\n"))

        ws.insertSpacesForTab = false
        view.refreshAllUI()
        tv.setSelectedRange(NSRange(location: 0, length: tv.string.utf16.count))
        tv.insertTab(nil)
        XCTAssertEqual(tv.string, "\to    e\n\t      two\n\n\t    three\n\tfour")
        tv.insertBacktab(nil)
        XCTAssertEqual(tv.string, "o    e\n      two\n\n    three\nfour")
    }

    @MainActor func testLineCommandsKeepCombiningMarks() throws {
        let (_, view, window) = editor()
        _ = window
        let tv = view.editorHostView.textView
        // A mark that follows a space joins it into one Character. The commands must not move it.
        let text = "  \u{064B}نص\n  \u{0301}b"
        func units() -> [UInt16] { Array(tv.string.utf16) }
        tv.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertEqual(units(), Array(text.utf16))
        tv.setSelectedRange(NSRange(location: 0, length: text.utf16.count))
        tv.outdentSelectedLines()
        XCTAssertEqual(units(), Array("\u{064B}نص\n\u{0301}b".utf16))
        tv.indentSelectedLines()
        XCTAssertEqual(units(), Array("    \u{064B}نص\n    \u{0301}b".utf16))
        tv.outdentSelectedLines()
        tv.commentStyle = SquirrelCommentStyle(open: "<!--", close: "-->")
        tv.toggleCommentOnSelectedLines()
        XCTAssertEqual(units(), Array("<!-- \u{064B}نص -->\n<!-- \u{0301}b -->".utf16))
        tv.toggleCommentOnSelectedLines()
        XCTAssertEqual(units(), Array("\u{064B}نص\n\u{0301}b".utf16))
    }

    @MainActor func testToggleComment() throws {
        let (ws, view, window) = editor()
        _ = window
        let tv = view.editorHostView.textView
        func language(_ ext: String) throws -> String {
            try XCTUnwrap(
                ws.supportedFormats.first { $0.extensions.components(separatedBy: ", ").contains(ext) }
            ).name
        }
        func style(_ title: String, _ ext: String) throws -> SquirrelCommentStyle? {
            SquirrelCommentStyle.resolve(
                title: title, languageName: try language(ext), formats: ws.supportedFormats)
        }
        XCTAssertEqual(try style("a.py", "py"), SquirrelCommentStyle(open: "#", close: nil))
        XCTAssertEqual(try style("Untitled.txt", "py"), SquirrelCommentStyle(open: "#", close: nil))
        XCTAssertEqual(try style("query.sql", "sql"), SquirrelCommentStyle(open: "--", close: nil))
        XCTAssertEqual(try style("page.html", "html"), SquirrelCommentStyle(open: "<!--", close: "-->"))
        XCTAssertEqual(try style("run.ps1", "ps1"), SquirrelCommentStyle(open: "#", close: nil))
        XCTAssertEqual(try style("menu.applescript", "applescript"), SquirrelCommentStyle(open: "--", close: nil))
        XCTAssertNil(try style("data.json", "json"))
        XCTAssertNil(try style("notes.txt", "txt"))

        let code = "func a() {\n    let x = 1\n\n        return\n}\n"
        ws.openFile(try file("a.swift", code))
        tick()
        XCTAssertEqual(tv.string, code)
        XCTAssertEqual(tv.commentStyle, SquirrelCommentStyle(open: "//", close: nil))
        let selection = NSRange(location: 17, length: 22)
        tv.setSelectedRange(selection)
        tv.toggleCommentOnSelectedLines()
        XCTAssertEqual(tv.string, "func a() {\n    // let x = 1\n\n    //     return\n}\n")
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 20, length: 25))
        tv.toggleCommentOnSelectedLines()
        XCTAssertEqual(tv.string, code)
        XCTAssertEqual(tv.selectedRange(), selection)

        // A caret comments its own line and stays on the same character.
        tv.setSelectedRange(NSRange(location: 2, length: 0))
        tv.toggleCommentOnSelectedLines()
        XCTAssertTrue(tv.string.hasPrefix("// func a() {\n"))
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 5, length: 0))
        tv.toggleCommentOnSelectedLines()
        XCTAssertEqual(tv.string, code)

        ws.openFile(try file("a.css", "a { }\n  b { }\n"))
        tick()
        tv.setSelectedRange(NSRange(location: 0, length: tv.string.utf16.count))
        tv.toggleCommentOnSelectedLines()
        XCTAssertEqual(tv.string, "/* a { } */\n/*   b { } */\n")
        tv.toggleCommentOnSelectedLines()
        XCTAssertEqual(tv.string, "a { }\n  b { }\n")
    }

    @MainActor func testCommentOpenedAboveTheViewportKeepsItsColor() throws {
        let (ws, view, window) = editor()
        _ = window
        let tv = view.editorHostView.textView
        let code = "/*\n" + String(repeating: "let value = 1\n", count: 400) + "*/\nlet after = 2\n"
        ws.openFile(try file("long.swift", code))
        tick()
        let manager = try XCTUnwrap(tv.layoutManager)
        let comment = ws.theme.syntaxColor(forTokenKind: 5)
        func color(_ location: Int) -> NSColor? {
            manager.temporaryAttribute(.foregroundColor, atCharacterIndex: location, effectiveRange: nil)
                as? NSColor
        }
        XCTAssertEqual(color(0), comment)
        // Line 300 is far below the comment's opening mark.
        let inside = 3 + 14 * 300
        tv.scrollRangeToVisible(NSRange(location: inside, length: 0))
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertGreaterThan(view.editorHostView.scrollView.contentView.bounds.minY, 2000)
        XCTAssertEqual(color(inside), comment)
        XCTAssertEqual(color(inside + 4), comment)
        let after = (code as NSString).range(of: "let after")
        tv.scrollRangeToVisible(after)
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        XCTAssertNotNil(color(after.location))
        XCTAssertNotEqual(color(after.location), comment)
    }

    @MainActor func testPastedLineEndingsBecomeNewlines() throws {
        let (_, view, window) = editor()
        _ = window
        let tv = view.editorHostView.textView
        tv.insertText("start\n", replacementRange: NSRange(location: NSNotFound, length: 0))
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        board.setString("a\r\nb\rc\n", forType: .string)
        XCTAssertTrue(tv.readSelection(from: board, type: .string))
        XCTAssertEqual(tv.string, "start\na\nb\nc\n")
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 12, length: 0))
        XCTAssertEqual(view.editorHostView.gutterView.index.starts, [0, 6, 8, 10, 12])
    }

    @MainActor func testGoToLine() throws {
        typealias Controller = SquirrelEditorBridgeController
        XCTAssertEqual(Controller.lineNumber(from: " 42 "), 42)
        XCTAssertEqual(Controller.lineNumber(from: "٤٢"), 42)
        for bad in ["", "0", "4a", "-3", "999999999999"] {
            XCTAssertNil(Controller.lineNumber(from: bad), bad)
        }
        let (ws, view, window) = editor()
        _ = window
        let tv = view.editorHostView.textView
        tv.insertText("one\nاثنان\nthree", replacementRange: NSRange(location: NSNotFound, length: 0))
        ws.editorController.jumpToLine(2)
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 4, length: 0))
        ws.editorController.jumpToLine(99)
        XCTAssertEqual(tv.selectedRange(), NSRange(location: 10, length: 0))
    }

    @MainActor func testAutosaveKeepsTheFileForAManualSave() throws {
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        XCTAssertTrue(ws.autoSaveEnabled)
        XCTAssertFalse(ws.autoSaveWritesFiles)
        let url = try file("work.txt", "one")
        ws.openFile(url)
        let id = try XCTUnwrap(ws.activeTab?.id)
        ws.handleLiveTextEdit(tabID: id, updatedText: "two")
        ws.flushAllAutoSaves()
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "one")
        XCTAssertEqual(ws.activeTab?.isDirty, true)
        XCTAssertNil(ws.activeTab?.saveError)
        XCTAssertEqual(store.restore().map(\.text), ["two"])

        XCTAssertTrue(ws.saveActiveDocument())
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "two")
        XCTAssertEqual(ws.activeTab?.isDirty, false)
        XCTAssertTrue(store.restore().isEmpty)

        // Turning the option on writes the draft that is already waiting.
        ws.handleLiveTextEdit(tabID: id, updatedText: "three")
        ws.flushAllAutoSaves()
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "two")
        ws.autoSaveWritesFiles = true
        ws.flushAllAutoSaves()
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "three")
        XCTAssertEqual(ws.activeTab?.isDirty, false)
        XCTAssertTrue(store.restore().isEmpty)
        XCTAssertTrue(defaults.bool(forKey: "sq.autoSaveWritesFiles"))
    }

    @MainActor func testLargeFilesNeedConfirmation() throws {
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        let url = try file("big.txt", "123456")
        ws.largeFileThreshold = 6
        var answers = [false, true]
        var asked = [Int64]()
        ws.confirmLargeFile = { _, size in
            asked.append(size)
            return answers.removeFirst()
        }
        ws.openFile(url)
        XCTAssertNil(ws.activeTab?.fileURL)
        ws.openFile(url)
        XCTAssertEqual(ws.activeTab?.text, "123456")
        XCTAssertEqual(asked, [6, 6])
        ws.largeFileThreshold = 7
        ws.openFile(try file("small.txt", "123456"))
        XCTAssertEqual(asked.count, 2)
        XCTAssertEqual(ws.tabs.count, 2)
    }

    @MainActor func testFirstLaunchLanguageFollowsTheMac() throws {
        XCTAssertEqual(AppUILanguage.language(forPreferred: ["ar-EG", "en-US"]), .ar)
        XCTAssertEqual(AppUILanguage.language(forPreferred: ["en-US", "ar"]), .en)
        XCTAssertEqual(AppUILanguage.language(forPreferred: []), .en)
        XCTAssertEqual(
            SquirrelWorkspaceState(defaults: defaults, drafts: store).uiLanguage, .systemDefault)
        defaults.set(AppUILanguage.systemDefault == .ar ? "en" : "ar", forKey: "sq.uiLanguage")
        XCTAssertNotEqual(
            SquirrelWorkspaceState(defaults: defaults, drafts: store).uiLanguage, .systemDefault)
    }
}
