import Foundation
import UserNotifications

enum StudentReminder {
    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        formatter.isLenient = false
        return formatter
    }

    static func date(day: String?, time: String) -> Date? {
        guard let day else { return nil }
        let parser = formatter("yyyy-MM-dd HH:mm")
        let text = day + " " + time
        guard let date = parser.date(from: text), parser.string(from: date) == text else { return nil }
        return date
    }

    static func clock(_ date: Date) -> String { formatter("HH:mm").string(from: date) }

    @MainActor
    static func save(_ item: TaskItem, in store: StudentStore) async throws {
        let center = UNUserNotificationCenter.current()
        if item.reminderEnabled == true && !item.done {
            guard let time = item.time, let date = date(day: item.deadline, time: time), date > Date() else {
                throw ReminderError.invalidDate
            }
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { throw ReminderError.denied }
            let previous = await center.pendingNotificationRequests().first { $0.identifier == item.id }
            let content = UNMutableNotificationContent()
            content.title = item.text
            content.body = item.detail ?? "计划时间到了"
            content.sound = .default
            let calendar = Calendar(identifier: .gregorian)
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            try await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
            store.saveTask(item)
            if let problem = store.error {
                cancel(item.id)
                if let previous { try? await center.add(previous) }
                throw ReminderError.storage(problem)
            }
        } else {
            store.saveTask(item)
            if let problem = store.error { throw ReminderError.storage(problem) }
            cancel(item.id)
        }
    }

    static func cancel(_ id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    enum ReminderError: LocalizedError {
        case invalidDate, denied, storage(String)
        var errorDescription: String? {
            switch self {
            case .invalidDate: return "提醒需要一个未来的时间。可以改时间，或关掉提醒后保存事项。"
            case .denied: return "可以在系统设置开启通知，或关掉提醒后保存事项。"
            case .storage(let message): return message
            }
        }
    }
}
