import SwiftUI
import HealthKit

struct HealthSummary: View {
    @State private var steps: Double?
    @State private var pulse: Double?
    @State private var sleep: TimeInterval?
    @State private var notice = ""
    @State private var loading = false
    private let health = HKHealthStore()

    var body: some View {
        Section("健康") {
            if let steps { Text("今日步数  \(Int(steps))") }
            if let pulse { Text("静息心率  \(Int(pulse)) 次/分") }
            if let sleep { Text("昨夜睡眠  \(Int(sleep/3600)) 小时 \(Int(sleep/60)%60) 分钟") }
            if !notice.isEmpty { Text(notice).font(.caption) }
            Button(loading ? "读取中" : "读取我的健康数据") { Task { await refresh() } }.disabled(loading)
        }
    }

    @MainActor private func refresh() async {
        loading = true
        defer { loading = false }
        steps = nil; pulse = nil; sleep = nil
        guard HKHealthStore.isHealthDataAvailable(),
              let stepType = HKObjectType.quantityType(forIdentifier: .stepCount),
              let heartType = HKObjectType.quantityType(forIdentifier: .restingHeartRate),
              let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis)
        else { notice = "此设备无法读取健康数据。"; return }
        do {
            try await health.requestAuthorization(toShare: [], read: [stepType,heartType,sleepType])
            let now = Date()
            let day = Calendar.current.startOfDay(for: now)
            steps = try await statistic(stepType, start: day, unit: .count(), total: true)
            pulse = try await statistic(heartType, start: day, unit: HKUnit.count().unitDivided(by: .minute()), total: false)
            let lastEvening = Calendar.current.date(byAdding: .hour, value: -6, to: day) ?? day
            sleep = try await sleepDuration(sleepType, from: lastEvening, to: min(now,day.addingTimeInterval(12*3600)))
            notice = steps == nil && pulse == nil && sleep == nil ? "暂无可读取的记录。" : ""
        } catch { notice = "本版本或设备暂时无法读取健康数据。可在系统健康设置中查看授权。" }
    }
    private func statistic(_ type: HKQuantityType, start: Date, unit: HKUnit, total: Bool) async throws -> Double? {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start,end: Date()), options: total ? .cumulativeSum : .discreteAverage) { _, result, error in
                if let error { continuation.resume(throwing: error); return }
                let value = total ? result?.sumQuantity() : result?.averageQuantity()
                continuation.resume(returning: value?.doubleValue(for: unit))
            }
            health.execute(query)
        }
    }
    private func sleepDuration(_ type: HKCategoryType, from: Date, to: Date) async throws -> TimeInterval? {
        try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: from,end: to), limit: HKObjectQueryNoLimit, sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate,ascending: true)]) { _, samples, error in
                if let error { continuation.resume(throwing: error); return }
                var last = from
                var duration = 0.0
                for sample in (samples as? [HKCategorySample] ?? []) where [1,3,4,5].contains(sample.value) {
                    let end = min(to,sample.endDate)
                    duration += max(0,end.timeIntervalSince(max(last,sample.startDate)))
                    last = max(last,end)
                }
                continuation.resume(returning: duration > 0 ? duration : nil)
            }
            health.execute(query)
        }
    }
}
