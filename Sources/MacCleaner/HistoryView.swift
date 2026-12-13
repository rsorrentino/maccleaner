import CleanerCore
import SwiftUI

struct HistoryView: View {
    @State private var entries: [HistoryEntry] = []

    var body: some View {
        List(Array(entries.enumerated()), id: \.offset) { _, entry in
            HStack {
                VStack(alignment: .leading) {
                    Text(entry.path).lineLimit(1).truncationMode(.middle)
                    Text("\(entry.date.formatted()) · \(entry.ruleID)\(entry.movedToTrash ? " · moved to Trash" : "")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(size(entry.bytes))
            }
        }
        .overlay {
            if entries.isEmpty { Text("Nothing has been cleaned yet").foregroundStyle(.secondary) }
        }
        .frame(minWidth: 560, minHeight: 360)
        .onAppear { entries = ((try? AppModel.history.entries()) ?? []).reversed() }
    }
}
