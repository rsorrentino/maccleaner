import CleanerCore
import Foundation

@main
enum Main {
    static func main() {
        // `--preview` prints what a clean would do and exits. It deletes nothing.
        guard CommandLine.arguments.contains("--preview") else {
            MacCleanerApp.main()
            return
        }
        Task {
            await printPreview()
            exit(0)
        }
        dispatchMain()
    }

    private static func printPreview() async {
        let cleaner = Cleaner(context: .live(), settings: AppModel.savedSettings(), history: AppModel.history)
        for (title, level) in [("DAILY", Level.gentle), ("LOW SPACE", Level.strong)] {
            let preview = await cleaner.preview(level: level)
            print("== \(title)")
            for command in preview.commands {
                print("run  \(command.tool.lastPathComponent) \(command.arguments.joined(separator: " "))  (up to \(size(command.upToBytes)))")
            }
            for item in preview.candidates {
                print("del  \(size(item.bytes))\t\(item.url.path)")
            }
            for skip in preview.skipped {
                print("skip \(skip.ruleID): \(skip.reason)")
            }
        }
        print("== NEEDS OK")
        for item in await AppModel.findPending(cleaner) {
            print("ask  \(size(item.bytes))\t\(item.url.path)")
        }
    }
}

func size(_ bytes: Int64) -> String {
    bytes.formatted(.byteCount(style: .file))
}
