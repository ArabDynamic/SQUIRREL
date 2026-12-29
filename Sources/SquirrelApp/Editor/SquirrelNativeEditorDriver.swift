import AppKit
import Foundation
import SquirrelCppEngine

/// Direct Pure-AppKit Editor Driver connecting `SquirrelEditorHostNSView` to `SquirrelWorkspaceState`
/// with zero SwiftUI `NSViewRepresentable` wrapper overhead.
@MainActor
public final class SquirrelNativeEditorDriver: NSObject, NSTextViewDelegate,
    @preconcurrency NSTextStorageDelegate
{
    public let hostView: SquirrelEditorHostNSView
    private let workspace: SquirrelWorkspaceState

    private var loadedTabID: UUID?
    private var loadedSyncToken: Int = -1
    private var appliedTheme: SquirrelTheme?
    private var appliedFontSize: CGFloat = 0
    private var appliedLineSpacing: CGFloat = -1
    private var appliedFontFamily: EditorFontFamily?
    private var appliedDirection: TextDirectionMode?
    private var appliedSyntaxEnabled: Bool?
    private var isProgrammaticChange = false

    private var scrollObserver: NSObjectProtocol?
    private var frameObserver: NSObjectProtocol?
    private var pendingColor: DispatchWorkItem?
    private var appliedGrammar: UInt8?
    private var appliedAutoDirection = false
    private var history: [UUID: UndoManager] = [:]

    public func undoManager(for view: NSTextView) -> UndoManager? {
        guard let id = loadedTabID else { return nil }
        if let manager = history[id] { return manager }
        let manager = UndoManager()
        manager.levelsOfUndo = 200
        history[id] = manager
        return manager
    }

    public init(hostView: SquirrelEditorHostNSView, workspace: SquirrelWorkspaceState) {
        self.hostView = hostView
        self.workspace = workspace
        super.init()

        workspace.editorController.activateTab = { [weak self] in self?.syncFromWorkspace() }
        hostView.textView.delegate = self
        hostView.textView.textStorage?.delegate = self
        hostView.textView.onFilesDropped = { [weak workspace] urls in
            workspace?.openURLs(urls)
        }
        workspace.editorController.hostView = hostView

        hostView.scrollView.contentView.postsBoundsChangedNotifications = true
        scrollObserver = NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: hostView.scrollView.contentView,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleScroll()
            }
        }

        hostView.scrollView.postsFrameChangedNotifications = true
        frameObserver = NotificationCenter.default.addObserver(
            forName: NSView.frameDidChangeNotification,
            object: hostView.scrollView,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.hostView.gutterView.needsDisplay = true
            }
        }
    }

    deinit {
        pendingColor?.cancel()
        if let s = scrollObserver { NotificationCenter.default.removeObserver(s) }
        if let f = frameObserver { NotificationCenter.default.removeObserver(f) }
    }

    public func syncFromWorkspace() {
        guard let doc = workspace.activeTab else { return }

        let tv = hostView.textView
        let sv = hostView.scrollView
        let gv = hostView.gutterView
        workspace.editorController.hostView = hostView

        tv.autoIndentEnabled = workspace.autoIndent
        tv.autoCloseBracketsEnabled = workspace.autoCloseBrackets
        tv.insertSpacesForTab = workspace.insertSpacesForTab
        tv.tabSpacesWidth = workspace.tabWidth
        tv.commentStyle =
            doc.isRichDocument || doc.isBinaryReadOnly
            ? nil
            : SquirrelCommentStyle.resolve(
                title: doc.title, languageName: doc.languageName, formats: workspace.supportedFormats)
        tv.isEditable = !doc.isBinaryReadOnly
        tv.isSelectable = true
        tv.layoutManager?.showsInvisibleCharacters = workspace.showInvisibles

        let wrap = workspace.wordWrap
        if let tc = tv.textContainer, tc.widthTracksTextView != wrap {
            let unbounded = CGFloat.greatestFiniteMagnitude
            sv.hasHorizontalScroller = !wrap
            tv.maxSize = NSSize(width: unbounded, height: unbounded)
            tv.isHorizontallyResizable = !wrap
            tv.autoresizingMask = wrap ? [.width] : [.width, .height]
            tc.widthTracksTextView = wrap
            if wrap {
                // The view grew to its longest line. Return it to the visible width before wrapping.
                let width = max(sv.contentSize.width, 200)
                tv.setFrameSize(NSSize(width: width, height: tv.frame.height))
                tc.size = NSSize(
                    width: max(width - tv.textContainerInset.width * 2, 100), height: unbounded)
            } else {
                tc.size = NSSize(width: unbounded, height: unbounded)
                tv.sizeToFit()
            }
            gv.needsDisplay = true
        }

        let theme = workspace.theme
        let fontSize = workspace.fontSize
        let lineSpacing = workspace.lineSpacing
        let fontFamily = workspace.fontFamily
        let dir = workspace.effectiveDirection(for: doc)
        let syntaxOn = workspace.syntaxColoringEnabled && !doc.isRichDocument && !doc.isBinaryReadOnly

        gv.theme = theme
        gv.fontSize = fontSize
        hostView.setGutterSide(isRTL: dir == .rtl)
        hostView.setGutterVisible(
            workspace.showLineNumbers, lineCount: Int(doc.lineCount), fontSize: fontSize)

        sv.backgroundColor = theme.editorBackground
        tv.backgroundColor = doc.isRichDocument ? .white : theme.editorBackground
        tv.insertionPointColor = doc.isRichDocument ? .black : theme.caretColor

        let font = fontFamily.resolveFont(size: fontSize, isProseDocument: doc.isProseDocument)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = lineSpacing
        let autoParagraphs = workspace.directionPolicy == .smartAuto && doc.isProseDocument
        switch dir {
        case .rtl:
            para.baseWritingDirection = .rightToLeft
            para.alignment = .right
        case .ltr:
            para.baseWritingDirection = .leftToRight
            para.alignment = .left
        }

        let tabChanged = (loadedTabID != doc.id)
        let syncChanged = (loadedSyncToken != doc.externalSyncToken)
        let styleChanged =
            (appliedTheme != theme)
            || (appliedFontSize != fontSize)
            || (appliedLineSpacing != lineSpacing)
            || (appliedFontFamily != fontFamily)
            || (appliedDirection != dir)
            || (appliedGrammar != doc.grammarFamily)
            || (autoParagraphs != appliedAutoDirection)
            || (appliedSyntaxEnabled != syntaxOn)

        appliedAutoDirection = autoParagraphs
        appliedGrammar = doc.grammarFamily
        if tabChanged || syncChanged {
            pendingColor?.cancel()
            tv.breakUndoCoalescing()
            history = history.filter { id, _ in workspace.tabs.contains { $0.id == id } }
            isProgrammaticChange = true
            loadedTabID = doc.id
            loadedSyncToken = doc.externalSyncToken
            workspace.editorController.activeLoadedTabID = doc.id

            tv.isRichText = doc.isRichDocument
            tv.importsGraphics = doc.isRichDocument
            if let rich = doc.formattedText {
                tv.textStorage?.setAttributedString(rich)
                tv.backgroundColor = .white
                tv.insertionPointColor = .black
            } else {
                tv.string = doc.text
                applyVisualStyle(to: tv, font: font, paragraphStyle: para, direction: dir, theme: theme)
            }
            gv.index.reset(doc.text)

            let totalLen = (doc.text as NSString).length
            let loc = min(max(0, doc.savedSelection.location), totalLen)
            let len = min(max(0, doc.savedSelection.length), totalLen - loc)
            tv.setSelectedRange(NSRange(location: loc, length: len))

            if tabChanged {

                sv.contentView.scroll(to: NSPoint(x: 0, y: max(0, doc.savedScrollY)))
                sv.reflectScrolledClipView(sv.contentView)
            }
            isProgrammaticChange = false

            appliedTheme = theme
            appliedFontSize = fontSize
            appliedLineSpacing = lineSpacing
            appliedFontFamily = fontFamily
            appliedDirection = dir
            appliedSyntaxEnabled = syntaxOn

            updateGutterActiveLine(in: tv)
            applyOptionalViewportSyntaxColors(
                in: tv, grammar: doc.grammarFamily, theme: theme, enabled: syntaxOn)
        } else if styleChanged {
            isProgrammaticChange = true
            if !doc.isRichDocument {
                applyVisualStyle(to: tv, font: font, paragraphStyle: para, direction: dir, theme: theme)
            }
            isProgrammaticChange = false

            appliedTheme = theme
            appliedFontSize = fontSize
            appliedLineSpacing = lineSpacing
            appliedFontFamily = fontFamily
            appliedDirection = dir
            appliedSyntaxEnabled = syntaxOn

            applyOptionalViewportSyntaxColors(
                in: tv, grammar: doc.grammarFamily, theme: theme, enabled: syntaxOn)
            gv.needsDisplay = true
        }
    }

    private func applyVisualStyle(
        to tv: NSTextView,
        font: NSFont,
        paragraphStyle: NSParagraphStyle,
        direction: TextDirectionMode,
        theme: SquirrelTheme
    ) {
        let preservedSel = tv.selectedRange()

        tv.baseWritingDirection = paragraphStyle.baseWritingDirection
        tv.alignment = paragraphStyle.alignment
        tv.defaultParagraphStyle = paragraphStyle
        tv.font = font
        tv.textColor = theme.textColor

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: theme.textColor,
            .paragraphStyle: paragraphStyle,
        ]
        tv.typingAttributes = attrs

        if let storage = tv.textStorage, storage.length > 0 {
            let full = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.setAttributes(attrs, range: full)
            if appliedAutoDirection && storage.length < 65536 {
                styleParagraphs(in: storage, range: full, base: paragraphStyle)
            }
            storage.endEditing()
            let loc = min(max(0, preservedSel.location), storage.length)
            let len = min(max(0, preservedSel.length), storage.length - loc)
            tv.setSelectedRange(NSRange(location: loc, length: len))
        }
        tv.needsDisplay = true
    }

    private func styleParagraphs(in storage: NSTextStorage, range: NSRange, base: NSParagraphStyle) {
        let text = storage.mutableString
        var location = range.location
        while location < NSMaxRange(range) {
            let paragraph = text.paragraphRange(for: NSRange(location: location, length: 0))
            guard paragraph.length > 0 else { break }
            let sample = text.substring(
                with: NSRange(location: paragraph.location, length: min(256, paragraph.length)))
            if let first = sample.unicodeScalars.first(where: { CharacterSet.letters.contains($0) }) {
                let rtl = (0x590...0x8ff).contains(first.value) || (0xfb1d...0xfefc).contains(first.value)
                let style = base.mutableCopy() as! NSMutableParagraphStyle
                style.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
                style.alignment = rtl ? .right : .left
                let existing =
                    storage.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil)
                    as? NSParagraphStyle
                if existing?.alignment != style.alignment
                    || existing?.baseWritingDirection != style.baseWritingDirection
                {
                    storage.addAttribute(.paragraphStyle, value: style, range: paragraph)
                }
            }
            location = NSMaxRange(paragraph)
        }
    }

    public func textStorage(
        _ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions,
        range: NSRange, changeInLength delta: Int
    ) {
        guard !isProgrammaticChange, mask.contains(.editedCharacters) else { return }
        hostView.gutterView.index.update(storage.mutableString, range: range, delta: delta)
    }

    public func textDidChange(_ notification: Notification) {
        guard !isProgrammaticChange, let id = loadedTabID,
            let tv = notification.object as? SquirrelSmartNSTextView, !tv.hasMarkedText()
        else { return }
        let index = hostView.gutterView.index
        if index.length != tv.textStorage?.length { index.reset(tv.string) }
        updateGutterActiveLine(in: tv)
        hostView.gutterView.needsDisplay = true
        if appliedAutoDirection, index.length < 65536, let storage = tv.textStorage,
            let base = tv.defaultParagraphStyle
        {
            let sel = tv.selectedRange()
            let range = storage.mutableString.paragraphRange(for: sel)
            isProgrammaticChange = true
            styleParagraphs(in: storage, range: range, base: base)
            if tv.selectedRange() != sel { tv.setSelectedRange(sel) }
            isProgrammaticChange = false
        }
        workspace.recordEdit(tabID: id, lines: index.count, length: index.length)
        scheduleColors()
    }

    public func textViewDidChangeSelection(_ notification: Notification) {
        guard !isProgrammaticChange, let tv = notification.object as? NSTextView else { return }
        updateGutterActiveLine(in: tv)
    }

    private func handleScroll() {
        hostView.gutterView.needsDisplay = true
        scheduleColors()
    }

    private func scheduleColors() {
        pendingColor?.cancel()
        guard workspace.syntaxColoringEnabled, let doc = workspace.activeTab,
            !doc.isRichDocument, !doc.isBinaryReadOnly
        else { return }
        let grammar = doc.grammarFamily
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.workspace.syntaxColoringEnabled else { return }
            self.applyOptionalViewportSyntaxColors(
                in: self.hostView.textView, grammar: grammar, theme: self.workspace.theme, enabled: true)
        }
        pendingColor = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.035, execute: work)
    }

    private func updateGutterActiveLine(in tv: NSTextView) {
        let pos = hostView.gutterView.index.position(tv.selectedRange().location)
        hostView.gutterView.activeLineNumber = pos.line
        hostView.onCursorMoved?(pos.line, pos.column)
    }

    private func applyOptionalViewportSyntaxColors(
        in tv: NSTextView,
        grammar: UInt8,
        theme: SquirrelTheme,
        enabled: Bool
    ) {
        guard !tv.hasMarkedText(),
            let lm = tv.layoutManager,
            let tc = tv.textContainer
        else { return }

        guard let ns = tv.textStorage?.mutableString else { return }
        let totalLen = ns.length
        let fullRange = NSRange(location: 0, length: totalLen)
        guard totalLen > 0 else { return }

        guard enabled, grammar != UInt8(SQ_GRAMMAR_PLAIN) else {
            lm.removeTemporaryAttribute(.foregroundColor, forCharacterRange: fullRange)
            return
        }

        let visRect = tv.visibleRect.insetBy(dx: 0, dy: -500)
        let glyphRange = lm.glyphRange(forBoundingRect: visRect, in: tc)
        var target = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let s0 = max(0, target.location - 1500)
        let s1 = min(totalLen, NSMaxRange(target) + 1500, s0 + 32768)
        target = NSIntersectionRange(
            ns.lineRange(for: NSRange(location: s0, length: max(0, s1 - s0))), fullRange)
        if target.length > 32768 {
            target = ns.rangeOfComposedCharacterSequences(
                for: NSRange(location: s0, length: max(0, s1 - s0)))
        }
        guard target.length > 0 else { return }

        lm.removeTemporaryAttribute(.foregroundColor, forCharacterRange: target)
        // The lexer keeps no state between calls. Reading from the top of the file lets a block
        // comment or string that opens above the viewport keep its color. Larger files fall back
        // to reading the visible slice alone.
        if NSMaxRange(target) <= Self.statefulColoringLimit {
            let prefix = NSRange(location: 0, length: NSMaxRange(target))
            let spans = SquirrelNativeBridge.lexVisibleSlice(
                ns.substring(with: prefix), grammar: grammar, maxSpans: Self.statefulSpanLimit)
            if spans.count < Self.statefulSpanLimit {
                for sp in spans {
                    let visible = NSIntersectionRange(
                        NSRange(location: Int(sp.start), length: Int(sp.length)), target)
                    if visible.length > 0 {
                        lm.addTemporaryAttribute(
                            .foregroundColor, value: theme.syntaxColor(forTokenKind: sp.kind),
                            forCharacterRange: visible)
                    }
                }
                return
            }
        }
        let slice = ns.substring(with: target)
        let spans = SquirrelNativeBridge.lexVisibleSlice(slice, grammar: grammar)
        for sp in spans {
            let absLoc = target.location + Int(sp.start)
            let candidate = NSRange(location: absLoc, length: Int(sp.length))
            let safe = NSIntersectionRange(candidate, fullRange)
            if safe.length > 0 && safe.location == absLoc {
                lm.addTemporaryAttribute(
                    .foregroundColor, value: theme.syntaxColor(forTokenKind: sp.kind), forCharacterRange: safe
                )
            }
        }
    }

    static let statefulColoringLimit = 200_000
    static let statefulSpanLimit = 65_536
}
