# MacCleaner Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A menu bar app that deletes recreatable files by itself, warns when the disk is low, and lists leftovers for approval.

**Architecture:** A UI-free library `CleanerCore` holds every decision and every deletion, with the outside world injected through `CleanerContext`. A thin SwiftUI executable `MacCleaner` shows it in the menu bar.

**Tech Stack:** Swift 6.4, Swift Package Manager, SwiftUI `MenuBarExtra`, `SMAppService`, UserNotifications, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-12-maccleaner-design.md`

## Global Constraints

- `platforms: [.macOS(.v15)]`, `swift-tools-version: 6.0`, no third-party dependencies.
- Bundle identifier `local.maccleaner`, `LSUIElement` true, installed to `~/Applications/MacCleaner.app`.
- Defaults: cache age 7 days, Trash age 30 days, low space 20 GB (20_000_000_000), low-space cooldown 6 hours, free-space check every 15 minutes, automatic cleaning OFF until the user turns it on.
- Never touched: `Documents`, `Desktop`, `Downloads`, `Pictures`, `.ssh`, `Library/Keychains`, `Library/Preferences`, `Library/Mobile Documents`, any `com.apple.*` item, caches of running apps.
- Every file deletion goes through `SafetyGuard.validate`. No shell strings; tools run with an argument array.
- No test reads or writes the real home folder or runs a real tool.
- Every commit ends with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.
- Work on branch `feature/v1`.

## Review Focus

1. A tool or server is running out of a cache (`npx`, `uvx`): that entry is kept, and `--force` is never passed. (Tasks 2, 3)
2. A cache root is a symlink to somewhere else: the rule is skipped, nothing behind the link is deleted. (Task 1)
3. An old cache folder holds one recently changed file deep inside: the whole folder is kept. (Task 1)
4. The disk is completely full and writing history fails: cleaning still runs. (Task 3)
5. A tool command hangs on a lock: it is killed after the time limit and the run continues. (Task 2)

## Files

```
Package.swift
Sources/CleanerCore/{SafetyGuard,DiskScanner,Rule,Rules,Settings,Context,CommandRunner,
                     History,Cleaner,Scheduler,LeftoverFinder}.swift
Sources/MacCleaner/{MacCleanerApp,AppModel,MenuView,PreviewView,ReviewView,SettingsView,
                    HistoryView,LiveContext,Notifier}.swift
Tests/CleanerCoreTests/{Fixture,SafetyGuard,DiskScanner,Rules,CommandRunner,Cleaner,
                        Scheduler,LeftoverFinder}Tests.swift
