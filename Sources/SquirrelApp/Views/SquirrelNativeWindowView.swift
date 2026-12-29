import AppKit
import Combine
import SwiftUI

private final class SquirrelSolidBarView: NSView {
    var fillColor: NSColor = .clear {
        didSet { if oldValue != fillColor { needsDisplay = true } }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        fillColor.setFill()
        dirtyRect.intersection(bounds).fill()
    }
}

// MARK: - Helper: Draggable Empty Header Center (Moves Borderless Window + Double-Click Zoom)

private final class SquirrelWindowDragStrip: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            window?.zoom(nil)
        } else {
            window?.performDrag(with: event)
        }
    }
}

private final class SquirrelTrafficButton: NSButton {
    let circleColor: NSColor
    let glyph: String
    var showSymbol: Bool = false {
        didSet {
            if oldValue != showSymbol { needsDisplay = true }
        }
    }

    init(color: NSColor, glyph: String, tooltip: String, target: AnyObject?, action: Selector?) {
        self.circleColor = color
        self.glyph = glyph
        super.init(frame: NSRect(x: 0, y: 0, width: 13, height: 13))
        self.title = ""
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.focusRingType = .none
        self.toolTip = tooltip
        setAccessibilityLabel(tooltip)
        self.target = target
        self.action = action
        self.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: 13),
            heightAnchor.constraint(equalToConstant: 13),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(ovalIn: rect)
        circleColor.setFill()
        path.fill()
        NSColor.black.withAlphaComponent(0.22).setStroke()
        path.lineWidth = 0.6
        path.stroke()

        if showSymbol {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9.5, weight: .bold),
                .foregroundColor: NSColor.black.withAlphaComponent(0.75),
            ]
            let s = glyph as NSString
            let sz = s.size(withAttributes: attrs)
            s.draw(
                at: NSPoint(x: (bounds.width - sz.width) * 0.5, y: (bounds.height - sz.height) * 0.5 - 0.5),
                withAttributes: attrs
            )
        }
    }
}

private final class SquirrelTrafficClusterView: NSView {
    private var buttons: [SquirrelTrafficButton] = []
    private var tracking: NSTrackingArea?

    func setButtons(_ btns: [SquirrelTrafficButton]) {
        buttons = btns
        let stack = NSStackView(views: btns)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        buttons.forEach { $0.showSymbol = true }
    }

    override func mouseExited(with event: NSEvent) {
        buttons.forEach { $0.showSymbol = false }
    }
}

private final class SquirrelNativeIconButton: NSButton {
    private var symbolName: String
    private let symbolPointSize: CGFloat
    private let dirtyDotView = NSView(frame: .zero)
    private var isActiveHighlight: Bool = false
    private var isHovered: Bool = false
    private var iconTint: NSColor = .white
    private var tracking: NSTrackingArea?

    init(
        symbol: String,
        buttonSize: CGFloat = 26,
        symbolPointSize: CGFloat = 15.5,
        tooltip: String,
        target: AnyObject?,
        action: Selector?
    ) {
        self.symbolName = symbol
        self.symbolPointSize = symbolPointSize
        super.init(frame: NSRect(x: 0, y: 0, width: buttonSize, height: buttonSize))

        self.title = ""
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.focusRingType = .none
        self.imagePosition = .imageOnly
        self.imageScaling = .scaleProportionallyDown
        self.toolTip = tooltip
        setAccessibilityLabel(tooltip)
        self.target = target
        self.action = action
        self.wantsLayer = true
        self.layer?.cornerRadius = 6
        self.translatesAutoresizingMaskIntoConstraints = false

        dirtyDotView.wantsLayer = true
        dirtyDotView.layer?.backgroundColor = NSColor.systemOrange.cgColor
        dirtyDotView.layer?.cornerRadius = 2.25
        dirtyDotView.isHidden = true
        dirtyDotView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(dirtyDotView)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: buttonSize),
            heightAnchor.constraint(equalToConstant: buttonSize),
            dirtyDotView.widthAnchor.constraint(equalToConstant: 4.5),
            dirtyDotView.heightAnchor.constraint(equalToConstant: 4.5),
            dirtyDotView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1),
            dirtyDotView.topAnchor.constraint(equalTo: topAnchor, constant: 1),
        ])

        applySymbolImage()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func applySymbolImage() {
        let cfg = NSImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .regular)
        let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: toolTip)?
            .withSymbolConfiguration(cfg)
        img?.isTemplate = true
        self.image = img
    }

    func configure(
        symbol: String? = nil, tint: NSColor, active: Bool = false, dirtyDot: Bool = false,
        tooltip: String? = nil
    ) {
        if let s = symbol, s != symbolName {
            self.symbolName = s
            applySymbolImage()
        }
        self.iconTint = tint
        self.isActiveHighlight = active
        self.dirtyDotView.isHidden = !dirtyDot
        if let tt = tooltip, toolTip != tt {
            self.toolTip = tt
            setAccessibilityLabel(tt)
        }
        updateVisualHighlight()
    }

    private func updateVisualHighlight() {
        contentTintColor = iconTint.withAlphaComponent((isActiveHighlight || isHovered) ? 1.0 : 0.88)
        if isActiveHighlight {
            layer?.backgroundColor = iconTint.withAlphaComponent(0.18).cgColor
        } else if isHovered {
            layer?.backgroundColor = iconTint.withAlphaComponent(0.10).cgColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
        updateVisualHighlight()
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
        updateVisualHighlight()
    }
}

