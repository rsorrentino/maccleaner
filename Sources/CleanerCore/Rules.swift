public enum Rules {
    public static let all: [Rule] = developer + general + ask

    private static func command(_ tool: String, _ arguments: String...) -> Action {
        .command(tool: tool, arguments: arguments)
    }

    private static let developer: [Rule] = [
        Rule(id: "uv", title: "uv cache", explanation: "Python packages. Downloaded again when needed.",
             sizePaths: [".cache/uv"],
             gentle: [command("uv", "cache", "prune")],
             strong: [command("uv", "cache", "clean")]),
        Rule(id: "homebrew", title: "Homebrew", explanation: "Old downloads and package versions.",
             sizePaths: ["Library/Caches/Homebrew"],
             gentle: [command("brew", "cleanup", "--prune=30")],
             strong: [command("brew", "cleanup", "--prune=all")]),
        Rule(id: "npm", title: "npm", explanation: "Node packages. Downloaded again when needed.",
             sizePaths: [".npm"],
             gentle: [command("npm", "cache", "verify")],
             strong: [command("npm", "cache", "clean", "--force"),
                      .deleteChildren(root: ".npm/_npx", age: .untouched, excluding: [])]),
        Rule(id: "pnpm", title: "pnpm", explanation: "Packages no project uses any more.",
             sizePaths: ["Library/pnpm/store", "Library/Caches/pnpm"],
             gentle: [command("pnpm", "store", "prune")],
             strong: [command("pnpm", "store", "prune")]),
        Rule(id: "cocoapods", title: "CocoaPods", explanation: "Downloaded pods.",
             sizePaths: ["Library/Caches/CocoaPods"],
             gentle: [],
             strong: [command("pod", "cache", "clean", "--all")]),
        Rule(id: "xcode", title: "Xcode", explanation: "Unusable simulators and build output.",
             sizePaths: ["Library/Developer/CoreSimulator/Devices", "Library/Developer/Xcode/DerivedData"],
             gentle: [command("xcrun", "simctl", "delete", "unavailable")],
             strong: [command("xcrun", "simctl", "delete", "unavailable"),
                      .deleteChildren(root: "Library/Developer/Xcode/DerivedData", age: .any, excluding: [])]),
    ]

    private static func sweep(_ id: String, _ title: String, _ explanation: String,
                              root: String, age: AgeRule, excluding: [String] = []) -> Rule {
        let action = Action.deleteChildren(root: root, age: age, excluding: excluding)
        return Rule(id: id, title: title, explanation: explanation, gentle: [action], strong: [action])
    }

    private static let general: [Rule] = [
        sweep("app-caches", "App caches", "Temporary files apps rebuild by themselves.",
              root: "Library/Caches", age: .untouched,
              // Handled by their own rule, or Apple's without the com.apple prefix.
              excluding: ["ms-playwright", "Cypress", "Homebrew", "CocoaPods", "pnpm",
                          "CloudKit", "FamilyCircle", "familycircled", "GeoServices",
                          // Hold things that cannot be recreated, or are costly to lose.
                          "JetBrains", "pypoetry", "llama.cpp",
                          "Animoji", "GameKit", "askpermissiond", "AMSDataMigratorTool", "mbuseragent",
                          "JetPackCache", "PassKit"]),
        sweep("logs", "Logs", "Old diagnostic logs.", root: "Library/Logs", age: .untouched,
              excluding: ["Assistant", "Baseband", "SiriTTSService", "PrivacyPreservingMeasurement",
                          "PhotosUpgrade.aapbz", "DiscRecording.log", "fsck_hfs.log"]),
        sweep("trash", "Trash", "Items you threw away a while ago.", root: ".Trash", age: .inTrash),
    ]

    private static func optional(_ id: String, _ title: String, _ explanation: String, path: String) -> Rule {
        Rule(id: id, title: title, explanation: explanation, treatment: .ask,
             gentle: [.delete(path: path)], strong: [.delete(path: path)])
    }

    private static let ask: [Rule] = [
        optional("playwright", "Playwright browsers", "Needs `playwright install` to come back.",
                 path: "Library/Caches/ms-playwright"),
        optional("puppeteer", "Puppeteer browsers", "Downloaded browsers for automation.", path: ".cache/puppeteer"),
        optional("cypress", "Cypress", "Needs `cypress install` to come back.", path: "Library/Caches/Cypress"),
        optional("ollama-models", "Ollama models", "Downloaded AI models.", path: ".ollama/models"),
    ]
}
