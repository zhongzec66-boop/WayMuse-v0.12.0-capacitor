import Foundation
import UserNotifications

enum StudentReminder {
    static func schedule(_ item: TaskItem) async throws {
        guard let day = item.deadline, let clock = item.time else { throw ReminderError.invalidDate }
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.calendar = Calendar(identifier: .gregorian)
        parser.dateFormat = "yyyy-MM-dd HH:mm"
        parser.isLenient = false
        let text = day + " " + clock
        guard let date = parser.date(from: text), parser.string(from: date) == text, date > Date() else { throw ReminderError.invalidDate }
        let center = UNUserNotificationCenter.current()
        guard try await center.requestAuthorization(options: [.alert,.sound]) else { throw ReminderError.denied }
        let content = UNMutableNotificationContent()
        content.title = item.text
        content.body = item.detail ?? "计划时间到了"
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year,.month,.day,.hour,.minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        try await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
    }
    static func cancel(_ id: String) { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id]) }
    enum ReminderError: LocalizedError {
        case invalidDate, denied
        var errorDescription: String? {
            switch self {
            case .invalidDate: return "请选择未来的日期和时间。"
            case .denied: return "请在 iPhone 设置里允许 WayMuse 通知。"
            }
        }
    }
}
