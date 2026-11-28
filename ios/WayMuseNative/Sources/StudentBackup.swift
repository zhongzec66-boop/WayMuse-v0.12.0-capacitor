import SwiftUI
import UniformTypeIdentifiers
import CryptoKit

struct StudentArchive: Codable {
    var tasks: [TaskItem]
    var courses: [Course]
    var memories: [MemoryItem]

    static func read(_ data: Data) throws -> Self {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let direct = try? decoder.decode(Self.self, from: data) { return direct }
        struct WebBackup: Decodable { let app: String; let schemaVersion: Int; let entries: [String:String] }
        let backup = try decoder.decode(WebBackup.self, from: data)
        guard backup.app == "WayMuse", (1...3).contains(backup.schemaVersion) else { throw CocoaError(.fileReadCorruptFile) }
        func rows(_ key: String) throws -> [[String:Any]] {
            guard let raw = backup.entries["waymuse-demo-" + key] else { return [] }
            guard let list = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [Any] else { throw CocoaError(.fileReadCorruptFile) }
            return try list.enumerated().map { index, value in
                var row: [String:Any]
                if let object = value as? [String:Any] { row = object }
                else if let text = value as? String { row = ["text": text] }
                else { throw CocoaError(.fileReadCorruptFile) }
                if (row["id"] as? String ?? "").isEmpty {
                    let seed = try JSONSerialization.data(withJSONObject: row, options: .sortedKeys)
                    row["id"] = SHA256.hash(data: Data("\(key)-\(index)-".utf8) + seed).map { String(format: "%02x", $0) }.joined()
                }
                return row
            }
        }
        let tasks = try rows("tasks").map { r -> TaskItem in
            guard let text = r["text"] as? String, let id = r["id"] as? String else { throw CocoaError(.fileReadCorruptFile) }
            return TaskItem(id: id, text: text, done: r["done"] as? Bool ?? false, deadline: r["deadline"] as? String, category: r["category"] as? String, completedAt: (r["completedAt"] as? Double).map { Date(timeIntervalSince1970: $0/1000) }, time: r["time"] as? String)
        }
        let courses = try rows("courses").map { r -> Course in
            guard let name = r["name"] as? String, let id = r["id"] as? String, let day = r["weekday"] as? Int, (0...6).contains(day), let start = r["start"] as? String, let end = r["end"] as? String else { throw CocoaError(.fileReadCorruptFile) }
            return Course(id: id, name: name, weekday: day == 0 ? 7 : day, start: start, end: end, place: r["place"] as? String ?? "", weeks: r["weeks"] as? [Int] ?? [], color: r["color"] as? String, starred: r["starred"] as? Bool ?? false, note: r["note"] as? String ?? "")
        }
        let memories = try rows("memories").map { r -> MemoryItem in
            guard let id = r["id"] as? String, let text = r["text"] as? String else { throw CocoaError(.fileReadCorruptFile) }
            return MemoryItem(id: id, text: text, kind: r["kind"] as? String ?? "normal", createdAt: (r["createdAt"] as? Double).map { Date(timeIntervalSince1970: $0/1000) } ?? Date())
        }
        return Self(tasks: tasks, courses: courses, memories: memories)
    }
}

struct ArchiveDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let value = configuration.file.regularFileContents else { throw CocoaError(.fileReadUnknown) }
        data = value
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct StudentBackupSettings: View {
    @EnvironmentObject var store: StudentStore
    @State private var exporting = false
    @State private var importing = false
    @State private var document: ArchiveDocument?
    @State private var preview: StudentArchive?
    var body: some View {
        Section("课表、待办与记忆") {
            Button("导出学生资料") {
                do {
                    let encoder = JSONEncoder()
                    encoder.dateEncodingStrategy = .iso8601
                    document = try ArchiveDocument(encoder.encode(StudentArchive(tasks: store.tasks, courses: store.courses, memories: store.memories)))
                    exporting = true
                } catch { store.error = error.localizedDescription }
            }
            Button("从 WayMuse 备份导入") { importing = true }
            if let preview {
                Text("备份含 \(preview.courses.count) 节课、\(preview.tasks.count) 项待办和 \(preview.memories.count) 条记忆。相同编号保留本机内容。")
                Button("确认合并") { store.merge(preview); self.preview = nil }
                Button("取消导入") { self.preview = nil }
            }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "WayMuse学生资料") { result in
            if case .failure(let error) = result { store.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                preview = try StudentArchive.read(Data(contentsOf: url))
            } catch { preview = nil; store.error = error.localizedDescription }
        }
    }
}
