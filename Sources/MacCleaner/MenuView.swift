import AppKit
import CleanerCore
import SwiftUI

struct MenuView: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("\(size(model.freeBytes)) free")
        Text("Freed this week: \(size(model.freedThisWeek))")
        if model.trashBlocked {
            Button("Trash skipped: grant Full Disk Access…") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
            }
        }
        if !model.lastSkipped.isEmpty {
            Menu("Skipped last time (\(model.lastSkipped.count))") {
                ForEach(Array(model.lastSkipped.enumerated()), id: \.offset) { _, skip in
                    Text("\(skip.ruleID): \(skip.reason)")
                }
            }
        }
        if !model.pending.isEmpty {
            Button("Needs your OK (\(model.pending.count))…") { open("review") }
        }
        Divider()
        if model.settings.autoEnabled {
            Text("Next clean: \(model.nextClean.formatted(.relative(presentation: .named)))")
            Button(model.isBusy ? "Cleaning…" : "Clean now") {
                let level: Level = model.freeBytes < model.settings.lowSpaceBytes ? .strong : .gentle
                Task { await model.cleanNow(level: level) }
            }
            .disabled(model.isBusy)
        } else {
            Text("Automatic cleaning is off")
            Button("Preview and turn on…") { open("preview") }
        }
        Button("History…") { open("history") }
        Button("Settings…") { open("settings") }
        Divider()
        Button("Quit") { NSApplication.shared.terminate(nil) }
    }

    private func open(_ window: String) {
        openWindow(id: window)
        NSApplication.shared.activate()
    }
}
