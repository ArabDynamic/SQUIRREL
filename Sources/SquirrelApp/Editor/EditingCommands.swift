import AppKit

/// How one line is commented out in a language. `close` is set for languages without line comments.
public struct SquirrelCommentStyle: Equatable {
    public let open: String
    public let close: String?

    private static let line: [String: [String]] = [
        "//": [
            "swift", "swiftinterface", "rs", "c", "h", "cpp", "hpp", "cc", "cxx", "hh", "hxx", "ipp",
            "inl", "m", "mm", "metal", "zig", "odin", "d", "go", "mod", "s", "js", "mjs", "cjs", "jsx",
            "ts", "mts", "cts", "tsx", "scss", "less", "styl", "java", "kt", "kts", "scala", "groovy",
            "gradle", "cs", "csx", "fs", "fsx", "dart", "jsonc", "json5", "xcconfig", "prisma", "proto",
            "thrift", "php", "phtml",
        ],
        "#": [
            "py", "pyi", "pyw", "sh", "bash", "zsh", "fish", "ksh", "csh", "command", "rb", "rake",
            "gemspec", "pl", "pm", "r", "rmd", "jl", "nim", "ex", "exs", "yaml", "yml", "toml", "lock",
            "cfg", "conf", "env", "properties", "editorconfig", "cmake", "mk", "nix", "tf", "hcl",
            "dockerfile", "graphql", "gql", "capnp", "sum", "ps1",
        ],
        "--": ["sql", "psql", "lua", "hs", "lhs", "applescript"],
        ";": ["ini", "asm", "nasm", "clj", "cljs", "edn", "lisp", "scm", "rkt"],
        "%": ["tex", "bib", "sty", "cls", "erl", "hrl"],
        "'": ["vb"],
    ]
    private static let block: [String: (String, String)] = [
        "html": ("<!--", "-->"), "htm": ("<!--", "-->"), "xhtml": ("<!--", "-->"),
        "vue": ("<!--", "-->"), "svelte": ("<!--", "-->"), "astro": ("<!--", "-->"),
        "xml": ("<!--", "-->"), "plist": ("<!--", "-->"), "svg": ("<!--", "-->"),
        "xsd": ("<!--", "-->"), "xsl": ("<!--", "-->"), "storyboard": ("<!--", "-->"),
        "xib": ("<!--", "-->"), "entitlements": ("<!--", "-->"), "md": ("<!--", "-->"),
        "markdown": ("<!--", "-->"), "mdx": ("<!--", "-->"), "css": ("/*", "*/"),
        "sass": ("/*", "*/"), "ml": ("(*", "*)"), "mli": ("(*", "*)"),
    ]
    private static let table: [String: SquirrelCommentStyle] = {
        var result = [String: SquirrelCommentStyle]()
        for (mark, extensions) in line {
            for ext in extensions { result[ext] = SquirrelCommentStyle(open: mark, close: nil) }
        }
        for (ext, pair) in block { result[ext] = SquirrelCommentStyle(open: pair.0, close: pair.1) }
        return result
    }()

    /// The file extension decides. A language chosen by hand decides when the extension is not one of its own.
    public static func resolve(title: String, languageName: String, formats: [SupportedFormatInfo])
        -> SquirrelCommentStyle?
    {
        let ext = (title as NSString).pathExtension.lowercased()
        let listed =
            formats.first { $0.name == languageName }?.extensions.lowercased()
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map(String.init) ?? []
        if !ext.isEmpty, listed.isEmpty || listed.contains(ext) { return table[ext] }
        return listed.first.flatMap { table[$0] }
    }
}

extension SquirrelSmartNSTextView {
    var indentUnit: String {
        insertSpacesForTab ? String(repeating: " ", count: max(2, tabSpacesWidth)) : "\t"
    }

    /// Whole lines touched by the selection. A selection that ends at the start of a line leaves that line out.
    private func selectedLineBlock(_ ns: NSString, _ sel: NSRange) -> NSRange {
        var end = NSMaxRange(sel)
        if sel.length > 0, ns.character(at: end - 1) == 10 { end -= 1 }
        return ns.lineRange(for: NSRange(location: sel.location, length: end - sel.location))
    }

