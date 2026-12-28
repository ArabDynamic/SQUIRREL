import AppKit
import Foundation
import SquirrelCppEngine
import SwiftUI

public enum AppUILanguage: String, CaseIterable, Identifiable {
    case en = "en"
    case ar = "ar"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .en: return "English"
        case .ar: return "العربية"
        }
    }

    public func tr(_ english: String, _ arabic: String) -> String {
        self == .en ? english : arabic
    }

    /// The language of a first launch follows the Mac.
    public static var systemDefault: AppUILanguage {
        language(forPreferred: Locale.preferredLanguages)
    }

    static func language(forPreferred identifiers: [String]) -> AppUILanguage {
        (identifiers.first ?? "en").lowercased().hasPrefix("ar") ? .ar : .en
    }
}

// MARK: - 10 Professional Developer & Writer Themes (Default: Charcoal Black)

public enum SquirrelTheme: String, CaseIterable, Identifiable {
    // Dark Themes
    case charcoalBlack = "charcoal_black"
    case obsidianOLED = "obsidian_oled"
    case oneDarkPro = "one_dark_pro"
    case tokyoNight = "tokyo_night"
    case draculaStudio = "dracula_studio"
    case monokaiCharcoal = "monokai_charcoal"
    // Light Themes
    case purePaper = "pure_paper"
    case finderLight = "finder_light"
    case solarizedCream = "solarized_cream"
    case nordicSnow = "nordic_snow"

    public var id: String { rawValue }

    public var isDark: Bool {
        switch self {
        case .charcoalBlack, .obsidianOLED, .oneDarkPro, .tokyoNight, .draculaStudio, .monokaiCharcoal:
            return true
        case .purePaper, .finderLight, .solarizedCream, .nordicSnow:
            return false
        }
    }

    public var colorScheme: ColorScheme {
        isDark ? .dark : .light
    }

    public func title(in lang: AppUILanguage) -> String {
        switch self {
        case .charcoalBlack: return lang.tr("Charcoal Black (Default)", "فحمي (افتراضي)")
        case .obsidianOLED: return lang.tr("Obsidian OLED", "أسود عميق OLED")
        case .oneDarkPro: return lang.tr("One Dark Pro", "ون دارك برو")
        case .tokyoNight: return lang.tr("Tokyo Night", "ليل طوكيو")
        case .draculaStudio: return lang.tr("Dracula Studio", "دراكولا")
        case .monokaiCharcoal: return lang.tr("Monokai Warm", "مونوكاي دافئ")
        case .purePaper: return lang.tr("Pure Paper Light", "ورق أبيض")
        case .finderLight: return lang.tr("Finder Light", "فايندر الفاتح")
        case .solarizedCream: return lang.tr("Solarized Cream", "كريمي دافئ للقراءة")
        case .nordicSnow: return lang.tr("Nordic Snow", "ثلجي هادئ")
        }
    }

    public var editorBackground: NSColor {
        switch self {
        case .charcoalBlack: return NSColor(srgbRed: 0.071, green: 0.075, blue: 0.086, alpha: 1.0)  // #121316 Charcoal Black
        case .obsidianOLED: return NSColor(srgbRed: 0.035, green: 0.037, blue: 0.043, alpha: 1.0)
        case .oneDarkPro: return NSColor(srgbRed: 0.118, green: 0.133, blue: 0.165, alpha: 1.0)
        case .tokyoNight: return NSColor(srgbRed: 0.102, green: 0.106, blue: 0.149, alpha: 1.0)
        case .draculaStudio: return NSColor(srgbRed: 0.129, green: 0.133, blue: 0.173, alpha: 1.0)
        case .monokaiCharcoal: return NSColor(srgbRed: 0.114, green: 0.118, blue: 0.098, alpha: 1.0)
        case .purePaper: return NSColor(srgbRed: 1.000, green: 1.000, blue: 1.000, alpha: 1.0)
        case .finderLight: return NSColor(srgbRed: 0.976, green: 0.980, blue: 0.988, alpha: 1.0)
        case .solarizedCream: return NSColor(srgbRed: 0.992, green: 0.965, blue: 0.890, alpha: 1.0)
        case .nordicSnow: return NSColor(srgbRed: 0.925, green: 0.937, blue: 0.957, alpha: 1.0)
        }
    }

