# Settings (/docs/settings)

Open Settings with **Reclaim › Settings…** or <kbd>⌘</kbd> <kbd>,</kbd>. Changes apply at once unless noted.

## General [#general]

| Setting | What it does | Default |
| --- | --- | --- |
| Move to Trash instead of deleting permanently | Ticked items go to the Trash, so you can put them back. Space is freed only when you empty it. Items that need the helper are left alone in this mode. | Off |
| Tick Safe items after each scan | Safe items are ticked as soon as a scan finishes. Rebuild and Personal items never are. | On |
| Check for updates weekly | Once a week, asks GitHub whether there is a newer release and shows it at the foot of the sidebar. The only time Reclaim uses the network. **Check Now** checks once, whatever this is set to. | Off |
| Restore Default Settings | Resets every setting on every tab, except your rules. | — |

## Scanning [#scanning]

| Setting | What it does | Default |
| --- | --- | --- |
| Scan | The whole disk, or only your home folder. The whole disk also finds system caches and leftovers outside your home. | Whole disk |
| Large files from | The size from which a file appears in Large Files. The list updates as you change it. | 500 MB |
| Old downloads after | How long a file in Downloads must be unchanged before it is suggested. | 90 days |
| Compare duplicates from | The smallest file Duplicates compares. | 1 MB |
| Never scan these folders | Folders skipped completely: nothing in them is measured, suggested or deletable. | None |

Scope, the downloads age and excluded folders take effect at the next scan.

## Rules [#rules]

Your own rules for things Reclaim doesn't know about, such as a project's generated folders. Anything that matches is listed under **Your Rules** at the next scan.

- **Add Rule…** asks for a name, a pattern and a level. **Choose…** fills the pattern from a folder, and **Try a path** shows whether a path matches before you save.
- **Patterns** are matched against the full path: `*` matches within one folder name, `**` across folders, `?` one character, and `~` is your home folder. A pattern that doesn't start with `/` or `~` matches at any depth, so `storage/tenant*` finds every `storage/tenant…` folder.
- **Levels** work like the built-in ones. Safe items are ticked after each scan and, with scheduled auto-clean on, deleted without asking, so keep Safe for things that rebuild themselves.
- Your rules are checked before the built-in ones, top to bottom; drag to reorder. Untick a rule to turn it off without deleting it.
- **More › Export Rules…** saves them as JSON to share or back up; **Import Rules…** adds them back.

Protected folders are never deleted, whatever a rule says.

**Never suggested** lists what you hid by right-clicking a suggestion: single items, and kinds such as Any “Hugging Face models”. Hidden items are still scanned, measured and shown in the Disk Map, but never suggested, ticked or cleaned automatically. **Suggest Again** brings one back at the next scan.

Restore Default Settings keeps your rules and hidden items.

## Automation [#automation]

<Screenshot src="settings-automation.png" dark="dark-settings-automation.png" narrow alt="Automation settings: menu bar, open at login, scheduled scans, auto-clean and low-space alerts." />

| Setting | What it does | Default |
| --- | --- | --- |
| Show Reclaim in the menu bar | Free space, the last scan, Scan Now and Clean Safe Items in the menu bar. | On |
| Show free space next to the icon | Free space as text beside the menu-bar icon, updated every minute. | Off |
| Open at login | Starts Reclaim when you log in, so the menu bar and schedules are always on. | Off |
| Scan automatically | Never, every day or every week, while Reclaim is open. | Never |
| Delete Safe items untouched for a day | After each scheduled scan, deletes Safe items nothing changed for 24 hours. [Details](/docs/automation#auto-clean). | Off |
| Warn when free space is low | A notification once each time free space drops below the threshold. | On |
| Warn below | The free-space threshold for that warning, and for the menu-bar icon's warning. | 10 GB |
| Send a weekly summary | A notification once a week with how free space changed and what the last scan found. | Off |

## Appearance [#appearance]

<Screenshot src="settings-appearance.png" dark="dark-settings-appearance.png" narrow alt="Appearance settings: system, light or dark, accent colour swatches, custom colour and a preview." />

| Setting | What it does | Default |
| --- | --- | --- |
| Appearance | Follow the system, or always light or dark. | System |
| Accent color | The colour of buttons, selections and the reclaimable part of the storage bar. Twelve presets. | Indigo |
| Custom color | Pick any colour; Reclaim switches to it. | — |