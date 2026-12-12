import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Form {
            if model.settings.autoEnabled {
                Toggle("Clean automatically", isOn: $model.settings.autoEnabled)
            } else {
                // Turning it on goes through the preview, so it is seen first.
                Button("Preview and turn on automatic cleaning…") { openWindow(id: "preview") }
            }
            Stepper("Delete caches and logs unused for \(model.settings.cacheAgeDays) days",
                    value: $model.settings.cacheAgeDays, in: 1...90)
            Stepper("Delete Trash items after \(model.settings.trashAgeDays) days",
                    value: $model.settings.trashAgeDays, in: 1...365)
            Stepper("Low space below \(model.settings.lowSpaceBytes / 1_000_000_000) GB",
                    value: $model.settings.lowSpaceBytes, in: 5_000_000_000...200_000_000_000, step: 5_000_000_000)
            Stepper("Warn at most every \(model.settings.lowSpaceCooldownHours) hours",
                    value: $model.settings.lowSpaceCooldownHours, in: 1...48)
            Toggle("Start at login", isOn: Binding(get: { model.startsAtLogin }, set: { model.setStartsAtLogin($0) }))
            if let error = model.loginError {
                Text(error).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
    }
}
