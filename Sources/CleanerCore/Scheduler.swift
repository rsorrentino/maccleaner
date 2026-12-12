import Foundation

public struct ScheduleState: Codable, Equatable, Sendable {
    public var lastDaily: Date?
    public var lastLowSpace: Date?

    public init(lastDaily: Date? = nil, lastLowSpace: Date? = nil) {
        self.lastDaily = lastDaily
        self.lastLowSpace = lastLowSpace
    }
}

public enum Decision: Equatable, Sendable {
    case nothing, daily, lowSpace, warnOnly
}

public enum Scheduler {
    public static func decide(now: Date, freeBytes: Int64, state: ScheduleState, settings: Settings) -> Decision {
        let cooldown = Double(settings.lowSpaceCooldownHours) * 3600
        if freeBytes < settings.lowSpaceBytes, isDue(state.lastLowSpace, after: cooldown, now: now) {
            return settings.autoEnabled ? .lowSpace : .warnOnly
        }
        if settings.autoEnabled, isDue(state.lastDaily, after: 86_400, now: now) { return .daily }
        return .nothing
    }

    /// A date in the future means the clock moved back, which should not stop cleaning.
    private static func isDue(_ last: Date?, after interval: TimeInterval, now: Date) -> Bool {
        guard let last else { return true }
        return last > now || now.timeIntervalSince(last) >= interval
    }
}
