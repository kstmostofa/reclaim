# Command line (/docs/cli)

The `reclaim` command finds and cleans the same things as the app, from Terminal or a script. It uses the app's rules and settings, and its deletions appear in the app's [History](/docs/guide#history).

## Install [#install]

```sh
brew install kstmostofa/tap/reclaim
```

Or download `reclaim-cli.tar.gz` from the [latest release](https://github.com/kstmostofa/reclaim/releases/latest), unpack it and move `reclaim` somewhere on your `PATH`, such as `/usr/local/bin`. You don't need the app installed.

## Scan [#scan]

```sh
reclaim scan              # your home folder
reclaim scan ~/Sites      # one folder
reclaim scan --disk       # the whole disk
```

It lists what can be reclaimed by safety level and kind, then the 20 largest items. Scanning never deletes anything.

| Option | What it does |
| --- | --- |
| `--level safe` | Only Safe items; `rebuild` adds Rebuild items. Everything is shown by default. |
| `--limit 50`, `--all` | List the 50 largest, or every item. |
| `--json` | Print the result as JSON, with each item's path, size, level, rule, reason and what happens after deleting it. |
| `--no-app-settings` | Ignore the app's rules, hidden items and excluded folders. |

## Projects [#projects]

```sh
reclaim projects               # every project in your home folder, with when it was last worked on
reclaim projects --stale 180   # only those untouched for six months
```

A project is a folder with build output or dependencies, grouped by git repository. Last activity is the later of the last change and the last commit. Add `--json` for scripts.

## Clean [#clean]

```sh
reclaim clean                       # Safe items in your home folder, after asking
reclaim clean ~/Sites --level rebuild   # also node_modules, vendor, Pods and the like
reclaim clean --untouched 30 --yes  # Safe items nothing has changed for a month, without asking
reclaim clean --dry-run             # only show what would go
reclaim clean --stale-projects 180  # build output and dependencies of projects untouched for six months
```

`clean` lists what it will remove and asks before deleting. It deletes Safe items unless you add `--level rebuild`. **Personal items are never deleted from the command line**; review those in the app.

| Option | What it does |
| --- | --- |
| `--level rebuild` | Also delete Rebuild items, which need a reinstall or download. |
| `--untouched <days>` | Only items nothing has changed for that many days. |
| `--stale-projects <days>` | Only build output and dependencies of projects with no change or commit for that many days. Includes Rebuild items such as `node_modules` unless you also pass `--safe`. |
| `--dry-run`, `-n` | Show what would be deleted, and stop. |
| `--yes`, `-y` | Don't ask. Needed in scripts and cron jobs, where there is nobody to answer. |
| `--trash` / `--permanent` | Move to the Trash, or delete permanently, whatever the app is set to. |
| `--disk` | Clean the whole disk. |
| `--json` | Print the result as JSON (with `--yes` or `--dry-run`). |

Protected folders are never deleted. Items owned by root or another user need the app's [helper](/docs/system) and are skipped; the summary says how many.

## Settings from the app [#settings-from-the-app]

Unless you pass `--no-app-settings`, `reclaim` reads from the app:

- your [rules](/docs/settings#rules),
- what you chose to **never suggest**,
- folders you excluded from scans,
- the age for old downloads, and the **Move to Trash** setting (for `clean`).

## Full Disk Access [#full-disk-access]

`reclaim` sees what your terminal app may see. Without Full Disk Access for Terminal (or iTerm, Ghostty and so on), it skips Desktop, Documents, Downloads and other apps' data, and says so. Turn it on in **System Settings › Privacy & Security › Full Disk Access**.

## Exit status [#exit-status]

`0` when it worked, `1` when something could not be deleted or the scan failed, and `2` for a mistake in the command, or when `clean` needs `--yes` because nobody can answer.