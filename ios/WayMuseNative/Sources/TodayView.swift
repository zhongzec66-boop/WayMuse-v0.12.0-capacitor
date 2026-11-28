import SwiftUI

/// Today 页：按 Capacitor 版的原定排布重建。
///
/// 结构（与网页版一致）：
/// 1. 顶部问候
/// 2. 今日简报卡：最该做的一件事 + 还剩几件 + 完成按钮
/// 3. 今天的时间轴：课程块，标「正在上 / 下一节」
/// 4. 本周进度（轻量）
struct TodayView: View {
    @ObservedObject var store: StudentStore
    /// Duo 展开时传左右留白，普通 iPhone 传 0
    var duoInset: CGFloat = 0

    private var today: String { TodayLogic.todayKey() }
    private var weekday: Int {
        let value = Calendar.current.component(.weekday, from: Date())
        // Calendar: 1 = 周日；业务: 1 = 周一
        return value == 1 ? 7 : value - 1
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                greeting
                briefCard
                timeline
                weekProgress
            }
            .padding(.horizontal, 20 + duoInset)
            .padding(.vertical, 16)
        }
        .background(wayPaper.ignoresSafeArea())
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greetingText)
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(Color(red: 0.09, green: 0.16, blue: 0.12))
            Text(Date(), style: .date)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
        }
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 6 { return "还没睡？" }
        if hour < 11 { return "早上好" }
        if hour < 14 { return "中午好" }
        if hour < 18 { return "下午好" }
        return "晚上好"
    }

    @ViewBuilder
    private var briefCard: some View {
        let display = store.todayTasks(today: today)
        let top = display.first
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                Text(top == nil ? "今天 · 空档" : "最高优先级")
                    .font(.system(size: 12, weight: .medium))
            }
            .foregroundColor(Color(red: 0.04, green: 0.42, blue: 0.26))

            if let top {
                Text(top.text)
                    .font(.system(size: 20, weight: .semibold))
                Text(display.count > 1 ? "还剩 \(display.count - 1) 个任务，先专注搞定这件。" : "只剩这一件，做完就清空。")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    Button {
                        store.toggleTask(id: top.id)
                    } label: {
                        Label("完成这件", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 14, weight: .medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(Color(red: 0.04, green: 0.42, blue: 0.26))
                            .foregroundColor(.white)
                            .clipShape(Capsule())
                    }
                    if let deadline = top.deadline {
                        Text(TodayLogic.relativeDeadline(deadline, today: today))
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                }
            } else {
                Text("今天没有硬安排")
                    .font(.system(size: 20, weight: .semibold))
                Text("没有课，也没有到期的事。适合推进一直拖着的那件。")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.black.opacity(0.06), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var timeline: some View {
        let courses = store.todayCourses(weekday: weekday)
        VStack(alignment: .leading, spacing: 10) {
            Text("今天的时间轴")
                .font(.system(size: 15, weight: .semibold))
            if courses.isEmpty {
                Text("今天没有课。")
                    .font(.system(size: 14))
                    .foregroundColor(.secondary)
            } else {
                ForEach(courses) { course in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(course.start)
                                .font(.system(size: 13, weight: .medium))
                                .monospacedDigit()
                            Text(course.end)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        .frame(width: 48, alignment: .leading)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(course.name)
                                .font(.system(size: 15, weight: .medium))
                            if !course.place.isEmpty {
                                Text(course.place)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private var weekProgress: some View {
        let calendar = Calendar.current
        let offset = (calendar.component(.weekday, from: Date()) + 5) % 7
        let days = Set((0..<7).compactMap { calendar.date(byAdding: .day, value: $0 - offset, to: Date()).map { TodayLogic.todayKey($0) } })
        let thisWeek = store.tasks.filter { days.contains($0.deadline ?? "") }
        let done = thisWeek.filter { $0.done }.count
        let total = thisWeek.count
        return VStack(alignment: .leading, spacing: 6) {
            Text("本周")
                .font(.system(size: 15, weight: .semibold))
            Text(total == 0 ? "还没有任务。" : "已完成 \(done) / \(total)")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
        }
        .padding(.top, 4)
    }
}


