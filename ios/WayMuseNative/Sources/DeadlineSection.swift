import SwiftUI

/// 作业与考试卡的文案与倒计时计算。
/// 规则照 `src/pages/DeadlineCards.tsx` 的 `dueText`：
/// 逾期优先，其次按 分钟 / 小时 / 天 分档，并且**不足一小时不显示「逾期 0 小时」**。
enum DeadlineMath {

    /// 截止时刻：有具体时间用具体时间；没写时间时，作业默认 23:59、考试默认 09:00。
    static func due(_ item: TaskItem) -> Date? {
        let fallback = item.category == "exam" ? "09:00" : "23:59"
        return StudentReminder.date(day: item.deadline, time: item.time ?? fallback)
    }

    static func hours(_ item: TaskItem, now: Date = Date()) -> Double? {
        guard let due = due(item) else { return nil }
        return due.timeIntervalSince(now) / 3600
    }

    static func dueText(_ hours: Double?) -> String {
        guard let hours else { return "没有截止时间" }
        if hours < 0 {
            let overdue = abs(hours)
            if overdue < 1 {
                return "逾期 \(max(1, Int((overdue * 60).rounded()))) 分钟"
            }
            return overdue < 24
                ? "逾期 \(Int(overdue.rounded())) 小时"
                : "逾期 \(Int((overdue / 24).rounded())) 天"
        }
        if hours < 1 { return "还剩 \(max(1, Int((hours * 60).rounded()))) 分钟" }
        if hours < 24 { return "还剩 \(Int(hours.rounded())) 小时" }
        return "还剩 \(Int((hours / 24).rounded())) 天"
    }

    /// 48 / 12 / 2 小时分级标记；不在这三档内返回 nil。
    static func tier(_ hours: Double?) -> (label: String, color: Color)? {
        guard let hours, hours >= 0 else { return nil }
        if hours <= 2 { return ("2h", Color(red: 0.72, green: 0.16, blue: 0.14)) }
        if hours <= 12 { return ("12h", Color(red: 0.85, green: 0.42, blue: 0.06)) }
        if hours <= 48 { return ("48h", Color(red: 0.62, green: 0.50, blue: 0.06)) }
        return nil
    }

    static func isOverdue(_ hours: Double?) -> Bool {
        guard let hours else { return false }
        return hours < 0
    }
}

/// 计划页里的「作业与考试」区块：倒计时分级 + 批量完成/删除。
/// 单条点开复用已有的 `TaskForm`，不再另写一套编辑表单。
struct DeadlineSection: View {
    @EnvironmentObject private var store: StudentStore
    @State private var editing: TaskItem?
    @State private var selecting = false
    @State private var selection = Set<String>()
    @State private var confirmingDelete = false

    private var items: [TaskItem] {
        store.tasks
            .filter { $0.category == "assignment" || $0.category == "exam" }
            .sorted { lhs, rhs in
                let l = DeadlineMath.due(lhs) ?? .distantFuture
                let r = DeadlineMath.due(rhs) ?? .distantFuture
                if l == r { return lhs.text < rhs.text }
                return l < r
            }
    }

    private var pending: [TaskItem] { items.filter { !$0.done } }
    private var finished: [TaskItem] { items.filter { $0.done } }

    var body: some View {
        Section {
            if items.isEmpty {
                Text("还没有作业或考试。加一条，到期前会按 48 / 12 / 2 小时提醒你。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(pending) { item in
                    row(item)
                }
                if !finished.isEmpty {
                    DisclosureGroup("已完成 \(finished.count) 项") {
                        ForEach(finished) { item in row(item) }
                    }
                    .font(.footnote)
                }
            }
        } header: {
            HStack {
                Text("作业与考试")
                Spacer()
                if !items.isEmpty {
                    Button(selecting ? "完成选择" : "批量") {
                        selecting.toggle()
                        if !selecting { selection.removeAll() }
                    }
                    .font(.footnote)
                    .textCase(nil)
                }
            }
        } footer: {
            if selecting {
                HStack(spacing: 16) {
                    Button("全选待办") { selection = Set(pending.map(\.id)) }
                    Button("完成所选") { completeSelected() }
                        .disabled(selection.isEmpty)
                    Button("删除所选", role: .destructive) { confirmingDelete = true }
                        .disabled(selection.isEmpty)
                }
                .font(.footnote)
            }
        }
        .sheet(item: $editing) { TaskForm(item: $0, store: store) }
        .alert("删除所选事项？", isPresented: $confirmingDelete) {
            Button("删除", role: .destructive) { deleteSelected() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("共 \(selection.count) 项，删除后不可恢复。")
        }
    }

    @ViewBuilder
    private func row(_ item: TaskItem) -> some View {
        let hours = DeadlineMath.hours(item)
        HStack(spacing: 10) {
            if selecting {
                Button {
                    if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
                } label: {
                    Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selection.contains(item.id) ? wayGreen : Color.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(selection.contains(item.id) ? "取消选择" : "选择")
            } else {
                Button { store.toggleTask(id: item.id) } label: {
                    Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(item.done ? wayGreen : Color.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(item.done ? "恢复待办" : "标为完成")
            }

            Button { editing = item } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.text.isEmpty ? "未命名" : item.text)
                            .strikethrough(item.done)
                            .foregroundStyle(item.done ? .secondary : .primary)
                        if let tier = DeadlineMath.tier(hours), !item.done {
                            Text(tier.label)
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(tier.color.opacity(0.14), in: Capsule())
                                .foregroundStyle(tier.color)
                        }
                    }
                    HStack(spacing: 4) {
                        if item.category == "exam" {
                            Text("考试").font(.caption2).foregroundStyle(.secondary)
                        } else if let weight = item.weight {
                            Text("占 \(weight)%").font(.caption2).foregroundStyle(.secondary)
                        }
                        if let name = item.courseName, !name.isEmpty {
                            Text(name).font(.caption2).foregroundStyle(.secondary)
                        }
                        Text(DeadlineMath.dueText(hours))
                            .font(.caption)
                            .foregroundStyle(DeadlineMath.isOverdue(hours) && !item.done ? Color(red: 0.72, green: 0.16, blue: 0.14) : .secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func completeSelected() {
        for id in selection { store.toggleTask(id: id) }
        selection.removeAll()
        selecting = false
    }

    private func deleteSelected() {
        for id in selection { store.deleteTask(id: id) }
        selection.removeAll()
        selecting = false
    }
}
