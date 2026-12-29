import AppKit
import SwiftUI

private struct SquirrelFlatTextField: View {
    let placeholder: String
    @Binding var text: String
    var onSubmitAction: (() -> Void)? = nil

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 12))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.primary.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8)
            )
            .onSubmit {
                onSubmitAction?()
            }
    }
}

private struct SquirrelFlatButton: View {
    let title: String
    var icon: String? = nil
    var isActive: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                }
                if !title.isEmpty {
                    Text(title)
                        .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(
                isDisabled
                    ? Color.primary.opacity(0.32)
                    : (isActive ? Color.primary : Color.primary.opacity(0.86))
            )
            .padding(.horizontal, title.isEmpty ? 8 : 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isActive ? Color.accentColor.opacity(0.19) : Color.primary.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(Color.primary.opacity(isActive ? 0.28 : 0.12), lineWidth: 0.8)
            )
            .contentShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }
}

private struct SquirrelCleanSwitchRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                isOn.toggle()
            }
        } label: {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.primary.opacity(0.90))
                    .lineLimit(1)

                Spacer(minLength: 8)

                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(isOn ? Color.accentColor : Color.primary.opacity(0.16))
                        .frame(width: 32, height: 18)

                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .padding(2)
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct SquirrelSegmentedPill<T: Hashable>: View {
    let options: [(value: T, label: String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, opt in
                let selected = (selection == opt.value)
                Button {
                    selection = opt.value
                } label: {
                    Text(opt.label)
                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.68))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(selected ? Color.accentColor.opacity(0.20) : Color.clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
        )
    }
}

private struct SquirrelCleanMenuRow<T: Hashable>: View {
    let title: String
    let options: [(value: T, label: String)]
    @Binding var selection: T

