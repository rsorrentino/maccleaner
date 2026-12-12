import SwiftUI

struct MacCleanerApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuView(model: model)
        } label: {
            Image(systemName: "paintbrush")
            Text(size(model.freeBytes))
        }

        Window("Preview", id: "preview") { PreviewView(model: model) }
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        Window("Needs your OK", id: "review") { ReviewView(model: model) }
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        Window("History", id: "history") { HistoryView() }
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
        Window("Settings", id: "settings") { SettingsView(model: model) }
            .defaultLaunchBehavior(.suppressed)
            .restorationBehavior(.disabled)
            .windowResizability(.contentSize)
    }
}
