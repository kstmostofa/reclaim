# Changelog

## 1.3.0

Uninstall apps with everything they leave behind, a Projects screen, a first scan in seconds, and a smarter menu bar.

### New
- **Projects:** a new screen listing every project with build output or dependencies, grouped by git repository, with when it was last changed or committed to. Show only projects untouched for 1, 3, 6 or 12 months and tick their junk in one go. From Terminal: `reclaim projects` and `reclaim clean --stale-projects <days>`.
- **Uninstall apps:** a new Apps screen lists your apps with their size and when you last used them. Pick one, or drop an app onto the window, to see it with everything it keeps in your Library (Application Support, caches, preferences, containers, saved state, logs, web data and launch agents) and remove them together. Apps owned by root, such as App Store apps, go to the Trash after macOS asks for your password.
- **Fast first scan:** Reclaim keeps the last scan when you quit. The next time you open it, Scan reads only the folders that changed in the meantime (on a home folder, under a second instead of 10 s). It scans everything when the saved scan is over a day old, a setting changed, Reclaim was updated, or macOS can't tell what changed.
- **Smarter menu bar:** how free space changed over the last 7 days, the three biggest kinds of suggestion (click to open one), progress while cleaning, a warning icon when space is low, and, if you turn it on, free space next to the icon.
- **Weekly summary**, off by default: a notification once a week with how your free space changed and what the last scan found.

### Fixed
- History now shows runs of the `reclaim` command without restarting the app.
- Projects and items directly in the home folder show as `~`.

### Updating
- With Check for updates on, Reclaim 1.2.0 shows this version in the sidebar. Or run `brew upgrade --cask reclaim-app` if you installed it with Homebrew, `brew upgrade reclaim` for the command, or `curl -fsSL https://reclaim.mostofa.me/install.sh | sh`.
- As before, macOS may ask you to Open Anyway again, Full Disk Access may need switching off and on, and the helper asks to be paired again.
- The first scan after updating is a full one; from then on, scans after launch only read what changed.

## 1.2.0

Rescans in seconds, a `reclaim` command for Terminal and Homebrew, a free-space chart, Simulators, and Never Suggest This.

### New
- **Rescans in seconds:** after a scan, Reclaim watches for file changes, and Scan Again reads only the folders that changed (on a home folder, 0.07 s instead of 8 s, with identical results). It scans everything once a day, after settings that affect suggestions change, or with the new Full Scan (⇧⌘R).
- **Free space over time:** a chart on the Overview of free space over the last week, month or year, with cleanups marked.
- **Simulators:** a new screen listing Simulator runtimes and simulators whose runtime is gone, removed with Xcode's `xcrun simctl`.
- **More rules:** Unreal Engine `Intermediate`, `DerivedDataCache` and `Binaries`; the Go module cache, whose read-only folders Reclaim can now delete.
- **The `reclaim` command:** `reclaim scan` and `reclaim clean` from Terminal or scripts, with the app's rules, hidden items and excluded folders, JSON output, `--dry-run`, `--untouched <days>` and `--level rebuild`. It asks before deleting, never deletes Personal items, and records its runs in the app's History. Install with `brew install kstmostofa/tap/reclaim`, or from `reclaim-cli.tar.gz` on the release.
- **Homebrew:** `brew trust kstmostofa/tap`, then `brew install --cask kstmostofa/tap/reclaim-app` installs the app. Homebrew 7 asks you to trust a tap once before it installs apps from it.
- **Never Suggest This:** right-click a suggestion to hide it from every future scan, or hide everything a rule finds with Never Suggest Any “…”. Hidden items stay in the Disk Map, are never ticked or auto-cleaned, and are listed in Settings › Rules to bring back.

### Updating
- With Check for updates on, Reclaim 1.1.0 shows this version in the sidebar. Or run `curl -fsSL https://reclaim.mostofa.me/install.sh | sh`, or `brew upgrade --cask reclaim-app` if you installed it with Homebrew.
- As before, macOS may ask you to Open Anyway again, Full Disk Access may need switching off and on, and the helper asks to be paired again.