scripts/build-app.sh
```

---

### Task 1: Package, SafetyGuard, DiskScanner

**Files:** Create `Package.swift`, `SafetyGuard.swift`, `DiskScanner.swift`, `Fixture.swift` (in tests), `SafetyGuardTests.swift`, `DiskScannerTests.swift`, a stub `MacCleanerApp.swift`.

**Interfaces — produces:**
```swift
public enum SafetyError: Error, Equatable { case outsideRoot, isRoot, protected, rootIsSymlink }
public struct SafetyGuard: Sendable {
    public init(home: URL)
    public func validate(_ item: URL, inside root: URL) throws   // throws SafetyError
}
public struct Measurement: Equatable, Sendable { public let bytes: Int64; public let newestChange: Date }
public enum DiskScanner {
    public static func measure(_ url: URL) throws -> Measurement  // whole tree, symlinks not followed
    public static func children(of root: URL) throws -> [URL]     // direct children, hidden included
}
// tests
struct Fixture {   // a temporary fake home, removed on deinit (make it a final class)
    let home: URL
    func file(_ path: String, bytes: Int = 1, age: TimeInterval = 0) throws -> URL  // age applied to file AND its parents under home
    func link(_ path: String, to target: URL) throws -> URL
}
```

- [ ] **Step 1: Write the failing tests**

```swift
@Test func allowsChildOfRoot()        // validate(home/Library/Caches/foo, inside: Library/Caches) does not throw
@Test func rejectsRootItself()        // throws .isRoot
@Test func rejectsSiblingAndDotDot()  // root/../Documents/x throws .outsideRoot
@Test func rejectsProtected()         // each Never-touched folder, plus Caches/com.apple.foo and "documents/x" (case), throws .protected
@Test func rejectsSymlinkedRoot()     // Library/Caches -> Documents: throws .rootIsSymlink
@Test func symlinkItemIsAllowedAsLink() // Caches/link -> Documents: validate passes; removing it leaves Documents intact
@Test func newestChangeSeesDeepFile() // 30-day-old tree with one fresh nested file: newestChange within 60s of now
@Test func measureSkipsSymlinkTargets() // link to a 1 MB file outside: bytes < 1 MB
```

- [ ] **Step 2:** `swift test` — expected: build failure, types not defined.
- [ ] **Step 3: Implement.** `validate` resolves symlinks of the item's *parent* only and re-appends the last component; the root must equal its own resolved form. Protected matching is case-insensitive and relative to home. `measure` sums `totalFileAllocatedSize`.
- [ ] **Step 4:** `swift test` — expected: PASS.
- [ ] **Step 5: Commit** `add safety guard and disk scanner`.

### Task 2: Settings, rules, context, command runner

**Files:** Create `Settings.swift`, `Rule.swift`, `Rules.swift`, `Context.swift`, `CommandRunner.swift`, `RulesTests.swift`, `CommandRunnerTests.swift`.

**Interfaces — produces:**
```swift
public struct Settings: Codable, Equatable, Sendable {
    public var autoEnabled = false, cacheAgeDays = 7, trashAgeDays = 30
    public var lowSpaceBytes: Int64 = 20_000_000_000, lowSpaceCooldownHours = 6
}
public enum Treatment: Sendable { case auto, ask }
public enum Level: Sendable { case gentle, strong }
public enum AgeRule: Sendable, Equatable { case any, untouched, inTrash }
public enum Action: Sendable, Equatable {
    case command(tool: String, arguments: [String])
    case deleteChildren(root: String, age: AgeRule, excluding: [String])  // home-relative
    case delete(path: String)                                             // home-relative
}
public struct Rule: Sendable, Identifiable {
    public let id, title, explanation: String
    public let treatment: Treatment
    public let sizePaths: [String]
    public let gentle: [Action], strong: [Action]
}
public enum Rules { public static let all: [Rule] }

