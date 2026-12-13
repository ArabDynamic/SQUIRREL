import AppKit
import CoreFoundation
import SquirrelCppEngine

struct FileVersion: Equatable {
    let device: dev_t
    let inode: ino_t
    let size: off_t
    let seconds: Int
    let nanoseconds: Int

    init?(_ url: URL) {
        var info = stat()
        guard stat(url.path, &info) == 0 else { return nil }
        device = info.st_dev
        inode = info.st_ino
        size = info.st_size
        seconds = info.st_ctimespec.tv_sec
        nanoseconds = info.st_ctimespec.tv_nsec
    }
}

struct DocumentError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum LottieArchive {
    private static let error = DocumentError(
        "Cannot safely update this Lottie archive. تعذر تحديث الأرشيف بأمان.")
    // Read while unzip is writing. Waiting for the child first can fill the pipe.
    private static func run(_ path: String, _ arguments: [String], in folder: URL? = nil, limit: Int)
        throws -> Data
    {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.currentDirectoryURL = folder
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let reader = pipe.fileHandleForReading
        var data = Data()
        do {
            while let chunk = try reader.read(upToCount: 65536), !chunk.isEmpty {
                guard data.count + chunk.count <= limit else { throw error }
                data.append(chunk)
            }
        } catch {
            try? reader.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            throw error
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw error }
        return data
    }

    static func load(_ url: URL) throws -> (String, String) {
        let entries = try run("/usr/bin/unzip", ["-Z1", url.path], limit: 4 << 20)
        guard let listing = String(data: entries, encoding: .utf8) else { throw error }
        let names = listing.components(separatedBy: .newlines)
        guard
            let entry = names.first(where: {
                $0.range(of: #"^(animations|a)/[a-zA-Z0-9_. -]+\.json$"#, options: .regularExpression)
                    != nil
            }), names.filter({ $0 == entry }).count == 1
        else { throw error }
        let bytes = try run("/usr/bin/unzip", ["-p", url.path, entry], limit: 64 << 20)
        guard let text = String(data: bytes, encoding: .utf8) else { throw error }
        return (entry, text)
    }

    static func update(_ url: URL, entry: String, text: String) throws -> Data {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let archive = dir.appendingPathComponent("edited.zip")
        let file = dir.appendingPathComponent(entry)
        guard
            entry.range(of: #"^(animations|a)/[a-zA-Z0-9_. -]+\.json$"#, options: .regularExpression)
                != nil,
            let json = text.data(using: .utf8), json.count <= 64 << 20,
            (try? JSONSerialization.jsonObject(with: json)) is [String: Any]
        else {
            throw DocumentError("Invalid animation JSON. ملف الحركة غير صالح.")
        }
        try fm.createDirectory(
            at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: dir) }
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: url, to: archive)
        try json.write(to: file)
        _ = try run("/usr/bin/zip", ["-q", archive.path, entry], in: dir, limit: 65536)
        guard try run("/usr/bin/unzip", ["-p", archive.path, entry], limit: 64 << 20) == json else {
            throw error
        }
        return try Data(contentsOf: archive, options: .mappedIfSafe)
    }
}

extension SquirrelEncodingOption {
    static let arabic = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.windowsArabic.rawValue)))
    var foundation: String.Encoding {
        switch self {
        case .utf16LE: return .utf16LittleEndian
        case .utf16BE: return .utf16BigEndian
        case .latin1: return .isoLatin1
        case .win1256: return Self.arabic
        default: return .utf8
        }
    }

    func encoded(_ text: String, endings: SquirrelLineEndingOption) throws -> Data {
        let output =
            endings == .lf
            ? text : text.replacingOccurrences(of: "\n", with: endings == .crlf ? "\r\n" : "\r")
        guard var data = output.data(using: foundation, allowLossyConversion: false),
            String(data: data, encoding: foundation) == output
        else {
            throw DocumentError("Cannot represent text in \(badge). اختر حفظ باسم بترميز UTF-8.")
        }
        switch self {
        case .utf16LE: data.insert(contentsOf: [0xff, 0xfe], at: 0)
        case .utf16BE: data.insert(contentsOf: [0xfe, 0xff], at: 0)
        case .utf8Bom: data.insert(contentsOf: [0xef, 0xbb, 0xbf], at: 0)
        default: break
        }
        return data
    }
}

extension SquirrelNativeBridge {
    static let richTypes: [String: NSAttributedString.DocumentType] = [
        "rtf": .rtf, "doc": .docFormat, "docx": .officeOpenXML, "odt": .openDocument,
    ]

    static func write(_ doc: EditorTabDocument, to url: URL, text: String) throws {
        let target = url.resolvingSymlinksInPath()
        let ext = target.pathExtension.lowercased()
        let same =
            doc.fileURL?.resolvingSymlinksInPath().standardizedFileURL == target.standardizedFileURL
        let expected = same ? doc.diskVersion : FileVersion(target)
        func validate() throws {
            if FileVersion(target) != expected {
                throw DocumentError("File changed on disk. تغيّر الملف خارجيًا، احفظ نسخة أخرى.")
            }
        }
        try validate()
        let data: Data?
        if ext == "lottie" {
            guard let entry = doc.lottieEntry, let source = doc.fileURL,
                FileVersion(source) == doc.diskVersion
            else {
                throw DocumentError("Choose a JSON file. اختر امتداد JSON.")
            }
            data = try LottieArchive.update(source, entry: entry, text: text)
        } else if let type = richTypes[ext] {
            let attr = doc.formattedText ?? NSAttributedString(string: text)
            guard attr.string == text else {
                throw DocumentError("Formatting mismatch. تعذّر مطابقة النص والتنسيق.")
            }
            data = try attr.data(
                from: NSRange(location: 0, length: attr.length), documentAttributes: [.documentType: type])
        } else if doc.encoding == .utf8 || doc.encoding == .utf8Bom {
            data = nil
        } else {
            data = try doc.encoding.encoded(text, endings: doc.lineEnding)
        }
        try validate()
        let ok = target.path.withCString { path in
            if let data {
                return data.withUnsafeBytes { bytes in
                    sq_cpp_save_file_atomic(
                        path, bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, 0, 0)
                }
            }
            var copy = text
            return copy.withUTF8 {
                sq_cpp_save_file_atomic(
                    path, $0.baseAddress, $0.count, doc.lineEnding.rawValue, doc.encoding == .utf8Bom ? 1 : 0)
            }
        }
        if !ok { throw DocumentError("Save failed. تعذر حفظ \(target.lastPathComponent)") }
    }
}
