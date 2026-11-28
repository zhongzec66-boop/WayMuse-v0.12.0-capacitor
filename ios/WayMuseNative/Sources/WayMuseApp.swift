import SwiftUI

@main
struct WayMuseApp: App {
    @StateObject private var session = ChatSession()
    @StateObject private var store = WayMuseApp.makeStore()

    private static func makeStore() -> StudentStore {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--preview-student-data") {
            let store = StudentStore(fileName: "layout-preview.json", migratePreviousVersion: false)
            if store.tasks.isEmpty {
                let date = Date()
                let day = TodayLogic.todayKey(date)
                store.addTask(TaskItem(text: "完成数据结构作业", deadline: day))
                store.addTask(TaskItem(text: "复习高数第三章", deadline: day))
                store.addTask(TaskItem(text: "整理小组汇报资料", deadline: day))
                let weekday = (Calendar.current.component(.weekday, from: date) + 5) % 7 + 1
                store.importCourses([
                    Course(name: "高等数学", weekday: weekday, start: "09:00", end: "10:40", place: "教学楼 301"),
                    Course(name: "数据结构", weekday: weekday, start: "14:00", end: "15:40", place: "实验楼 205"),
                ])
                store.addMemory(MemoryItem(text: "今天终于把递归题讲清楚了。明天先复习一遍例题，再开始写实验报告。", kind: "diary"))
            }
            return store
        }
        #endif
        return StudentStore()
    }

    var body: some Scene {
        WindowGroup {
            MainShell()
                .environmentObject(session)
                .environmentObject(store)
                .preferredColorScheme(.light)
                .tint(wayGreen)
        }
    }
}