import AppKit
import Combine
import Foundation
import SquirrelCppEngine
import SwiftUI

@MainActor
public final class SquirrelWorkspaceState: ObservableObject {
    public static let shared = SquirrelWorkspaceState()
    private let defaults: UserDefaults
    private let drafts: DraftStore
    private let loadQueue = DispatchQueue(label: "com.squirrel.opener", qos: .userInitiated)
    private var opening: Set<URL> = []
    private var metricTasks: [UUID: Task<Void, Never>] = [:]
    private var jobs: [UUID: SaveJob] = [:]
    @Published var folderURL: URL?

    // Open Document Tabs
    @Published public var tabs: [EditorTabDocument] = []
    @Published public var selectedTabID: UUID?

    // Persistent Developer & Writer Settings (Defaults: Charcoal Black, English UI, Line Numbers ON, Auto-Save ON)
    @Published public var theme: SquirrelTheme {
        didSet {
            defaults.set(theme.rawValue, forKey: "sq.theme")
            if theme.isDark {
                lastDarkTheme = theme
                defaults.set(theme.rawValue, forKey: "sq.lastDarkTheme")
            } else {
                lastLightTheme = theme
                defaults.set(theme.rawValue, forKey: "sq.lastLightTheme")
            }
        }
    }
    public var lastDarkTheme: SquirrelTheme
    public var lastLightTheme: SquirrelTheme

    @Published public var uiLanguage: AppUILanguage {
        didSet { defaults.set(uiLanguage.rawValue, forKey: "sq.uiLanguage") }
    }
    @Published public var autoSaveEnabled: Bool {
        didSet {
            defaults.set(autoSaveEnabled, forKey: "sq.autoSaveEnabled")
            if !autoSaveEnabled {
                autoSaveTasks.values.forEach { $0.cancel() }
                autoSaveTasks.removeAll()
            } else if !oldValue {
                for tab in tabs where tab.isDirty { scheduleAutoSave(for: tab.id) }
            }
        }
    }
    /// Off by default: autosave keeps a recovery draft and leaves the file on disk for an explicit save.
    @Published public var autoSaveWritesFiles: Bool {
        didSet {
            defaults.set(autoSaveWritesFiles, forKey: "sq.autoSaveWritesFiles")
            guard autoSaveWritesFiles, !oldValue, autoSaveEnabled else { return }
            for index in tabs.indices where tabs[index].isDirty && tabs[index].fileURL != nil {
                tabs[index].savedDraftRevision = -1
                scheduleAutoSave(for: tabs[index].id)
            }
        }
    }
    @Published public var autoSaveDelaySeconds: Double {
        didSet { defaults.set(autoSaveDelaySeconds, forKey: "sq.autoSaveDelay") }
    }
    @Published public var showLineNumbers: Bool {
        didSet { defaults.set(showLineNumbers, forKey: "sq.showLineNumbers") }
    }
    @Published public var syntaxColoringEnabled: Bool {
        didSet { defaults.set(syntaxColoringEnabled, forKey: "sq.syntaxColoring") }
    }
    @Published public var wordWrap: Bool {
        didSet { defaults.set(wordWrap, forKey: "sq.wordWrap") }
    }
    @Published public var fontSize: CGFloat {
        didSet { defaults.set(Double(fontSize), forKey: "sq.fontSize") }
    }
    @Published public var lineSpacing: CGFloat {
        didSet { defaults.set(Double(lineSpacing), forKey: "sq.lineSpacing") }
    }
    @Published public var fontFamily: EditorFontFamily {
        didSet { defaults.set(fontFamily.rawValue, forKey: "sq.fontFamily") }
    }
    @Published public var directionPolicy: DirectionPolicyMode {
        didSet { defaults.set(directionPolicy.rawValue, forKey: "sq.directionPolicy") }
    }
    @Published public var tabWidth: Int {
        didSet { defaults.set(tabWidth, forKey: "sq.tabWidth") }
    }
    @Published public var insertSpacesForTab: Bool {
        didSet { defaults.set(insertSpacesForTab, forKey: "sq.insertSpaces") }
    }
    @Published public var autoIndent: Bool {
        didSet { defaults.set(autoIndent, forKey: "sq.autoIndent") }
    }
    @Published public var autoCloseBrackets: Bool {
        didSet { defaults.set(autoCloseBrackets, forKey: "sq.autoCloseBrackets") }
    }
    @Published public var showInvisibles: Bool {
        didSet { defaults.set(showInvisibles, forKey: "sq.showInvisibles") }
    }
    @Published public var trimTrailingWhitespaceOnSave: Bool {
        didSet { defaults.set(trimTrailingWhitespaceOnSave, forKey: "sq.trimTrailing") }
    }
    @Published public var ensureFinalNewlineOnSave: Bool {
        didSet { defaults.set(ensureFinalNewlineOnSave, forKey: "sq.finalNewline") }
    }
    @Published public var defaultEncoding: SquirrelEncodingOption {
        didSet { defaults.set(Int(defaultEncoding.rawValue), forKey: "sq.defaultEncoding") }
    }
    @Published public var defaultLineEnding: SquirrelLineEndingOption {
        didSet { defaults.set(Int(defaultLineEnding.rawValue), forKey: "sq.defaultEOL") }
    }

