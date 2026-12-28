import AppKit
import SquirrelCppEngine
import SwiftUI

public final class SquirrelCleanGutterView: NSView {
    let index = LineIndex()
    weak var textView: NSTextView?
    weak var scrollView: NSScrollView?

    var theme: SquirrelTheme = .charcoalBlack {
        didSet { if oldValue != theme { needsDisplay = true } }
    }
    var fontSize: CGFloat = 14.0 {
        didSet { if oldValue != fontSize { needsDisplay = true } }
    }
    var activeLineNumber: Int = 1 {
        didSet {
            if oldValue != activeLineNumber {
                needsDisplay = true
            }
        }
    }
    var isRTL: Bool = false {
        didSet {
            if oldValue != isRTL {
                needsDisplay = true
            }
        }
    }

    public override var isFlipped: Bool { true }

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    public static func numberFont(forEditorFontSize size: CGFloat, bold: Bool) -> NSFont {
        NSFont.monospacedDigitSystemFont(
            ofSize: max(10.5, size - 2.0), weight: bold ? .semibold : .regular)
    }

    public static func requiredWidth(forLineCount lines: Int, editorFontSize: CGFloat) -> CGFloat {
        let digits = "\(max(1, lines))" as NSString
        let font = numberFont(forEditorFontSize: editorFontSize, bold: true)
        let w = ceil(digits.size(withAttributes: [.font: font]).width)
        return 10 + max(w, 10) + 5
    }

    @inline(__always)
    private func drawX(forLabelWidth w: CGFloat) -> CGFloat {
        if isRTL {
            return 5.0
        } else {
            return max(10.0, bounds.width - 5.0 - w)
        }
    }

    public override func draw(_ dirtyRect: NSRect) {
        theme.gutterBackground.setFill()
        dirtyRect.intersection(bounds).fill()

        guard let textView,
            let scrollView,
            let layoutManager = textView.layoutManager,
            let textContainer = textView.textContainer
        else { return }

        let visibleDocRect = scrollView.contentView.documentVisibleRect
        let scrollY = visibleDocRect.origin.y
        let insetY = textView.textContainerInset.height

        guard let ns = textView.textStorage?.mutableString else { return }
        let totalLen = ns.length

        let normalAttrs: [NSAttributedString.Key: Any] = [
            .font: Self.numberFont(forEditorFontSize: fontSize, bold: false),
            .foregroundColor: theme.gutterNumberColor,
        ]
        let activeAttrs: [NSAttributedString.Key: Any] = [
            .font: Self.numberFont(forEditorFontSize: fontSize, bold: true),
            .foregroundColor: theme.gutterActiveNumberColor,
        ]

        if totalLen == 0 {
            let lineH = layoutManager.defaultLineHeight(
                for: textView.font ?? NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular))
            let y = insetY - scrollY
            let label = "1" as NSString
            let sz = label.size(withAttributes: activeAttrs)
            label.draw(
                at: NSPoint(x: drawX(forLabelWidth: sz.width), y: y + (lineH - sz.height) * 0.5),
                withAttributes: activeAttrs
            )
            return
        }

        let probeRect = NSRect(
            x: 0,
            y: max(0, visibleDocRect.minY - insetY),
            width: max(textContainer.containerSize.width, 200),
            height: visibleDocRect.height + insetY * 2
        )
        layoutManager.ensureLayout(forBoundingRect: probeRect, in: textContainer)
        let glyphRange = layoutManager.glyphRange(forBoundingRect: probeRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        let safeStart = min(charRange.location, totalLen)
        var lineNumber = index.position(safeStart).line
        var idx = safeStart
        let endIdx = min(totalLen, NSMaxRange(charRange))

        while idx < endIdx {
            let lineCharRange = ns.lineRange(for: NSRange(location: idx, length: 0))
            let glyphIndex = layoutManager.glyphIndexForCharacter(at: lineCharRange.location)
            let fragRect = layoutManager.lineFragmentRect(
                forGlyphAt: glyphIndex, effectiveRange: nil, withoutAdditionalLayout: false)
            let y = fragRect.minY + insetY - scrollY

            let attrs = (lineNumber == activeLineNumber) ? activeAttrs : normalAttrs
            let label = "\(lineNumber)" as NSString
            let sz = label.size(withAttributes: attrs)
            label.draw(
                at: NSPoint(x: drawX(forLabelWidth: sz.width), y: y + (fragRect.height - sz.height) * 0.5),
                withAttributes: attrs
            )

            lineNumber += 1
            let next = NSMaxRange(lineCharRange)
            if next <= idx { break }
            idx = next
        }

        if endIdx == totalLen && totalLen > 0 && ns.character(at: totalLen - 1) == 10 {
            let extra = layoutManager.extraLineFragmentRect
            if extra.height > 0 {
                let y = extra.minY + insetY - scrollY
                let attrs = (lineNumber == activeLineNumber) ? activeAttrs : normalAttrs
                let label = "\(lineNumber)" as NSString
                let sz = label.size(withAttributes: attrs)
                label.draw(
                    at: NSPoint(x: drawX(forLabelWidth: sz.width), y: y + (extra.height - sz.height) * 0.5),
                    withAttributes: attrs
                )
            }
        }
    }
}

