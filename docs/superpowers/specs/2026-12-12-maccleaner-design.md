# MacCleaner: design and build plan

## Context
A smart Mac app that keeps temporary and useless files cleared, for personal use. Developer tool caches are usually the largest source of clutter.

## Goals and limits
- **Goals:** clean recreatable files by itself; warn when space is low; list app leftovers for approval.
- **Not included:** large or old file finder, duplicate finder, sharing or selling the app.
- **Failure means:** it deletes something that cannot be recreated without your OK.

## Approaches
- **A. One menu bar app (chosen).** Simplest, one permission grant. Cleaning stops if you quit it.
- **B. App plus background job.** Cleans when the app is closed, but has more parts and fiddlier permissions.

## Design

**Shape:** native SwiftUI menu bar app (`MenuBarExtra`), starts at login (`SMAppService`), no third-party dependencies.

```
[ broom 42 GB free ]
  Freed this week: 12 GB
  Next clean: tomorrow 10:00
  Needs your OK (3) ...
  Clean now | History | Settings | Quit
```

**Deleted automatically** (only these):
- Developer caches, using each tool's own command:

| Tool | Daily or weekly | When space is low |
|---|---|---|
| uv | `uv cache prune` | `uv cache clean` |
| Homebrew | `brew cleanup --prune=30` | `brew cleanup --prune=all` |
| npm | `npm cache verify` | `npm cache clean --force`, plus old `~/.npm/_npx` entries |
| pnpm | `pnpm store prune` | same |
| CocoaPods | nothing | `pod cache clean --all` |
| Xcode | `xcrun simctl delete unavailable` | plus `DerivedData` |

- `~/Library/Caches` and `~/Library/Logs` items untouched for 7 days.
- Trash items that were put there more than 30 days ago.

**Listed for your OK:**
- Leftovers of removed apps (moved to the Trash, not erased).
- Downloaded tools and models that don't come back by themselves: Playwright, Puppeteer, Cypress, Ollama models.

**Never touched:** Documents, Desktop, Downloads, Photos, `com.apple.*` items, keys and settings files, caches of apps that are running.

**When it runs:** daily while the app is open. It checks free space every 15 minutes; below 20 GB it runs the stronger clean and notifies you, at most once every 6 hours.

**First launch:** preview only. It shows what it would delete and how much, and automatic cleaning starts after you turn it on.

**History:** every deletion is logged with path, size, rule and time.

The 7, 30, 20 GB and 6 hour values are my defaults, changeable in Settings.

## Implementation

Swift package at the repository root.

```
Package.swift
Sources/CleanerCore/        no UI, fully testable
  Rule.swift                what to clean, auto or ask, age, owning app
  Rules.swift               the built-in rule list above
  Scanner.swift             sizes and ages, never follows symlinks
  SafetyGuard.swift         every deletion must pass this
  Cleaner.swift             deletes or runs tool command, measures freed space
  LeftoverFinder.swift      bundle IDs in ~/Library with no installed app
  Scheduler.swift           daily and low-space decisions
  History.swift
Sources/MacCleaner/         SwiftUI menu bar, review list, settings, notifications
Tests/CleanerCoreTests/
scripts/build-app.sh        builds, assembles MacCleaner.app, signs, installs
```

Key points:
- `SafetyGuard`: resolve the real path, require it to be inside a rule's allowed root and not the root itself, reject the protected list.
- Home folder, clock, free-space reader and command runner are injected, so tests never touch real files.
- Tool paths are looked up explicitly. A login app doesn't get the shell's `PATH`, and npm and pnpm live under `~/.nvm`.
- A missing tool or denied folder is skipped and shown in the app, never treated as an error that stops the run.

Build order, test first:
1. Save this design to `docs/superpowers/specs/`, `git init`, write the detailed task plan (superpowers:writing-plans).
2. `SafetyGuard` and `Scanner`.
3. Rules, `Cleaner`, history.
4. Menu bar app with preview mode.
5. Scheduler, low-space warning, login item.
6. Leftover finder and review list.

## One thing you'll need to do
- Without a code signing certificate, macOS forgets the Full Disk Access permission (needed for the Trash) after each rebuild. Either add your Apple ID in Xcode (free) or create a self-signed code signing certificate in Keychain Access. I'll walk you through it at step 4.

## Verification
- `swift test` on temporary fixture folders, including symlink escapes, protected paths, age limits and running-app skips.
- `scripts/build-app.sh`, launch, and compare the preview with `du` before turning on automatic cleaning.
- Run one real clean and check free space with `df -h` before and after.
- Lower and raise the low-space threshold to confirm the warning fires once.
- Reboot or log out and in to confirm it starts at login.


## Details settled while planning
- The "Daily or weekly" column runs once a day.
- With automatic cleaning off, low space still produces a warning, without deleting.
- Everything you approve by hand (leftovers, downloaded tools, models) goes to the Trash. Space is freed when the Trash is emptied.
- `uv cache clean` is never run with `--force`, so it waits for running uv tools and gives up after a time limit.
- A cache folder that a running process was started from is skipped.
