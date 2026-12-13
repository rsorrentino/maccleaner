import AppKit
import CleanerCore
import SwiftUI

struct ReviewView: View {
    let model: AppModel
    @State private var selected: Set<URL> = []
    @State private var confirming = false

    private var chosen: [Candidate] { model.pending.filter { selected.contains($0.url) } }

    var body: some View {
        VStack(alignment: .leading) {
            Text("These are not deleted automatically. Check each one before removing it.")
                .foregroundStyle(.secondary)
            List(model.pending) { item in
                HStack {
                    Toggle(isOn: Binding(
                        get: { selected.contains(item.url) },
                        set: { if $0 { selected.insert(item.url) } else { selected.remove(item.url) } })
                    ) {
                        VStack(alignment: .leading) {
                            Text(title(item))
                            Text(item.url.path(percentEncoded: false))
                                .font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                    }
                    Spacer()
                    Text(size(item.bytes)).foregroundStyle(.secondary)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                }
            }
            .overlay {
                if model.pending.isEmpty { Text("Nothing needs your OK").foregroundStyle(.secondary) }
            }
            ForEach(Array(model.removalProblems.enumerated()), id: \.offset) { _, skip in
                Text(skip.reason).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Move to Trash…") { confirming = true }
                    .disabled(chosen.isEmpty || model.isBusy)
            }
        }
        .padding()
        .frame(minWidth: 640, minHeight: 400)
        .task { await model.refreshPending() }
        .confirmationDialog("Move \(chosen.count) items (\(size(chosen.reduce(0) { $0 + $1.bytes }))) to the Trash?",
                            isPresented: $confirming) {
            Button("Move to Trash", role: .destructive) {
                let items = chosen
                selected = []
                Task { await model.remove(items) }
            }
        } message: {
            Text("Quit any app that uses these first. Space is freed when the Trash is emptied. With automatic cleaning on, MacCleaner deletes them for good after \(model.settings.trashAgeDays) days.")
        }
    }

    private func title(_ item: Candidate) -> String {
        Rules.all.first { $0.id == item.ruleID }.map { "\($0.title) — \($0.explanation)" }
            ?? "Left behind by \(item.url.lastPathComponent)?"
    }
}
