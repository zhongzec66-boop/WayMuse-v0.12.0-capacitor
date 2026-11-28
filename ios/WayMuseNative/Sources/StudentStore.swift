import Foundation
import Combine

/// 本机学生数据（课程 / 任务 / 记忆）。
///
/// 先做最小可用：JSON 落在 Documents 下，跨启动保留。
/// 不接服务端同步——同步模型尚未设计（见 docs/API-CONTRACT.md 第 7 节）。
final class StudentStore: ObservableObject {
    @Published private(set) var courses: [Course] = []
    @Published private(set) var tasks: [TaskItem] = []
    @Published private(set) var memories: [MemoryItem] = []

    private let fileURL: URL

    init(fileName: String = "student-data.json") {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.fileURL = directory.appendingPathComponent(fileName)
        load()
    }

    // MARK: - 读取

    var openTasks: [TaskItem] { tasks.filter { !$0.done } }

    func todayTasks(today: String = TodayLogic.todayKey()) -> [TaskItem] {
        TodayLogic.displayTasks(tasks, today: today)
    }

    func todayCourses(weekday: Int) -> [Course] {
        TodayLogic.coursesToday(courses, weekday: weekday)
    }

    // MARK: - 写入

    func addCourse(_ course: Course) {
        courses.append(course)
        save()
    }

    func updateCourse(_ course: Course) {
        guard let index = courses.firstIndex(where: { $0.id == course.id }) else { return }
        courses[index] = course
        save()
    }

    func deleteCourse(id: String) {
        courses.removeAll { $0.id == id }
        save()
    }

    func addTask(_ task: TaskItem) {
        tasks.append(task)
        save()
    }

    func toggleTask(id: String) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].done.toggle()
        tasks[index].completedAt = tasks[index].done ? Date() : nil
        save()
    }

    func deleteTask(id: String) {
        tasks.removeAll { $0.id == id }
        save()
    }

    func addMemory(_ memory: MemoryItem) {
        memories.append(memory)
        save()
    }

    func deleteMemory(id: String) {
        memories.removeAll { $0.id == id }
        save()
    }

    // MARK: - 持久化

    private struct Snapshot: Codable {
        var courses: [Course]
        var tasks: [TaskItem]
        var memories: [MemoryItem]
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(Snapshot.self, from: data) else { return }
        courses = snapshot.courses
        tasks = snapshot.tasks
        memories = snapshot.memories
    }

    private func save() {
        let snapshot = Snapshot(courses: courses, tasks: tasks, memories: memories)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
