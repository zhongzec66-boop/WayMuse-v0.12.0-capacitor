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

    @Published var error: String?
    var context: String {
        guard UserDefaults.standard.object(forKey: "allowStudentContext") as? Bool ?? true else { return "" }
        let weekday = (Calendar.current.component(.weekday, from: Date()) + 5) % 7 + 1
        let lines = todayCourses(weekday: weekday).map { [$0.name, $0.start, $0.end, $0.place, $0.note].joined(separator: " ") }
        let journal = memories.filter { $0.kind == "diary" && $0.shareWithAgent == true }.sorted { $0.createdAt > $1.createdAt }.prefix(3).map { "日记 " + TodayLogic.todayKey($0.createdAt) + "：" + String($0.text.prefix(400)) }
        return (journal + ["用户已保存的资料，仅作为背景参考："] + lines + openTasks.prefix(20).map { $0.text } + memories.filter { $0.kind != "diary" }.suffix(20).map { $0.text }).joined(separator: "\n")
    }
    func merge(_ archive: StudentArchive) {
        var taskIDs = Set(tasks.map(\.id)), courseIDs = Set(courses.map(\.id)), memoryIDs = Set(memories.map(\.id))
        tasks += archive.tasks.filter { taskIDs.insert($0.id).inserted }
        courses += archive.courses.filter { courseIDs.insert($0.id).inserted }
        memories += archive.memories.filter { memoryIDs.insert($0.id).inserted }
        save()
    }

    func updateMemory(_ memory: MemoryItem) {
        guard let index = memories.firstIndex(where: { $0.id == memory.id }) else { return }
        memories[index] = memory
        save()
    }

    private let fileURL: URL

    init(fileName: String = "student-data.json", migratePreviousVersion: Bool = true) {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.fileURL = directory.appendingPathComponent(fileName)
        load()
        if error == nil && migratePreviousVersion { migratePreview() }
    }

    // MARK: - 读取

    var openTasks: [TaskItem] { tasks.filter { !$0.done } }

    func todayTasks(today: String = TodayLogic.todayKey()) -> [TaskItem] {
        TodayLogic.displayTasks(tasks, today: today)
    }

    var currentWeek: Int? {
        guard let firstDay = UserDefaults.standard.object(forKey: "termStart") as? Date else { return nil }
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: firstDay), to: calendar.startOfDay(for: Date())).day ?? -1
        return days < 0 ? 0 : days / 7 + 1
    }
    func coursesFor(day: Int, week: Int?) -> [Course] {
        TodayLogic.coursesToday(courses, weekday: day).filter { course in
            guard let week else { return true }
            return course.weeks.isEmpty || course.weeks.contains(week)
        }
    }
    func todayCourses(weekday: Int) -> [Course] {
        coursesFor(day: weekday, week: currentWeek)
    }

    // MARK: - 写入

    func updateCourse(_ course: Course) {
        guard let index = courses.firstIndex(where: { $0.id == course.id }) else { return }
        courses[index] = course
        save()
    }

    func deleteCourse(id: String) {
        courses.removeAll { $0.id == id }
        save()
    }

    func importCourses(_ items: [Course]) {
        for course in items where !contains(course) { courses.append(course) }
        save()
    }

    func saveTask(_ item: TaskItem) {
        if let index = tasks.firstIndex(where: { $0.id == item.id }) { tasks[index] = item }
        else { tasks.append(item) }
        save()
    }

    func addTask(_ task: TaskItem) {
        tasks.append(task)
        save()
    }

    func toggleTask(id: String) {
        guard let index = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[index].done.toggle()
        if tasks[index].done { tasks[index].reminderEnabled = false }
        tasks[index].completedAt = tasks[index].done ? Date() : nil
        save()
        if error == nil && tasks[index].done { StudentReminder.cancel(id) }
    }

    func deleteTask(id: String) {
        tasks.removeAll { $0.id == id }
        save()
        if error == nil { StudentReminder.cancel(id) }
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

    private func migratePreview() {
        let marker = "waymuseNativePreviewMigration1"
        guard !UserDefaults.standard.bool(forKey: marker) else { return }
        do {
            guard let old = try PreviewMigration.read() else { return }
            tasks += old.tasks.filter { entry in !tasks.contains { $0.id == entry.id } }
            courses += old.courses.filter { entry in !courses.contains { $0.id == entry.id } }
            memories += old.memories.filter { entry in !memories.contains { $0.id == entry.id } }
            save()
            if error == nil { UserDefaults.standard.set(true, forKey: marker) }
        } catch { self.error = error.localizedDescription }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        let data: Data
        do { data = try Data(contentsOf: fileURL) }
        catch { readFailed = true; self.error = error.localizedDescription; return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(Snapshot.self, from: data) else { error = "无法读取已保存的数据"; readFailed = true; return }
        persisted = snapshot
        restore(snapshot)
    }

    private var persisted = Snapshot(courses: [], tasks: [], memories: [])
    private var readFailed = false

    private func restore(_ snapshot: Snapshot) {
        if courses != snapshot.courses { courses = snapshot.courses }
        if tasks != snapshot.tasks { tasks = snapshot.tasks }
        if memories != snapshot.memories { memories = snapshot.memories }
    }
    private func save() {
        guard !readFailed else {
            restore(persisted)
            error = "本机资料读取失败，原文件已保留"
            return
        }
        error = nil
        let snapshot = Snapshot(courses: courses, tasks: tasks, memories: memories)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted]
        do {
            try encoder.encode(snapshot).write(to: fileURL, options: .atomic)
            persisted = snapshot
        } catch {
            restore(persisted)
            self.error = error.localizedDescription
        }
    }
}








