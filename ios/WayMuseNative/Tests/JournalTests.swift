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
        let store = StudentStore(fileName:file)
        var entry = MemoryItem(text:"晚自习复习线代",kind:"diary")
        store.addMemory(entry)
        XCTAssertFalse(store.context.contains(entry.text))
        entry.shareWithAgent = true
        store.updateMemory(entry)
        let restored = StudentStore(fileName:file)
        XCTAssertTrue(restored.context.contains(entry.text))
        defaults.set(false, forKey:"allowStudentContext")
        XCTAssertEqual(restored.context,"")
        defaults.set(true, forKey:"allowStudentContext")
        entry.shareWithAgent = false
        restored.updateMemory(entry)
        XCTAssertFalse(restored.context.contains(entry.text))
        restored.deleteMemory(id:entry.id)
        XCTAssertFalse(StudentStore(fileName:file).memories.contains { $0.id == entry.id })
    }
}
