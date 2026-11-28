import SwiftUI

struct CompactWeek: View {
    @ObservedObject var store: StudentStore
    var edit: (Course) -> Void
    private var rows: [Course] {
        store.courses.filter { course in
            guard let week = store.currentWeek else { return true }
            return course.weeks.isEmpty || course.weeks.contains(week)
        }
    }
    var body: some View {
        if rows.isEmpty { Text("本周没有课程").foregroundStyle(.secondary) }
        else {
            Grid(horizontalSpacing: 2, verticalSpacing: 5) {
                GridRow {
                    Text("时间")
                    ForEach(["一","二","三","四","五","六","日"],id:\.self) { Text($0).frame(maxWidth:.infinity) }
                }.font(.caption2).foregroundStyle(.secondary)
                ForEach(Set(rows.map(\.start)).sorted(),id:\.self) { start in
                    GridRow {
                        Text(start).font(.caption2.monospacedDigit())
                        ForEach(1...7,id:\.self) { day in
                            VStack(spacing:2) {
                                ForEach(rows.filter { $0.weekday == day && $0.start == start }) { course in
                                    Button { edit(course) } label: {
                                        Text((course.starred ? "★" : "") + course.name)
                                            .font(.caption2).lineLimit(3).frame(maxWidth:.infinity).padding(.vertical,5)
                                            .background(courseTint(course.color).opacity(0.12), in:RoundedRectangle(cornerRadius:5))
                                    }.buttonStyle(.plain).accessibilityLabel(course.name + " " + course.start)
                                }
                            }.frame(maxWidth:.infinity)
                        }
                    }
                }
            }
        }
    }
}
