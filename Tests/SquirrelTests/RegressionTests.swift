import AppKit
import XCTest

@testable import SquirrelApp

final class RegressionTests: XCTestCase {
    typealias Bridge = SquirrelNativeBridge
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
    func file(_ name: String, _ contents: Data) throws -> URL {
        let url = root.appendingPathComponent(name)
        try contents.write(to: url)
        return url
    }

    func testEncodingsAndEOL() throws {
        for encoding in SquirrelEncodingOption.allCases where encoding != .binaryHex {
            for ending in SquirrelLineEndingOption.allCases {
                let value = encoding == .latin1 ? "café\nfin" : "السلام\nعليكم"
                let data = try encoding.encoded(value, endings: ending)
                let url = try file("example.txt", data)
                let doc = try Bridge.loadDocument(from: url)
                XCTAssertEqual(doc.text, value)
                XCTAssertEqual(doc.encoding, encoding)
                XCTAssertEqual(doc.lineEnding, ending)
                try Bridge.saveDocument(doc, to: url)
                XCTAssertEqual(try Data(contentsOf: url), data)
            }
        }
        XCTAssertThrowsError(try SquirrelEncodingOption.latin1.encoded("العربية", endings: .lf))
    }
    func testFileModesAndLink() throws {
        for mode in [0o600, 0o755] {
            let url = try file("example.sh", Data("a".utf8))
            try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
            let link = root.appendingPathComponent("link-\(mode)")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: url)
            var doc = try Bridge.loadDocument(from: link)
            doc.text = "edited"
            try Bridge.saveDocument(doc, to: link)
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), url.path)
            XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "edited")
            XCTAssertEqual(
                try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int, mode)
        }
    }
    func testProtectBinaryMixedAndExternal() throws {
        for data in [
            Data([0xff, 0xfe, 65]), Data([0xef, 0xbb, 0xbf, 0xff]), Data([65, 0, 66]),
            Data("A\r\nB\n".utf8),
            Data(repeating: 65, count: 16384) + Data([0, 1]),
            Data([0xff, 0xfe, 0, 0, 65, 0, 0, 0]), // UTF-32 LE cannot be edited as UTF-16.
            Data([0xef, 0xbb, 0xbf, 65, 0, 66]),
            Data([0xff, 0xfe, 0, 0xd8]), // Unpaired high surrogate.

        ] {
            let url = try file("input", data)
            let doc = try Bridge.loadDocument(from: url)
            XCTAssertThrowsError(try Bridge.saveDocument(doc, to: url))
            XCTAssertEqual(try Data(contentsOf: url), data)
        }
        let url = try file("sample", Data("v1".utf8))
        let doc = try Bridge.loadDocument(from: url)
        try Data("external".utf8).write(to: url)
        XCTAssertThrowsError(try Bridge.saveDocument(doc, to: url))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "external")
    }
    func testLottieRoundTrip() throws {
        let dir = root.appendingPathComponent("animations")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        let source = #"{"nm":""# + String(repeating: "x", count: 300000) + #""}"#
        try Data(source.utf8).write(to: dir.appendingPathComponent("main.json"))
        let manifest = try file("manifest.json", Data("{}".utf8))
        let process = Process()
        process.currentDirectoryURL = root
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = [
            "-q", "archive.lottie", "animations/main.json", manifest.lastPathComponent,
        ]
        try process.run()
        process.waitUntilExit()
        let url = root.appendingPathComponent("archive.lottie")
        var doc = try Bridge.loadDocument(from: url)
        XCTAssertEqual(doc.text, source)
        doc.text = #"{"nm":"new"}"#
        try Bridge.saveDocument(doc, to: url)
        XCTAssertEqual(try Bridge.loadDocument(from: url).text, doc.text)
        XCTAssertEqual(try Data(contentsOf: url).prefix(2), Data([80, 75]))
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        check.arguments = ["-tqq", url.path, "manifest.json"]
        try check.run()
        check.waitUntilExit()
        XCTAssertEqual(check.terminationStatus, 0)
        doc = try Bridge.loadDocument(from: url)
        doc.text = "{"
        XCTAssertThrowsError(try Bridge.saveDocument(doc, to: url))
    }

    func testNonoverlapAndUnicodeSearch() {
        XCTAssertEqual(
            Bridge.searchMatches(in: "aaaa", query: "aa"),
            [NSRange(location: 0, length: 2), NSRange(location: 2, length: 2)])
        XCTAssertEqual(Bridge.searchMatches(in: "CAFÉ café", query: "café").count, 2)
        XCTAssertEqual(Bridge.searchMatches(in: "😄 نص نص", query: "نص").map(\.location), [3, 6])
        XCTAssertEqual(
            Bridge.searchMatches(
                in: String(repeating: "ab ", count: 5001) + "a", query: "a", wholeWord: true
            ).count, 1)
        XCTAssertEqual(Bridge.searchMatches(in: "عَربي", query: "ع", wholeWord: true).count, 0)
    }
    func testIncrementalIndex() {
        let text = NSMutableString(string: "واحد\n🙂\nthree\n")
        let index = LineIndex()
        index.reset(text as String)
        for (location, length, content) in [
            (0, 0, "x\ny\n"), (4, 5, ""), (0, 2, "abc\n"), (0, 0, "🇸🇦\n"),
        ] {
            text.replaceCharacters(in: NSRange(location: location, length: length), with: content)
            index.update(
                text, range: NSRange(location: location, length: content.utf16.count),
                delta: content.utf16.count - length)
            let full = LineIndex()
            full.reset(text as String)
            XCTAssertEqual(index.starts, full.starts)
            XCTAssertEqual(index.position(text.length).line, full.count)
        }
    }

    @MainActor func testIndependentDraftsAndConflicts() throws {
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        for value in ["أولى", "ثانية"] {
            ws.handleLiveTextEdit(tabID: ws.activeTab!.id, updatedText: value)
            ws.createNewDocument()
        }
        ws.flushAllAutoSaves()
        XCTAssertEqual(Set(store.restore().map(\.text)), Set(["أولى", "ثانية"]))
        let url = try file("work.txt", Data("one".utf8))
        ws.autoSaveWritesFiles = true
        ws.openFile(url)
        ws.handleLiveTextEdit(tabID: ws.activeTab!.id, updatedText: "two")
        try Data("three".utf8).write(to: url)
        ws.flushAllAutoSaves()
        XCTAssertNotNil(ws.activeTab?.saveError)
        XCTAssertTrue(ws.activeTab!.isDirty)
        XCTAssertEqual(store.restore().count, 3)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "three")
    }

    @MainActor func testAutoSaveOff() throws {
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        ws.autoSaveWritesFiles = true
        let url = try file("work.txt", Data("one".utf8))
        ws.openFile(url)
        ws.autoSaveDelaySeconds = 0.3
        ws.handleLiveTextEdit(tabID: ws.activeTab!.id, updatedText: "two")
        ws.autoSaveEnabled = false
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "one")
        ws.autoSaveEnabled = true
        ws.flushAllAutoSaves()
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "two")
    }

    @MainActor func testActualEditingAndUndo() throws {
        let _ = NSApplication.shared
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        ws.autoSaveEnabled = false
        let bounds = NSRect(x: 0, y: 0, width: 740, height: 540)
        let window = SquirrelSingleWindow(
            contentRect: bounds, styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
        let view = SquirrelNativeWindowView(workspace: ws, frame: bounds)
        window.contentView = view
        let tv = view.editorHostView.textView
        window.makeFirstResponder(tv)
        func tick() { RunLoop.current.run(until: Date().addingTimeInterval(0.055)) }
        let url = try file("example.txt", Data(String(repeating: "a", count: 5001).utf8))
        ws.openFile(url)
        ws.findQuery = "a"
        ws.replaceText = "b"
        ws.replaceAll()
        tick()
        XCTAssertEqual(tv.string, String(repeating: "b", count: 5001))
        XCTAssertTrue(ws.searchMatches.isEmpty)
        let old = ws.activeTab!.id
        ws.createNewDocument()
        tick()
        for ch in ["\"", "a", "b", "c", "\""] {
            tv.insertText(ch, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        XCTAssertEqual(tv.string, "\"abc\"")
        ws.selectTab(old)
        tick()
        XCTAssertTrue(tv.undoManager?.canUndo == true)
        ws.editorController.performUndo()
        tick()
        XCTAssertEqual(tv.string, String(repeating: "a", count: 5001))
        tv.setSelectedRange(NSRange(location: 5, length: 0))
        tv.insertNewline(nil)
        XCTAssertEqual(view.editorHostView.gutterView.index.starts, [0, 6])
    }
    @MainActor func testRichCopiesAndAutoRecovery() throws {
        _ = NSApplication.shared
        let attribute = NSAttributedString(
            string: "Example",
            attributes: [
                .font: NSFont.boldSystemFont(ofSize: 24), .foregroundColor: NSColor.red, .underlineStyle: 1,
            ])
        for (ext, type) in Bridge.richTypes where ext != "doc" {
            let original = try attribute.data(
                from: NSRange(location: 0, length: attribute.length),
                documentAttributes: [.documentType: type])
            let file = try file("source." + ext, original)
            let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
            let view = SquirrelNativeWindowView(
                workspace: ws, frame: NSRect(x: 0, y: 0, width: 800, height: 520))
            ws.openFile(file)
            let tv = view.editorHostView.textView
            tv.setSelectedRange(NSRange(location: tv.string.utf16.count, length: 0))
            tv.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
            ws.flushAllAutoSaves()
            XCTAssertNil(ws.activeTab?.saveError)
            XCTAssertEqual(try Data(contentsOf: file), original)
            let doc = try XCTUnwrap(ws.activeTab)
            let recovery = try XCTUnwrap(store.restore().first(where: { $0.id == doc.id }))
            XCTAssertTrue(recovery.text.contains("!"))
            let copy = root.appendingPathComponent("new." + ext)
            try Bridge.saveDocument(doc, to: copy)
            let saved = try Bridge.loadDocument(from: copy)
            let rich = try XCTUnwrap(saved.formattedText)
            XCTAssertTrue(rich.string.contains("!"))
            let font = try XCTUnwrap(rich.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
            XCTAssertTrue(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
            XCTAssertEqual(font.pointSize, 24, accuracy: 0.1)
            XCTAssertNotNil(rich.attribute(.underlineStyle, at: 0, effectiveRange: nil))
            store.remove(doc.id)
        }
    }

    @MainActor func testLargeFastSwitchAndRapidSave() throws {
        _ = NSApplication.shared
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        ws.autoSaveWritesFiles = true
        let view = SquirrelNativeWindowView(
            workspace: ws, frame: NSRect(x: 0, y: 0, width: 760, height: 560))
        let data = Data(String(repeating: "let item = 42\n", count: 65536).utf8)
        let url = try file("test.swift", data)
        ws.openFile(url)
        let deadline = Date().addingTimeInterval(5)
        while ws.activeTab?.fileURL == nil && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        let id = try XCTUnwrap(ws.activeTab?.id)
        let tv = view.editorHostView.textView
        XCTAssertEqual(tv.string.utf8.count, data.count)
        tv.setSelectedRange(NSRange(location: data.count, length: 0))
        tv.insertText("A", replacementRange: NSRange(location: NSNotFound, length: 0))
        ws.saveInBackground()
        tv.insertText("ب", replacementRange: NSRange(location: NSNotFound, length: 0))
        ws.createNewDocument()
        ws.flushAllAutoSaves()
        XCTAssertEqual(try Data(contentsOf: url), data + Data("Aب".utf8))
        ws.selectTab(id)
        XCTAssertTrue(tv.string.hasSuffix("Aب"))
        XCTAssertFalse(ws.activeTab!.isDirty)
    }

    @MainActor func testSearchOrderingAndOverlap() throws {
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        ws.autoSaveEnabled = false
        ws.handleLiveTextEdit(tabID: ws.activeTab!.id, updatedText: "aaaa")
        ws.findQuery = "aa"
        ws.findNext()
        XCTAssertEqual(ws.activeMatchIndex, 0)
        ws.findNext()
        XCTAssertEqual(ws.activeMatchIndex, 1)
        ws.replaceText = "X"
        ws.replaceAll()
        XCTAssertEqual(ws.activeTab?.text, "XX")
        XCTAssertTrue(ws.searchMatches.isEmpty)
    }

    func testRandomizedBilingualLineIndex() {
        let text = NSMutableString(string: "سلام\nhello\n🌙")
        let index = LineIndex()
        index.reset(text as String)
        var seed: UInt64 = 20261213
        func choose(_ count: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1
            return Int(seed >> 32) % count
        }
        let samples = ["", "نصّ", "🌙", "abc", "\n", "a\nب\n", "👩🏽‍💻\n"]
        for _ in 0..<500 {
            let value = text as String
            let offsets = value.indices.map { $0.utf16Offset(in: value) } + [text.length]
            let start = choose(offsets.count)
            let end = min(offsets.count - 1, start + choose(3))
            let old = NSRange(location: offsets[start], length: offsets[end] - offsets[start])
            let sample = samples[choose(samples.count)]
            text.replaceCharacters(in: old, with: sample)
            index.update(text, range: NSRange(location: old.location, length: sample.utf16.count),
                         delta: sample.utf16.count - old.length)
            let rebuilt = LineIndex()
            rebuilt.reset(text as String)
            XCTAssertEqual(index.starts, rebuilt.starts)
            XCTAssertEqual(index.length, text.length)
        }
    }

    @MainActor func testBilingualLargeFileRoundTrip() throws {
        _ = NSApplication.shared
        let ws = SquirrelWorkspaceState(defaults: defaults, drafts: store)
        ws.autoSaveWritesFiles = true
        let editor = SquirrelNativeWindowView(
            workspace: ws, frame: NSRect(x: 0, y: 0, width: 900, height: 550))
        let line = "مساء الخير 🌙 — Swift 6 | العربية والإنجليزية\n"
        let rows = 65_536
        let original = String(repeating: line, count: rows)
        let disk = { (value: String) in Data(value.replacingOccurrences(of: "\n", with: "\r\n").utf8) }
        let url = try file("سماء الليل.txt", disk(original))
        ws.openFile(url)
        let deadline = Date().addingTimeInterval(15)
        while ws.activeTab?.fileURL == nil && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        XCTAssertEqual(ws.activeTab?.lineEnding, .crlf)
        let tv = editor.editorHostView.textView
        XCTAssertEqual(tv.string, original)
        let id = try XCTUnwrap(ws.selectedTabID)
        let expected = NSMutableString(string: original)
        for (offset, addition) in [(original.utf16.count, "End"), (line.utf16.count * (rows / 2), "وسط\n"), (0, "بداية\n")] {
            tv.setSelectedRange(NSRange(location: offset, length: 0))
            tv.insertText(addition, replacementRange: NSRange(location: NSNotFound, length: 0))
            expected.insert(addition, at: offset)
            ws.saveInBackground()
        }
        ws.createNewDocument()
        ws.flushAllAutoSaves()
        ws.selectTab(id)
        XCTAssertEqual(tv.string, expected as String)
        XCTAssertEqual(try Data(contentsOf: url), disk(expected as String))
        XCTAssertEqual(try Bridge.loadDocument(from: url).text, expected as String)
        XCTAssertFalse(ws.activeTab?.isDirty ?? true)
    }
}