// MARK: - Custom NSTextView Subclass (Finder File-Drop Interception + Smart Editing)

public final class SquirrelSmartNSTextView: NSTextView {
    public var onFilesDropped: (([URL]) -> Void)?
    public var autoIndentEnabled: Bool = true
    public var autoCloseBracketsEnabled: Bool = true
    public var insertSpacesForTab: Bool = true
    public var tabSpacesWidth: Int = 4
    public var commentStyle: SquirrelCommentStyle?

    public override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if extractFileURLs(from: sender) != nil { return .copy }
        return super.draggingEntered(sender)
    }

    public override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if extractFileURLs(from: sender) != nil { return .copy }
        return super.draggingUpdated(sender)
    }

    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let urls = extractFileURLs(from: sender), !urls.isEmpty {
            onFilesDropped?(urls)
            return true
        }
        return super.performDragOperation(sender)
    }

    private func extractFileURLs(from info: NSDraggingInfo) -> [URL]? {
        let pb = info.draggingPasteboard
        guard
            let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
                as? [URL],
            !urls.isEmpty
        else { return nil }
        return urls
    }

    func applyUndoableEdit(
        in range: NSRange, replacement: String, select newSelection: NSRange? = nil
    ) {
        guard isEditable, let storage = self.textStorage else { return }
        let clampedLoc = min(max(0, range.location), storage.length)
        let clampedLen = min(max(0, range.length), storage.length - clampedLoc)
        let safeRange = NSRange(location: clampedLoc, length: clampedLen)
        if shouldChangeText(in: safeRange, replacementString: replacement) {
            storage.replaceCharacters(in: safeRange, with: replacement)
            didChangeText()
            if let sel = newSelection {
                let loc = min(max(0, sel.location), storage.length)
                let len = min(max(0, sel.length), storage.length - loc)
                setSelectedRange(NSRange(location: loc, length: len))
            }
        }
    }

    public override func insertNewline(_ sender: Any?) {
        if hasMarkedText() || !autoIndentEnabled {
            super.insertNewline(sender)
            return
        }

        guard let ns = textStorage?.mutableString else { return }
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: sel.location, length: 0))
        let prefixLen = max(0, sel.location - lineRange.location)
        let before = ns.substring(with: NSRange(location: lineRange.location, length: prefixLen))

        var indent = ""
        for ch in before {
            if ch == " " || ch == "\t" { indent.append(ch) } else { break }
        }

        let unit = insertSpacesForTab ? String(repeating: " ", count: max(2, tabSpacesWidth)) : "\t"

        if sel.length == 0 && sel.location > 0 && sel.location < ns.length {
            let l = ns.character(at: sel.location - 1)
            let r = ns.character(at: sel.location)
            if (l == 123 && r == 125) || (l == 91 && r == 93) || (l == 40 && r == 41) {
                let inner = indent + unit
                let expanded = "\n\(inner)\n\(indent)"
                let caret = sel.location + 1 + (inner as NSString).length
                applyUndoableEdit(
                    in: sel, replacement: expanded, select: NSRange(location: caret, length: 0))
                return
            }
        }

        let trimmed = before.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix("{") || trimmed.hasSuffix(":") || trimmed.hasSuffix("[")
            || trimmed.hasSuffix("(")
        {
            indent += unit
        }

        applyUndoableEdit(
            in: sel,
            replacement: "\n" + indent,
            select: NSRange(location: sel.location + 1 + (indent as NSString).length, length: 0)
        )
    }

    public override func insertTab(_ sender: Any?) {
        if hasMarkedText() {
            super.insertTab(sender)
            return
        }
        let sel = selectedRange()
        if sel.length > 0, let ns = textStorage?.mutableString,
            ns.rangeOfCharacter(from: .newlines, options: [], range: sel).location != NSNotFound
        {
            indentSelectedLines()
            return
        }
        if !insertSpacesForTab {
            super.insertTab(sender)
            return
        }
        let spaces = String(repeating: " ", count: max(2, tabSpacesWidth))
        applyUndoableEdit(
            in: sel,
            replacement: spaces,
            select: NSRange(location: sel.location + spaces.count, length: 0)
        )
    }

    public override func insertBacktab(_ sender: Any?) {
        if hasMarkedText() {
            super.insertBacktab(sender)
            return
        }
        outdentSelectedLines()
    }

    public override func readSelection(
        from pboard: NSPasteboard, type: NSPasteboard.PasteboardType
    ) -> Bool {
        if !isRichText, let raw = pboard.string(forType: .string), raw.utf16.contains(13) {
            let range = rangeForUserTextChange
            guard range.location != NSNotFound else { return false }
            let text = Self.normalizedLineEndings(raw)
            applyUndoableEdit(
                in: range, replacement: text,
                select: NSRange(location: range.location + (text as NSString).length, length: 0))
            return true
        }
        return super.readSelection(from: pboard, type: type)
    }

    public override func insertText(_ string: Any, replacementRange: NSRange) {
        if hasMarkedText() || !autoCloseBracketsEnabled {
            super.insertText(string, replacementRange: replacementRange)
            return
        }

        if let s = string as? String, s.utf8.count == 1,
            replacementRange.location == NSNotFound || replacementRange == selectedRange()
        {
            let sel = selectedRange()
            guard let ns = textStorage?.mutableString else { return }
            let pairs: [String: String] = ["{": "}", "[": "]", "(": ")", "\"": "\"", "`": "`"]
            let closers: Set<String> = ["}", "]", ")", "\"", "`"]

            if sel.length > 0, let close = pairs[s] {
                let wrapped = s + ns.substring(with: sel) + close
                applyUndoableEdit(
                    in: sel,
                    replacement: wrapped,
                    select: NSRange(location: sel.location + 1, length: sel.length)
                )
                return
            }

            if sel.length == 0, closers.contains(s), sel.location < ns.length {
                if ns.substring(with: NSRange(location: sel.location, length: 1)) == s {
                    setSelectedRange(NSRange(location: sel.location + 1, length: 0))
                    return
                }
            }

            if sel.length == 0, let close = pairs[s] {
                var ok = true
                if s == "\"" || s == "`", sel.location < ns.length {
                    let next = ns.substring(with: NSRange(location: sel.location, length: 1))
                    if next.rangeOfCharacter(from: .alphanumerics) != nil { ok = false }
                }
                if ok {
                    applyUndoableEdit(
                        in: sel,
                        replacement: s + close,
                        select: NSRange(location: sel.location + 1, length: 0)
                    )
                    return
                }
            }
        }
        super.insertText(string, replacementRange: replacementRange)
    }
}

