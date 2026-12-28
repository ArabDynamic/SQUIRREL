import AppKit

/// A recovery record never grants permission to overwrite the previous file.
struct DraftStore {
    struct Draft: Codable {
        let id: UUID
        let title: String
        let text: String
        let encoding: UInt8
        let ending: UInt8
        let rich: Data?
    }
    let folder: URL
    static var standard: DraftStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DraftStore(folder: base.appendingPathComponent("SQUIRREL/Drafts", isDirectory: true))
    }

    func save(_ doc: EditorTabDocument) throws {
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let rich = try doc.formattedText.map {
            try $0.data(
                from: NSRange(location: 0, length: $0.length),
                documentAttributes: [.documentType: NSAttributedString.DocumentType.rtfd])
        }
        let draft = Draft(
            id: doc.id, title: doc.title, text: doc.text, encoding: doc.encoding.rawValue,
            ending: doc.lineEnding.rawValue, rich: rich)
        try PropertyListEncoder().encode(draft).write(to: location(doc.id), options: .atomic)
    }

    private func location(_ id: UUID) -> URL {
        folder.appendingPathComponent(id.uuidString + ".draft")
    }
    func remove(_ id: UUID) { try? FileManager.default.removeItem(at: location(id)) }

    func restore() -> [EditorTabDocument] {
        let files =
            (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil))
            ?? []
        return files.filter { $0.pathExtension == "draft" }.sorted { $0.path < $1.path }.compactMap {
            url in
            guard let data = try? Data(contentsOf: url),
                let draft = try? PropertyListDecoder().decode(Draft.self, from: data)
            else { return nil }
            var doc = EditorTabDocument(
                id: draft.id, title: draft.title, text: draft.text,
                encoding: SquirrelEncodingOption(rawValue: draft.encoding) ?? .utf8,
                lineEnding: SquirrelLineEndingOption(rawValue: draft.ending) ?? .lf)
            if let rich = draft.rich,
                let attr = try? NSAttributedString(
                    data: rich, options: [.documentType: NSAttributedString.DocumentType.rtfd],
                    documentAttributes: nil)
            {
                doc.formattedText = attr
                doc.isRichDocument = true
                doc.text = attr.string
            }
            if doc.title.lowercased().hasSuffix(".lottie") { doc.title += ".json" }
            doc.isDirty = true
            doc.savedDraftRevision = doc.editRevision
            doc.updateMetrics()
            return doc
        }
    }
}

/// Only a close, a manual save or termination must wait for a running disk commit.
final class SaveJob {
    static let writer = DispatchQueue(label: "com.squirrel.writer", qos: .utility)
    private let result: DispatchWorkItem
    private final class Output { var value: Result<FileVersion?, Error>? }
    private let output = Output()
    let revision: Int
    let draft: Bool

    init(
        document: EditorTabDocument, store: DraftStore, writesFile: Bool, trim: Bool, newline: Bool,
        finished: @escaping () -> Void
    ) {
        revision = document.editRevision
        draft =
            !writesFile || document.fileURL == nil || document.isImported || document.preserveMixedEOL
        let output = self.output
        let draft = self.draft
        result = DispatchWorkItem {
            output.value = Result {
                if !draft, let url = document.fileURL {
                    try SquirrelNativeBridge.saveDocument(
                        document, to: url, trimTrailingWhitespace: trim, ensureFinalNewline: newline)
                    return FileVersion(url)
                }
                try store.save(document)
                return nil
            }
        }
        result.notify(queue: .main, execute: finished)
        Self.writer.async(execute: result)
    }
    func wait() -> Result<FileVersion?, Error> {
        result.wait()
        return output.value!
    }
}