    // Header Popovers
    @Published public var showSettingsPopover: Bool = false
    @Published public var showSearchPopover: Bool = false {
        didSet {
            if oldValue && !showSearchPopover {
                searchTask?.cancel()
                searchMatches.removeAll(keepingCapacity: false)
            }
        }
    }
    @Published public var showFontPopover: Bool = false
    @Published public var showLanguagePopover: Bool = false
    @Published public var languageFilterQuery: String = ""

    // Search & Replace Popover State
    @Published public var findQuery: String = "" {
        didSet {
            searchStarted = false
            activeMatchIndex = 0
        }
    }
    @Published public var replaceText: String = ""
    @Published public var caseSensitiveSearch: Bool = false
    @Published public var wholeWordSearch: Bool = false
    @Published public var searchMatches: [NSRange] = []
    @Published public var activeMatchIndex: Int = 0

    // Footer Status
    @Published public var statusBadge: String?

    public let editorController = SquirrelEditorBridgeController()
    public let supportedFormats: [SupportedFormatInfo] = SquirrelNativeBridge.allSupportedFormats()

    private var autoSaveTasks: [UUID: Task<Void, Never>] = [:]
    public var onRequestResetVerticalWindow: (() -> Void)?
    public var onCloseWindow: (() -> Void)?
    public var onMinimizeWindow: (() -> Void)?
    public var onZoomWindow: (() -> Void)?

    /// Files at least this large are opened only after the user agrees.
    var largeFileThreshold: Int64 = 100 << 20
    var confirmLargeFile: ((URL, Int64) -> Bool)?