final class SquirrelTabPillView: NSView {
    let tabID: UUID
    let onSelect: (UUID) -> Void
    let onClose: (UUID) -> Void

    private let titleLabel = NSTextField(labelWithString: "")
    let closeButton = NSButton(frame: .zero)
    private let dirtyDot = NSView(frame: .zero)

    init(
        tab: EditorTabDocument,
        isSelected: Bool,
        theme: SquirrelTheme,
        closeTooltip: String,
        onSelect: @escaping (UUID) -> Void,
        onClose: @escaping (UUID) -> Void
    ) {
        self.tabID = tab.id
        self.onSelect = onSelect
        self.onClose = onClose
        super.init(frame: .zero)

        wantsLayer = true
        translatesAutoresizingMaskIntoConstraints = false

        let fg = theme.textColor
        layer?.backgroundColor =
            (isSelected ? theme.accent.withAlphaComponent(0.13) : NSColor.clear).cgColor
        layer?.borderColor =
            (isSelected ? theme.accent.withAlphaComponent(0.34) : fg.withAlphaComponent(0.10)).cgColor
        layer?.borderWidth = 0.7
        layer?.cornerRadius = 7

        dirtyDot.wantsLayer = true
        dirtyDot.layer?.backgroundColor = NSColor.systemOrange.cgColor
        dirtyDot.layer?.cornerRadius = 2.25
        dirtyDot.isHidden = !tab.isDirty
        dirtyDot.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            dirtyDot.widthAnchor.constraint(equalToConstant: 4.5),
            dirtyDot.heightAnchor.constraint(equalToConstant: 4.5),
        ])

        titleLabel.stringValue = tab.title
        toolTip = tab.fileURL?.path ?? tab.title
        setAccessibilityLabel(tab.title)
        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: isSelected ? .semibold : .regular)
        titleLabel.textColor = isSelected ? theme.accent : fg.withAlphaComponent(0.78)
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.maximumNumberOfLines = 1
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        closeButton.isBordered = false
        closeButton.focusRingType = .none
        closeButton.title = ""
        closeButton.toolTip = closeTooltip
        closeButton.setAccessibilityLabel(closeTooltip + " " + tab.title)
        closeButton.target = self
        closeButton.action = #selector(handleClose)
        if let xImg = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 9.5, weight: .semibold))
        {
            xImg.isTemplate = true
            closeButton.image = xImg
            closeButton.contentTintColor = fg.withAlphaComponent(0.58)
        }
        closeButton.imagePosition = .imageOnly
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        // Keep a fixed hit area at the physical right edge, even for RTL filenames.
        addSubview(dirtyDot)
        addSubview(titleLabel)
        addSubview(closeButton)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            dirtyDot.leftAnchor.constraint(equalTo: leftAnchor, constant: 8),
            dirtyDot.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.leftAnchor.constraint(equalTo: leftAnchor, constant: tab.isDirty ? 18 : 8),
            titleLabel.rightAnchor.constraint(equalTo: closeButton.leftAnchor, constant: -3),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            closeButton.rightAnchor.constraint(equalTo: rightAnchor, constant: -3),
            closeButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 20),
            closeButton.heightAnchor.constraint(equalToConstant: 20),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func mouseDown(with event: NSEvent) {
        onSelect(tabID)
    }

    @objc private func handleClose() {
        onClose(tabID)
    }
}

private enum SquirrelPopoverKind: Equatable {
    case settings
    case font
    case search
    case language
    case about
}

@MainActor
public final class SquirrelNativeWindowView: NSView, NSPopoverDelegate {
    private let workspace: SquirrelWorkspaceState
    private var cancellables = Set<AnyCancellable>()
    private var lastTabsSignature: String = ""

    // Structural Bars (Exact Top-Down Flipped Pixel Frames)
    private let headerBar = SquirrelSolidBarView()
    private let sep1 = SquirrelSolidBarView()
    private let tabBar = SquirrelSolidBarView()
    private let sep2 = SquirrelSolidBarView()
    public let editorHostView = SquirrelEditorHostNSView(frame: .zero)
    private let sep3 = SquirrelSolidBarView()
    private let footerBar = SquirrelSolidBarView()

    // Direct Pure AppKit Editor Driver
    private var editorDriver: SquirrelNativeEditorDriver!

