import AppKit
import Foundation
import SquirrelCppEngine

public enum SquirrelNativeBridge {
    private static func decodeCString<T>(_ tuple: T) -> String {
        withUnsafePointer(to: tuple) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) { cPtr in
                String(cString: cPtr)
            }
        }
    }

    public static func currentMemoryMB() -> Double {
        Double(sq_cpp_process_footprint_bytes()) / (1024.0 * 1024.0)
    }

    public static func allSupportedFormats() -> [SupportedFormatInfo] {
        let total = sq_rust_supported_format_count()
        var list: [SupportedFormatInfo] = []
        list.reserveCapacity(total)

        var nameBuf = [CChar](repeating: 0, count: 64)
        var extBuf = [CChar](repeating: 0, count: 160)
        var grammar: UInt8 = 0

        for idx in 0..<total {
            if sq_rust_get_supported_format(idx, &nameBuf, nameBuf.count, &extBuf, extBuf.count, &grammar) {
                list.append(
                    SupportedFormatInfo(
                        id: idx,
                        name: String(cString: nameBuf),
                        extensions: String(cString: extBuf),
                        grammar: grammar
                    ))
            }
        }
        return list
    }

    public static func detectLanguage(fileName: String, sample: String = "") -> SquirrelLanguageSpec {
        var s = sample
        return fileName.withCString { cPath in
            s.withUTF8 { buf in
                sq_rust_detect_language(cPath, buf.baseAddress, min(buf.count, 256))
            }
        }
    }

    public static func loadDocument(from input: URL, legacyEncoding: SquirrelEncodingOption? = nil)
        throws -> EditorTabDocument
    {
        let url = input.resolvingSymlinksInPath().standardizedFileURL
        let ext = url.pathExtension.lowercased()
        guard let version = FileVersion(url) else { throw CocoaError(.fileReadNoSuchFile) }
        var doc: EditorTabDocument
        if ext == "lottie" {
            let (entry, text) = try LottieArchive.load(url)
            doc = EditorTabDocument(
                fileURL: url, title: url.lastPathComponent, text: text,
                languageName: "Lottie JSON", grammarFamily: UInt8(SQ_GRAMMAR_DATA))
            doc.lottieEntry = entry
        } else if let type = richTypes[ext] {
            let attr = try NSAttributedString(
                url: url, options: [.documentType: type], documentAttributes: nil)
            doc = EditorTabDocument(
                fileURL: url, title: url.lastPathComponent, text: attr.string,
                languageName: ext.uppercased(), isRichDocument: true)
            doc.formattedText = attr
        } else {
            doc = try loadPlain(url, legacyEncoding: legacyEncoding)
        }
        guard version == FileVersion(url) else {
            throw DocumentError("File changed while opening. أعد فتح الملف.")
        }
        doc.diskVersion = version
        if doc.isRichDocument || doc.lottieEntry != nil {
            doc.updateMetrics()
        }
        return doc
    }

    private static func loadPlain(_ url: URL, legacyEncoding: SquirrelEncodingOption?) throws
        -> EditorTabDocument
    {
        // 3. C++20 mmap + ARM64 NEON universal loader
        var mmapBuf = SquirrelMmapBuffer()
        let ok = url.path.withCString { cPath in
            sq_cpp_load_file_fast(cPath, &mmapBuf)
        }
        guard ok else {
            throw NSError(
                domain: "SQUIRREL.IO",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not open file: \(url.lastPathComponent)"]
            )
        }
        defer { sq_cpp_free_buffer(&mmapBuf) }

        var text: String
        if let ptr = mmapBuf.normalized_utf8, mmapBuf.utf8_len > 0 {
            let rawBuf = UnsafeBufferPointer(start: ptr, count: mmapBuf.utf8_len)
            text = String(decoding: rawBuf, as: UTF8.self)
        } else {
            text = ""
        }

        let langName = decodeCString(mmapBuf.language.name)
        var enc = SquirrelEncodingOption(rawValue: mmapBuf.metrics.encoding) ?? .utf8
        let eol = SquirrelLineEndingOption(rawValue: mmapBuf.metrics.line_ending) ?? .lf
        let isBin = mmapBuf.metrics.is_binary != 0
        if enc == .latin1, legacyEncoding != .latin1 {
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            if let arabic = String(data: data, encoding: SquirrelEncodingOption.arabic),
                arabic.data(using: SquirrelEncodingOption.arabic) == data
            {
                let sample = arabic.unicodeScalars.prefix(4096)
                let letters = sample.filter { CharacterSet.letters.contains($0) }
                let count = letters.filter { (0x0600...0x06ff).contains($0.value) }.count
                if legacyEncoding == .win1256 || (count >= 3 && count * 2 >= letters.count) {
                    text = arabic.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(
                        of: "\r", with: "\n")
                    enc = .win1256
                }
            }
        }
        let dir: TextDirectionMode =
            isBin
            ? .ltr
            : SmartScriptDetector.detectDirection(
                text: text,
                fileName: url.lastPathComponent,
                grammarFamily: mmapBuf.language.grammar
            )

        var document = EditorTabDocument(
            fileURL: url,
            title: url.lastPathComponent,
            text: text,
            languageName: langName.isEmpty ? "Plain Text" : langName,
            grammarFamily: mmapBuf.language.grammar,
            isRichDocument: false,
            detectedDirection: dir,
            encoding: enc,
            lineEnding: eol,
            isBinaryReadOnly: isBin,
            byteCount: mmapBuf.metrics.byte_count,
            lineCount: max(1, mmapBuf.metrics.line_count),
            wordCount: mmapBuf.metrics.word_count,
            charCount: mmapBuf.metrics.utf8_char_count
        )
        document.preserveMixedEOL = mmapBuf.metrics.line_ending == 3
        return document
    }

    public static func saveDocument(
        _ doc: EditorTabDocument,
        to url: URL,
        trimTrailingWhitespace: Bool = false,
        ensureFinalNewline: Bool = false
    ) throws {
        if doc.isBinaryReadOnly {
            throw NSError(
                domain: "SQUIRREL.IO",
                code: 2,
                userInfo: [
                    NSLocalizedDescriptionKey: "Binary Hex view is read-only. Use Save As to export text."
                ]
            )
        }

        var outputText = doc.text
        if trimTrailingWhitespace {
            outputText =
                outputText
                .components(separatedBy: "\n")
                .map { line in
                    var s = line
                    while s.last == " " || s.last == "\t" { s.removeLast() }
                    return s
                }
                .joined(separator: "\n")
        }
        if ensureFinalNewline && !outputText.isEmpty && !outputText.hasSuffix("\n") {
            outputText.append("\n")
        }

        if doc.preserveMixedEOL && doc.fileURL == url {
            throw DocumentError("Mixed line endings. استخدم حفظ باسم لتوحيد نهايات الأسطر.")
        }
        try write(doc, to: url, text: doc.isRichDocument ? doc.text : outputText)
    }

    public static func analyzeMetrics(for text: String) -> SquirrelTextMetrics {
        var copy = text
        return copy.withUTF8 { buf in
            sq_cpp_neon_analyze_utf8(buf.baseAddress, buf.count)
        }
    }

    public static func searchMatches(
        in text: String,
        query: String,
        caseInsensitive: Bool = true,
        wholeWord: Bool = false,
        limit: Int = .max
    ) -> [NSRange] {
        guard limit > 0, !query.isEmpty, !text.isEmpty else { return [] }
        var pattern = NSRegularExpression.escapedPattern(for: query)
        if wholeWord { pattern = #"(?<![\p{L}\p{M}\p{N}_])"# + pattern + #"(?![\p{L}\p{M}\p{N}_])"# }
        guard
            let regex = try? NSRegularExpression(
                pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
        else { return [] }
        var ranges: [NSRange] = []
        regex.enumerateMatches(
            in: text, options: [.reportProgress], range: NSRange(location: 0, length: text.utf16.count)
        ) { result, _, stop in
            if Task.isCancelled {
                stop.pointee = true
                return
            }
            if let match = result { ranges.append(match.range) }
            if ranges.count >= limit { stop.pointee = true }
        }
        return ranges
    }

    public static func lexVisibleSlice(_ sliceText: String, grammar: UInt8, maxSpans: Int = 8192)
        -> [SquirrelTokenSpan]
    {
        guard grammar != UInt8(SQ_GRAMMAR_PLAIN), !sliceText.isEmpty else { return [] }
        var spans = [SquirrelTokenSpan](repeating: SquirrelTokenSpan(), count: maxSpans)
        var s = sliceText
        let count = s.withUTF8 { buf in
            sq_rust_lex_utf8_to_utf16_spans(buf.baseAddress, buf.count, grammar, &spans, maxSpans)
        }
        if count < spans.count {
            spans.removeSubrange(count..<spans.count)
        }
        return spans
    }
}
