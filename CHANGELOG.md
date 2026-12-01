# Changelog

## Unreleased

### New
- **Never Suggest This:** right-click a suggestion to hide it from every future scan, or hide everything a rule finds with Never Suggest Any “…”. Hidden items stay in the Disk Map, are never ticked or auto-cleaned, and are listed in Settings › Rules to bring back.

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
