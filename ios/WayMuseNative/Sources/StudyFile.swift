import SwiftUI
import PDFKit
import UniformTypeIdentifiers

enum StudyFile {
    static func read(_ url: URL) throws -> String {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 12_000_000 else { throw FileProblem.tooLarge }
        let text: String
        if url.pathExtension.lowercased() == "pdf" {
            guard let document = PDFDocument(url: url) else { throw FileProblem.unreadable }
            var pages: [String] = []
            var length = 0
            for i in 0..<document.pageCount {
                let page = document.page(at: i)?.string ?? ""
                length += page.utf16.count
                guard length <= 12000 else { throw FileProblem.tooLong }
                pages.append(page)
            }
            text = pages.joined(separator: "\n")
        } else { text = try String(contentsOf: url, encoding: .utf8) }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw FileProblem.unreadable }
        guard text.utf16.count <= 12000 else { throw FileProblem.tooLong }
        return text
    }
    enum FileProblem: LocalizedError {
        case tooLong, tooLarge, unreadable
        var errorDescription: String? {
            switch self {
            case .tooLong: return "文档较长，请选取本次想讨论的章节再导入。"
            case .tooLarge: return "请选择小于 12 MB 的文档。"
            case .unreadable: return "没有读到可用文字。扫描件请先识别文字。"
            }
        }
    }
}

struct MemoryDocuments: View {
    @AppStorage("identityDoc") private var identity = ""
    @AppStorage("soulDoc") private var soul = ""
    @AppStorage("memoryDoc") private var memory = ""
    var body: some View {
        Section("记忆文件") {
            document("我是谁 · IDENTITY.md", $identity)
            document("我的原则 · SOUL.md", $soul)
            document("我记得的事 · MEMORY.md", $memory)
        }
    }
    private func document(_ title: String, _ text: Binding<String>) -> some View {
        DisclosureGroup(title) { TextEditor(text: text).frame(minHeight: 140) }
    }
}
