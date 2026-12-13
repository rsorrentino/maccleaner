import AppKit
import CleanerCore
import Observation
import ServiceManagement

@MainActor @Observable
final class AppModel {
    nonisolated static let history = History(file: URL.applicationSupportDirectory.appending(path: "MacCleaner/history.jsonl"))
    private nonisolated static let settingsKey = "settings"
    private nonisolated static let scheduleKey = "schedule"

    nonisolated static func savedSettings() -> Settings {
        UserDefaults.standard.data(forKey: settingsKey)
            .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
    }

    var settings = AppModel.savedSettings() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: Self.settingsKey)
            if settings.autoEnabled, !oldValue.autoEnabled { turnedOn() }
        }
    }
    var schedule = UserDefaults.standard.data(forKey: AppModel.scheduleKey)
        .flatMap { try? JSONDecoder().decode(ScheduleState.self, from: $0) } ?? ScheduleState() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(schedule), forKey: Self.scheduleKey) }
    }
    var startsAtLogin = SMAppService.mainApp.status == .enabled
    var loginError: String?
    var freeBytes: Int64?
    var isLow: Bool { freeBytes.map { $0 < settings.lowSpaceBytes } ?? false }
    var freedThisWeek: Int64 = 0
    var trashBlocked = false
    var isBusy = false
    var preview: CleanerCore.Preview?
    var lowSpacePreview: CleanerCore.Preview?
    var lastSkipped: [Skip] = []
    var lastFreed: Int64 = 0
    var pending: [Candidate] = []
    var removalProblems: [Skip] = []

    private var cleaner: Cleaner {
        Cleaner(context: .live(), settings: settings, history: Self.history)
    }

    init() {
        Task {
            var lastTick = Date.distantPast
            while !Task.isCancelled {
                await refresh()
                if lastTick == .distantPast { await refreshPending() }
                if Date().timeIntervalSince(lastTick) >= 15 * 60 {
                    lastTick = Date()
                    await tick()
                }
                try? await Task.sleep(for: .seconds(60))
            }
        }
        Task {
            for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification).map({ _ in () }) {
                await tick()
            }
        }
    }

    var freeText: String { freeBytes.map(size) ?? "—" }

    var nextClean: Date {
        max(Date(), schedule.lastDaily?.addingTimeInterval(86_400) ?? Date())
    }

    /// Runs whatever is due now.
    func tick() async {
        guard !isBusy, let free = try? CleanerContext.live().freeBytes() else { return }
        let now = Date()
        switch Scheduler.decide(now: now, freeBytes: free, state: schedule, settings: settings) {
        case .nothing:
            break
        case .daily:
            schedule.lastDaily = now
            await cleanNow(level: .gentle)
            await refreshPending()
        case .lowSpace:
            schedule.lastDaily = now
            schedule.lastLowSpace = now
            await cleanNow(level: .strong)
            await Notifier.send(title: "Low disk space",
                                body: "Cleaned \(size(lastFreed)). \(freeText) free now.")
        case .warnOnly:
            schedule.lastLowSpace = now
            await Notifier.send(title: "Low disk space",
                                body: "Only \(size(free)) free. Open MacCleaner to see what can be cleaned.")
        }
    }

    func refreshPending() async {
        pending = await Self.findPending(cleaner)
    }

    nonisolated static func findPending(_ cleaner: Cleaner) async -> [Candidate] {
        await cleaner.pending() + LeftoverFinder.live().find()
    }

    func remove(_ items: [Candidate]) async {
        // Wait for a background clean instead of dropping what was confirmed.
        while isBusy { try? await Task.sleep(for: .seconds(1)) }
        isBusy = true
        defer { isBusy = false }
        removalProblems = await cleaner.removeApproved(items).skipped
        await refreshPending()
    }

    func setStartsAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        startsAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func turnedOn() {
        schedule.lastLowSpace = nil
        setStartsAtLogin(true)
        // The preview may still be closing its own work; tick once it is done.
        Task {
            while isBusy { try? await Task.sleep(for: .seconds(1)) }
            await tick()
        }
    }

    func refresh() async {
        let context = CleanerContext.live()
        freeBytes = try? context.freeBytes()
        freedThisWeek = (try? Self.history.freed(since: Date(timeIntervalSinceNow: -7 * 86_400))) ?? 0
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: context.home.appending(path: ".Trash").path)
            trashBlocked = false
        } catch {
            trashBlocked = true
        }
    }

    func showPreview() async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        let cleaner = cleaner
        preview = await cleaner.preview(level: .gentle)
        lowSpacePreview = await cleaner.preview(level: .strong)
    }

    func cleanNow(level: Level) async {
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        let report = await cleaner.clean(level: level)
        lastSkipped = report.skipped
        lastFreed = report.freedBytes
        await refresh()
    }
}
