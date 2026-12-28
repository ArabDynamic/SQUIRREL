import AppKit
import XCTest

@testable import SquirrelApp

/// Measures what the editor lays out and can scroll to for large documents.
final class LayoutProbeTests: XCTestCase {
    @MainActor final class Rig {
        let root: URL
        let defaults: UserDefaults
        let ws: SquirrelWorkspaceState
        let window: SquirrelSingleWindow
        let view: SquirrelNativeWindowView
        var host: SquirrelEditorHostNSView { view.editorHostView }
        var tv: SquirrelSmartNSTextView { host.textView }
        var sv: NSScrollView { host.scrollView }

        init(_ prepare: (UserDefaults) -> Void = { _ in }) throws {
            _ = NSApplication.shared
            root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defaults = UserDefaults(suiteName: root.lastPathComponent)!
            prepare(defaults)
            ws = SquirrelWorkspaceState(
                defaults: defaults, drafts: DraftStore(folder: root.appendingPathComponent("drafts")))
            ws.autoSaveEnabled = false
            let bounds = NSRect(x: 0, y: 0, width: 900, height: 700)
            window = SquirrelSingleWindow(
                contentRect: bounds, styleMask: [.borderless, .resizable], backing: .buffered,
                defer: false)
            view = SquirrelNativeWindowView(workspace: ws, frame: bounds)
            view.autoresizingMask = [.width, .height]
            window.contentView = view
            window.alphaValue = 0
            window.orderBack(nil)
            window.makeFirstResponder(view.editorHostView.textView)
        }

        func finish() {
            window.orderOut(nil)
            defaults.removePersistentDomain(forName: root.lastPathComponent)
            try? FileManager.default.removeItem(at: root)
        }

        func tick(_ seconds: Double = 0.25) {
            RunLoop.current.run(until: Date().addingTimeInterval(seconds))
        }

        func resize(_ width: CGFloat, _ height: CGFloat) {
            window.setContentSize(NSSize(width: width, height: height))
            view.layoutSubtreeIfNeeded()
        }

        func open(_ name: String, _ text: String) throws {
            let url = root.appendingPathComponent(name)
            try Data(text.utf8).write(to: url)
            ws.openFile(url)
            let deadline = Date().addingTimeInterval(15)
            while ws.activeTab?.fileURL?.lastPathComponent != name && Date() < deadline { tick(0.01) }
        }

        private func r(_ rect: NSRect) -> String {
            String(
                format: "(%.0f,%.0f %.0fx%.0f)", rect.minX, rect.minY, min(rect.width, 1e9),
                min(rect.height, 1e9))
        }
        private func z(_ size: NSSize) -> String {
            String(format: "%.0fx%.0f", min(size.width, 1e9), min(size.height, 1e9))
        }

        func probe(_ label: String) {
            tick()
            view.layoutSubtreeIfNeeded()
            guard let lm = tv.layoutManager, let tc = tv.textContainer, let storage = tv.textStorage
            else {
                print("DIAG \(label) no TextKit 1 objects")
                return
            }
            let inset = tv.textContainerInset
            let clip = sv.contentView
            let lazyFrame = tv.frame
            let lazyContainer = tc.size

            // What the user gets from Cmd+Down before any forced layout.
            tv.scrollToEndOfDocument(nil)
            tick()
            let glyphs = lm.numberOfGlyphs
            var lastLineVisible = true
            if glyphs > 0 {
                var last = lm.lineFragmentRect(forGlyphAt: glyphs - 1, effectiveRange: nil)
                last.origin.y += inset.height
                lastLineVisible = tv.visibleRect.intersects(last)
            }
            print("DIAG \(label) END lastLineVisible=\(lastLineVisible) frameH=\(Int(tv.frame.height))")

            // The way the app itself reveals the end of the document.
            tv.scrollRangeToVisible(NSRange(location: storage.length, length: 0))
            tick()
            let reachedY = tv.visibleRect.maxY
            let afterScrollFrame = tv.frame

            // Ground truth after complete layout.
            lm.ensureLayout(for: tc)
            let used = lm.usedRect(for: tc)
            let needHeight = used.maxY + inset.height * 2
            let needWidth = used.maxX + inset.width * 2
            tick()
            let finalFrame = tv.frame
            let visibleWidth = clip.bounds.width
            var parts: [String] = ["DIAG", label]
            parts.append("len=\(storage.length)")
            parts.append("wrap=\(ws.wordWrap)")
            parts.append("host=" + r(host.frame))
            parts.append("gutter=" + r(host.gutterView.frame))
            parts.append("sv=" + r(sv.frame))
            parts.append("clip=" + r(clip.frame))
            parts.append("tvLazy=" + r(lazyFrame))
            parts.append("tvAfterScroll=" + r(afterScrollFrame))
            parts.append("tvFinal=" + r(finalFrame))
            parts.append("tcLazy=" + z(lazyContainer))
            parts.append("tc=" + z(tc.size))
            parts.append("used=" + r(used))
            parts.append("min=" + z(tv.minSize))
            parts.append("max=" + z(tv.maxSize))
            parts.append("vres=\(tv.isVerticallyResizable)")
            parts.append("hres=\(tv.isHorizontallyResizable)")
            parts.append("mask=\(tv.autoresizingMask.rawValue)")
            parts.append("wTracks=\(tc.widthTracksTextView)")
            parts.append("hTracks=\(tc.heightTracksTextView)")
            parts.append("hScroller=\(sv.hasHorizontalScroller)")
            print(parts.joined(separator: " "))

            let reachable: CGFloat = max(reachedY, lazyFrame.height)
            let missingLazy: CGFloat = max(0, needHeight - reachable)
            let missingFinal: CGFloat = max(0, needHeight - finalFrame.height)
            let hiddenRight: CGFloat = sv.hasHorizontalScroller ? 0 : max(0, needWidth - visibleWidth)
            let unreachableRight: CGFloat = max(0, needWidth - finalFrame.width)
            var result: [String] = ["DIAG", label, "RESULT"]
            result.append(String(format: "needH=%.0f", needHeight))
            result.append(String(format: "lazyH=%.0f", lazyFrame.height))
            result.append(String(format: "reachedY=%.0f", reachedY))
            result.append(String(format: "finalH=%.0f", finalFrame.height))
            result.append(String(format: "missingBottomLazy=%.0f", missingLazy))
            result.append(String(format: "missingBottomFinal=%.0f", missingFinal))
            result.append(String(format: "needW=%.0f", min(needWidth, 1e9)))
            result.append(String(format: "tvW=%.0f", finalFrame.width))
            result.append(String(format: "visibleW=%.0f", visibleWidth))
            result.append(String(format: "hiddenRightNoScroller=%.0f", min(hiddenRight, 1e9)))
            result.append(String(format: "unreachableRight=%.0f", min(unreachableRight, 1e9)))
            print(result.joined(separator: " "))
            fflush(stdout)
        }
    }