public final class SquirrelEditorHostNSView: NSView {
    var onCursorMoved: ((Int, Int) -> Void)?
    public let gutterView: SquirrelCleanGutterView
    public let scrollView: NSScrollView
    public let textView: SquirrelSmartNSTextView
    private var gutterWidthConstraint: NSLayoutConstraint!
    private var ltrConstraints: [NSLayoutConstraint] = []
    private var rtlConstraints: [NSLayoutConstraint] = []
    public private(set) var isRTLGutter: Bool = false

    public override init(frame frameRect: NSRect) {
        let sv = SquirrelSmartNSTextView.scrollableTextView()
        sv.borderType = .noBorder
        sv.hasVerticalScroller = true
        sv.hasHorizontalScroller = false
        sv.autohidesScrollers = true
        sv.drawsBackground = true
        sv.focusRingType = .none

        let tv: SquirrelSmartNSTextView
        if let smart = sv.documentView as? SquirrelSmartNSTextView {
            tv = smart
        } else {
            let fallback = SquirrelSmartNSTextView(frame: NSRect(x: 0, y: 0, width: 700, height: 900))
            sv.documentView = fallback
            tv = fallback
        }

        tv.isRichText = false
        tv.importsGraphics = false
        tv.allowsUndo = true
        tv.usesFindBar = false
        tv.drawsBackground = true
        tv.focusRingType = .none
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        // The factory caps the view at the first window width and 10,000,000 points of height.
        // Long lines and very tall documents need room to grow.
        let unbounded = CGFloat.greatestFiniteMagnitude
        tv.maxSize = NSSize(width: unbounded, height: unbounded)
        if let container = tv.textContainer {
            container.size = NSSize(width: container.size.width, height: unbounded)
        }
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.lineFragmentPadding = 0.0
        tv.textContainerInset = NSSize(width: 10, height: 12)
        tv.layoutManager?.allowsNonContiguousLayout = true
        tv.isAutomaticQuoteSubstitutionEnabled = false
        tv.isAutomaticDashSubstitutionEnabled = false
        tv.isAutomaticTextReplacementEnabled = false
        tv.isContinuousSpellCheckingEnabled = false
        tv.isGrammarCheckingEnabled = false
        tv.registerForDraggedTypes([.fileURL])

        self.scrollView = sv
        self.textView = tv
        self.gutterView = SquirrelCleanGutterView(frame: .zero)
        gutterView.textView = tv
        gutterView.scrollView = sv

        super.init(frame: frameRect)
        userInterfaceLayoutDirection = .leftToRight

        gutterView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(gutterView)
        addSubview(scrollView)

        let initialW = SquirrelCleanGutterView.requiredWidth(forLineCount: 1, editorFontSize: 14.0)
        gutterWidthConstraint = gutterView.widthAnchor.constraint(equalToConstant: initialW)

        NSLayoutConstraint.activate([
            gutterView.topAnchor.constraint(equalTo: topAnchor),
            gutterView.bottomAnchor.constraint(equalTo: bottomAnchor),
            gutterWidthConstraint,
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])

        ltrConstraints = [
            gutterView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.leadingAnchor.constraint(equalTo: gutterView.trailingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ]
        rtlConstraints = [
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: gutterView.leadingAnchor),
            gutterView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ]
        NSLayoutConstraint.activate(ltrConstraints)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Automatically moves line numbers to the RIGHT side for Arabic/RTL and LEFT side for English/Code.
    public func setGutterSide(isRTL: Bool) {
        guard isRTL != isRTLGutter else { return }
        isRTLGutter = isRTL
        gutterView.isRTL = isRTL
        if isRTL {
            NSLayoutConstraint.deactivate(ltrConstraints)
            NSLayoutConstraint.activate(rtlConstraints)
        } else {
            NSLayoutConstraint.deactivate(rtlConstraints)
            NSLayoutConstraint.activate(ltrConstraints)
        }
        needsLayout = true
        gutterView.needsDisplay = true
    }

    public func setGutterVisible(_ visible: Bool, lineCount: Int, fontSize: CGFloat) {
        gutterView.isHidden = !visible
        let target: CGFloat =
            visible
            ? SquirrelCleanGutterView.requiredWidth(forLineCount: lineCount, editorFontSize: fontSize)
            : 0.0
        if abs(gutterWidthConstraint.constant - target) > 0.25 {
            gutterWidthConstraint.constant = target
            gutterView.needsDisplay = true
        }
    }
}

// MARK: - Editor Bridge Controller

public final class SquirrelEditorBridgeController: ObservableObject {
    public weak var hostView: SquirrelEditorHostNSView?
    public var activeLoadedTabID: UUID?
    var activateTab: (() -> Void)?