    public var barBackground: NSColor {
        switch self {
        case .charcoalBlack: return NSColor(srgbRed: 0.051, green: 0.054, blue: 0.063, alpha: 1.0)  // #0D0E10 Deep Charcoal Chrome
        case .obsidianOLED: return NSColor(srgbRed: 0.020, green: 0.021, blue: 0.025, alpha: 1.0)
        case .oneDarkPro: return NSColor(srgbRed: 0.090, green: 0.102, blue: 0.129, alpha: 1.0)
        case .tokyoNight: return NSColor(srgbRed: 0.078, green: 0.082, blue: 0.118, alpha: 1.0)
        case .draculaStudio: return NSColor(srgbRed: 0.098, green: 0.102, blue: 0.133, alpha: 1.0)
        case .monokaiCharcoal: return NSColor(srgbRed: 0.086, green: 0.090, blue: 0.075, alpha: 1.0)
        case .purePaper: return NSColor(srgbRed: 0.953, green: 0.957, blue: 0.965, alpha: 1.0)
        case .finderLight: return NSColor(srgbRed: 0.929, green: 0.937, blue: 0.953, alpha: 1.0)
        case .solarizedCream: return NSColor(srgbRed: 0.953, green: 0.922, blue: 0.839, alpha: 1.0)
        case .nordicSnow: return NSColor(srgbRed: 0.878, green: 0.898, blue: 0.925, alpha: 1.0)
        }
    }

    public var gutterBackground: NSColor {
        switch self {
        case .charcoalBlack: return NSColor(srgbRed: 0.063, green: 0.067, blue: 0.077, alpha: 1.0)
        case .obsidianOLED: return NSColor(srgbRed: 0.028, green: 0.030, blue: 0.035, alpha: 1.0)
        case .oneDarkPro: return NSColor(srgbRed: 0.106, green: 0.120, blue: 0.149, alpha: 1.0)
        case .tokyoNight: return NSColor(srgbRed: 0.090, green: 0.094, blue: 0.133, alpha: 1.0)
        case .draculaStudio: return NSColor(srgbRed: 0.114, green: 0.118, blue: 0.153, alpha: 1.0)
        case .monokaiCharcoal: return NSColor(srgbRed: 0.100, green: 0.104, blue: 0.086, alpha: 1.0)
        case .purePaper: return NSColor(srgbRed: 0.976, green: 0.978, blue: 0.984, alpha: 1.0)
        case .finderLight: return NSColor(srgbRed: 0.953, green: 0.959, blue: 0.971, alpha: 1.0)
        case .solarizedCream: return NSColor(srgbRed: 0.973, green: 0.944, blue: 0.865, alpha: 1.0)
        case .nordicSnow: return NSColor(srgbRed: 0.902, green: 0.918, blue: 0.941, alpha: 1.0)
        }
    }

    public var textColor: NSColor {
        switch self {
        case .charcoalBlack, .obsidianOLED:
            return NSColor(srgbRed: 0.925, green: 0.933, blue: 0.949, alpha: 1.0)
        case .oneDarkPro:
            return NSColor(srgbRed: 0.855, green: 0.878, blue: 0.918, alpha: 1.0)
        case .tokyoNight:
            return NSColor(srgbRed: 0.784, green: 0.824, blue: 0.965, alpha: 1.0)
        case .draculaStudio, .monokaiCharcoal:
            return NSColor(srgbRed: 0.965, green: 0.965, blue: 0.945, alpha: 1.0)
        case .purePaper, .finderLight:
            return NSColor(srgbRed: 0.095, green: 0.102, blue: 0.118, alpha: 1.0)
        case .solarizedCream:
            return NSColor(srgbRed: 0.165, green: 0.212, blue: 0.235, alpha: 1.0)
        case .nordicSnow:
            return NSColor(srgbRed: 0.180, green: 0.204, blue: 0.251, alpha: 1.0)
        }
    }

    public var accent: NSColor {
        isDark
            ? NSColor(srgbRed: 1, green: 0.69, blue: 0.36, alpha: 1)
            : NSColor(srgbRed: 0.65, green: 0.29, blue: 0.04, alpha: 1)
    }

