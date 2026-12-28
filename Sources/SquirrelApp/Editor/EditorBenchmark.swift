import AppKit

/// Runs only on explicit request, in a private workspace. No sampling loop in normal use.
@MainActor
func runEditorBenchmark() throws {
    _ = NSApplication.shared
    let suite = "com.squirrel.benchmark." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: root)
    }
    let ws = SquirrelWorkspaceState(defaults: defaults, drafts: DraftStore(folder: root))
    ws.autoSaveEnabled = CommandLine.arguments.contains("--autosave")
    ws.autoSaveWritesFiles = ws.autoSaveEnabled
    ws.syntaxColoringEnabled = CommandLine.arguments.contains("--syntax")
    let bounds = NSRect(x: 0, y: 0, width: 900, height: 540)
    let window = SquirrelSingleWindow(
        contentRect: bounds, styleMask: [.borderless, .resizable], backing: .buffered, defer: false)
    let view = SquirrelNativeWindowView(workspace: ws, frame: bounds)
    window.contentView = view
    window.isOpaque = false
    window.backgroundColor = .clear
    let tv = view.editorHostView.textView
    window.makeFirstResponder(tv)
    func tick(_ seconds: Double) { RunLoop.current.run(until: Date().addingTimeInterval(seconds)) }
    func cpuTime() -> Double {
        var r = rusage()
        getrusage(RUSAGE_SELF, &r)
        return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(
            r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6
    }
    func idle(_ phase: String) {
        tick(1.5)
        let start = ProcessInfo.processInfo.systemUptime
        let cpu = cpuTime()
        tick(3)
        let percent = (cpuTime() - cpu) * 100 / (ProcessInfo.processInfo.systemUptime - start)
        print(
            String(
                format: "Idle %@ CPU=%.3f%% footprint=%.2f MiB", phase, percent,
                SquirrelNativeBridge.currentMemoryMB()))
        fflush(stdout)
    }
    if CommandLine.arguments.contains("--idle") {
        window.center()
        window.orderFront(nil)
        idle("visible")
        let file = root.appendingPathComponent("idle.swift")
        try String(repeating: "let value = 123\n", count: 262144).write(
            to: file, atomically: true, encoding: .utf8)
        ws.openFile(file)
        tick(0.5)
        precondition(tv.textStorage?.length == 4_194_304)
        idle("4MiB")
        window.orderOut(nil)
        idle("hidden")
        return
    }
    print("Editor syntax=\(ws.syntaxColoringEnabled) autosave=\(ws.autoSaveEnabled)")
    for rows in [256, 4096, 16384, 65536, 262144] {
        try autoreleasepool {
            let file = root.appendingPathComponent("speed-\(rows).swift")
            let line = String(repeating: "abcdefg ", count: 7) + "1234567\n"
            try String(repeating: line, count: rows).write(to: file, atomically: true, encoding: .utf8)
            let start = ProcessInfo.processInfo.systemUptime
            ws.openFile(file)
            while ws.activeTab?.fileURL?.lastPathComponent != file.lastPathComponent,
                ProcessInfo.processInfo.systemUptime - start < 15
            { tick(0.005) }
            precondition(tv.textStorage?.length == rows * 64)
            view.layoutSubtreeIfNeeded()
            let open = (ProcessInfo.processInfo.systemUptime - start) * 1000
            tick(0.15)
            tv.setSelectedRange(NSRange(location: rows * 64, length: 0))
            tick(0.15)
            var ms = [Double]()
            for _ in 0..<7 {
                let t = ProcessInfo.processInfo.systemUptime
                tv.insertText("a", replacementRange: NSRange(location: NSNotFound, length: 0))
                ms.append((ProcessInfo.processInfo.systemUptime - t) * 1000)
                tick(0.1)
            }
            precondition(
                tv.textStorage?.length == rows * 64 + 7
                    && view.editorHostView.gutterView.index.count == rows + 1)
            tick(0.35)
            print(
                String(
                    format: "bytes=%d open=%.2f ms median=%.2f ms footprint=%.2f MiB", rows * 64, open,
                    ms.sorted()[3], SquirrelNativeBridge.currentMemoryMB()),
                ms.map { String(format: "%.3f", $0) }.joined(separator: ","))
            fflush(stdout)
            if ws.autoSaveEnabled {
                ws.flushAllAutoSaves()
                precondition(ws.activeTab?.isDirty == false)
                let saved = try Data(contentsOf: file)
                precondition(saved.count == rows * 64 + 7 && saved.suffix(7).allSatisfy { $0 == 97 })
            } else {
                // Generated benchmark data only.
                ws.tabs[ws.activeTabIndex!].isDirty = false
            }
            ws.closeTab(ws.selectedTabID!)
            tick(0.05)
        }
    }
}
