import Foundation
import Testing
@testable import CleanerCore

@Suite struct SchedulerTests {
    let now = Date(timeIntervalSince1970: 1_000_000)
    let plenty: Int64 = 50_000_000_000
    let low: Int64 = 5_000_000_000

    var enabled: Settings {
        var settings = Settings()
        settings.autoEnabled = true
        return settings
    }

    func hoursAgo(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

    func decide(_ free: Int64, daily: Date? = nil, lowSpace: Date? = nil, _ settings: Settings) -> Decision {
        Scheduler.decide(now: now, freeBytes: free, state: ScheduleState(lastDaily: daily, lastLowSpace: lowSpace), settings: settings)
    }

    @Test func disabledAndPlentyDoesNothing() {
        #expect(decide(plenty, Settings()) == .nothing)
    }

    @Test func disabledAndLowWarnsOnly() {
        #expect(decide(low, Settings()) == .warnOnly)
    }

    @Test func dailyWhenNeverRunOr24hPassed() {
        #expect(decide(plenty, enabled) == .daily)
        #expect(decide(plenty, daily: hoursAgo(23), enabled) == .nothing)
        #expect(decide(plenty, daily: hoursAgo(24), enabled) == .daily)
    }

    @Test func lowSpaceBeatsDaily() {
        #expect(decide(low, enabled) == .lowSpace)
    }

    @Test func lowSpaceRespectsCooldown() {
        #expect(decide(low, daily: hoursAgo(1), lowSpace: hoursAgo(5), enabled) == .nothing)
        #expect(decide(low, daily: hoursAgo(1), lowSpace: hoursAgo(6), enabled) == .lowSpace)
        #expect(decide(low, lowSpace: hoursAgo(5), Settings()) == .nothing)
    }

    @Test func atThresholdIsNotLow() {
        #expect(decide(20_000_000_000, daily: hoursAgo(1), enabled) == .nothing)
    }

    @Test func clockMovedBackStillRuns() {
        #expect(decide(plenty, daily: hoursAgo(-48), enabled) == .daily)
        #expect(decide(low, daily: hoursAgo(1), lowSpace: hoursAgo(-48), enabled) == .lowSpace)
    }
}