    static func sampleCode(lines count: Int) -> String {
        var lines = [String]()
        lines.reserveCapacity(count)
        for i in 0..<count {
            if i % 97 == 0 {
                lines.append(
                    "let wide\(i) = \"" + String(repeating: "wide code line ", count: 40)
                        + "\" // نهاية السطر")
            } else {
                lines.append("    func item\(i)() -> Int { return \(i) } // تعليق")
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    @MainActor func testLargeCodeGeometry() throws {
        let rig = try Rig()
        defer { rig.finish() }
        let tv = rig.tv
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let scroller = NSScroller.preferredScrollerStyle.rawValue
        let textKit2 = tv.textLayoutManager != nil
        print("DIAG env os=\(os) scrollerStyle=\(scroller) textKit2=\(textKit2)")
        rig.probe("empty")
        let code = Self.sampleCode(lines: 4000)
        try rig.open("Large.swift", code)
        for second in 1...4 {
            rig.tick(1)
            print("DIAG idle second=\(second) frameH=\(Int(tv.frame.height))")
        }
        rig.probe("open-wrap")
        rig.resize(620, 480)
        rig.probe("wrap-shrink")
        rig.resize(1300, 900)
        rig.probe("wrap-grow")
        rig.ws.fontSize = 20
        rig.probe("wrap-font20")
        rig.ws.fontSize = 14
        rig.ws.wordWrap = false
        rig.probe("nowrap")
        rig.resize(700, 500)
        rig.probe("nowrap-shrink")
        rig.resize(1100, 800)
        rig.probe("nowrap-grow")
        rig.ws.wordWrap = true
        rig.probe("rewrap")
        rig.resize(900, 700)
        rig.probe("rewrap-resize")

        let first = try XCTUnwrap(rig.ws.selectedTabID)
        rig.ws.createNewDocument()
        rig.probe("untitled-empty")
        tv.insertText(code, replacementRange: NSRange(location: NSNotFound, length: 0))
        rig.probe("untitled-insert")
        if ProcessInfo.processInfo.environment["CI"] != nil {
            rig.ws.createNewDocument()
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
            tv.paste(nil)
            rig.probe("untitled-paste")
            XCTAssertEqual(tv.string, code)
        }
        rig.ws.selectTab(first)
        rig.probe("switch-back")

        try rig.open("Huge.swift", Self.sampleCode(lines: 30000))
        rig.probe("huge-open")
        rig.ws.folderURL = rig.root
        rig.probe("huge-sidebar")
        rig.ws.showLineNumbers = false
        rig.probe("huge-no-gutter")
        rig.ws.showLineNumbers = true
        rig.ws.folderURL = nil

        let prose = String(
            repeating: "هذا سطر عربي طويل يُستخدم لقياس الالتفاف والاتجاه داخل المحرّر مع English words.\n",
            count: 600)
        try rig.open("مقال.txt", prose)
        rig.probe("arabic-wrap")
        rig.ws.wordWrap = false
        rig.probe("arabic-nowrap")
        rig.ws.wordWrap = true
        rig.probe("arabic-rewrap")
    }

    @MainActor func testLaunchWithoutWrap() throws {
        let rig = try Rig { $0.set(false, forKey: "sq.wordWrap") }
        defer { rig.finish() }
        rig.probe("launch-nowrap-empty")
        try rig.open("Large.swift", Self.sampleCode(lines: 4000))
        rig.probe("launch-nowrap-open")
        rig.resize(640, 480)
        rig.probe("launch-nowrap-shrink")
        rig.ws.wordWrap = true
        rig.probe("launch-nowrap-then-wrap")
    }
}
