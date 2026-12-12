import CleanerCore
import Foundation
import Observation

@MainActor @Observable
final class AppModel {
    nonisolated static let history = History(file: URL.applicationSupportDirectory.appending(path: "MacCleaner/history.jsonl"))
    private nonisolated static let settingsKey = "settings"

    nonisolated static func savedSettings() -> Settings {
        UserDefaults.standard.data(forKey: settingsKey)
            .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings()
    }

    var settings = AppModel.savedSettings() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(settings), forKey: Self.settingsKey) }
    }
    var freeBytes: Int64 = 0
    var freedThisWeek: Int64 = 0
    var trashBlocked = false
    var isBusy = false
    var preview: Preview?
    var lowSpacePreview: Preview?
    var lastSkipped: [Skip] = []

    private var cleaner: Cleaner {
        Cleaner(context: .live(), settings: settings, history: Self.history)
    }

    init() {
        Task {
            while !Task.isCancelled {
                await refresh()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func refresh() async {
        let context = CleanerContext.live()
        freeBytes = (try? context.freeBytes()) ?? 0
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
        await refresh()
    }
}
