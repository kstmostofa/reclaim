# Uninstall apps (/docs/apps)

Dragging an app to the Trash leaves its data behind: settings, caches, containers, logs and sometimes gigabytes in Application Support. **Apps** in the sidebar removes an app together with all of it.

## Finding an app [#finding-an-app]

The list shows the apps in **Applications** (and folders inside it) and in your home folder's **Applications**, with each app's size and when you last used it. Apple's own apps and Reclaim itself are left out.

- **Not used for** in the toolbar shows only apps you haven't used for 3, 6 or 12 months.
- **Filter apps** finds an app by name or bundle identifier.
- **Drop an app** onto the window to pick it, wherever it is.

*Last used* comes from Spotlight, or, when Spotlight has no record (after an update, say), from the last time the app saved its settings or data. *Open now* means the app is running.

## What gets removed [#what-gets-removed]

Select an app to see it with everything Reclaim found for it, each with its size and a checkbox:

| Where | What |
| --- | --- |
| The app | The `.app` itself |
| `~/Library/Application Support` | Its data |
| `~/Library/Caches` | Its caches |
| `~/Library/Preferences` | Its settings, including per-Mac settings in `ByHost` |
| `~/Library/Containers`, `Group Containers` | Sandboxed data, for the app and its extensions |
| `~/Library/Saved Application State` | Window positions |
| `~/Library/Logs` | Its logs |
| `~/Library/HTTPStorages`, `WebKit`, `Cookies` | Web data and cookies |
| `~/Library/LaunchAgents` | Background updaters and helpers that start at login |

Files are matched by the app's **bundle identifier** (such as `com.figma.Desktop`) and the identifiers of its extensions. A few folders named after the app itself, such as `Application Support/Figma`, are marked **Named after the app**; check those before removing them. Files of another installed app are never included, even when its identifier starts the same way.

Untick anything you want to keep, then click **Uninstall…**. Reclaim asks once, then removes the ticked items the way it deletes anything else, following your Trash setting. The run is recorded in [History](/docs/guide#history).

## Things to know [#things-to-know]

- **Quit the app first.** While it is open, Reclaim offers a **Quit** button instead of Uninstall.
- **Apps owned by root**, such as App Store apps and apps installed with an installer, are moved to the Trash the way Finder does it: macOS asks for an administrator's password.
- **Only your Library is searched.** Files an installer put in `/Library`, such as system-wide launch daemons, are not removed. Uninstallers that ship with an app remove those.
- **Leftovers of apps you already removed** show up after a scan under **App Leftovers**.