    // Header Controls (Left -> Center -> Right, Fixed LTR Order)
    private let trafficCluster = SquirrelTrafficClusterView()
    private var closeBtn: SquirrelTrafficButton!
    private var minBtn: SquirrelTrafficButton!
    private var zoomBtn: SquirrelTrafficButton!

    private var settingsBtn: SquirrelNativeIconButton!
    private var newBtn: SquirrelNativeIconButton!
    private var openBtn: SquirrelNativeIconButton!
    private var saveBtn: SquirrelNativeIconButton!
    private var undoBtn: SquirrelNativeIconButton!
    private var redoBtn: SquirrelNativeIconButton!
    private var fontBtn: SquirrelNativeIconButton!

    private let dragCenter = SquirrelWindowDragStrip()

    private let logoButton = NSButton(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
    private let brandLabel = NSTextField(labelWithString: "SQUIRREL")
    private var themeBtn: SquirrelNativeIconButton!
    private var langBtn: SquirrelNativeIconButton!
    private var searchBtn: SquirrelNativeIconButton!

    // Tab Strip Stack
    private let tabsStack = NSView()
    private let tabScroll = NSScrollView()
    private var tabList: SquirrelNativeIconButton!
    private var refreshPending = false
    private let cursorLabel = NSTextField(labelWithString: "")
    private var browser: NSHostingView<FolderView>?
    private var folderSignature = ""
    private var lastCursor = (1, 1)
    private var activePill: NSView?
    private var lastWidth: CGFloat = 0
    private var addTabBtn: SquirrelNativeIconButton!

    // Footer Controls
    private let footerTitleLabel = NSTextField(labelWithString: "Untitled.txt")
    private let footerStatusLabel = NSTextField(labelWithString: "")
    private let footerStatsLabel = NSTextField(labelWithString: "Words: 0  •  Lines: 1  •  Chars: 0")
    private let footerEncodingLabel = NSTextField(labelWithString: "UTF-8")
    private let footerSep = SquirrelSolidBarView()
    private let footerLangButton = NSButton(frame: .zero)

    private var activePopoverKind: SquirrelPopoverKind?
    private var activePopover: NSPopover?

    public init(workspace: SquirrelWorkspaceState, frame: NSRect) {
        self.workspace = workspace
        super.init(frame: frame)

        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.masksToBounds = true
        layer?.borderWidth = 1.0
        userInterfaceLayoutDirection = .leftToRight
        registerForDraggedTypes([.fileURL])

        editorDriver = SquirrelNativeEditorDriver(hostView: editorHostView, workspace: workspace)

        for v in [footerBar, sep3, editorHostView, sep2, tabBar, sep1, headerBar] {
            addSubview(v)
        }

        buildHeaderContents()
        buildTabBarContents()
        buildFooterContents()
        editorHostView.onCursorMoved = { [weak self] line, column in
            self?.lastCursor = (line, column)
            self?.updateCursor()
        }
        bindWorkspace()
        refreshAllUI()
        layout()
    }

    required init?(coder: NSCoder) { fatalError() }

    public override func layout() {
        super.layout()
        let w = bounds.width
        let h = bounds.height

        let headerH: CGFloat = 46
        let tabH: CGFloat = 36
        let footerH: CGFloat = 30
        let topUsed = headerH + 1 + tabH + 1
        let bottomUsed = footerH + 1
        let editorH = max(0, h - topUsed - bottomUsed)

        footerBar.frame = NSRect(x: 0, y: 0, width: w, height: footerH)
        sep3.frame = NSRect(x: 0, y: footerH, width: w, height: 1)
        let sidebar = browser == nil ? 0 : min(235, w * 0.28)
        let rtl = workspace.uiLanguage == .ar
        browser?.frame = NSRect(
            x: rtl ? w - sidebar : 0, y: bottomUsed, width: sidebar, height: editorH)
        editorHostView.frame = NSRect(
            x: rtl ? 0 : sidebar, y: bottomUsed, width: w - sidebar, height: editorH)
        if w != lastWidth {
            lastWidth = w
            brandLabel.isHidden = w < 570
            footerStatsLabel.isHidden = w < 810
            cursorLabel.isHidden = w < 600
            footerTitleLabel.isHidden = w < 570
            revealTab()
        }
        sep2.frame = NSRect(x: 0, y: h - topUsed, width: w, height: 1)
        tabBar.frame = NSRect(x: 0, y: h - headerH - 1 - tabH, width: w, height: tabH)
        sep1.frame = NSRect(x: 0, y: h - headerH - 1, width: w, height: 1)
        headerBar.frame = NSRect(x: 0, y: h - headerH, width: w, height: headerH)
    }

    private func updateCursor() {
        let (line, column) = lastCursor
        let value = workspace.tr("Ln \(line)   Col \(column)", "سطر \(line)   عمود \(column)")
        if cursorLabel.stringValue != value { cursorLabel.stringValue = value }
    }

    private func syncFolder() {
        let signature =
            (workspace.folderURL?.path ?? "") + workspace.uiLanguage.rawValue + workspace.theme.rawValue
        guard signature != folderSignature else { return }
        folderSignature = signature
        browser?.removeFromSuperview()
        browser = nil
        if let folder = workspace.folderURL {
            let pane = NSHostingView(
                rootView: FolderView(
                    root: folder, language: workspace.uiLanguage, theme: workspace.theme,
                    open: { [weak self] url in self?.workspace.openFile(url) },
                    close: { [weak self] in self?.workspace.folderURL = nil }))
            addSubview(pane)
            browser = pane
        }
        needsLayout = true
    }

    private func buildHeaderContents() {
        headerBar.userInterfaceLayoutDirection = .leftToRight

        closeBtn = SquirrelTrafficButton(
            color: NSColor(srgbRed: 1.00, green: 0.37, blue: 0.34, alpha: 1),
            glyph: "×",
            tooltip: "Hide Window",
            target: self,
            action: #selector(onCloseClicked)
        )
        minBtn = SquirrelTrafficButton(
            color: NSColor(srgbRed: 1.00, green: 0.74, blue: 0.18, alpha: 1),
            glyph: "−",
            tooltip: "Minimize",
            target: self,
            action: #selector(onMinClicked)
        )
        zoomBtn = SquirrelTrafficButton(
            color: NSColor(srgbRed: 0.16, green: 0.78, blue: 0.25, alpha: 1),
            glyph: "+",
            tooltip: "Zoom",
            target: self,
            action: #selector(onZoomClicked)
        )
        trafficCluster.translatesAutoresizingMaskIntoConstraints = false
        trafficCluster.setButtons([closeBtn, minBtn, zoomBtn])

        settingsBtn = SquirrelNativeIconButton(
            symbol: "gearshape", tooltip: "Settings (⌘,)", target: self,
            action: #selector(onSettingsClicked))
        newBtn = SquirrelNativeIconButton(
            symbol: "doc.badge.plus", tooltip: "New Tab (⌘N)", target: self,
            action: #selector(onNewClicked))
        openBtn = SquirrelNativeIconButton(
            symbol: "folder", tooltip: "Open File or Folder (⌘O)", target: self, action: #selector(onOpenClicked))
        saveBtn = SquirrelNativeIconButton(
            symbol: "square.and.arrow.down", tooltip: "Save (⌘S)", target: self,
            action: #selector(onSaveClicked))
        undoBtn = SquirrelNativeIconButton(
            symbol: "arrow.uturn.backward", tooltip: "Undo (⌘Z)", target: self,
            action: #selector(onUndoClicked))
        redoBtn = SquirrelNativeIconButton(
            symbol: "arrow.uturn.forward", tooltip: "Redo (⇧⌘Z)", target: self,
            action: #selector(onRedoClicked))
        fontBtn = SquirrelNativeIconButton(
            symbol: "textformat.size", tooltip: "Font Size", target: self,
            action: #selector(onFontClicked))

        let leftStack = NSStackView(views: [
            trafficCluster, settingsBtn, newBtn, openBtn, saveBtn, undoBtn, redoBtn, fontBtn,
        ])
        leftStack.orientation = .horizontal
        leftStack.alignment = .centerY
        leftStack.spacing = 5
        leftStack.setCustomSpacing(12, after: trafficCluster)
        leftStack.translatesAutoresizingMaskIntoConstraints = false

        // Draggable Center
        dragCenter.translatesAutoresizingMaskIntoConstraints = false

        // Far-Right Cluster (Right-to-Left: Clickable Logo at very right edge -> SQUIRREL -> Mode -> Language -> Search)
        logoButton.isBordered = false
        logoButton.bezelStyle = .regularSquare
        logoButton.focusRingType = .none
        logoButton.title = ""
        logoButton.imagePosition = .imageOnly
        logoButton.imageScaling = .scaleProportionallyUpOrDown
        logoButton.target = self
        logoButton.action = #selector(onAboutLogoClicked)
        logoButton.toolTip = "About SQUIRREL"
        logoButton.wantsLayer = true
        logoButton.layer?.cornerRadius = 6
        logoButton.translatesAutoresizingMaskIntoConstraints = false
        if let img = loadHeaderSilhouetteImage() {
            img.isTemplate = true
            logoButton.image = img
        }
        NSLayoutConstraint.activate([
            logoButton.widthAnchor.constraint(equalToConstant: 21),
            logoButton.heightAnchor.constraint(equalToConstant: 21),
        ])

        brandLabel.font = NSFont.monospacedSystemFont(ofSize: 13.5, weight: .bold)
        brandLabel.lineBreakMode = .byClipping
        brandLabel.translatesAutoresizingMaskIntoConstraints = false

        themeBtn = SquirrelNativeIconButton(
            symbol: "sun.max", tooltip: "Toggle Light / Dark", target: self,
            action: #selector(onThemeClicked))
        langBtn = SquirrelNativeIconButton(
            symbol: "globe", tooltip: "Switch Language", target: self, action: #selector(onLangClicked))
        searchBtn = SquirrelNativeIconButton(
            symbol: "magnifyingglass", tooltip: "Find & Replace (⌘F)", target: self,
            action: #selector(onSearchClicked))

        let rightStack = NSStackView(views: [searchBtn, langBtn, themeBtn, brandLabel, logoButton])
        rightStack.orientation = .horizontal
        rightStack.alignment = .centerY
        rightStack.spacing = 5
        rightStack.setCustomSpacing(10, after: themeBtn)
        rightStack.setCustomSpacing(6, after: brandLabel)
        rightStack.translatesAutoresizingMaskIntoConstraints = false

        headerBar.addSubview(leftStack)
        headerBar.addSubview(dragCenter)
        headerBar.addSubview(rightStack)

        NSLayoutConstraint.activate([
            leftStack.leadingAnchor.constraint(equalTo: headerBar.leadingAnchor, constant: 12),
            leftStack.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),

            rightStack.trailingAnchor.constraint(equalTo: headerBar.trailingAnchor, constant: -12),
            rightStack.centerYAnchor.constraint(equalTo: headerBar.centerYAnchor),

            dragCenter.leadingAnchor.constraint(equalTo: leftStack.trailingAnchor, constant: 4),
            dragCenter.trailingAnchor.constraint(equalTo: rightStack.leadingAnchor, constant: -4),
            dragCenter.topAnchor.constraint(equalTo: headerBar.topAnchor),
            dragCenter.bottomAnchor.constraint(equalTo: headerBar.bottomAnchor),
        ])
    }

    private func buildTabBarContents() {
        tabBar.userInterfaceLayoutDirection = .leftToRight

        tabScroll.drawsBackground = false
        tabScroll.borderType = .noBorder
        tabScroll.hasHorizontalScroller = false
        tabScroll.hasVerticalScroller = false
        tabScroll.horizontalScrollElasticity = .allowed
        tabScroll.documentView = tabsStack
        tabScroll.translatesAutoresizingMaskIntoConstraints = false
        addTabBtn = SquirrelNativeIconButton(
            symbol: "plus", buttonSize: 26, symbolPointSize: 13, tooltip: "New Tab", target: self,
            action: #selector(onNewClicked))
        tabList = SquirrelNativeIconButton(
            symbol: "chevron.down", buttonSize: 26, symbolPointSize: 12, tooltip: "Tabs", target: self,
            action: #selector(showTabList))
        for v in [tabScroll, addTabBtn!, tabList!] { tabBar.addSubview(v) }
        NSLayoutConstraint.activate([
            tabScroll.leadingAnchor.constraint(equalTo: tabBar.leadingAnchor, constant: 9),
            tabScroll.centerYAnchor.constraint(equalTo: tabBar.centerYAnchor),
            tabScroll.heightAnchor.constraint(equalToConstant: 28),
            addTabBtn.leadingAnchor.constraint(equalTo: tabScroll.trailingAnchor, constant: 5),
            addTabBtn.centerYAnchor.constraint(equalTo: tabBar.centerYAnchor),
            tabList.leadingAnchor.constraint(equalTo: addTabBtn.trailingAnchor, constant: 2),
            tabList.trailingAnchor.constraint(equalTo: tabBar.trailingAnchor, constant: -9),
            tabList.centerYAnchor.constraint(equalTo: tabBar.centerYAnchor),
        ])
    }

    private func revealTab() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let pill = self.activePill else { return }
            self.tabsStack.layoutSubtreeIfNeeded()
            self.tabsStack.scrollToVisible(pill.frame.insetBy(dx: -4, dy: 0))
        }
    }

    @objc private func showTabList() {
        let menu = NSMenu()
        for doc in workspace.tabs {
            let item = NSMenuItem(
                title: (doc.isDirty ? "• " : "") + doc.title, action: #selector(pickTab(_:)),
                keyEquivalent: "")
            item.target = self
            item.representedObject = doc.id
            item.toolTip = doc.fileURL?.path
            if workspace.selectedTabID == doc.id { item.state = .on }
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: tabList)
    }

    @objc private func pickTab(_ item: NSMenuItem) {
        if let id = item.representedObject as? UUID { workspace.selectTab(id) }
    }

    private func buildFooterContents() {
        footerBar.userInterfaceLayoutDirection = .leftToRight

        for lbl in [
            cursorLabel, footerTitleLabel, footerStatusLabel, footerStatsLabel, footerEncodingLabel,
        ] {
            lbl.lineBreakMode = .byTruncatingMiddle
            lbl.maximumNumberOfLines = 1
            lbl.translatesAutoresizingMaskIntoConstraints = false
        }

        footerTitleLabel.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        footerStatusLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        footerStatsLabel.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        cursorLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        footerStatusLabel.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        footerTitleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        footerEncodingLabel.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)

        footerSep.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            footerSep.widthAnchor.constraint(equalToConstant: 1),
            footerSep.heightAnchor.constraint(equalToConstant: 11),
        ])

        footerLangButton.isBordered = false
        footerLangButton.focusRingType = .none
        footerLangButton.wantsLayer = true
        footerLangButton.layer?.cornerRadius = 5
        footerLangButton.font = NSFont.systemFont(ofSize: 11.5, weight: .medium)
        footerLangButton.target = self
        footerLangButton.action = #selector(onLanguageSelectorClicked)
        footerLangButton.translatesAutoresizingMaskIntoConstraints = false
        footerLangButton.setContentHuggingPriority(.required, for: .horizontal)

        let leftStack = NSStackView(views: [footerTitleLabel, footerStatusLabel])
        leftStack.orientation = .horizontal
        leftStack.alignment = .centerY
        leftStack.spacing = 5
        leftStack.translatesAutoresizingMaskIntoConstraints = false

        let rightStack = NSStackView(views: [
            footerStatsLabel, cursorLabel, footerEncodingLabel, footerSep, footerLangButton,
        ])
        rightStack.orientation = .horizontal
        rightStack.alignment = .centerY
        rightStack.spacing = 8
        rightStack.translatesAutoresizingMaskIntoConstraints = false

        footerBar.addSubview(leftStack)
        footerBar.addSubview(rightStack)

        NSLayoutConstraint.activate([
            leftStack.leadingAnchor.constraint(equalTo: footerBar.leadingAnchor, constant: 10),
            leftStack.centerYAnchor.constraint(equalTo: footerBar.centerYAnchor),
            leftStack.trailingAnchor.constraint(
                lessThanOrEqualTo: rightStack.leadingAnchor, constant: -10),

            rightStack.trailingAnchor.constraint(equalTo: footerBar.trailingAnchor, constant: -8),
            rightStack.centerYAnchor.constraint(equalTo: footerBar.centerYAnchor),
            footerLangButton.heightAnchor.constraint(equalToConstant: 21),
        ])
    }

    // MARK: - Combine Live Bindings

    private func bindWorkspace() {
        workspace.objectWillChange
            .sink { [weak self] _ in
                guard let self, !self.refreshPending else { return }
                self.refreshPending = true
                DispatchQueue.main.async { [weak self] in
                    self?.refreshPending = false
                    self?.refreshAllUI()
                }
            }
            .store(in: &cancellables)
    }

    public func refreshAllUI() {
        let theme = workspace.theme
        let fg = theme.textColor
        let muted = fg.withAlphaComponent(0.74)
        syncFolder()
        updateCursor()
        cursorLabel.textColor = theme.accent
        tabList.configure(tint: muted, tooltip: workspace.tr("All tabs", "جميع التبويبات"))

        appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        layer?.backgroundColor = theme.editorBackground.cgColor
        layer?.borderColor = fg.withAlphaComponent(theme.isDark ? 0.16 : 0.18).cgColor

        headerBar.fillColor = theme.barBackground
        tabBar.fillColor = theme.barBackground
        footerBar.fillColor = theme.barBackground
        sep1.fillColor = fg.withAlphaComponent(0.11)
        sep2.fillColor = fg.withAlphaComponent(0.09)
        sep3.fillColor = fg.withAlphaComponent(0.11)
        footerSep.fillColor = fg.withAlphaComponent(0.18)

        closeBtn.toolTip = workspace.tr("Hide Window", "إخفاء النافذة")
        minBtn.toolTip = workspace.tr("Minimize", "تصغير")
        zoomBtn.toolTip = workspace.tr("Zoom", "تكبير النافذة")

        let isPopoverShown = (activePopover?.isShown == true)
        settingsBtn.configure(
            tint: fg, active: isPopoverShown && activePopoverKind == .settings,
            tooltip: workspace.tr("Editor Settings (⌘,)", "إعدادات المحرّر (⌘,)"))
        newBtn.configure(tint: fg, tooltip: workspace.tr("New Tab (⌘N)", "تبويب جديد (⌘N)"))
        openBtn.configure(tint: fg, tooltip: workspace.tr("Open File or Folder (⌘O)", "فتح ملف أو مجلد (⌘O)"))
        saveBtn.configure(
            tint: workspace.activeTab?.saveError == nil ? fg : .systemRed,
            dirtyDot: workspace.activeTab?.isDirty == true, tooltip: workspace.tr("Save (⌘S)", "حفظ (⌘S)")
        )
        undoBtn.configure(tint: fg, tooltip: workspace.tr("Undo (⌘Z)", "تراجع (⌘Z)"))
        redoBtn.configure(tint: fg, tooltip: workspace.tr("Redo (⇧⌘Z)", "إعادة (⇧⌘Z)"))
        fontBtn.configure(
            tint: fg, active: isPopoverShown && activePopoverKind == .font,
            tooltip: workspace.tr("Font Size", "حجم الخط"))

        logoButton.contentTintColor = theme.accent
        logoButton.toolTip = workspace.tr("About SQUIRREL", "عن SQUIRREL")
        logoButton.layer?.backgroundColor =
            (isPopoverShown && activePopoverKind == .about)
            ? fg.withAlphaComponent(0.14).cgColor : NSColor.clear.cgColor
        brandLabel.textColor = fg.withAlphaComponent(0.95)
        themeBtn.configure(
            symbol: theme.isDark ? "sun.max" : "moon", tint: fg,
            tooltip: workspace.tr("Toggle Light / Dark", "تبديل الوضع الفاتح / الداكن"))
        langBtn.configure(tint: fg, tooltip: workspace.tr("Switch UI Language", "تغيير لغة الواجهة"))
        searchBtn.configure(
            tint: fg, active: isPopoverShown && activePopoverKind == .search,
            tooltip: workspace.tr("Find & Replace (⌘F)", "بحث واستبدال (⌘F)"))
        addTabBtn.configure(tint: muted, tooltip: workspace.tr("New Tab (⌘N)", "تبويب جديد (⌘N)"))

        let sig =
            "\(theme.rawValue)|\(workspace.uiLanguage.rawValue)|\(workspace.selectedTabID?.uuidString ?? "")|"
            + workspace.tabs.map { "\($0.id.uuidString):\($0.title):\($0.isDirty)" }.joined(
                separator: ",")
        if sig != lastTabsSignature {
            lastTabsSignature = sig
            tabsStack.subviews.forEach { $0.removeFromSuperview() }
            var offset: CGFloat = 0
            let closeTip = workspace.tr("Close Tab (⌘W)", "إغلاق التبويب (⌘W)")
            for tab in workspace.tabs {
                let pill = SquirrelTabPillView(
                    tab: tab,
                    isSelected: (workspace.selectedTabID == tab.id),
                    theme: theme,
                    closeTooltip: closeTip,
                    onSelect: { [weak self] id in self?.workspace.selectTab(id) },
                    onClose: { [weak self] id in self?.workspace.closeTab(id) }
                )
                pill.translatesAutoresizingMaskIntoConstraints = true
                let labelWidth = (tab.title as NSString).size(withAttributes: [
                    .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
                ]).width
                let width = max(105, min(210, ceil(labelWidth) + 49))
                pill.frame = NSRect(x: offset, y: 1, width: width, height: 26)
                tabsStack.addSubview(pill)
                offset += width + 5
                if workspace.selectedTabID == tab.id { activePill = pill }
            }
            tabsStack.setFrameSize(NSSize(width: offset, height: 28))
            revealTab()
        }

        if let doc = workspace.activeTab {
            footerTitleLabel.stringValue = doc.title
            footerTitleLabel.textColor = muted

            let status: String
            if doc.saveError != nil {
                status = workspace.tr("Save failed • Save As…", "تعذّر الحفظ • احفظ باسم")
            } else if doc.isBinaryReadOnly {
                status = workspace.tr("Read only", "للقراءة فقط")
            } else if let badge = workspace.statusBadge {
                status = badge
            } else if doc.savedDraftRevision == doc.editRevision {
                status = workspace.tr("Draft saved", "حُفظت المسودة")
            } else if doc.isImported || doc.preserveMixedEOL {
                status = workspace.tr("Save a copy", "حفظ نسخة")
            } else if doc.isDirty {
                status = workspace.tr("Edited", "معدّل")
            } else if doc.lastAutoSavedAt != nil {
                status = workspace.tr("Saved", "محفوظ")
            } else {
                status = ""
            }
            footerTitleLabel.toolTip = doc.fileURL?.path
            footerStatusLabel.stringValue = status
            footerStatusLabel.toolTip = doc.saveError ?? status
            footerStatusLabel.textColor =
                doc.saveError != nil ? .systemRed : (doc.isDirty ? theme.accent : muted)
            footerStatusLabel.isHidden = status.isEmpty
            footerStatsLabel.stringValue =
                workspace.uiLanguage == .en
                ? "Words: \(doc.wordCount)  •  Lines: \(doc.lineCount)  •  Chars: \(doc.charCount)"
                : "الكلمات: \(doc.wordCount)  •  الأسطر: \(doc.lineCount)  •  الأحرف: \(doc.charCount)"
            footerStatsLabel.textColor = muted

            footerEncodingLabel.stringValue =
                doc.isRichDocument
                ? ""
                : doc.encoding.badge
                    + (doc.isBinaryReadOnly
                        ? "" : " · " + (doc.preserveMixedEOL ? "Mixed" : doc.lineEnding.shortBadge))
            footerEncodingLabel.textColor = muted

            let briefLanguage = doc.languageName.components(separatedBy: " / ").first ?? doc.languageName
            let langTitle = NSAttributedString(
                string: " \(briefLanguage) ⌃ ",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 11.5, weight: .medium),
                    .foregroundColor: fg.withAlphaComponent(0.90),
                ]
            )
            footerLangButton.attributedTitle = langTitle
            footerLangButton.layer?.backgroundColor =
                fg.withAlphaComponent((isPopoverShown && activePopoverKind == .language) ? 0.15 : 0.07)
                .cgColor
            footerLangButton.toolTip =
                doc.languageName + " • "
                + workspace.tr("Select Language / Extension", "اختيار اللغة والامتداد")
        }

        editorDriver.syncFromWorkspace()
    }

    // MARK: - Actions & Popovers

    @objc private func onCloseClicked() { workspace.onCloseWindow?() }
    @objc private func onMinClicked() { workspace.onMinimizeWindow?() }
    @objc private func onZoomClicked() { workspace.onZoomWindow?() }
    @objc private func onNewClicked() { workspace.createNewDocument() }
    @objc private func onOpenClicked() { workspace.presentOpenPanel() }
    @objc private func onSaveClicked() { workspace.saveActiveDocument(saveAs: false) }
    @objc private func onUndoClicked() { workspace.editorController.performUndo() }
    @objc private func onRedoClicked() { workspace.editorController.performRedo() }
    @objc private func onThemeClicked() { workspace.toggleDarkLightMode() }
    @objc private func onLangClicked() { workspace.toggleUILanguage() }

    @objc public func onSettingsClicked() {
        togglePopover(.settings, anchor: settingsBtn, edge: .minY) {
            DeveloperSettingsPopoverView(state: workspace)
        }
    }

    @objc public func onFontClicked() {
        togglePopover(.font, anchor: fontBtn, edge: .minY) {
            FontSizePopoverView(state: workspace)
        }
    }

    @objc public func onSearchClicked() {
        workspace.requestSearch()
        togglePopover(.search, anchor: searchBtn, edge: .minY) {
            SearchPopoverView(state: workspace)
        }
    }

    @objc public func onLanguageSelectorClicked() {
        workspace.languageFilterQuery = ""
        togglePopover(.language, anchor: footerLangButton, edge: .maxY) {
            LanguageExtensionsPopoverView(state: workspace) { [weak self] in
                self?.closeActivePopover()
            }
        }
    }

    @objc public func onAboutLogoClicked() {
        togglePopover(.about, anchor: logoButton, edge: .minY) {
            AboutSquirrelPopoverView(state: workspace)
        }
    }

    private func closeActivePopover() {
        if let pop = activePopover, pop.isShown {
            pop.performClose(nil)
        }
        activePopover = nil
        activePopoverKind = nil
        workspace.showSearchPopover = false
        refreshAllUI()
    }

    private func togglePopover<Content: View>(
        _ kind: SquirrelPopoverKind,
        anchor: NSView,
        edge: NSRectEdge,
        @ViewBuilder content: () -> Content
    ) {
        if activePopoverKind == kind, let existing = activePopover, existing.isShown {
            closeActivePopover()
            return
        }

        if let existing = activePopover, existing.isShown {
            existing.performClose(nil)
        }

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.delegate = self
        pop.appearance = NSAppearance(named: workspace.theme.isDark ? .darkAqua : .aqua)
        let host = NSHostingController(
            rootView: PopoverSurface(workspace: workspace, content: content()))
        pop.contentViewController = host
        // Without a size the popover is placed for a placeholder height, then takes the SwiftUI size
        // without moving, and ends up away from its button.
        pop.contentSize = host.sizeThatFits(in: NSSize(width: 4000, height: 4000))
        activePopover = pop
        activePopoverKind = kind
        workspace.showSearchPopover = (kind == .search)
        pop.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: edge)
        refreshAllUI()
    }

    public func popoverDidClose(_ notification: Notification) {
        if let closed = notification.object as? NSPopover, closed === activePopover {
            activePopover = nil
            activePopoverKind = nil
            workspace.showSearchPopover = false
            refreshAllUI()
        }
    }

    // MARK: - Window-Wide Finder File Drop (Single Instance Guaranteed)

    public override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        extractFileURLs(from: sender) != nil ? .copy : []
    }

    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if let urls = extractFileURLs(from: sender), !urls.isEmpty {
            workspace.openURLs(urls)
            return true
        }
        return false
    }

    private func extractFileURLs(from info: NSDraggingInfo) -> [URL]? {
        guard
            let urls = info.draggingPasteboard.readObjects(
                forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
            !urls.isEmpty
        else { return nil }
        return urls
    }

    private func loadHeaderSilhouetteImage() -> NSImage? {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "SQUIRREL_HeaderLogo", withExtension: "png"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                "Resources/SQUIRREL_HeaderLogo.png"),
        ]
        for case let url? in candidates {
            if let img = NSImage(contentsOf: url) { return img }
        }
        return nil
    }
}