    private var currentLabel: String {
        options.first(where: { $0.value == selection })?.label ?? ""
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(Color.primary.opacity(0.82))
                .lineLimit(1)

            Spacer(minLength: 8)

            Menu {
                ForEach(Array(options.enumerated()), id: \.offset) { _, opt in
                    Button {
                        selection = opt.value
                    } label: {
                        HStack {
                            Text(opt.label)
                            if selection == opt.value {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(currentLabel)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color.primary.opacity(0.92))
                        .lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.55))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color.primary.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8)
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Popover 0: Simple About Us ("من نحن" / "About SQUIRREL")

public struct AboutSquirrelPopoverView: View {
    @ObservedObject var state: SquirrelWorkspaceState

    public init(state: SquirrelWorkspaceState) {
        self.state = state
    }

    private func loadLogo() -> NSImage? {
        let candidates: [URL?] = [
            Bundle.main.url(forResource: "SQUIRREL_HeaderLogo", withExtension: "png"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                "Resources/SQUIRREL_HeaderLogo.png"),
        ]
        for case let url? in candidates {
            if let img = NSImage(contentsOf: url) {
                img.isTemplate = true
                return img
            }
        }
        return nil
    }

    public var body: some View {
        VStack(spacing: 10) {
            if let img = loadLogo() {
                Image(nsImage: img)
                    .resizable()
                    .renderingMode(.template)
                    .foregroundStyle(Color.primary.opacity(0.92))
                    .frame(width: 44, height: 44)
            }

            VStack(spacing: 5) {
                Text("SQUIRREL")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .tracking(1.0)
                Text(state.tr("Native text and code editor", "محرّر نصوص وشيفرة لنظام ماك"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(spacing: 8) {
                HStack(spacing: 7) {
                    Link("Arab Dynamic", destination: URL(string: "https://arabdynamic.com/")!)
                    Text("·").foregroundStyle(.tertiary)
                    Link("MIT License", destination: URL(string: "https://github.com/ArabDynamic/SQUIRREL/blob/main/LICENSE")!)
                }
                .font(.system(size: 12, weight: .medium))

                HStack(spacing: 16) {
                    Link(destination: URL(string: "https://github.com/ArabDynamic/SQUIRREL")!) {
                        Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Link(destination: URL(string: "https://github.com/Binhanaa")!) {
                        Text(verbatim: "@Binhanaa")
                    }
                }
                .font(.system(size: 11.5, weight: .medium))
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(16)
        .frame(width: 265)
        .environment(\.layoutDirection, state.uiLanguage == .ar ? .rightToLeft : .leftToRight)
    }
}

public struct FontSizePopoverView: View {
    @ObservedObject var state: SquirrelWorkspaceState

    public init(state: SquirrelWorkspaceState) {
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(state.tr("Font Size", "حجم الخط"))
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Text("\(Int(state.fontSize)) pt")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 8) {
                SquirrelFlatButton(title: "", icon: "minus") {
                    state.zoomOut()
                }

                Slider(value: $state.fontSize, in: 10...34, step: 1)
                    .tint(Color(nsColor: state.theme.accent))

                SquirrelFlatButton(title: "", icon: "plus") {
                    state.zoomIn()
                }
            }

            Divider().opacity(0.22)

            HStack(spacing: 8) {
                Text(state.tr("Line Spacing", "تباعد الأسطر"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)

                Slider(value: $state.lineSpacing, in: 0...12, step: 1)
                    .tint(Color(nsColor: state.theme.accent))

                SquirrelFlatButton(title: state.tr("Reset", "افتراضي")) {
                    state.resetZoom()
                    state.lineSpacing = 3.0
                }
            }
        }
        .padding(16)
        .frame(width: 270)
        .environment(\.layoutDirection, state.uiLanguage == .ar ? .rightToLeft : .leftToRight)
    }
}

public struct SearchPopoverView: View {
    @ObservedObject var state: SquirrelWorkspaceState

    public init(state: SquirrelWorkspaceState) {
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(state.tr("Find & Replace", "بحث واستبدال"))
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if !state.findQuery.isEmpty {
                    Text(
                        state.searchMatches.isEmpty
                            ? state.tr("0 matches", "0 نتائج")
                            : "\(state.activeMatchIndex + 1) / \(state.searchMatches.count)"
                    )
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                }
            }

            HStack(spacing: 6) {
                SquirrelFlatTextField(
                    placeholder: state.tr("Find in document...", "بحث في المستند..."),
                    text: $state.findQuery
                ) {
                    state.findNext(forward: true)
                }
                .onChange(of: state.findQuery) {
                    state.requestSearch()
                }

                SquirrelFlatButton(title: "", icon: "chevron.up", isDisabled: state.searchMatches.isEmpty) {
                    state.findNext(forward: false)
                }

                SquirrelFlatButton(title: "", icon: "chevron.down", isDisabled: state.searchMatches.isEmpty) {
                    state.findNext(forward: true)
                }
            }

            HStack(spacing: 6) {
                SquirrelFlatButton(title: "Aa", isActive: state.caseSensitiveSearch) {
                    state.caseSensitiveSearch.toggle()
                    state.requestSearch()
                }
                .help(state.tr("Match Case", "مطابقة حالة الأحرف"))

                SquirrelFlatButton(
                    title: state.tr("Whole Word", "كلمة كاملة"), isActive: state.wholeWordSearch
                ) {
                    state.wholeWordSearch.toggle()
                    state.requestSearch()
                }

                Spacer()
            }

            Divider().opacity(0.22)

            SquirrelFlatTextField(
                placeholder: state.tr("Replace with...", "استبدال بـ..."),
                text: $state.replaceText
            )

            HStack(spacing: 8) {
                SquirrelFlatButton(
                    title: state.tr("Replace", "استبدال"), isDisabled: state.searchMatches.isEmpty
                ) {
                    state.replaceCurrent()
                }

                SquirrelFlatButton(
                    title: state.tr("Replace All", "استبدال الكل"), isDisabled: state.searchMatches.isEmpty
                ) {
                    state.replaceAll()
                }

                Spacer()
            }
        }
        .padding(16)
        .frame(width: 365)
        .environment(\.layoutDirection, state.uiLanguage == .ar ? .rightToLeft : .leftToRight)
    }
}

public struct DeveloperSettingsPopoverView: View {
    @ObservedObject var state: SquirrelWorkspaceState

    public init(state: SquirrelWorkspaceState) {
        self.state = state
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 7) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.85))
                    Text(state.tr("Editor settings", "إعدادات المحرر"))
                        .font(.system(size: 13.5, weight: .bold))
                    Spacer()
                }

                // 1. Themes
                settingsSectionCard(
                    title: state.tr("THEMES (DARK & LIGHT)", "المظاهر الداكنة والفاتحة")
                ) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(SquirrelTheme.allCases) { item in
                            let selected = (state.theme == item)
                            Button {
                                state.theme = item
                            } label: {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(Color(nsColor: item.editorBackground))
                                        .overlay(
                                            Circle().strokeBorder(Color.primary.opacity(0.28), lineWidth: 1)
                                        )
                                        .frame(width: 13, height: 13)

                                    Text(item.title(in: state.uiLanguage))
                                        .font(.system(size: 11, weight: selected ? .semibold : .regular))
                                        .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.82))
                                        .lineLimit(1)

                                    Spacer(minLength: 0)
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(Color.primary)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7)
                                        .fill(
                                            selected
                                                ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.04))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7)
                                        .strokeBorder(
                                            Color.primary.opacity(selected ? 0.28 : 0.08), lineWidth: 0.8)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 2. Auto-Save & Files
                settingsSectionCard(title: state.tr("AUTO-SAVE & FILES", "الحفظ التلقائي والملفات")) {
                    SquirrelCleanSwitchRow(
                        title: state.tr("Enable Automatic Save", "الحفظ التلقائي"),
                        isOn: $state.autoSaveEnabled
                    )

                    if state.autoSaveEnabled {
                        SquirrelCleanSwitchRow(
                            title: state.tr(
                                "Write Changes to the Original File", "كتابة التغييرات في الملف الأصلي"),
                            isOn: $state.autoSaveWritesFiles
                        )

                        SquirrelCleanMenuRow(
                            title: state.tr("Auto-Save Delay", "مهلة الحفظ التلقائي"),
                            options: [(0.5, "0.5s"), (0.9, "0.9s"), (2.0, "2.0s"), (5.0, "5.0s")],
                            selection: $state.autoSaveDelaySeconds
                        )
                    }

                    SquirrelCleanSwitchRow(
                        title: state.tr("Trim Trailing Whitespace on Save", "إزالة المسافات الزائدة عند الحفظ"),
                        isOn: $state.trimTrailingWhitespaceOnSave
                    )

                    SquirrelCleanSwitchRow(
                        title: state.tr("Insert Final Newline on Save", "إنهاء الملف بسطر جديد عند الحفظ"),
                        isOn: $state.ensureFinalNewlineOnSave
                    )

                    SquirrelCleanMenuRow(
                        title: state.tr("Default Encoding", "الترميز الافتراضي"),
                        options: SquirrelEncodingOption.allCases
                            .filter { $0 != .binaryHex }
                            .map { ($0, $0.badge) },
                        selection: $state.defaultEncoding
                    )

                    SquirrelCleanMenuRow(
                        title: state.tr("Line Endings", "نهايات الأسطر"),
                        options: SquirrelLineEndingOption.allCases.map { ($0, $0.fullLabel) },
                        selection: $state.defaultLineEnding
                    )
                }

