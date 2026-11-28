import Foundation

// The earlier native preview used UUIDs, Sunday-first weekdays and minute counts.
enum PreviewMigration {
    struct Snapshot: Decodable {
        let tasks: [Task]
        let courses: [ClassEntry]
        let memories: [Memory]
        struct Task: Decodable { let id: UUID; let title: String; let due: Date; let done: Bool }
        struct ClassEntry: Decodable {
            let id: UUID; let name: String; let weekday: Int; let start: Int; let end: Int
            let place: String; let note: String; let important: Bool; let color: Int
        }
        struct Memory: Decodable { let id: UUID; let text: String; let updated: Date }
    }

    static func read() throws -> (tasks: [TaskItem], courses: [Course], memories: [MemoryItem])? {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WayMuseStudentData.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let old = try JSONDecoder().decode(Snapshot.self, from: Data(contentsOf: url))
        func clock(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }
        let colors = ["#036F3B", "#2865AC", "#AF6125", "#7252A3", "#C84B85"]
        let tasks = old.tasks.map { TaskItem(id: $0.id.uuidString, text: $0.title, done: $0.done, deadline: TodayLogic.todayKey($0.due), time: clock(Calendar.current.component(.hour, from: $0.due) * 60 + Calendar.current.component(.minute, from: $0.due))) }
        let courses = old.courses.map { Course(id: $0.id.uuidString, name: $0.name, weekday: ($0.weekday + 5) % 7 + 1, start: clock($0.start), end: clock($0.end), place: $0.place, color: colors.indices.contains($0.color) ? colors[$0.color] : nil, starred: $0.important, note: $0.note) }
        let memories = old.memories.map { MemoryItem(id: $0.id.uuidString, text: $0.text, createdAt: $0.updated) }
        return (tasks, courses, memories)
    }
}