    public var gutterNumberColor: NSColor {
        isDark
            ? NSColor(srgbRed: 0.51, green: 0.55, blue: 0.61, alpha: 1.0)
            : NSColor(srgbRed: 0.38, green: 0.41, blue: 0.48, alpha: 1.0)
    }

    public var gutterActiveNumberColor: NSColor {
        isDark
            ? NSColor(srgbRed: 0.78, green: 0.81, blue: 0.87, alpha: 1.0)
            : NSColor(srgbRed: 0.18, green: 0.21, blue: 0.27, alpha: 1.0)
    }

    public var caretColor: NSColor {
        isDark
            ? NSColor(srgbRed: 0.45, green: 0.74, blue: 1.00, alpha: 1.0)
            : NSColor(srgbRed: 0.06, green: 0.40, blue: 0.90, alpha: 1.0)
    }

    public func syntaxColor(forTokenKind kind: UInt8) -> NSColor {
        if isDark {
            switch Int(kind) {
            case SQ_TOK_KEYWORD: return NSColor(srgbRed: 0.98, green: 0.49, blue: 0.53, alpha: 1.0)
            case SQ_TOK_TYPE: return NSColor(srgbRed: 0.46, green: 0.83, blue: 0.97, alpha: 1.0)
            case SQ_TOK_STRING: return NSColor(srgbRed: 0.64, green: 0.87, blue: 0.56, alpha: 1.0)
            case SQ_TOK_NUMBER: return NSColor(srgbRed: 0.95, green: 0.76, blue: 0.43, alpha: 1.0)
            case SQ_TOK_COMMENT: return NSColor(srgbRed: 0.46, green: 0.52, blue: 0.60, alpha: 1.0)
            case SQ_TOK_PREPROCESSOR: return NSColor(srgbRed: 0.82, green: 0.66, blue: 0.99, alpha: 1.0)
            case SQ_TOK_ATTRIBUTE: return NSColor(srgbRed: 0.80, green: 0.67, blue: 0.98, alpha: 1.0)
            case SQ_TOK_FUNCTION: return NSColor(srgbRed: 0.45, green: 0.74, blue: 0.99, alpha: 1.0)
            case SQ_TOK_TAG: return NSColor(srgbRed: 0.50, green: 0.89, blue: 0.62, alpha: 1.0)
            case SQ_TOK_HEADING: return NSColor(srgbRed: 0.99, green: 0.74, blue: 0.36, alpha: 1.0)
            default: return textColor
            }
        } else {
            switch Int(kind) {
            case SQ_TOK_KEYWORD: return NSColor(srgbRed: 0.74, green: 0.11, blue: 0.27, alpha: 1.0)
            case SQ_TOK_TYPE: return NSColor(srgbRed: 0.04, green: 0.42, blue: 0.64, alpha: 1.0)
            case SQ_TOK_STRING: return NSColor(srgbRed: 0.11, green: 0.48, blue: 0.22, alpha: 1.0)
            case SQ_TOK_NUMBER: return NSColor(srgbRed: 0.67, green: 0.36, blue: 0.03, alpha: 1.0)
            case SQ_TOK_COMMENT: return NSColor(srgbRed: 0.45, green: 0.50, blue: 0.56, alpha: 1.0)
            case SQ_TOK_PREPROCESSOR: return NSColor(srgbRed: 0.49, green: 0.23, blue: 0.76, alpha: 1.0)
            case SQ_TOK_ATTRIBUTE: return NSColor(srgbRed: 0.46, green: 0.21, blue: 0.74, alpha: 1.0)
            case SQ_TOK_FUNCTION: return NSColor(srgbRed: 0.06, green: 0.35, blue: 0.74, alpha: 1.0)
            case SQ_TOK_TAG: return NSColor(srgbRed: 0.08, green: 0.47, blue: 0.28, alpha: 1.0)
            case SQ_TOK_HEADING: return NSColor(srgbRed: 0.74, green: 0.31, blue: 0.04, alpha: 1.0)
            default: return textColor
            }
        }
    }
}

// MARK: - Typography & Direction Enums