                // 3. Code & Editor
                settingsSectionCard(title: state.tr("CODE & EDITOR", "الشيفرة والتحرير")) {
                    SquirrelCleanSwitchRow(
                        title: state.tr("Show Line Numbers", "إظهار أرقام الأسطر"),
                        isOn: $state.showLineNumbers
                    )

                    SquirrelCleanSwitchRow(
                        title: state.tr("Syntax Token Coloring", "تلوين الشيفرة"),
                        isOn: $state.syntaxColoringEnabled
                    )

                    SquirrelCleanSwitchRow(
                        title: state.tr("Word Wrap Lines", "التفاف الأسطر الطويلة"),
                        isOn: $state.wordWrap
                    )

                    SquirrelCleanSwitchRow(
                        title: state.tr("Auto-Indent on Enter", "مسافة بادئة تلقائية للأسطر"),
                        isOn: $state.autoIndent
                    )

                    SquirrelCleanSwitchRow(
                        title: state.tr(
                            "Auto-Close Brackets & Quotes", "إغلاق الأقواس وعلامات التنصيص تلقائياً"),
                        isOn: $state.autoCloseBrackets
                    )

                    SquirrelCleanSwitchRow(
                        title: state.tr("Show Invisible Characters", "إظهار المحارف المخفية"),
                        isOn: $state.showInvisibles
                    )

                    SquirrelCleanSwitchRow(
                        title: state.tr("Insert Spaces Instead of Tabs", "استخدام المسافات بدلاً من Tab"),
                        isOn: $state.insertSpacesForTab
                    )

                    HStack {
                        Text(state.tr("Tab Size", "حجم المسافة البادئة (Tab)"))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.82))
                        Spacer()
                        SquirrelSegmentedPill(
                            options: [(2, "2"), (4, "4"), (8, "8")],
                            selection: $state.tabWidth
                        )
                    }
                    .padding(.top, 2)
                }

                // 4. Typography & Language
                settingsSectionCard(title: state.tr("TYPOGRAPHY & LANGUAGE", "الخطوط واتجاه النص")) {
                    SquirrelCleanMenuRow(
                        title: state.tr("Font Family", "نوع الخط"),
                        options: EditorFontFamily.allCases.map { ($0, $0.label(in: state.uiLanguage)) },
                        selection: $state.fontFamily
                    )

                    SquirrelCleanMenuRow(
                        title: state.tr("Text Direction", "اتجاه النص"),
                        options: DirectionPolicyMode.allCases.map { ($0, $0.label(in: state.uiLanguage)) },
                        selection: $state.directionPolicy
                    )

                    HStack {
                        Text(state.tr("App UI Language", "لغة واجهة التطبيق"))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.primary.opacity(0.82))
                        Spacer()
                        SquirrelSegmentedPill(
                            options: AppUILanguage.allCases.map { ($0, $0.displayName) },
                            selection: $state.uiLanguage
                        )
                    }
                    .padding(.top, 2)
                }

                // 5. Footer Actions
                HStack(spacing: 8) {
                    SquirrelFlatButton(title: state.tr("Reset Window Size", "استعادة حجم النافذة")) {
                        state.onRequestResetVerticalWindow?()
                    }

                    Spacer()

                    SquirrelFlatButton(title: state.tr("Reset Defaults", "استعادة الإعدادات الافتراضية")) {
                        state.resetAllSettingsToDefaults()
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 416, height: 500)
        .environment(\.layoutDirection, state.uiLanguage == .ar ? .rightToLeft : .leftToRight)
    }

    private func settingsSectionCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)

            VStack(alignment: .leading, spacing: 6) {
                content()
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
            )
        }
    }
}

