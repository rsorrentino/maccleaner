# Decisions taken while building, and known limits

- Task 3: Ruling: HistoryEntry gets movedToTrash, excluded from freed(since:) — items moved to Trash free no space — "freed this week" would otherwise overstate.
- Task 3: Ruling: added test symlinkedRootIsSkippedOnce, and app-caches also excludes CloudKit/FamilyCircle (Apple items without com.apple prefix) — spec: never touch Apple items — those caches are not cleaned.
- Task 3: Ruling: fixed a Task 1 bug found here (measure threw on a plain file) with test measuresPlainFile — single files would never be cleaned.
- Task 4: Ruling: added --preview flag (prints, deletes nothing) — the only way to check the preview without clicking — a small extra entry point.
- Task 4: Ruling: turning automatic cleaning on is only possible from the Preview window (menu and Settings lead there), and the window shows the low-space run too — spec: preview first — one more click.
- Task 4: Ruling: UV_LOCK_TIMEOUT=30 and the tool message is shown in the skip reason — uv refuses while uvx servers run (verified) — uv cache may stay uncleaned while they run.
- Task 4: Ruling: GeoServices added to app-caches exclusions — Apple item without com.apple prefix.
- Task 4: Ruling: no signing certificate yet, built ad-hoc; asking the user at the end instead of blocking — Full Disk Access would reset on rebuild.
- Task 5: Ruling: turning automatic cleaning on also registers the login item (switchable in Settings) — spec says the app starts at login — unwanted login item.
- Task 5: Ruling: "Clean now" runs the strong clean when already below the threshold, and unreadable free space skips the tick — spec low-space behavior — none significant.
- Task 6: Ruling: end-to-end "turn on and clean" is left to the user — it deletes real files and the spec makes turning it on their decision — the real run is unverified until they do it.
- Final: fixed brew autoremove, DerivedData while Xcode runs, unrecreatable caches, pnpm working folder, untested rule table — new tests RED→GREEN, suite 49/49

## Fixed afterwards
All earlier deferred items are fixed and tested (57 tests).

## Still true
- The uv cache is not cleaned while programs run from it.
- A folder that fails to delete part-way is not logged.
- The app has no signing certificate, so Full Disk Access resets after each rebuild.
- No end-to-end real clean has been verified.
