import SwiftUI

struct FolderView: View {
    let root: URL
    let language: AppUILanguage
    let theme: SquirrelTheme
    let open: (URL) -> Void
    let close: () -> Void
    @State private var current: URL?
    @State private var children: [URL] = []
    @State private var error: String?
    @State private var refreshID = UUID()

    var body: some View {
        let folder = current ?? root
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    current = folder.deletingLastPathComponent()
                } label: {
                    Image(systemName: "arrow.up")
                }
                .disabled(folder.standardizedFileURL == root.standardizedFileURL)
                .help(language.tr("Parent folder", "المجلد الأعلى"))
                Text(folder.lastPathComponent).lineLimit(1).truncationMode(.middle).fontWeight(.semibold)
                Spacer(minLength: 0)
                Button {
                    refreshID = UUID()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help(language.tr("Reload", "تحديث"))
                Button(action: close) { Image(systemName: "xmark") }.help(
                    language.tr("Close sidebar", "إغلاق الشريط الجانبي"))
            }.padding(11)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    if let error { Text(error).foregroundStyle(.secondary).padding(8) }
                    ForEach(children, id: \.self) { entry in
                        Button {
                            if entry.hasDirectoryPath { current = entry } else { open(entry) }
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: entry.hasDirectoryPath ? "folder.fill" : "doc.text")
                                    .foregroundColor(
                                        entry.hasDirectoryPath ? Color(nsColor: theme.accent) : .secondary
                                    )
                                    .frame(width: 16)
                                Text(entry.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Spacer(minLength: 0)
                            }.padding(.vertical, 5).padding(.horizontal, 6).contentShape(Rectangle())
                        }.help(entry.path)
                    }
                }.padding(6)
            }
        }
        .font(.system(size: 12)).buttonStyle(.plain)
        .foregroundStyle(Color(nsColor: theme.textColor))
        .background(Color(nsColor: theme.barBackground))
        .environment(\.layoutDirection, language == .ar ? .rightToLeft : .leftToRight)
        .task(id: folder.path + refreshID.uuidString) {
            children = []
            error = nil
            do {
                let listing = try await Task.detached(priority: .utility) {
                    try FileManager.default.contentsOfDirectory(
                        at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
                    ).sorted {
                        if $0.hasDirectoryPath != $1.hasDirectoryPath { return $0.hasDirectoryPath }
                        return $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent)
                            == .orderedAscending
                    }
                }.value
                if !Task.isCancelled {
                    children = listing
                    if listing.isEmpty { error = language.tr("Empty folder", "مجلد فارغ") }
                }
            } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
        }
    }
}