    init(defaults: UserDefaults = .standard, drafts: DraftStore = .standard) {
        self.defaults = defaults
        self.drafts = drafts

        let savedDark =
            SquirrelTheme(rawValue: defaults.string(forKey: "sq.lastDarkTheme") ?? "") ?? .charcoalBlack
        let savedLight =
            SquirrelTheme(rawValue: defaults.string(forKey: "sq.lastLightTheme") ?? "") ?? .purePaper
        self.lastDarkTheme = savedDark.isDark ? savedDark : .charcoalBlack
        self.lastLightTheme = savedLight.isDark ? .purePaper : savedLight

        self.theme =
            SquirrelTheme(rawValue: defaults.string(forKey: "sq.theme") ?? "") ?? .charcoalBlack
        self.uiLanguage =
            AppUILanguage(rawValue: defaults.string(forKey: "sq.uiLanguage") ?? "") ?? .systemDefault
        self.autoSaveEnabled = defaults.object(forKey: "sq.autoSaveEnabled") as? Bool ?? true
        self.autoSaveWritesFiles = defaults.object(forKey: "sq.autoSaveWritesFiles") as? Bool ?? false
        let delay = defaults.object(forKey: "sq.autoSaveDelay") as? Double ?? 0.9
        self.autoSaveDelaySeconds = max(0.3, delay)
        self.showLineNumbers = defaults.object(forKey: "sq.showLineNumbers") as? Bool ?? true
        self.syntaxColoringEnabled = defaults.object(forKey: "sq.syntaxColoring") as? Bool ?? true
        self.wordWrap = defaults.object(forKey: "sq.wordWrap") as? Bool ?? true
        let fSize = defaults.object(forKey: "sq.fontSize") as? Double ?? 14.0
        self.fontSize = CGFloat(min(max(fSize, 10.0), 34.0))
        let lSpace = defaults.object(forKey: "sq.lineSpacing") as? Double ?? 3.0
        self.lineSpacing = CGFloat(min(max(lSpace, 0.0), 14.0))
        self.fontFamily =
            EditorFontFamily(rawValue: defaults.string(forKey: "sq.fontFamily") ?? "") ?? .smartAuto
        self.directionPolicy =
            DirectionPolicyMode(rawValue: defaults.string(forKey: "sq.directionPolicy") ?? "")
            ?? .smartAuto
        let tW = defaults.object(forKey: "sq.tabWidth") as? Int ?? 4
        self.tabWidth = [2, 4, 8].contains(tW) ? tW : 4
        self.insertSpacesForTab = defaults.object(forKey: "sq.insertSpaces") as? Bool ?? true
        self.autoIndent = defaults.object(forKey: "sq.autoIndent") as? Bool ?? true
        self.autoCloseBrackets = defaults.object(forKey: "sq.autoCloseBrackets") as? Bool ?? true
        self.showInvisibles = defaults.object(forKey: "sq.showInvisibles") as? Bool ?? false
        self.trimTrailingWhitespaceOnSave = defaults.object(forKey: "sq.trimTrailing") as? Bool ?? false
        self.ensureFinalNewlineOnSave = defaults.object(forKey: "sq.finalNewline") as? Bool ?? false
        let encRaw = UInt8(clamping: defaults.integer(forKey: "sq.defaultEncoding"))
        self.defaultEncoding = SquirrelEncodingOption(rawValue: encRaw) ?? .utf8
        let eolRaw = UInt8(clamping: defaults.integer(forKey: "sq.defaultEOL"))
        self.defaultLineEnding = SquirrelLineEndingOption(rawValue: eolRaw) ?? .lf

        restoreDraftOrCreateInitialTab()
    }

    public func tr(_ en: String, _ ar: String) -> String {
        uiLanguage.tr(en, ar)
    }

    public var activeTabIndex: Int? {
        guard let selectedTabID else { return nil }
        return tabs.firstIndex(where: { $0.id == selectedTabID })
    }

    public var activeTab: EditorTabDocument? {
        guard let idx = activeTabIndex else { return nil }
        return tabs[idx]
    }

    public func effectiveDirection(for doc: EditorTabDocument) -> TextDirectionMode {
        switch directionPolicy {
        case .smartAuto: return doc.detectedDirection
        case .forceLTR: return .ltr
        case .forceRTL: return .rtl
        }
    }

    public func resetAllSettingsToDefaults() {
        theme = .charcoalBlack
        lastDarkTheme = .charcoalBlack
        lastLightTheme = .purePaper
        uiLanguage = .systemDefault
        autoSaveEnabled = true
        autoSaveWritesFiles = false
        autoSaveDelaySeconds = 0.9
        showLineNumbers = true
        syntaxColoringEnabled = true
        wordWrap = true
        fontSize = 14.0
        lineSpacing = 3.0
        fontFamily = .smartAuto
        directionPolicy = .smartAuto
        tabWidth = 4
        insertSpacesForTab = true
        autoIndent = true
        autoCloseBrackets = true
        showInvisibles = false
        trimTrailingWhitespaceOnSave = false
        ensureFinalNewlineOnSave = false
        defaultEncoding = .utf8
        defaultLineEnding = .lf
        onRequestResetVerticalWindow?()
    }

    // MARK: - Quick Header Actions

    public func toggleDarkLightMode() {
        if theme.isDark {
            theme = lastLightTheme
        } else {
            theme = lastDarkTheme
        }
    }

    public func toggleUILanguage() {
        uiLanguage = (uiLanguage == .en) ? .ar : .en
    }

