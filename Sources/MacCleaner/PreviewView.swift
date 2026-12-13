import CleanerCore
import SwiftUI

struct PreviewView: View {
    let model: AppModel
    @State private var level = Level.gentle

    var body: some View {
        VStack(alignment: .leading) {
            Picker("Show", selection: $level) {
                Text("Daily clean").tag(Level.gentle)
                Text("When space is low").tag(Level.strong)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if model.isLow, !model.settings.autoEnabled {
                Text("Space is low now, so turning on runs the \"When space is low\" list right away.")
                    .foregroundStyle(.orange)
            }

            if let preview = level == .gentle ? model.preview : model.lowSpacePreview {
                List {
                    Section("Commands") {
                        ForEach(Array(preview.commands.enumerated()), id: \.offset) { _, command in
                            row("\(command.tool.lastPathComponent) \(command.arguments.joined(separator: " "))",
                                "up to \(size(command.upToBytes))")
                        }
                    }
                    Section("Files and folders") {
                        ForEach(preview.candidates) { item in
                            row(item.url.path(percentEncoded: false), size(item.bytes))
                        }
                    }
                    if !preview.skipped.isEmpty {
                        Section("Skipped") {
                            // Negative ids: the commands above already use 0, 1, 2… in this list.
                            ForEach(preview.skipped.indices.map { -1 - $0 }, id: \.self) { key in
                                row(preview.skipped[-1 - key].ruleID, preview.skipped[-1 - key].reason)
                            }
                        }
                    }
                }
            } else {
                ProgressView("Looking…").frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            HStack {
                Button("Look again") { Task { await model.showPreview() } }.disabled(model.isBusy)
                Spacer()
                if model.settings.autoEnabled {
                    Text("Automatic cleaning is on")
                } else {
                    Button("Turn on automatic cleaning") { model.settings.autoEnabled = true }
                        .disabled(model.preview == nil || model.lowSpacePreview == nil)
                }
            }
        }
        .padding()
        .frame(minWidth: 640, minHeight: 420)
        .task {
            await model.refresh()
            if model.isLow { level = .strong }
            await model.showPreview()
        }
    }

    private func row(_ title: String, _ detail: String) -> some View {
        HStack {
            Text(title).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(detail).foregroundStyle(.secondary)
        }
    }
}