## 1.1.0

History, your own rules, 50 more places to look, and an optional update check.

### New
- **History** in the sidebar: space reclaimed in total and this month, every run by month, and each item with the reason anything failed. Show the log in Finder or clear it.
- **Your own rules** in Settings › Rules: a name, a path pattern and a level, with a live path tester, reordering, and import and export as JSON.
- **More rules:** Swift package `.build`, Maven `target`, Angular `.angular`, Unity `Library`, Terraform `.terraform`; npx, Yarn Berry, Bun, Deno, uv, Poetry, Cargo git, SwiftPM, Maven, Conda, Puppeteer and Cypress caches; Hugging Face and Ollama models; VS Code, Cursor, Windsurf and VSCodium caches; Gradle daemon logs; watchOS, tvOS and visionOS device support, Android system images and tools cache, FVM Flutter versions and Xcode archives.
- **Update check**, off by default: turn on Check for updates weekly in Settings › General, on the welcome screen, or when asked once after updating. A new version shows at the foot of the sidebar with its release notes, a Download button and the Terminal command. Reclaim › Check for Updates… checks at any time. Only the release lookup goes to GitHub; nothing about you or your disk is sent.

### Changed
- Sizes read "0 bytes" instead of "Zero KB".
- 90+ places it knows to look, up from 42.

### Updating from 1.0.0
- Run `curl -fsSL https://reclaim.mostofa.me/install.sh | sh`, or download `Reclaim.dmg` and replace the app in Applications.
- As before, macOS may ask you to Open Anyway again, Full Disk Access may need switching off and on, and the helper asks to be paired again.
- 1.0.0 has no update check, so this is the last update you need to look for yourself if you turn it on.

## 1.0.0

The first release of Reclaim, a free, open-source Mac storage cleaner for developers. Download `Reclaim.dmg` and drag Reclaim to Applications; `Reclaim.zip` holds the same app.

### Scan and clean
- Scans the whole disk in parallel, measuring the space files really use: hard links count once, sparse disk images count what they occupy, and other drives are left alone.
- Suggestions grouped by kind, each labelled **Safe**, **Rebuild** or **Personal** and explained: what it is, why it is listed, and what happens after deleting it. Only Safe items are ticked for you.
- Rules for build caches (`.next`, `.nuxt`, `.turbo`, `.svelte-kit`, `.parcel-cache`, `.dart_tool`, `__pycache__`, Rust `target`, Gradle, Android build intermediates, Xcode DerivedData), dependencies (`node_modules`, `vendor`, `Pods`, Python virtual environments), package-manager caches (npm, pnpm, Yarn, pip, Composer, Gradle, Homebrew, CocoaPods, Cargo, Go, pub, Playwright), app caches and logs, mobile tooling, leftovers of uninstalled apps, the Trash and old downloads.
- One-click delete with no confirmation per file, a progress toast, and the reason for anything that could not be removed. Optional Move to Trash mode. Every run is kept in a history.
- Protected folders (the disk root, system folders, every home folder and its main folders) are never deleted as a whole, however the path is written.

### Explore
- Disk Map: the whole disk as a size-sorted tree; drill in and tick anything that is not protected.
- Large Files, and Duplicates: byte-for-byte matches only, with hard links and APFS copies that share storage handled correctly.
- Docker and OrbStack: build cache, dangling and unused images, stopped containers and unused volumes, removed with Docker's own commands.
- System: an optional root helper, locked to this app, for system caches and logs, root-owned leftovers and local Time Machine snapshots.

### Around the Mac
- Menu-bar monitor with free space, Scan Now and Clean Safe Items.
- Daily or weekly scheduled scans, optional auto-clean of Safe items untouched for a day, low-space alerts, open at login.
- Light and dark, Indigo or any accent colour.

### Known limitations
- Not notarized: open it the first time through System Settings › Privacy & Security › Open Anyway.
- Full Disk Access must be granted once in System Settings, and again after updating.
- After updating, the helper asks to be paired again.
- Tested on Apple silicon with macOS 27; built for Apple silicon and Intel, macOS 14 and later.