    public func applyLanguageFormat(_ fmt: SupportedFormatInfo) {
        guard let idx = activeTabIndex else { return }
        tabs[idx].languageName = fmt.name
        tabs[idx].grammarFamily = fmt.grammar
        if fmt.grammar != UInt8(SQ_GRAMMAR_PROSE) {
            tabs[idx].detectedDirection = .ltr
        } else {
            tabs[idx].detectedDirection = SmartScriptDetector.detectDirection(
                text: tabs[idx].text,
                fileName: tabs[idx].title,
                grammarFamily: fmt.grammar
            )
        }
    }

    public func zoomIn() {
        fontSize = min(34, fontSize + 1)
    }

    public func zoomOut() {
        fontSize = max(10, fontSize - 1)
    }

    public func resetZoom() {
        fontSize = 14.0
    }

    // MARK: - Tab & File Management (Single Window Guaranteed)

    private func restoreDraftOrCreateInitialTab() {
        tabs = drafts.restore()
        if let old = defaults.string(forKey: "sq.unsavedScratchDraft"), !old.isEmpty {
            var doc = EditorTabDocument(text: old)
            doc.isDirty = true
            doc.updateMetrics()
            tabs.append(doc)
            if (try? drafts.save(doc)) != nil { defaults.removeObject(forKey: "sq.unsavedScratchDraft") }
        }
        if tabs.isEmpty { createNewDocument() } else { selectedTabID = tabs[0].id }
    }