public struct LanguageExtensionsPopoverView: View {
    @ObservedObject var state: SquirrelWorkspaceState
    public var onSelect: (() -> Void)?

    public init(state: SquirrelWorkspaceState, onSelect: (() -> Void)? = nil) {
        self.state = state
        self.onSelect = onSelect
    }

    private var filteredFormats: [SupportedFormatInfo] {
        let q = state.languageFilterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !q.isEmpty else { return state.supportedFormats }
        return state.supportedFormats.filter {
            $0.name.localizedCaseInsensitiveContains(q)
                || $0.extensions.localizedCaseInsensitiveContains(q)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                TextField(
                    state.tr("Language or extension…", "تصفية اللغة أو الامتداد..."),
                    text: $state.languageFilterQuery
                )
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                if !state.languageFilterQuery.isEmpty {
                    Button {
                        state.languageFilterQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12.5))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.07)))
            .overlay(
                RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8))

            Divider().opacity(0.22)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(filteredFormats) { fmt in
                        let isCurrent = (state.activeTab?.languageName == fmt.name)
                        Button {
                            state.applyLanguageFormat(fmt)
                            state.showLanguagePopover = false
                            onSelect?()
                        } label: {
                            HStack(alignment: .center, spacing: 8) {
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(fmt.name)
                                        .font(.system(size: 12.5, weight: isCurrent ? .semibold : .regular))
                                        .foregroundStyle(Color.primary)
                                        .lineLimit(1)
                                    Text(fmt.extensions)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                if isCurrent {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(Color.primary)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(isCurrent ? Color.primary.opacity(0.13) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 270)
        }
        .padding(11)
        .frame(width: 320)
        .environment(\.layoutDirection, state.uiLanguage == .ar ? .rightToLeft : .leftToRight)
    }
}

struct PopoverSurface<Content: View>: View {
    @ObservedObject var workspace: SquirrelWorkspaceState
    let content: Content

    var body: some View {
        content
            .background(Color(nsColor: workspace.theme.barBackground))
            .tint(Color(nsColor: workspace.theme.accent))
            .accentColor(Color(nsColor: workspace.theme.accent))
            .environment(\.colorScheme, workspace.theme.colorScheme)
    }
}