    public var textView: SquirrelSmartNSTextView? { hostView?.textView }
    public var scrollView: NSScrollView? { hostView?.scrollView }
    public var gutterView: SquirrelCleanGutterView? { hostView?.gutterView }

    public func focusEditor() {
        guard let tv = textView else { return }
        tv.window?.makeFirstResponder(tv)
    }

    public func performUndo() {
        textView?.undoManager?.undo()
    }

    public func performRedo() {
        textView?.undoManager?.redo()
    }

    public func liveText(for tabID: UUID, fallback: String) -> String {
        if activeLoadedTabID == tabID, let s = textView?.string {
            return s
        }
        return fallback
    }

    public func currentSelectionAndScroll() -> (NSRange, CGFloat) {
        let sel = textView?.selectedRange() ?? NSRange(location: 0, length: 0)
        let y = scrollView?.contentView.documentVisibleRect.origin.y ?? 0
        return (sel, y)
    }

    public func selectAndRevealRange(_ range: NSRange) {
        guard let tv = textView else { return }
        guard let ns = tv.textStorage?.mutableString else { return }
        guard range.location >= 0, NSMaxRange(range) <= ns.length else { return }
        tv.setSelectedRange(range)
        tv.scrollRangeToVisible(range)
        tv.showFindIndicator(for: range)
        gutterView?.needsDisplay = true
    }

    /// Reads a line number typed with Western or Arabic digits.
    static func lineNumber(from text: String) -> Int? {
        var value = 0
        var seen = false
        for character in text.trimmingCharacters(in: .whitespaces) {
            guard let digit = character.wholeNumberValue, value < 100_000_000 else { return nil }
            value = value * 10 + digit
            seen = true
        }
        return seen && value > 0 ? value : nil
    }

    public func jumpToLine(_ targetLine: Int) {
        guard let tv = textView else { return }
        guard let ns = tv.textStorage?.mutableString else { return }
        guard let index = gutterView?.index else { return }
        let idx = index.starts[max(1, min(targetLine, index.count)) - 1]
        let range = NSRange(location: min(idx, ns.length), length: 0)
        tv.setSelectedRange(range)
        tv.scrollRangeToVisible(range)
        tv.window?.makeFirstResponder(tv)
        gutterView?.needsDisplay = true
    }
}
