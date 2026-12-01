import Foundation
import Testing
@testable import ReclaimCore

@Suite struct SpaceLogTests {
    @Test func appendsLoadsAndCompacts() throws {
        let fx = try Fixture()
        let log = SpaceLog(fileURL: URL(fileURLWithPath: fx.path("space.jsonl")))
        let now = Date()
        try log.append(SpaceSample(date: now.addingTimeInterval(-500 * 86_400), free: 1, total: 10))
        try log.append(SpaceSample(date: now, free: 5, total: 10, reclaimable: 2))
        try log.append(SpaceSample(date: now.addingTimeInterval(-3600), free: 4, total: 10))
        #expect(log.load().map(\.free) == [1, 4, 5])
        try log.compact(now: now)
        #expect(log.load().map(\.free) == [4, 5])
        #expect(log.load().last?.reclaimable == 2)
    }

    @Test func trendBucketsByDayWithLowestFree() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day = 86_400.0
        let samples = [
            SpaceSample(date: now.addingTimeInterval(-40 * day), free: 99, total: 100),
            SpaceSample(date: now.addingTimeInterval(-2 * day), free: 50, total: 100),
            SpaceSample(date: now.addingTimeInterval(-2 * day + 60), free: 40, total: 100, reclaimable: 7),
            SpaceSample(date: now.addingTimeInterval(-60), free: 60, total: 100),
        ]
        let trend = SpaceTrend(samples: samples, range: 30 * day, now: now, calendar: calendar)
        #expect(trend.points.map(\.free) == [40, 60])
        #expect(trend.points.first?.reclaimable == 7)
        #expect(trend.change == 20)
        #expect(SpaceTrend(samples: [samples[3]], range: 30 * day, now: now).change == nil)
    }
}
