<img src="docs/images/icon.png" width="128" alt="MacCleaner icon">

# MacCleaner

A macOS menu bar app that clears recreatable clutter, mostly developer caches, and warns when disk space runs low.

> **It deletes files.** Check the preview before turning automatic cleaning on. No warranty, see [LICENSE](LICENSE).

## Screenshots

Demo data.

**Preview**, before anything is deleted:

<img src="docs/images/preview.png" width="640" alt="Preview of the commands, files and skipped items of a daily clean">

**Needs your OK**:

<img src="docs/images/review.png" width="640" alt="List of downloads and leftovers waiting for approval">

**History** and **Settings**:

<img src="docs/images/history.png" width="480" alt="History of cleaned items"> <img src="docs/images/settings.png" width="330" alt="Settings window">

## Install

Needs macOS 15 or later and Xcode with Swift 6.

```sh
git clone https://github.com/rsorrentino/maccleaner.git
cd maccleaner
scripts/build-app.sh
open ~/Applications/MacCleaner.app
```

There is no Dock icon: click the paintbrush in the menu bar, then **Preview and turn on**. Automatic cleaning is off until you do.

## What it does

**Deleted automatically**
- Caches of uv, Homebrew, npm, pnpm, CocoaPods and Xcode, mostly through each tool's own command.
- Items in `~/Library/Caches` and `~/Library/Logs` unused for 7 days (some are excluded).
- Items in the Trash for more than 30 days.

**Only with your OK** (moved to the Trash): leftovers of removed apps, Playwright, Puppeteer and Cypress downloads, Ollama models.

**Never deleted by the app itself:** Documents, Desktop, Downloads, Pictures, `.ssh`, keychains, preferences, iCloud Drive and `com.apple.*` items.

Cleaning runs daily. Below 20 GB free, a stronger clean runs at most every 6 hours. Ages and limits can be changed in Settings.

To see what would be cleaned without opening the app:

```sh
~/Applications/MacCleaner.app/Contents/MacOS/MacCleaner --preview
```

## Permissions

Cleaning the Trash needs Full Disk Access. macOS forgets it after each rebuild unless you sign with your own certificate:

```sh
SIGN_IDENTITY="<certificate name>" scripts/build-app.sh
```

## Uninstall

Turn off **Start at login** in Settings, quit, then delete `~/Applications/MacCleaner.app` and `~/Library/Application Support/MacCleaner`.
