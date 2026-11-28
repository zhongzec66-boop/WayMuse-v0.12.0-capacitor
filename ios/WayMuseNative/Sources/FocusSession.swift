import ActivityKit
import SwiftUI

struct FocusSession: View {
    @AppStorage("focusEnd") private var end = 0.0
    @State private var minutes = 25
    @State private var notice = ""
    var body: some View {
        Section("专注") {
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                let remaining = Int(ceil(end - tick.date.timeIntervalSince1970))
                if remaining > 0 {
                    HStack {
                        Text(String(format: "%02d:%02d", remaining/60, remaining%60)).monospacedDigit()
                        Spacer()
                        Button("结束专注") { finish() }
                    }
                } else {
                    Stepper("专注 \(minutes) 分钟", value: $minutes, in: 5...120, step: 5)
                    Button("开始专注") { start() }
                }
            }
            if !notice.isEmpty { Text(notice).font(.caption) }
        }
    }
    private func start() {
        let deadline = Date().addingTimeInterval(Double(minutes * 60))
        end = deadline.timeIntervalSince1970
        notice = ""
        if #available(iOS 16.1, *), ActivityAuthorizationInfo().areActivitiesEnabled {
            Task {
                for activity in Activity<WayMuseActivityAttributes>.activities { await activity.end(using: nil, dismissalPolicy: .immediate) }
                guard end == deadline.timeIntervalSince1970 else { return }
                let state = WayMuseActivityAttributes.ContentState(title: "专注中", detail: "WayMuse", dueAt: ISO8601DateFormatter().string(from: deadline))
                do { _ = try Activity.request(attributes: WayMuseActivityAttributes(sessionName: "focus"), contentState: state, pushType: nil) }
                catch { notice = "计时已开始，锁屏实时活动暂不可用。" }
            }
        }
    }
    private func finish() {
        end = 0
        if #available(iOS 16.1, *) {
            Task { for activity in Activity<WayMuseActivityAttributes>.activities { await activity.end(using: nil, dismissalPolicy: .immediate) } }
        }
    }
}
