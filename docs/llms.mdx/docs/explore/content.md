# Disk Map and duplicates (/docs/explore)

## Disk Map [#disk-map]

<Screenshot src="disk-map.png" dark="dark-disk-map.png" alt="The Disk Map listing folders with size bars, sizes, their share of the parent folder and file counts." />

The whole scan as folders and files, largest first. Each row has a bar for its share of the folder you are in, its size, the number of files inside and when anything in it last changed.

- **Go deeper:** double-click a folder, or right-click it and choose **Open**.
- **Go back:** click any folder in the trail at the top, or press <kbd>⌘</kbd> <kbd>↑</kbd>.
- **Tick anything** that is not protected. Protected folders, such as the top level of the disk or your home folder, have a dimmed checkbox.
- **Badges** mark folders a rule already suggests. A lock means a folder could not be read, so its size is a lower bound.
- **Small files** under 1 MB are not listed one by one; their total appears below the list.

## Projects [#projects]

Every folder with build output or dependencies, one row per project, so old projects can be cleaned in one go.

- **Grouped by git repository.** Everything inside a repository counts as one project, so a monorepo's packages are together. A folder outside any repository is its own project.
- **Last activity** is the later of the last change to anything in the project and the last commit or checkout.
- **Untouched for** shows only projects nobody has worked on for 1, 3, 6 or 12 months. **Tick** then ticks their Safe items, or their Safe and Rebuild items such as `node_modules` and `vendor`.
- The checkbox on a row ticks all of that project's items; select a row to tick them one by one.

Tooling outside your projects, such as Xcode's DerivedData or package caches in your Library, is not listed here; it stays in its own category. From Terminal, `reclaim projects` lists the same, and `reclaim clean --stale-projects 180` cleans projects untouched for six months. See [Command line](/docs/cli).

## Large Files [#large-files]

Files of 500 MB or more that no other suggestion covers. Files inside apps and photo libraries are left out, because deleting part of a bundle breaks it. Everything here is <Level of="personal" />: only you know whether you still need it. Change the size in [Scanning › Large files from](/docs/settings#scanning).

## Duplicates [#duplicates]

After a scan, open **Duplicates** and click **Find Duplicates**. Reclaim compares files of 1 MB or more and lists only files whose contents are identical, byte for byte.

### How duplicates are found [#how-duplicates-are-found]

<Steps>
<Step>
**By size.** Files with a unique size cannot have a twin, so they are dropped first.
</Step>

<Step>
**By their edges.** The first and last 64 KB of the remaining files are compared.
</Step>

<Step>
**By full contents.** Only the candidates left are read in full and compared by SHA-256. On a typical Mac this takes seconds.
</Step>
</Steps>

### What it leaves out [#what-it-leaves-out]

- Anything inside apps, libraries and other bundles.
- Hidden folders such as `~/.vscode`, and installed packages such as `node_modules` and `site-packages`: copies there belong to tools, and deleting one can break them.
- App and system data in `~/Library`, `/Library` and `/Users/Shared`.
- Anything another suggestion already covers.

### Hard links and APFS copies [#hard-links-and-apfs-copies]

**Hard links** are one file with several names, so they never appear as duplicates. **APFS copies**, such as those made with Finder's Duplicate, can share storage with the original. Reclaim detects them from where their data sits on disk and marks them *Shares storage*. Deleting one frees almost nothing, so they don't count towards the reclaimable total.

### Choosing which copy to keep [#choosing-which-copy-to-keep]

Nothing is ticked for you. The **Keep** menu in the toolbar ticks all but one copy in every group shown:

- **Keep Oldest Copy** or **Keep Newest Copy**, by modification date.
- **Keep the Copy in a Folder…**: in groups with a copy in the folder you choose, that copy is kept.
- **Untick All Copies**.

Filter first to apply Keep to only some groups. Right-click a copy for **Keep Only This Copy**.

<Callout type="warn">
If every copy in a group is ticked, the group shows a warning: deleting them all leaves you with none.
</Callout>