public enum TextDirectionMode: String, CaseIterable, Identifiable {
    case ltr = "LTR"
    case rtl = "RTL"

    public var id: String { rawValue }
}

public enum DirectionPolicyMode: String, CaseIterable, Identifiable {
    case smartAuto = "auto"
    case forceLTR = "ltr"
    case forceRTL = "rtl"

    public var id: String { rawValue }

    public func label(in lang: AppUILanguage) -> String {
        switch self {
        case .smartAuto: return lang.tr("Smart Auto (Arabic / English)", "تلقائي ذكي (عربي / إنجليزي)")
        case .forceLTR: return lang.tr("Always Left-to-Right (LTR)", "دائماً من اليسار لليمين (LTR)")
        case .forceRTL: return lang.tr("Always Right-to-Left (RTL)", "دائماً من اليمين لليسار (RTL)")
        }
    }
}

public enum EditorFontFamily: String, CaseIterable, Identifiable {
    case smartAuto = "auto"
    case sfMono = "sf_mono"
    case sfPro = "sf_pro"
    case menlo = "menlo"
    case courierNew = "courier_new"
    case geezaPro = "geeza_pro"

    public var id: String { rawValue }

    public func label(in lang: AppUILanguage) -> String {
        switch self {
        case .smartAuto: return lang.tr("Smart Auto (Prose / Code)", "تلقائي (مقالات / أكواد)")
        case .sfMono: return "SF Mono (Developer)"
        case .sfPro: return "SF Pro (System Clean)"
        case .menlo: return "Menlo"
        case .courierNew: return "Courier New"
        case .geezaPro: return "Geeza Pro (Arabic)"
        }
    }

    public func resolveFont(size: CGFloat, isProseDocument: Bool) -> NSFont {
        switch self {
        case .smartAuto:
            return isProseDocument
                ? NSFont.systemFont(ofSize: size, weight: .regular)
                : NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .sfMono:
            return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .sfPro:
            return NSFont.systemFont(ofSize: size, weight: .regular)
        case .menlo:
            return NSFont(name: "Menlo-Regular", size: size)
                ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .courierNew:
            return NSFont(name: "CourierNewPSMT", size: size)
                ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .geezaPro:
            return NSFont(name: "GeezaPro", size: size)
                ?? NSFont.systemFont(ofSize: size, weight: .regular)
        }
    }
}

// MARK: - 5-Filter Smart Script & Direction Detector

public enum SmartScriptDetector {
    @inline(__always)
    private static func isArabicScalar(_ v: UInt32) -> Bool {
        (v >= 0x0600 && v <= 0x06FF)
            || (v >= 0x0750 && v <= 0x077F)
            || (v >= 0x08A0 && v <= 0x08FF)
            || (v >= 0xFB50 && v <= 0xFDFF)
            || (v >= 0xFE70 && v <= 0xFEFF)
    }

    @inline(__always)
    private static func isLatinScalar(_ v: UInt32) -> Bool {
        (v >= 0x0041 && v <= 0x005A)
            || (v >= 0x0061 && v <= 0x007A)
            || (v >= 0x00C0 && v <= 0x024F)
    }

    private static let strictCodeExtensions: Set<String> = [
        "swift", "rs", "c", "h", "cpp", "hpp", "cc", "cxx", "m", "mm", "metal",
        "zig", "go", "s", "asm", "js", "mjs", "cjs", "jsx", "ts", "mts", "tsx",
        "py", "pyi", "rb", "php", "pl", "lua", "r", "jl", "java", "kt", "kts",
        "scala", "gradle", "cs", "fs", "dart", "ex", "exs", "erl", "hs", "ml",
        "clj", "lisp", "scm", "sh", "bash", "zsh", "fish", "ps1", "sql", "graphql",
        "gql", "proto", "prisma", "css", "scss", "sass", "less", "json", "jsonc",
        "jsonl", "yaml", "yml", "toml", "xml", "plist", "ini", "cfg", "conf",
        "env", "cmake", "mk", "nix", "tf", "hcl", "dockerfile", "lottie",
    ]