    private func capture(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }),
            editorController.activeLoadedTabID == id,
            let tv = editorController.textView
        else { return }
        var doc = tabs[idx]
        let (selection, y) = editorController.currentSelectionAndScroll()
        doc.savedSelection = selection
        doc.savedScrollY = y
        if doc.isDirty {
            doc.text = tv.string
            if doc.isRichDocument, let storage = tv.textStorage {
                doc.formattedText = NSAttributedString(attributedString: storage)
            }
        }
        tabs[idx] = doc
    }

    private func leaveCurrent() {
        guard let id = selectedTabID else { return }
        capture(id)
        if autoSaveEnabled { beginSave(id) }
    }

    public func selectTab(_ id: UUID) {
        guard selectedTabID != id, tabs.contains(where: { $0.id == id }) else { return }
        leaveCurrent()
        selectedTabID = id
        activateSelection()
    }

    private func activateSelection() {
        editorController.activateTab?()
        searchStarted = false
        activeMatchIndex = 0
        if showSearchPopover { requestSearch() } else { searchMatches = [] }
        editorController.focusEditor()
    }

    public func createNewDocument() {
        leaveCurrent()
        var n = 1
        while tabs.contains(where: { $0.title == (n == 1 ? "Untitled.txt" : "Untitled \(n).txt") }) {
            n += 1
        }
        let doc = EditorTabDocument(
            title: n == 1 ? "Untitled.txt" : "Untitled \(n).txt",
            encoding: defaultEncoding, lineEnding: defaultLineEnding)
        tabs.append(doc)
        selectedTabID = doc.id
        activateSelection()
    }

    public func openURLs(_ urls: [URL]) {
        for url in urls {
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                folderURL = url
            } else {
                openFile(url)
            }
        }
    }

    public func openFile(_ input: URL) {
        let url = input.resolvingSymlinksInPath().standardizedFileURL
        if let existing = tabs.first(where: { $0.fileURL == url }) {
            selectTab(existing.id)
            return
        }
        let size = Int64(FileVersion(url)?.size ?? 0)
        if size >= largeFileThreshold {
            let allowed = confirmLargeFile.map { $0(url, size) } ?? askAboutLargeFile(url, size)
            if !allowed { return }
        }
        let encoding = defaultEncoding
        let load = { try SquirrelNativeBridge.loadDocument(from: url, legacyEncoding: encoding) }
        if (size >= 512 * 1024
            && SquirrelNativeBridge.richTypes[url.pathExtension.lowercased()] == nil)
            || url.pathExtension.lowercased() == "lottie"
        {
            guard !opening.contains(url) else { return }
            opening.insert(url)
            flashStatus(tr("Opening…", "جارٍ الفتح…"))
            loadQueue.async { [weak self] in
                let result = Result { try load() }
                DispatchQueue.main.async { [weak self] in
                    self?.opening.remove(url)
                    self?.acceptOpen(result)
                }
            }
        } else {
            acceptOpen(Result { try load() })
        }
    }

    private func askAboutLargeFile(_ url: URL, _ size: Int64) -> Bool {
        let megabytes = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
        let alert = NSAlert()
        alert.messageText = tr(
            "Open “\(url.lastPathComponent)” (\(megabytes))?",
            "فتح «\(url.lastPathComponent)» (\(megabytes))؟")
        alert.informativeText = tr(
            "A file this large can make SQUIRREL slow or unresponsive.",
            "ملف بهذا الحجم قد يجعل SQUIRREL بطيئًا أو غير مستجيب.")
        alert.addButton(withTitle: tr("Cancel", "إلغاء"))
        alert.addButton(withTitle: tr("Open Anyway", "فتح على أي حال"))
        return alert.runModal() == .alertSecondButtonReturn
    }

    private func acceptOpen(_ result: Result<EditorTabDocument, Error>) {
        do {
            let loaded = try result.get()
            if let existing = tabs.first(where: { $0.fileURL == loaded.fileURL }) {
                selectTab(existing.id)
                return
            }
            if tabs.count == 1, let first = tabs.first, first.fileURL == nil, !first.isDirty,
                first.text.isEmpty
            {
                tabs[0] = loaded
            } else {
                leaveCurrent()
                tabs.append(loaded)
            }
            selectedTabID = loaded.id
            statusBadge = nil
            activateSelection()
        } catch { flashStatus(error.localizedDescription) }
    }

    public func presentOpenPanel() {
        let panel = NSOpenPanel()
        panel.title = tr("Open Files or Folder", "فتح ملفات أو مجلد")
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { openURLs(panel.urls) }
    }

    @discardableResult
    public func saveActiveDocument(saveAs: Bool = false) -> Bool {
        guard let id = selectedTabID else { return false }
        return save(id, saveAs: saveAs)
    }

    private func save(_ id: UUID, saveAs: Bool = false) -> Bool {
        autoSaveTasks.removeValue(forKey: id)?.cancel()
        finishSave(id)
        capture(id)
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return false }
        var doc = tabs[idx]
        if !saveAs, !doc.isDirty, doc.fileURL != nil, !doc.isBinaryReadOnly, !doc.isImported,
            !trimTrailingWhitespaceOnSave, !ensureFinalNewlineOnSave
        {
            if let url = doc.fileURL, FileVersion(url) != doc.diskVersion {
                tabs[idx].saveError = tr("File changed on disk", "تغيّر الملف على القرص")
                return false
            }
            flashStatus(tr("Saved", "محفوظ"))
            return true
        }
        let export =
            saveAs || doc.fileURL == nil || doc.isBinaryReadOnly || doc.isImported || doc.preserveMixedEOL
        var destination = doc.fileURL
        if export {
            let panel = NSSavePanel()
            panel.title = tr("Save a Copy", "حفظ نسخة")
            panel.nameFieldStringValue = doc.isBinaryReadOnly ? doc.title + ".txt" : doc.title
            if doc.isImported || doc.preserveMixedEOL {
                panel.message = tr(
                    "Use a new filename to protect the original and its formatting.",
                    "اختر اسمًا جديدًا لحماية الملف الأصلي وتنسيقه.")
                panel.nameFieldStringValue = "Copy - " + doc.title
            }
            panel.canCreateDirectories = true
            panel.isExtensionHidden = false
            guard panel.runModal() == .OK,
                let url = panel.url?.resolvingSymlinksInPath().standardizedFileURL
            else {
                if autoSaveEnabled && doc.isDirty { scheduleAutoSave(for: id) }
                return false
            }
            guard
                !tabs.contains(where: {
                    $0.fileURL == url
                        && ($0.id != id || doc.isImported || doc.isBinaryReadOnly || doc.preserveMixedEOL)
                })
            else {
                flashStatus(tr("Choose another name", "اختر اسمًا آخر"))
                return false
            }
            destination = url
            if doc.isBinaryReadOnly || (saveAs && doc.saveError != nil && url != doc.fileURL) {
                doc.encoding = .utf8
            }
            doc.isBinaryReadOnly = false
        }
        guard let url = destination else { return false }
        do {
            try SquirrelNativeBridge.saveDocument(
                doc, to: url, trimTrailingWhitespace: trimTrailingWhitespaceOnSave,
                ensureFinalNewline: ensureFinalNewlineOnSave)
            if export {
                var reopened = try SquirrelNativeBridge.loadDocument(
                    from: url, legacyEncoding: doc.encoding)
                reopened.savedSelection = doc.savedSelection
                reopened.savedScrollY = doc.savedScrollY
                tabs[idx] = reopened
                if id == selectedTabID {
                    selectedTabID = reopened.id
                    activateSelection()
                }
            } else {
                doc.diskVersion = FileVersion(url)
                doc.isDirty = false
                doc.saveError = nil
                doc.savedDraftRevision = -1
                doc.lastAutoSavedAt = Date()
                tabs[idx] = doc
            }
            drafts.remove(id)
            flashStatus(tr("Saved", "تم الحفظ"))
            return true
        } catch {
            tabs[idx].saveError = error.localizedDescription
            if doc.isDirty { try? drafts.save(doc) }
            return false
        }
    }

    private func confirmClose(_ id: UUID) -> Bool {
        performImmediateAutoSaveIfEligible(tabID: id)
        guard let doc = tabs.first(where: { $0.id == id }), doc.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = tr("Save changes to “\(doc.title)”?", "حفظ التغييرات في «\(doc.title)»؟")
        alert.informativeText =
            doc.saveError ?? tr("Discarding removes this draft.", "سيؤدي التجاهل إلى حذف هذه المسودة.")
        alert.addButton(withTitle: tr("Save", "حفظ"))
        alert.addButton(withTitle: tr("Cancel", "إلغاء")).keyEquivalent = "\u{1b}"
        alert.addButton(withTitle: tr("Discard", "تجاهل")).hasDestructiveAction = true
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save(id, saveAs: doc.saveError != nil)
        case .alertThirdButtonReturn:
            drafts.remove(id)
            return true
        default: return false
        }
    }

    public func mayTerminate() -> Bool {
        flushAllAutoSaves()
        let records = tabs.filter {
            $0.isDirty
                && (!autoSaveEnabled || $0.saveError != nil || $0.savedDraftRevision != $0.editRevision
                    || keepsFileForManualSave($0))
        }
        for doc in records where !confirmClose(doc.id) { return false }
        return true
    }

    /// A recovered draft is not linked to its file, so edits to a file on disk are confirmed before quitting.
    private func keepsFileForManualSave(_ doc: EditorTabDocument) -> Bool {
        !autoSaveWritesFiles && doc.fileURL != nil && !doc.isImported && !doc.preserveMixedEOL
            && !doc.isBinaryReadOnly
    }

    public func closeTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }), confirmClose(id) else { return }
        autoSaveTasks.removeValue(forKey: id)?.cancel()
        metricTasks.removeValue(forKey: id)?.cancel()
        drafts.remove(id)
        let selected = id == selectedTabID || tabs[idx].id == selectedTabID
        tabs.remove(at: idx)
        if tabs.isEmpty {
            selectedTabID = nil
            createNewDocument()
        } else if selected {
            selectedTabID = tabs[min(idx, tabs.count - 1)].id
            activateSelection()
        }
    }

    func recordEdit(tabID: UUID, lines: Int, length: Int) {
        guard let i = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        var doc = tabs[i]
        doc.isDirty = true
        doc.editRevision &+= 1
        doc.lineCount = UInt64(lines)
        let rev = doc.editRevision
        if length < 16384, let tv = editorController.textView {
            doc.text = tv.string
            doc.updateMetrics()
        }
        tabs[i] = doc
        metricTasks.removeValue(forKey: tabID)?.cancel()
        if length >= 16384 {
            metricTasks[tabID] = Task { @MainActor [weak self] in
                do { try await Task.sleep(nanoseconds: 240_000_000) } catch { return }
                guard let self,
                    let idx = self.tabs.firstIndex(where: { $0.id == tabID && $0.editRevision == rev })
                else { return }
                var copy = self.tabs[idx]
                copy.text = self.editorController.liveText(for: tabID, fallback: copy.text)
                let snapshot = copy
                let updated = await Task.detached(priority: .utility) { () -> EditorTabDocument in
                    var value = snapshot
                    value.updateMetrics()
                    return value
                }.value
                guard !Task.isCancelled,
                    let j = self.tabs.firstIndex(where: { $0.id == tabID && $0.editRevision == rev })
                else { return }
                var latest = self.tabs[j]
                latest.text = updated.text
                latest.wordCount = updated.wordCount
                latest.charCount = updated.charCount
                latest.byteCount = updated.byteCount
                latest.detectedDirection = updated.detectedDirection
                self.tabs[j] = latest
                self.metricTasks[tabID] = nil
            }
        }
        if showSearchPopover && !findQuery.isEmpty { requestSearch() }
        if autoSaveEnabled { scheduleAutoSave(for: tabID) }
    }

    public func handleLiveTextEdit(tabID: UUID, updatedText: String) {
        guard let i = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        var doc = tabs[i]
        doc.text = updatedText
        doc.editRevision &+= 1
        doc.isDirty = true
        doc.updateMetrics()
        tabs[i] = doc
        if autoSaveEnabled { scheduleAutoSave(for: tabID) }
    }

    private func scheduleAutoSave(for id: UUID) {
        autoSaveTasks[id]?.cancel()
        let delay = UInt64(max(0.3, min(60, autoSaveDelaySeconds)) * 1_000_000_000)
        autoSaveTasks[id] = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: delay) } catch { return }
            guard let self, self.autoSaveEnabled else { return }
            self.autoSaveTasks[id] = nil
            self.beginSave(id)
        }
    }

    private func beginSave(_ id: UUID) {
        guard autoSaveEnabled, jobs[id] == nil, let i = tabs.firstIndex(where: { $0.id == id }),
            tabs[i].isDirty, !tabs[i].isBinaryReadOnly, tabs[i].savedDraftRevision != tabs[i].editRevision
        else { return }
        capture(id)
        let doc = tabs[i]
        let revision = doc.editRevision
        jobs[id] = SaveJob(
            document: doc, store: drafts, writesFile: autoSaveWritesFiles,
            trim: trimTrailingWhitespaceOnSave, newline: ensureFinalNewlineOnSave
        ) { [weak self] in
            guard let self, self.jobs[id]?.revision == revision else { return }
            self.finishSave(id)
        }
    }

    private func finishSave(_ id: UUID) {
        guard let job = jobs.removeValue(forKey: id), let i = tabs.firstIndex(where: { $0.id == id })
        else { return }
        var doc = tabs[i]
        switch job.wait() {
        case .success(let version):
            if job.draft {
                doc.savedDraftRevision = job.revision
            } else {
                doc.diskVersion = version
                doc.isDirty = doc.editRevision != job.revision
                drafts.remove(id)
            }
            doc.lastAutoSavedAt = Date()
            doc.saveError = nil
            if doc.editRevision != job.revision && autoSaveEnabled { scheduleAutoSave(for: id) }
        case .failure(let error):
            capture(id)
            doc = tabs[i]
            doc.saveError = error.localizedDescription
            try? drafts.save(doc)
        }
        tabs[i] = doc
    }

    public func performImmediateAutoSaveIfEligible(tabID id: UUID) {
        autoSaveTasks.removeValue(forKey: id)?.cancel()
        finishSave(id)
        guard autoSaveEnabled else { return }
        beginSave(id)
        finishSave(id)
    }

    public func flushAllAutoSaves() {
        for id in tabs.map(\.id) { performImmediateAutoSaveIfEligible(tabID: id) }
    }

    func saveInBackground() {
        guard autoSaveEnabled else { return }
        for id in tabs.map(\.id) { beginSave(id) }
    }

    private var searchTask: Task<Void, Never>?
    private var searchStarted = false

    public func requestSearch() {
        searchTask?.cancel()
        activeMatchIndex = 0
        searchStarted = false
        searchMatches = []
        guard let doc = activeTab, !findQuery.isEmpty else { return }
        let query = findQuery
        let insensitive = !caseSensitiveSearch
        let whole = wholeWordSearch
        searchTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 90_000_000) } catch { return }
            guard let self, self.selectedTabID == doc.id else { return }
            let text = self.editorController.liveText(for: doc.id, fallback: doc.text)
            let worker = Task.detached(priority: .userInitiated) {
                SquirrelNativeBridge.searchMatches(
                    in: text, query: query, caseInsensitive: insensitive, wholeWord: whole)
            }
            let results = await withTaskCancellationHandler(
                operation: { await worker.value }, onCancel: { worker.cancel() })
            if !Task.isCancelled, self.selectedTabID == doc.id { self.searchMatches = results }
        }
    }

    public func recomputeSearchMatches() {
        searchTask?.cancel()
        guard let doc = activeTab, !findQuery.isEmpty else {
            searchMatches = []
            activeMatchIndex = 0
            searchStarted = false
            return
        }
        let text = editorController.liveText(for: doc.id, fallback: doc.text)
        searchMatches = SquirrelNativeBridge.searchMatches(
            in: text, query: findQuery,
            caseInsensitive: !caseSensitiveSearch, wholeWord: wholeWordSearch)
        if activeMatchIndex >= searchMatches.count { activeMatchIndex = 0 }
    }

    public func findNext(forward: Bool = true) {
        if searchMatches.isEmpty || !showSearchPopover { recomputeSearchMatches() }
        guard !searchMatches.isEmpty else { return }
        let count = searchMatches.count
        if searchStarted {
            activeMatchIndex = (activeMatchIndex + (forward ? 1 : count - 1)) % count
        } else {
            activeMatchIndex = forward ? 0 : count - 1
        }
        searchStarted = true
        editorController.selectAndRevealRange(searchMatches[activeMatchIndex])
    }

    public func replaceCurrent() {
        guard let doc = activeTab, !doc.isBinaryReadOnly, let tv = editorController.textView else {
            return
        }
        recomputeSearchMatches()
        guard searchMatches.indices.contains(activeMatchIndex) else { return }
        let range = searchMatches[activeMatchIndex]
        tv.applyUndoableEdit(
            in: range, replacement: replaceText,
            select: NSRange(location: range.location + replaceText.utf16.count, length: 0))
        recomputeSearchMatches()
    }

    public func replaceAll() {
        guard let doc = activeTab, !doc.isBinaryReadOnly, !findQuery.isEmpty else { return }
        recomputeSearchMatches()
        let ranges = searchMatches
        guard !ranges.isEmpty else { return }
        let text = editorController.liveText(for: doc.id, fallback: doc.text) as NSString
        if let tv = editorController.textView, editorController.activeLoadedTabID == doc.id,
            doc.isRichDocument,
            let storage = tv.textStorage
        {
            let result = NSMutableAttributedString(attributedString: storage)
            result.beginEditing()
            for range in ranges.reversed() { result.replaceCharacters(in: range, with: replaceText) }
            result.endEditing()
            let range = NSRange(location: 0, length: storage.length)
            tv.breakUndoCoalescing()
            guard tv.shouldChangeText(in: range, replacementString: result.string) else { return }
            storage.setAttributedString(result)
            tv.didChangeText()
            tv.breakUndoCoalescing()
        } else {
            let result = NSMutableString(capacity: text.length)
            var last = 0
            for r in ranges {
                if r.location > last {
                    result.append(text.substring(with: NSRange(location: last, length: r.location - last)))
                }
                result.append(replaceText)
                last = NSMaxRange(r)
            }
            if last < text.length { result.append(text.substring(from: last)) }
            if let tv = editorController.textView, editorController.activeLoadedTabID == doc.id {
                tv.breakUndoCoalescing()
                tv.applyUndoableEdit(
                    in: NSRange(location: 0, length: text.length), replacement: result as String,
                    select: NSRange(location: 0, length: 0))
                tv.breakUndoCoalescing()
            } else {
                handleLiveTextEdit(tabID: doc.id, updatedText: result as String)
            }
        }
        searchStarted = false
        activeMatchIndex = 0
        recomputeSearchMatches()
        flashStatus(tr("Replaced \(ranges.count)", "تم استبدال \(ranges.count)"))
    }

    private func flashStatus(_ text: String) {
        statusBadge = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if statusBadge == text {
                statusBadge = nil
            }
        }
    }
}
