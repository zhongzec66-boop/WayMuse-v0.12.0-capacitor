import XCTest
@testable import WayMuseNative

final class JournalTests: XCTestCase {
    func testJournalConsentPersistsAndCanBeWithdrawn() throws {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: "allowStudentContext")
        defaults.set(true, forKey: "allowStudentContext")
        defer { defaults.set(previous, forKey: "allowStudentContext") }
        let file = UUID().uuidString + ".json"
        let url = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent(file)
        defer { try? FileManager.default.removeItem(at:url) }
        let store = StudentStore(fileName:file, migratePreviousVersion: false)
        var entry = MemoryItem(text:"晚自习复习线代",kind:"diary")
        store.addMemory(entry)
        XCTAssertFalse(store.context.contains(entry.text))
        entry.shareWithAgent = true
        store.updateMemory(entry)
        let restored = StudentStore(fileName:file, migratePreviousVersion: false)
        XCTAssertTrue(restored.context.contains(entry.text))
        defaults.set(false, forKey:"allowStudentContext")
        XCTAssertEqual(restored.context,"")
        defaults.set(true, forKey:"allowStudentContext")
        entry.shareWithAgent = false
        restored.updateMemory(entry)
        XCTAssertFalse(restored.context.contains(entry.text))
        restored.deleteMemory(id:entry.id)
        XCTAssertFalse(StudentStore(fileName:file, migratePreviousVersion: false).memories.contains { $0.id == entry.id })
    }
    func testSavedTaskAndCourseFlowThroughTodayAndKeepEdits() {
        let file = UUID().uuidString + ".json"
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(file)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = StudentStore(fileName: file, migratePreviousVersion: false)
        let day = TodayLogic.todayKey()
        let task = TaskItem(text: "复习高数", deadline: day)
        store.saveTask(task)
        XCTAssertEqual(store.todayTasks(today: day).first?.id, task.id)
        store.toggleTask(id: task.id)
        XCTAssertTrue(store.todayTasks(today: day).isEmpty)
        let course = Course(name: "高数", weekday: 1, start: "08:00", end: "09:40", weeks: [2])
        store.importCourses([course])
        var edited = course
        edited.note = "带讲义"
        edited.starred = true
        edited.color = "#2865AC"
        store.updateCourse(edited)
        store.importCourses([course])
        let restored = StudentStore(fileName: file, migratePreviousVersion: false)
        XCTAssertTrue(restored.coursesFor(day: 1, week: 1).isEmpty)
        XCTAssertEqual(restored.coursesFor(day: 1, week: 2), [edited])
        XCTAssertEqual(restored.tasks.first?.done, true)
    }

    func testUnreadableStoreDoesNotPublishAFalseSave() throws {
        let file = UUID().uuidString + ".json"
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(file)
        defer { try? FileManager.default.removeItem(at: url) }
        let original = Data("not a student archive".utf8)
        try original.write(to: url)
        let store = StudentStore(fileName: file, migratePreviousVersion: false)
        store.saveTask(TaskItem(text: "未保存"))
        XCTAssertNotNil(store.error)
        XCTAssertTrue(store.tasks.isEmpty)
        XCTAssertEqual(try Data(contentsOf: url), original)
    }
}