    /// Evaluates 5 cascading filters to determine whether a document should align & flow RTL (Arabic) or LTR (English/Code):
    /// Filter 1: Programming source-code extension check -> LTR
    /// Filter 2: Opening/First meaningful letter script (decisive on short/newly-typed text)
    /// Filter 3: Arabic vs English total word-count majority
    /// Filter 4: Line-start script majority (handles Arabic articles containing English technical names)
    /// Filter 5: Character-count density score
    public static func detectDirection(text: String, fileName: String, grammarFamily: UInt8)
        -> TextDirectionMode
    {
        // Filter 1: Dedicated code extension
        let ext = (fileName as NSString).pathExtension.lowercased()
        if strictCodeExtensions.contains(ext) {
            return .ltr
        }
        if grammarFamily != UInt8(SQ_GRAMMAR_PROSE) && grammarFamily != UInt8(SQ_GRAMMAR_MARKUP)
            && !ext.isEmpty
        {
            return .ltr
        }

        // Sample a bounded prefix without counting every grapheme in the file.
        let sample = text.prefix(8192)

        var arabicWords = 0
        var englishWords = 0
        var arabicChars = 0
        var englishChars = 0
        var arabicLineStarts = 0
        var englishLineStarts = 0
        var firstScript: TextDirectionMode?

        var currentWordHasArabic = false
        var currentWordHasLatin = false
        var lineResolvedStart = false

        let flushWord = {
            if currentWordHasArabic && !currentWordHasLatin {
                arabicWords += 1
            } else if currentWordHasLatin && !currentWordHasArabic {
                englishWords += 1
            } else if currentWordHasArabic && currentWordHasLatin {
                arabicWords += 1
            }
            currentWordHasArabic = false
            currentWordHasLatin = false
        }

        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if v == 10 || v == 13 {
                flushWord()
                lineResolvedStart = false
                continue
            }
            if v == 32 || v == 9 || CharacterSet.punctuationCharacters.contains(scalar) {
                if v == 32 || v == 9 {
                    flushWord()
                }
                continue
            }

            if isArabicScalar(v) {
                arabicChars += 1
                currentWordHasArabic = true
                if firstScript == nil { firstScript = .rtl }
                if !lineResolvedStart {
                    arabicLineStarts += 1
                    lineResolvedStart = true
                }
            } else if isLatinScalar(v) {
                englishChars += 1
                currentWordHasLatin = true
                if firstScript == nil { firstScript = .ltr }
                if !lineResolvedStart {
                    englishLineStarts += 1
                    lineResolvedStart = true
                }
            }
        }
        flushWord()

        let totalWords = arabicWords + englishWords
        if totalWords == 0 {
            // Empty untitled buffer defaults to LTR when UI defaults to English
            return .ltr
        }

        // Filter 2: Short / just-started typing (1 to 4 words) -> first typed script rules immediately
        if totalWords <= 4, let firstScript {
            if arabicWords > 0 && englishWords == 0 { return .rtl }
            if englishWords > 0 && arabicWords == 0 { return .ltr }
            if arabicWords != englishWords {
                return arabicWords > englishWords ? .rtl : .ltr
            }
            return firstScript
        }

        // Filter 3 + 4 + 5: Weighted multi-filter consensus
        // - Word majority is primary
        // - Line-start majority & character density handle mixed Arabic articles mentioning English tech words
        if arabicWords > englishWords {
            return .rtl
        }
        if arabicLineStarts > englishLineStarts && arabicChars * 10 >= englishChars * 7 {
            return .rtl
        }
        if arabicWords == englishWords {
            if arabicChars != englishChars {
                return arabicChars > englishChars ? .rtl : .ltr
            }
            return firstScript ?? .ltr
        }
        return .ltr
    }
}

// MARK: - Encoding & Line Endings

public enum SquirrelLineEndingOption: UInt8, CaseIterable, Identifiable {
    case lf = 0
    case crlf = 1
    case cr = 2

    public var id: UInt8 { rawValue }

    public var shortBadge: String {
        switch self {
        case .lf: return "LF"
        case .crlf: return "CRLF"
        case .cr: return "CR"
        }
    }

    public var fullLabel: String {
        switch self {
        case .lf: return "LF (macOS / Unix)"
        case .crlf: return "CRLF (Windows)"
        case .cr: return "CR (Classic)"
        }
    }
}

