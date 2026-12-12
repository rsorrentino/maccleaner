public struct Settings: Codable, Equatable, Sendable {
    public var autoEnabled = false
    public var cacheAgeDays = 7
    public var trashAgeDays = 30
    public var lowSpaceBytes: Int64 = 20_000_000_000
    public var lowSpaceCooldownHours = 6

    public init() {}
}