    /// Rewrites each selected line and keeps the selection on the same text.
    /// `edit` receives a line without its terminator and returns the new line and the offset where it changed.
    private func rewriteSelectedLines(_ edit: (String) -> (String, Int)?) {
        guard let ns = textStorage?.mutableString else { return }
        let sel = selectedRange()
        let block = selectedLineBlock(ns, sel)
        var output = ""
        var newStart = sel.location
        var newEnd = NSMaxRange(sel)
        var index = block.location
        while index < NSMaxRange(block) {
            var contentsEnd = 0
            var lineEnd = 0
            ns.getLineStart(
                nil, end: &lineEnd, contentsEnd: &contentsEnd, for: NSRange(location: index, length: 0))
            let line = ns.substring(with: NSRange(location: index, length: contentsEnd - index))
            let terminator = ns.substring(
                with: NSRange(location: contentsEnd, length: lineEnd - contentsEnd))
            if let (changed, column) = edit(line) {
                let delta = (changed as NSString).length - (line as NSString).length
                let pivot = index + column
                // An insertion at the caret pushes it right. A removal pulls it back, but not past the change.
                func moved(_ position: Int, _ inclusive: Bool) -> Int {
                    if position < pivot || (position == pivot && !inclusive) { return 0 }
                    return delta >= 0 ? delta : max(delta, pivot - position)
                }
                newStart += moved(sel.location, sel.length == 0)
                newEnd += moved(NSMaxRange(sel), true)
                output += changed
            } else {
                output += line
            }
            output += terminator
            if lineEnd <= index { break }
            index = lineEnd
        }
        guard output != ns.substring(with: block) else { return }
        breakUndoCoalescing()
        applyUndoableEdit(
            in: block, replacement: output,
            select: NSRange(location: newStart, length: max(0, newEnd - newStart)))
        breakUndoCoalescing()
    }

    private static func leadingWhitespace(_ line: String) -> Int {
        var count = 0
        for unit in line.utf16 {
            if unit == 32 || unit == 9 { count += 1 } else { break }
        }
        return count
    }

    /// Tab on a selection that spans lines, and Shift Right in the menu.
    public func indentSelectedLines() {
        let unit = indentUnit
        rewriteSelectedLines { line in
            SquirrelSmartNSTextView.leadingWhitespace(line) == line.utf16.count ? nil : (unit + line, 0)
        }
    }

    /// Shift-Tab, and Shift Left in the menu.
    public func outdentSelectedLines() {
        let width = max(2, tabSpacesWidth)
        rewriteSelectedLines { line in
            var remove = 0
            for unit in line.utf16.prefix(width) {
                if unit == 9 {
                    if remove == 0 { remove = 1 }
                    break
                }
                if unit == 32 { remove += 1 } else { break }
            }
            return remove == 0 ? nil : (String(line.dropFirst(remove)), 0)
        }
    }

    /// Comments the selected lines out, or back in when every one of them is already a comment.
    public func toggleCommentOnSelectedLines() {
        guard let style = commentStyle, let ns = textStorage?.mutableString else {
            NSSound.beep()
            return
        }
        let block = selectedLineBlock(ns, selectedRange())
        let lines = ns.substring(with: block).components(separatedBy: "\n")
            .map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
            .filter { SquirrelSmartNSTextView.leadingWhitespace($0) != $0.utf16.count }
        func isCommented(_ line: String) -> Bool {
            let body = line.dropFirst(SquirrelSmartNSTextView.leadingWhitespace(line))
            guard body.hasPrefix(style.open) else { return false }
            guard let close = style.close else { return true }
            return body.count >= style.open.count + close.count && body.hasSuffix(close)
        }
        // Blank selections get a comment mark to start typing after.
        let remove = !lines.isEmpty && lines.allSatisfy(isCommented)
        let column = lines.map(SquirrelSmartNSTextView.leadingWhitespace).min() ?? 0
        let onlyBlank = lines.isEmpty
        rewriteSelectedLines { line in
            let blank = SquirrelSmartNSTextView.leadingWhitespace(line) == line.utf16.count
            if blank && !onlyBlank { return nil }
            if remove {
                let indent = SquirrelSmartNSTextView.leadingWhitespace(line)
                var body = String(line.dropFirst(indent).dropFirst(style.open.count))
                if let close = style.close {
                    body = String(body.dropLast(close.count))
                    if body.hasSuffix(" ") { body.removeLast() }
                }
                if body.hasPrefix(" ") { body.removeFirst() }
                return (String(line.prefix(indent)) + body, indent)
            }
            let at = min(column, line.utf16.count)
            let head = String(line.prefix(at))
            let body = String(line.dropFirst(at))
            if let close = style.close {
                return ("\(head)\(style.open) \(body) \(close)", at)
            }
            return ("\(head)\(style.open) \(body)", at)
        }
    }

    /// Pasted and dropped text arrives with the line endings of its source. The editor keeps `\n` only.
    static func normalizedLineEndings(_ text: String) -> String {
        guard text.utf16.contains(13) else { return text }
        let ns = NSMutableString(string: text)
        _ = ns.replaceOccurrences(
            of: "\r\n", with: "\n", options: .literal, range: NSRange(location: 0, length: ns.length))
        _ = ns.replaceOccurrences(
            of: "\r", with: "\n", options: .literal, range: NSRange(location: 0, length: ns.length))
        return ns as String
    }
}
