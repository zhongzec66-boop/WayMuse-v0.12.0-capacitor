import Foundation

// 学生数据模型：课程 / 任务 / 记忆。
// 字段对齐 Capacitor 版的 Course / Task / Memory，额外加颜色、重点、备注三项
// （chez 11-16 要求：课表要颜色、重点标记、备注，且重导入时保留用户设置）。

struct Course: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    /// 1 = 周一 … 7 = 周日（与 Web 版一致）
    var weekday: Int
    /// "08:00"
    var start: String
    /// "09:40"
    var end: String
    var place: String
    /// 周次；空数组表示每周都上
    var weeks: [Int]

    /// 用户设置：颜色（十六进制，如 "#036F3B"），未设置为 nil
    var color: String?
    /// 用户设置：重点标记
    var starred: Bool
    /// 用户设置：备注
    var note: String

    init(
        id: String = UUID().uuidString,
        name: String,
        weekday: Int,
        start: String,
        end: String,
        place: String = "",
        weeks: [Int] = [],
        color: String? = nil,
        starred: Bool = false,
        note: String = ""
    ) {
        self.id = id
        self.name = name
        self.weekday = weekday
        self.start = start
        self.end = end
        self.place = place
        self.weeks = weeks
        self.color = color
        self.starred = starred
        self.note = note
    }
}

struct TaskItem: Identifiable, Codable, Hashable {
    var id: String
    var text: String
    var done: Bool
    /// "2026-11-16"（本地日期字符串），nil 表示没有截止日期
    var deadline: String?
    var category: String?
    var detail: String?
    var time: String?
    var reminderEnabled: Bool?
    var courseName: String?
    var weight: Int?
    var completedAt: Date?

    init(
        id: String = UUID().uuidString,
        text: String,
        done: Bool = false,
        deadline: String? = nil,
        category: String? = nil,
        completedAt: Date? = nil,
        detail: String? = nil, time: String? = nil, courseName: String? = nil, weight: Int? = nil
    ) {
        self.id = id
        self.text = text
        self.done = done
        self.deadline = deadline
        self.category = category
        self.completedAt = completedAt
        self.detail = detail
        self.time = time
        self.courseName = courseName
        self.weight = weight
    }
}

struct MemoryItem: Identifiable, Codable, Hashable {
    var id: String
    var text: String
    /// normal / emotion / habit
    var shareWithAgent: Bool?
    var kind: String
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        text: String,
        kind: String = "normal",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.text = text
        self.kind = kind
        self.createdAt = createdAt
    }
}



