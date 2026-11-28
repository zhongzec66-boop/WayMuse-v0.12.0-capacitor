import Foundation
import PDFKit

/// 读取用户选中的文档，只取文本；超长按段落切成多段。
enum StudyFile {
    static let maxChars = 12_000
    static let segmentChars = 5_000

    enum Problem: LocalizedError {
        case tooLarge
        case unreadable
        var errorDescription: String? {
            switch self {
            case .tooLarge: return "文件太大，请选择小于 12 MB 的文档。"
            case .unreadable: return "没有读到可用文字。扫描件请先用图片发给我。"
            }
        }
    }

    static func read(_ url: URL) throws -> [DocAttachment] {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }

        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= 12_000_000 else { throw Problem.tooLarge }

        let text: String
        if url.pathExtension.lowercased() == "pdf" {
            guard let document = PDFDocument(url: url) else { throw Problem.unreadable }
            var pages: [String] = []
            var length = 0
            for index in 0..<document.pageCount {
                let page = document.page(at: index)?.string ?? ""
                length += page.count
                if length > maxChars { break }
                pages.append(page)
            }
            text = pages.joined(separator: "\n")
        } else {
            var decoded = ""
            if let utf8 = try? String(contentsOf: url, encoding: .utf8) {
                decoded = utf8
            } else if let data = try? Data(contentsOf: url),
                      let latin = String(data: data, encoding: .isoLatin1) {
                // 非 UTF-8 的纯文本（如 GBK）用 Latin-1 兜底，至少不空
                decoded = latin
            }
            text = decoded
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw Problem.unreadable }

        let clipped = String(trimmed.prefix(maxChars))
        let chunks = segment(clipped)
        let name = url.lastPathComponent
        return chunks.enumerated().map { index, chunk in
            DocAttachment(
                name: name,
                text: chunk,
                segment: index + 1,
                segments: chunks.count
            )
        }
    }

    /// 按段落切，不切断句子；每段约 5,000 字
    static func segment(_ text: String) -> [String] {
        guard text.count > segmentChars else { return [text] }
        var chunks: [String] = []
        var current = ""
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if current.count + line.count > segmentChars, !current.isEmpty {
                chunks.append(current)
                current = ""
            }
            current += line + "\n"
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }
}
