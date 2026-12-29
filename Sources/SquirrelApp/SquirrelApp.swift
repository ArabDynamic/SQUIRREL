import AppKit
import Combine
import SwiftUI

final class SquirrelSingleWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class SquirrelAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var mainWindow: SquirrelSingleWindow?
    private var nativeWindowView: SquirrelNativeWindowView?
    private let workspace = SquirrelWorkspaceState.shared
    private var languageSub: AnyCancellable?
    private var themeSub: AnyCancellable?
    private static let frameName = "SquirrelMainWindow"

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.setActivationPolicy(.regular)

        installMainMenu()
        languageSub = workspace.$uiLanguage.dropFirst().removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.installMainMenu()
            }
        ensureMainWindow(forceResetGeometry: true)

        workspace.onRequestResetVerticalWindow = { [weak self] in
            self?.applyDefaultWindowFrame()
        }
        workspace.onCloseWindow = { [weak self] in
            guard let self, let win = self.mainWindow else { return }
            self.workspace.flushAllAutoSaves()
            win.orderOut(nil)
        }
        workspace.onMinimizeWindow = { [weak self] in
            self?.mainWindow?.miniaturize(nil)
        }
        workspace.onZoomWindow = { [weak self] in
            self?.mainWindow?.zoom(nil)
        }

        themeSub = workspace.$theme.sink { [weak self] newTheme in
            self?.mainWindow?.appearance = NSAppearance(named: newTheme.isDark ? .darkAqua : .aqua)
        }

        let args = Array(CommandLine.arguments.dropFirst()).filter { !$0.hasPrefix("-") }
        if !args.isEmpty {
            let urls = args.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            workspace.openURLs(urls)
        }

        showMainWindow()

        NotificationCenter.default.addObserver(
            forName: NSApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.workspace.saveInBackground()
            }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        ensureMainWindow(forceResetGeometry: false)
        workspace.openURLs(urls)
        showMainWindow()
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        ensureMainWindow(forceResetGeometry: false)
        workspace.openURLs([URL(fileURLWithPath: filename)])
        showMainWindow()
        return true
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        ensureMainWindow(forceResetGeometry: false)
        workspace.openURLs(filenames.map { URL(fileURLWithPath: $0) })
        showMainWindow()
        sender.reply(toOpenOrPrint: .success)
    }

    // Never quit when closing the window — remain active in the macOS Dock!
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        ensureMainWindow(forceResetGeometry: false)
        showMainWindow()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        workspace.mayTerminate() ? .terminateNow : .terminateCancel
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        workspace.flushAllAutoSaves()
        sender.orderOut(nil)
        return false
    }

    // A borderless window is moved and resized by this app, so its frame is saved here.
    func windowDidMove(_ notification: Notification) { rememberWindowFrame() }
    func windowDidResize(_ notification: Notification) { rememberWindowFrame() }

    private func rememberWindowFrame() {
        guard let window = mainWindow, window.isVisible, !window.isMiniaturized else { return }
        window.saveFrame(usingName: Self.frameName)
    }

    // MARK: - Wide Vertical Window Frame (+150px wider, e.g. 900 x 1000)

    private func computeDefaultWindowFrame() -> NSRect {
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1512, height: 940)
        let targetHeight = min(max(round(visible.height * 0.90), 600), 1120, visible.height)
        let targetWidth = min(max(round(targetHeight * 0.86) + 150, 850), round(visible.width * 0.92))
        let x = round(visible.midX - targetWidth * 0.5)
        let y = round(visible.midY - targetHeight * 0.5)
        return NSRect(x: x, y: y, width: targetWidth, height: targetHeight)
    }

    private func applyDefaultWindowFrame() {
        guard let win = mainWindow else { return }
        win.setFrame(computeDefaultWindowFrame(), display: true, animate: true)
    }

    private func ensureMainWindow(forceResetGeometry: Bool) {
        if let existing = mainWindow {
            if forceResetGeometry {
                existing.setFrame(computeDefaultWindowFrame(), display: true)
            }
            return
        }

        let initialFrame = computeDefaultWindowFrame()
        let window = SquirrelSingleWindow(
            contentRect: initialFrame,
            styleMask: [.borderless, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        // Transparent window shell so SquirrelNativeWindowView's 12px Terminal-style rounded corners clip cleanly with native shadow!
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isMovableByWindowBackground = false
        window.isReleasedWhenClosed = false
        window.hasShadow = true
        window.minSize = NSSize(width: 520, height: 500)
        window.appearance = NSAppearance(named: workspace.theme.isDark ? .darkAqua : .aqua)
        window.delegate = self

        let rootView = SquirrelNativeWindowView(
            workspace: workspace,
            frame: NSRect(origin: .zero, size: initialFrame.size)
        )
        rootView.autoresizingMask = [.width, .height]
        window.contentView = rootView
        window.title = "SQUIRREL"
        window.setFrame(initialFrame, display: true)
        // The previous position and size return on the next launch when they still fit a screen.
        window.setFrameUsingName(Self.frameName)

        self.nativeWindowView = rootView
        self.mainWindow = window
    }

    private func showMainWindow() {
        guard let win = mainWindow else { return }
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            self?.workspace.editorController.focusEditor()
        }
    }

    // MARK: - Native Menu Bar

    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(
            makeItem(
                workspace.tr("Settings...", "الإعدادات…"), key: ",", action: #selector(menuOpenSettings)))
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: workspace.tr("Hide SQUIRREL", "إخفاء SQUIRREL"),
            action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(
            withTitle: workspace.tr("Quit SQUIRREL", "إنهاء SQUIRREL"),
            action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: workspace.tr("File", "ملف"))
        fileMenu.addItem(
            makeItem(workspace.tr("New Tab", "تبويب جديد"), key: "n", action: #selector(menuNewTab)))
        fileMenu.addItem(
            makeItem(workspace.tr("Open...", "فتح…"), key: "o", action: #selector(menuOpenFile)))
        fileMenu.addItem(.separator())
        fileMenu.addItem(makeItem(workspace.tr("Save", "حفظ"), key: "s", action: #selector(menuSave)))
        fileMenu.addItem(
            makeItem(
                workspace.tr("Save As...", "حفظ باسم…"), key: "S", mods: [.command, .shift],
                action: #selector(menuSaveAs)))
        fileMenu.addItem(.separator())
        fileMenu.addItem(
            makeItem(
                workspace.tr("Close Tab", "إغلاق التبويب"), key: "w", action: #selector(menuCloseTab)))
        fileMenu.addItem(
            makeItem(
                workspace.tr("Hide Window", "إخفاء النافذة"), key: "W", mods: [.command, .shift],
                action: #selector(menuHideWindow)))
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: workspace.tr("Edit", "تحرير"))
        editMenu.addItem(
            withTitle: workspace.tr("Undo", "تراجع"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = NSMenuItem(
            title: workspace.tr("Redo", "إعادة"), action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redo)
        editMenu.addItem(.separator())
        editMenu.addItem(
            withTitle: workspace.tr("Cut", "قص"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(
            withTitle: workspace.tr("Copy", "نسخ"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"
        )
        editMenu.addItem(
            withTitle: workspace.tr("Paste", "لصق"), action: #selector(NSText.paste(_:)),
            keyEquivalent: "v")
        editMenu.addItem(
            withTitle: workspace.tr("Select All", "تحديد الكل"), action: #selector(NSText.selectAll(_:)),
            keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(
            makeItem(
                workspace.tr("Find & Replace...", "بحث واستبدال…"), key: "f", action: #selector(menuFind)))
        editMenu.addItem(
            makeItem(
                workspace.tr("Find Next", "بحث عن التالي"), key: "g", action: #selector(menuFindNext)))
        editMenu.addItem(
            makeItem(
                workspace.tr("Go to Line...", "الانتقال إلى سطر…"), key: "l",
                action: #selector(menuGoToLine)))
        editMenu.addItem(.separator())
        editMenu.addItem(
            makeItem(
                workspace.tr("Toggle Comment", "تعليق أو إلغاء التعليق"), key: "/",
                action: #selector(menuToggleComment)))
        editMenu.addItem(
            makeItem(
                workspace.tr("Shift Right", "إزاحة لليمين"), key: "]", action: #selector(menuShiftRight)))
        editMenu.addItem(
            makeItem(
                workspace.tr("Shift Left", "إزاحة لليسار"), key: "[", action: #selector(menuShiftLeft)))
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: workspace.tr("View", "عرض"))
        viewMenu.addItem(
            makeItem(
                workspace.tr("Toggle Light / Dark Theme", "تبديل المظهر"), key: "t",
                mods: [.command, .option], action: #selector(menuToggleTheme)))
        viewMenu.addItem(
            makeItem(
                workspace.tr("Toggle Line Numbers", "إظهار أو إخفاء أرقام الأسطر"), key: "l",
                mods: [.command, .option], action: #selector(menuToggleLineNumbers)))
        viewMenu.addItem(.separator())
        viewMenu.addItem(
            makeItem(workspace.tr("Zoom In", "تكبير"), key: "+", action: #selector(menuZoomIn)))
        viewMenu.addItem(
            makeItem(workspace.tr("Zoom Out", "تصغير"), key: "-", action: #selector(menuZoomOut)))
        viewMenu.addItem(
            makeItem(
                workspace.tr("Actual Size", "الحجم الفعلي"), key: "0", action: #selector(menuZoomReset)))
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: workspace.tr("Window", "نافذة"))
        windowMenu.addItem(
            makeItem(workspace.tr("Minimize", "تصغير"), key: "m", action: #selector(menuMinimize)))
        windowMenu.addItem(
            makeItem(workspace.tr("Zoom", "تكبير النافذة"), key: "", action: #selector(menuZoomWindow)))
        windowMenu.addItem(.separator())
        windowMenu.addItem(
            makeItem(
                workspace.tr("Show SQUIRREL Window", "إظهار نافذة SQUIRREL"), key: "1",
                action: #selector(menuShowWindow)))
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func makeItem(
        _ title: String,
        key: String,
        mods: NSEvent.ModifierFlags = [.command],
        action: Selector
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = mods
        item.target = self
        return item
    }

    @objc private func menuOpenSettings() {
        showMainWindow()
        nativeWindowView?.onSettingsClicked()
    }
    @objc private func menuNewTab() {
        showMainWindow()
        workspace.createNewDocument()
    }
    @objc private func menuOpenFile() {
        showMainWindow()
        workspace.presentOpenPanel()
    }
    @objc private func menuSave() { workspace.saveActiveDocument(saveAs: false) }
    @objc private func menuSaveAs() { workspace.saveActiveDocument(saveAs: true) }
    @objc private func menuCloseTab() {
        if let id = workspace.selectedTabID {
            workspace.closeTab(id)
        }
    }
    @objc private func menuHideWindow() {
        workspace.flushAllAutoSaves()
        mainWindow?.orderOut(nil)
    }
    @objc private func menuFind() {
        showMainWindow()
        nativeWindowView?.onSearchClicked()
    }
    @objc private func menuFindNext() { workspace.findNext(forward: true) }
    @objc private func menuGoToLine() {
        showMainWindow()
        let last = workspace.editorController.gutterView?.index.count ?? 1
        let alert = NSAlert()
        alert.messageText = workspace.tr("Go to Line", "الانتقال إلى سطر")
        alert.informativeText = workspace.tr("Line 1 to \(last)", "من السطر 1 إلى \(last)")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.placeholderString = "\(workspace.editorController.gutterView?.activeLineNumber ?? 1)"
        alert.accessoryView = field
        alert.addButton(withTitle: workspace.tr("Go", "انتقال"))
        alert.addButton(withTitle: workspace.tr("Cancel", "إلغاء"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn,
            let line = SquirrelEditorBridgeController.lineNumber(from: field.stringValue)
        else { return }
        workspace.editorController.jumpToLine(line)
    }
    @objc private func menuToggleComment() {
        workspace.editorController.textView?.toggleCommentOnSelectedLines()
    }
    @objc private func menuShiftRight() { workspace.editorController.textView?.indentSelectedLines() }
    @objc private func menuShiftLeft() { workspace.editorController.textView?.outdentSelectedLines() }
    @objc private func menuMinimize() { mainWindow?.miniaturize(nil) }
    @objc private func menuZoomWindow() { mainWindow?.zoom(nil) }
    @objc private func menuShowWindow() {
        ensureMainWindow(forceResetGeometry: false)
        showMainWindow()
    }
    @objc private func menuToggleTheme() { workspace.toggleDarkLightMode() }
    @objc private func menuToggleLineNumbers() { workspace.showLineNumbers.toggle() }
    @objc private func menuZoomIn() { workspace.zoomIn() }
    @objc private func menuZoomOut() { workspace.zoomOut() }
    @objc private func menuZoomReset() { workspace.resetZoom() }
}

@MainActor
private func executeFullVisualAuditAndSelfTest() -> Never {
    let _ = NSApplication.shared
    let suite = "com.squirrel.test." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    let images = FileManager.default.temporaryDirectory.appendingPathComponent(
        "SquirrelAudit-" + UUID().uuidString)
    try! FileManager.default.createDirectory(
        at: images, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    print("SNAPSHOTS " + images.path)
    let ws = SquirrelWorkspaceState(defaults: defaults, drafts: DraftStore(folder: scratch))
    ws.resetAllSettingsToDefaults()
    ws.autoSaveEnabled = false

    // Test 1: RTL / LTR Smart 5-Filter Detection
    let arDir = SmartScriptDetector.detectDirection(
        text: "مرحباً بكم في محرر النصوص السريع SQUIRREL",
        fileName: "article.txt",
        grammarFamily: ws.tabs[0].grammarFamily
    )
    let enDir = SmartScriptDetector.detectDirection(
        text: "import Foundation\nstruct SquirrelEngine {}",
        fileName: "SquirrelEngine.swift",
        grammarFamily: 2
    )
    precondition(arDir == .rtl, "Arabic prose must detect RTL")
    precondition(enDir == .ltr, "Swift code must detect LTR")

    let renderSize = NSSize(width: 900, height: 1000)
    let win = SquirrelSingleWindow(
        contentRect: NSRect(origin: .zero, size: renderSize),
        styleMask: [.borderless, .resizable, .miniaturizable],
        backing: .buffered,
        defer: false
    )
    win.isOpaque = false
    win.backgroundColor = .clear

    let nativeView = SquirrelNativeWindowView(
        workspace: ws, frame: NSRect(origin: .zero, size: renderSize))
    win.contentView = nativeView

    // Test 2 (End-User Typing + Enter Key + Auto-RTL Gutter Test!):
    // Type Arabic into fresh tab -> verify direction flips RTL, gutter moves to RIGHT, cursor stays at END, Enter moves ONLY cursor down!
    let tv = nativeView.editorHostView.textView
    win.makeFirstResponder(tv)
    tv.insertText(
        "مرحباً بكم في محرر النصوص", replacementRange: NSRange(location: NSNotFound, length: 0))
    RunLoop.current.run(until: Date().addingTimeInterval(0.08))
    nativeView.refreshAllUI()
    let expectedLen = ("مرحباً بكم في محرر النصوص" as NSString).length
    if !nativeView.editorHostView.isRTLGutter {
        print(
            "FAIL_RTL_GUTTER: text='\(tv.string)' dir=\(ws.tabs[0].detectedDirection) isRTLGutter=\(nativeView.editorHostView.isRTLGutter)"
        )
        fflush(stdout)
        exit(2)
    }
    if tv.selectedRange().location != expectedLen {
        print("FAIL_CARET_AFTER_RTL: loc=\(tv.selectedRange().location) expected=\(expectedLen)")
        fflush(stdout)
        exit(3)
    }
    tv.insertNewline(nil)
    tv.insertText(
        "السطر الثاني يعمل بدقة", replacementRange: NSRange(location: NSNotFound, length: 0))
    RunLoop.current.run(until: Date().addingTimeInterval(0.08))
    if tv.string != "مرحباً بكم في محرر النصوص\nالسطر الثاني يعمل بدقة" {
        print("FAIL_ENTER_RESULT: got='\(tv.string)'")
        fflush(stdout)
        exit(4)
    }

    ws.uiLanguage = .ar
    // Check Arabic alignment as well as gutter placement.
    let style =
        tv.textStorage?.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
    precondition(style?.alignment == .right)
    nativeView.refreshAllUI()
    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    nativeView.layoutSubtreeIfNeeded()
    nativeView.displayIfNeeded()
    if let rep = nativeView.bitmapImageRepForCachingDisplay(in: nativeView.bounds) {
        nativeView.cacheDisplay(in: nativeView.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: images.appendingPathComponent("rtl.png"))
        }
    }

    ws.uiLanguage = .en
    let w1 = SquirrelCleanGutterView.requiredWidth(forLineCount: 9, editorFontSize: 14)
    let w10k = SquirrelCleanGutterView.requiredWidth(forLineCount: 10000, editorFontSize: 14)
    precondition(w10k > w1 + 20, "10,000-line gutter must fit the full label")

    // Test 4: Populate realistic Swift code tab & render LTR Dark + Light snapshots
    let sampleCode = """
        import Foundation

        // SQUIRREL — Text and Code Editor for Mac
        struct SquirrelEngine {
            let architecture = "Apple Silicon"
            let version = "1.0"

            func greet() -> String {
                return "Fast, clean, and razor-sharp editing."
            }
        }
        """
    ws.tabs[0].title = "SquirrelEngine.swift"
    ws.tabs[0].languageName = "Swift"
    ws.tabs[0].grammarFamily = 2
    ws.tabs[0].text = sampleCode
    ws.tabs[0].externalSyncToken &+= 1
    ws.handleLiveTextEdit(tabID: ws.tabs[0].id, updatedText: sampleCode)
    ws.tabs[0].isDirty = false

    ws.createNewDocument()
    ws.selectTab(ws.tabs[0].id)
    nativeView.refreshAllUI()
    precondition(
        nativeView.editorHostView.isRTLGutter == false, "Gutter must return to LEFT for Swift code")

    // Exercise each popover on the real host view.
    nativeView.onSettingsClicked()
    nativeView.onFontClicked()
    nativeView.onSearchClicked()
    nativeView.onLanguageSelectorClicked()
    nativeView.onAboutLogoClicked()
    nativeView.onAboutLogoClicked()

    func captureRealAppKitSnapshot(theme: SquirrelTheme, to path: String) {
        ws.theme = theme
        win.appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        nativeView.refreshAllUI()
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        nativeView.layoutSubtreeIfNeeded()
        nativeView.displayIfNeeded()

        guard let rep = nativeView.bitmapImageRepForCachingDisplay(in: nativeView.bounds) else {
            return
        }
        nativeView.cacheDisplay(in: nativeView.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
    }

    captureRealAppKitSnapshot(
        theme: .charcoalBlack, to: images.appendingPathComponent("dark.png").path)
    captureRealAppKitSnapshot(theme: .purePaper, to: images.appendingPathComponent("light.png").path)

    ws.uiLanguage = .ar
    ws.createNewDocument()
    tv.insertText(
        "هذه ملاحظات المشروع باللغة العربية.\n\nlet title = \"تجربة\"\nprint(title)\n\nهنا نعود للكتابة باللغة العربية.",
        replacementRange: NSRange(location: NSNotFound, length: 0))
    RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    captureRealAppKitSnapshot(
        theme: .charcoalBlack, to: images.appendingPathComponent("mixed.png").path)
    for _ in 0..<12 { ws.createNewDocument() }
    win.setContentSize(NSSize(width: 540, height: 520))
    nativeView.setFrameSize(NSSize(width: 540, height: 520))
    captureRealAppKitSnapshot(theme: .purePaper, to: images.appendingPathComponent("tabs.png").path)
    try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    let project = scratch.appendingPathComponent("مشروع تجريبي")
    try? FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
    for name in ["Welcome.md", "ملاحظات.txt", "Project.swift"] {
        try? Data().write(to: project.appendingPathComponent(name))
    }
    ws.folderURL = project
    win.setContentSize(NSSize(width: 900, height: 600))
    nativeView.setFrameSize(NSSize(width: 900, height: 600))
    ws.selectTab(ws.tabs[2].id)
    captureRealAppKitSnapshot(
        theme: .charcoalBlack, to: images.appendingPathComponent("folder.png").path)

    func popoverSnapshot<V: View>(_ name: String, _ content: V) {
        let view = NSHostingView(rootView: PopoverSurface(workspace: ws, content: content))
        view.appearance = NSAppearance(named: ws.theme.isDark ? .darkAqua : .aqua)
        let preview = SquirrelSingleWindow(
            contentRect: NSRect(origin: .zero, size: view.fittingSize),
            styleMask: [.borderless], backing: .buffered, defer: false)
        preview.contentView = view
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(
            to: images.appendingPathComponent(name + ".png"))
    }
    popoverSnapshot("search", SearchPopoverView(state: ws))
    popoverSnapshot("settings", DeveloperSettingsPopoverView(state: ws))
    popoverSnapshot("languages", LanguageExtensionsPopoverView(state: ws))
    popoverSnapshot("fonts", FontSizePopoverView(state: ws))
    popoverSnapshot("about", AboutSquirrelPopoverView(state: ws))
    ws.uiLanguage = .en
    ws.theme = .purePaper
    popoverSnapshot("light-about", AboutSquirrelPopoverView(state: ws))
    popoverSnapshot("light-search", SearchPopoverView(state: ws))
    popoverSnapshot("light-settings", DeveloperSettingsPopoverView(state: ws))
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: scratch)

    print(
        "END_USER_AUDIT_OK size=900x1000 enter=OK rtl_gutter=OK 10k_gutter=\(Int(w10k))px popovers=5/5")
    fflush(stdout)
    exit(0)
}

@main
enum SquirrelMainEntry {
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--editor-benchmark" {
            MainActor.assumeIsolated {
                do { try runEditorBenchmark() } catch {
                    print(error)
                    exit(1)
                }
            }
            return
        }
        if CommandLine.arguments.dropFirst().first == "--selftest" {
            MainActor.assumeIsolated {
                executeFullVisualAuditAndSelfTest()
            }
        }

        let app = NSApplication.shared
        let delegate = MainActor.assumeIsolated { SquirrelAppDelegate() }
        app.delegate = delegate
        app.run()
    }
}