public enum SquirrelEncodingOption: UInt8, CaseIterable, Identifiable {
    case utf8 = 0
    case utf8Bom = 1
    case utf16LE = 2
    case utf16BE = 3
    case win1256 = 4
    case latin1 = 5
    case binaryHex = 6

    public var id: UInt8 { rawValue }

    public var badge: String {
        switch self {
        case .utf8: return "UTF-8"
        case .utf8Bom: return "UTF-8 BOM"
        case .utf16LE: return "UTF-16 LE"
        case .utf16BE: return "UTF-16 BE"
        case .win1256: return "Windows-1256"
        case .latin1: return "ISO-8859-1"
        case .binaryHex: return "HEX"
        }
    }
}

public struct SupportedFormatInfo: Identifiable, Hashable {
    public let id: Int
    public let name: String
    public let extensions: String
    public let grammar: UInt8
}

// MARK: - Document Tab Model

public struct EditorTabDocument: Identifiable {
    public let id: UUID
    public var fileURL: URL?
    public var title: String
    public var text: String
    public var externalSyncToken: Int
    public var isDirty: Bool
    public var lastAutoSavedAt: Date?
    public var languageName: String
    public var grammarFamily: UInt8
    var diskVersion: FileVersion?
    var lottieEntry: String?
    var formattedText: NSAttributedString?
    var saveError: String?
    var editRevision = 0
    var savedDraftRevision = -1
    var preserveMixedEOL = false
    var isImported: Bool { formattedText != nil }
    public var isRichDocument: Bool
    public var detectedDirection: TextDirectionMode
    public var encoding: SquirrelEncodingOption
    public var lineEnding: SquirrelLineEndingOption
    public var isBinaryReadOnly: Bool

    public var byteCount: UInt64
    public var lineCount: UInt64
    public var wordCount: UInt64
    public var charCount: UInt64
    public var cursorLine: Int
    public var cursorColumn: Int

    public var savedSelection: NSRange
    public var savedScrollY: CGFloat

    public var isProseDocument: Bool {
        let ext = (title as NSString).pathExtension.lowercased()
        if ["txt", "md", "markdown", "rtf", "doc", "docx", "odt", "rst", "org"].contains(ext)
            || ext.isEmpty
        {
            return grammarFamily == UInt8(SQ_GRAMMAR_PROSE)
        }
        return false
    }

    public init(
        id: UUID = UUID(),
        fileURL: URL? = nil,
        title: String = "Untitled.txt",
        text: String = "",
        languageName: String = "Plain Text",
        grammarFamily: UInt8 = UInt8(SQ_GRAMMAR_PROSE),
        isRichDocument: Bool = false,
        detectedDirection: TextDirectionMode = .ltr,
        encoding: SquirrelEncodingOption = .utf8,
        lineEnding: SquirrelLineEndingOption = .lf,
        isBinaryReadOnly: Bool = false,
        byteCount: UInt64 = 0,
        lineCount: UInt64 = 1,
        wordCount: UInt64 = 0,
        charCount: UInt64 = 0
    ) {
        self.id = id
        self.fileURL = fileURL
        self.title = title
        self.text = text
        self.externalSyncToken = 1
        self.isDirty = false
        self.lastAutoSavedAt = nil
        self.languageName = languageName
        self.grammarFamily = grammarFamily
        self.isRichDocument = isRichDocument
        self.detectedDirection = detectedDirection
        self.encoding = encoding
        self.lineEnding = lineEnding
        self.isBinaryReadOnly = isBinaryReadOnly
        self.byteCount = byteCount
        self.lineCount = lineCount
        self.wordCount = wordCount
        self.charCount = charCount
        self.cursorLine = 1
        self.cursorColumn = 1
        self.savedSelection = NSRange(location: 0, length: 0)
        self.savedScrollY = 0
    }
}

extension EditorTabDocument {
    mutating func updateMetrics() {
        let m = SquirrelNativeBridge.analyzeMetrics(for: text)
        byteCount = m.byte_count
        lineCount = max(1, m.line_count)
        wordCount = m.word_count
        charCount = m.utf8_char_count
        detectedDirection = SmartScriptDetector.detectDirection(
            text: text, fileName: title, grammarFamily: grammarFamily)
    }
}
