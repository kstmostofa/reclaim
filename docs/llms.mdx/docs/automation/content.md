# Menu bar and schedules (/docs/automation)

## The menu bar [#the-menu-bar]

<Screenshot src="menu-bar.png" dark="dark-menu-bar.png" narrow alt="The Reclaim menu-bar window with free space, a storage bar, the last scan and Scan Now and Clean Safe Items buttons." />

- **Free space** and a small storage bar, with what the last scan found and how free space changed over the last 7 days.
- **The three biggest kinds of suggestion**; click one to open it in Reclaim.
- **Scan Now** starts a scan without opening the window.
- **Clean Safe Items** deletes every Safe suggestion Reclaim can delete, then shows a notification with the space freed.
- **Open Reclaim**, Settings and Quit.

When free space is below your [low-space threshold](#low-space-alerts), the icon changes to a drive with a warning sign. Turn on [Show free space next to the icon](/docs/settings#automation) to see the number at all times.

Hide it with [Show Reclaim in the menu bar](/docs/settings#automation). Scheduled scans and alerts keep running while Reclaim is open, even with its window closed.

## Scheduled scans [#scheduled-scans]

Choose **Every day** or **Every week** in [Automation › Scan automatically](/docs/settings#automation). A scan runs when one is due, including right after your Mac wakes, and by default only sends a notification such as *“12.4 GB can be reclaimed, 3.1 GB of it Safe.”*

## Auto-clean [#auto-clean]

Off by default, and the only time Reclaim deletes something nobody ticked at that moment. When **Delete Safe items untouched for a day** is on, each scheduled scan deletes:

- only <Level of="safe" /> items, never Rebuild or Personal ones;
- only items you can delete without the helper;
- only items where nothing inside changed for 24 hours, so a project you are working in keeps its caches.

It follows your Trash setting, is recorded in the history, and a notification tells you what was freed.

## Low-space alerts [#low-space-alerts]

Reclaim checks free space every few minutes and notifies you once when it drops below your threshold, 10 GB by default, and again only after it has recovered and dropped again.

## Weekly summary [#weekly-summary]

Turn on **Send a weekly summary** in [Automation](/docs/settings#automation) for one notification a week, such as *“6.2 GB of free space was used this week; 41 GB is left. The last scan found 18 GB you could reclaim.”* The first one comes a week after you turn it on. It is off by default.

## Open at login [#open-at-login]

Turn on **Open at login** in [Automation](/docs/settings#automation) so the menu bar and schedules are always running. If macOS asks you to approve it, Reclaim shows a button to **Login Items** in System Settings.

## Notifications [#notifications]

The first time you turn on a schedule, low-space alerts or the weekly summary, macOS asks whether Reclaim may send notifications. You can change this later in **System Settings › Notifications**.