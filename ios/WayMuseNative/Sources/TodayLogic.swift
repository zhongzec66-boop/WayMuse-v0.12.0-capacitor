import Foundation

// 今日三件的选取规则（纯函数，便于对照与测试）。
//
// 与 Web 版 src/todayTop3.ts 完全一致：
// 1. 只看未完成
// 2. 逾期（deadline < 今天）最前，按日期升序
// 3. 其次有截止日期（>= 今天），按日期升序
// 4. 最后没有截止日期，保持原数组顺序
enum TodayLogic {
    static func weekDates(containing date: Date) -> [Date] {
        let calendar = Calendar.current
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - offset, to: date) }
    }

    /// 今天的本地日期字符串，形如 "2026-11-16"
    static func todayKey(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// 返回排好序的候选；第一项就是「最该做的那件」
    static func rankedTasks(_ tasks: [TaskItem], today: String) -> [TaskItem] {
        let open = tasks.filter { !$0.done }
        let overdue = open
            .filter { task in
                guard let deadline = task.deadline else { return false }
                return deadline < today
            }
            .sorted { ($0.deadline ?? "") < ($1.deadline ?? "") }
        let scheduled = open
            .filter { task in
                guard let deadline = task.deadline else { return false }
                return deadline >= today
            }
            .sorted { ($0.deadline ?? "") < ($1.deadline ?? "") }
        let unscheduled = open.filter { $0.deadline == nil }
        return overdue + scheduled + unscheduled
    }

    /// 给界面用的展示顺序：最优先在前，其余保持原数组顺序（与 Web 版 display 一致）
    static func displayTasks(_ tasks: [TaskItem], today: String) -> [TaskItem] {
        let ranked = rankedTasks(tasks, today: today)
        guard let top = ranked.first else { return [] }
        let rest = tasks.filter { !$0.done && $0.id != top.id }
        return [top] + rest
    }

    /// "今天到期" / "明天到期" / "逾期 3 天" / "12-01 到期"
    static func relativeDeadline(_ deadline: String, today: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        guard
            let todayDate = formatter.date(from: today),
            let target = formatter.date(from: deadline)
        else { return deadline }
        let days = Calendar.current.dateComponents([.day], from: todayDate, to: target).day ?? 0
        if days < 0 { return "逾期 \(abs(days)) 天" }
        if days == 0 { return "今天到期" }
        if days == 1 { return "明天到期" }
        if days <= 7 { return "\(days) 天后" }
        return String(deadline.suffix(5)) + " 到期"
    }

    /// 今天的课程，按开始时间升序
    static func coursesToday(_ courses: [Course], weekday: Int) -> [Course] {
        courses
            .filter { $0.weekday == weekday }
            .sorted { $0.start < $1.start }
    }

    /// "08:00" → 8*60；用于判断当前/下一节
    static func minutes(_ time: String) -> Int {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return 0 }
        return hour * 60 + minute
    }
}