public struct RunningApp: Sendable, Equatable { public let bundleID, name: String }
public struct CommandResult: Sendable { public let status: Int32; public let output: String }
public struct CleanerContext: Sendable {
    public var home: URL
    public var now: @Sendable () -> Date
    public var freeBytes: @Sendable () throws -> Int64
    public var findTool: @Sendable (String) -> URL?
    public var run: @Sendable (URL, [String]) async throws -> CommandResult
    public var runningApps: @Sendable () -> [RunningApp]
    public var processCommands: @Sendable () -> [String]
}
public enum ToolLocator { public static func find(_ name: String, home: URL) -> URL? }
public enum CommandRunner {
    public static func run(_ tool: URL, _ arguments: [String], timeout: Duration = .seconds(600)) async throws -> CommandResult
}
```

Rule table (ids are fixed):

| id | treatment | gentle | strong |
|---|---|---|---|
| `uv` | auto | `uv cache prune` | `uv cache clean` |
| `homebrew` | auto | `brew cleanup --prune=30` | `brew cleanup --prune=all` |
| `npm` | auto | `npm cache verify` | `npm cache clean --force`, delete children of `.npm/_npx` (untouched) |
| `pnpm` | auto | `pnpm store prune` | same |
| `cocoapods` | auto | none | `pod cache clean --all` |
| `xcode` | auto | `xcrun simctl delete unavailable` | same, plus children of `Library/Developer/Xcode/DerivedData` (any) |
| `app-caches` | auto | children of `Library/Caches` (untouched), excluding `ms-playwright`, `Cypress`, `Homebrew`, `CocoaPods`, `pnpm` | same |
| `logs` | auto | children of `Library/Logs` (untouched) | same |
| `trash` | auto | children of `.Trash` (inTrash) | same |
| `playwright` | ask | delete `Library/Caches/ms-playwright` | same |
| `puppeteer` | ask | delete `.cache/puppeteer` | same |
| `cypress` | ask | delete `Library/Caches/Cypress` | same |
| `ollama-models` | ask | delete `.ollama/models` | same |

- [ ] **Step 1: Write the failing tests**

```swift
@Test func askRulesAreExactlyTheFour()   // Set(ids where .ask) == ["playwright","puppeteer","cypress","ollama-models"]
@Test func uvNeverForced()               // no command anywhere with tool "uv" contains "--force"
@Test func appCachesExcludeAskFolders()  // app-caches excludes "ms-playwright" and "Cypress"
@Test func findsNewestNvmNpm()           // fixture with .nvm/versions/node/v9.0.0 and v24.15.0: returns the v24 path
@Test func missingToolIsNil()            // find("nope", home:) == nil
@Test func runReturnsStatusAndOutput()   // run /bin/echo ["hi"]: status 0, output "hi\n"
@Test func runKillsOnTimeout()           // run /bin/sleep ["30"], timeout .seconds(1): throws, elapsed < 5s
@Test func largeOutputDoesNotDeadlock()  // run /usr/bin/seq ["200000"]: status 0
```

- [ ] **Step 2:** `swift test` — expected: FAIL.
- [ ] **Step 3: Implement.** `ToolLocator` checks `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`, then the highest numeric `~/.nvm/versions/node/*/bin`. `CommandRunner` sets `PATH` to the tool's folder + `/opt/homebrew/bin:/usr/bin:/bin` (npm needs `node` on it) and `HOMEBREW_NO_AUTO_UPDATE=1`, drains the pipe while running.
- [ ] **Step 4:** `swift test` — expected: PASS.
- [ ] **Step 5: Commit** `add cleaning rules and command runner`.

### Task 3: History and Cleaner

**Files:** Create `History.swift`, `Cleaner.swift`, `CleanerTests.swift`.

**Interfaces — consumes:** Tasks 1-2. **Produces:**
```swift
public struct HistoryEntry: Codable, Sendable, Equatable { public let date: Date; public let ruleID, path: String; public let bytes: Int64 }
public struct History: Sendable {
    public init(file: URL)                       // JSON lines
    public func append(_ entry: HistoryEntry) throws
    public func entries() throws -> [HistoryEntry]
    public func freed(since: Date) throws -> Int64
}
public struct Candidate: Sendable, Equatable, Identifiable { public let ruleID: String; public let url, root: URL; public let bytes: Int64; public var id: URL { url } }
public struct PlannedCommand: Sendable, Equatable { public let ruleID: String; public let tool: URL; public let arguments: [String]; public let upToBytes: Int64 }
public struct Skip: Sendable, Equatable { public let ruleID, reason: String }
public struct Preview: Sendable { public var candidates: [Candidate]; public var commands: [PlannedCommand]; public var skipped: [Skip] }
public struct Report: Sendable { public var freedBytes: Int64; public var deleted: Int; public var skipped: [Skip] }
public struct Cleaner: Sendable {
    public init(context: CleanerContext, rules: [Rule] = Rules.all, settings: Settings, history: History)
    public func preview(level: Level) async -> Preview          // auto rules only
    public func pending() async -> [Candidate]                  // ask rules that exist on disk
    public func clean(level: Level) async -> Report             // auto rules only; freedBytes = free-space difference, never < 0
    public func removeApproved(_ items: [Candidate]) async -> Report   // moves to Trash
}
```

- [ ] **Step 1: Write the failing tests** (fake context records commands; rules are passed in)

```swift
@Test func previewDeletesNothing()
@Test func keepsItemsYoungerThanAge()       // 6 days kept, 8 days deleted
@Test func trashUsesDateAddedNotModified()  // inject the date reader; old mtime + added yesterday is kept; unknown date is kept
@Test func skipsRunningAppCache()           // running com.google.Chrome keeps Caches/Google and Caches/com.google.Chrome
@Test func skipsItemNamedInProcessCommand() // processCommands contains ".npm/_npx/abc/...": abc kept
@Test func cleanNeverTouchesAskRules()
@Test func missingToolIsSkippedAndRunContinues()
@Test func failingCommandIsSkippedAndRunContinues()  // throwing run and non-zero status
@Test func unreadableRootIsSkipped()
@Test func historyFailureDoesNotStopCleaning()       // history file path is a directory
@Test func approvedItemsGoThroughGuard()             // candidate outside its root is not moved
@Test func historyRoundTripAndFreedSince()
```

- [ ] **Step 2:** `swift test` — expected: FAIL.
- [ ] **Step 3: Implement.** Running-app match: folder name equals the bundle ID or app name, or is a dot-separated component of the bundle ID other than `com`/`org`/`net`/`io`/`app`. Trash age reads `addedToDirectoryDateKey`; the reader is a `Cleaner` init parameter with that default. Re-measure at delete time; never reuse a preview. Approved items use `FileManager.trashItem`, injected the same way so tests move into the fixture.
- [ ] **Step 4:** `swift test` — expected: PASS.
- [ ] **Step 5: Commit** `add cleaner and history`.

### Task 4: Menu bar app with preview

**Files:** Create `AppModel.swift`, `LiveContext.swift`, `MenuView.swift`, `PreviewView.swift`, `HistoryView.swift`, `SettingsView.swift`, `scripts/build-app.sh`; replace `MacCleanerApp.swift`.

**Interfaces — produces:**
```swift
extension CleanerContext { static func live() -> CleanerContext }
@MainActor @Observable final class AppModel {
    var settings: Settings          // saved in UserDefaults on change
    var freeBytes: Int64; var isBusy: Bool; var preview: Preview?; var lastSkipped: [Skip]
    func refresh() async; func showPreview() async; func cleanNow(level: Level) async   // no-op while isBusy
}
```

- [ ] **Step 1: Implement the views** per the spec's menu: free space, freed this week, next clean, needs your OK, Clean now, History, Settings, Quit. Menu bar label is the SF Symbol `paintbrush` plus free space. While `autoEnabled` is false the menu shows "Preview" and "Turn on automatic cleaning"; the preview lists every candidate and command with "up to" sizes. `freeBytes` uses `volumeAvailableCapacityKey` so it matches `df`. History file: `~/Library/Application Support/MacCleaner/history.jsonl`. Settings has the four numeric values and the on/off switch. When `.Trash` can't be read, show "Trash skipped: grant Full Disk Access" with a button opening `x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles`.
- [ ] **Step 2: Write `scripts/build-app.sh`:** `swift build -c release`, assemble `dist/MacCleaner.app` with `Info.plist`, `codesign --force --sign "${SIGN_IDENTITY:--}"`, copy to `~/Applications`.
- [ ] **Step 3: Verify.** `swift test` passes; `scripts/build-app.sh && open ~/Applications/MacCleaner.app`; the menu appears, free space matches `df -h /System/Volumes/Data`, Preview deletes nothing and its sizes agree with `du`.
- [ ] **Step 4: Ask the user** to create a signing certificate (spec, "One thing you'll need to do") and rebuild with `SIGN_IDENTITY`.
- [ ] **Step 5: Commit** `add menu bar app with preview`.

### Task 5: Scheduler, warnings, login item

**Files:** Create `Scheduler.swift`, `SchedulerTests.swift`, `Notifier.swift`; modify `AppModel.swift`, `SettingsView.swift`.

**Interfaces — produces:**
```swift
public struct ScheduleState: Codable, Equatable, Sendable { public var lastDaily: Date?; public var lastLowSpace: Date? }
public enum Decision: Equatable, Sendable { case nothing, daily, lowSpace, warnOnly }
public enum Scheduler {
    public static func decide(now: Date, freeBytes: Int64, state: ScheduleState, settings: Settings) -> Decision
}
```

- [ ] **Step 1: Write the failing tests**

```swift
@Test func disabledAndPlentyDoesNothing()
@Test func disabledAndLowWarnsOnly()
@Test func dailyWhenNeverRunOr24hPassed()      // 23h -> nothing, 24h -> daily
@Test func lowSpaceBeatsDaily()
@Test func lowSpaceRespectsCooldown()          // 5h -> not lowSpace/warnOnly, 6h -> lowSpace
@Test func atThresholdIsNotLow()               // freeBytes == 20_000_000_000
@Test func clockMovedBackStillRuns()           // lastDaily in the future -> daily
```

- [ ] **Step 2:** `swift test` — expected: FAIL.
- [ ] **Step 3: Implement** `decide`, then in the app: a 15-minute timer plus a tick at launch and on wake; `daily` cleans `.gentle`, `lowSpace` cleans `.strong` then notifies with the amount freed, `warnOnly` notifies. A "Start at login" toggle uses `SMAppService.mainApp`.
- [ ] **Step 4:** `swift test` passes. Manually: set the threshold above current free space, confirm one notification, confirm none on the next tick.
- [ ] **Step 5: Commit** `add scheduling, warnings and login item`.

### Task 6: Leftovers and review list

**Files:** Create `LeftoverFinder.swift`, `LeftoverFinderTests.swift`, `ReviewView.swift`; modify `AppModel.swift`, `MenuView.swift`.

**Interfaces — produces:**
```swift
public struct LeftoverFinder: Sendable {
    public init(context: CleanerContext, installedIDs: Set<String>, isInstalled: @escaping @Sendable (String) -> Bool)
    public func find() -> [Candidate]      // ruleID "leftover"
}
```

- [ ] **Step 1: Write the failing tests**

```swift
@Test func findsSupportFolderOfRemovedApp()   // Application Support/com.gone.App listed
@Test func ignoresInstalledApple_SelfAndRunning()  // installed, com.apple.x, local.maccleaner, running
@Test func ignoresSameVendorHelpers()         // installed com.microsoft.VSCode -> com.microsoft.VSCode.ShipIt, com.microsoft.other ignored
@Test func ignoresPlainNames()                // "Code", "Google" are not bundle IDs
@Test func stripsSavedStateSuffix()           // com.gone.App.savedState
```

- [ ] **Step 2:** `swift test` — expected: FAIL.
- [ ] **Step 3: Implement.** Roots: `Library/Application Support`, `Library/Containers`, `Library/Saved Application State`. A bundle ID has at least 3 dot-separated parts and starts with `com`, `org`, `net`, `io`, `app`, `dev`, `co`, `me`, `ai` or `sh`. The app fills `installedIDs` from all bundles under `/Applications`, `~/Applications`, `/System/Applications` (including nested helpers) and `isInstalled` from `NSWorkspace.urlForApplication(withBundleIdentifier:)`. `ReviewView` lists these plus `Cleaner.pending()`, nothing pre-ticked, with size, path, "Show in Finder" and "Move to Trash" behind a confirmation that says space is freed when the Trash is emptied.
- [ ] **Step 4:** `swift test` passes; in the app, the list contains no installed app and `~/.ollama/models` appears.
- [ ] **Step 5: Commit** `add leftover review`.
- [ ] **Step 6: End-to-end verification** from the spec: note `df -h`, preview, turn on, Clean now, note `df -h`, check History, log out and in.
