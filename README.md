# Oma-Github-Repo-Installer — track, install and update your GitHub repos

A bar widget + `oma-gh` helper for [Omarchy](https://omarchy.org/)
(Hyprland/Wayland) that turns every local GitHub checkout into one searchable
dashboard:

- **Auto-discovery** — finds every top-level git repo under `$HOME` whose
  origin is on github.com, plus every installed Omarchy shell plugin.
- **Versions & drift** — shows each project's declared version, current commit
  and branch, and how many commits it is behind upstream.
- **New-version notices** — each row shows when a newer version is available,
  and the header tells you when a newer release of the plugin itself exists
  (with a link to Releases).
- **Safe updates for dirty checkouts** — a checkout with uncommitted work is
  marked `local changes`. Updating it stashes your edits, pulls and rebuilds,
  then restores them. Default `update-all` skips dirty repos instead of
  touching them; the **Dirty worktree safe updates** option makes bulk updates
  save and restore too.
- **Update one, or all** — pulls and rebuilds a project (or everything that is
  behind) from the panel; it runs in a floating terminal so you can watch.
- **Install from a URL** — paste a GitHub URL (or `owner/repo`) and it clones,
  follows the repo's own install steps / build system, and adds a launcher and
  menu row. A project is installed once: a repo already present as a checkout or
  as an Omarchy plugin is refused (and shown once in the list).
- **Launch from the panel** — a ▶ button on each app opens it (and opens a
  plugin's panel). A checkout of an installed plugin also points at that
  plugin's panel, so its ▶ button works even without a built binary.
- **Launcher entries for plugins** — every installed plugin gets a desktop
  entry that opens its panel from the app menu, kept in sync on install,
  update, and refresh; uninstall removes it.
- **Follows the repo's own instructions** — before installing it reads the
  project's README/INSTALL docs and runs the documented command it can verify
  (`./install.sh`, `make install`, `cargo install --path …`, …). Removal runs
  the documented uninstall step first.
- **Reliable plugin activation** — after installing an Omarchy plugin it waits
  for the shell to discover it, uses the right placement, checks that it
  actually turned on, and prints the exact command to run if it did not.
- **Forget / uninstall** — hide a project (keep its files), or fully uninstall
  it, reverting the Omarchy defaults and menu row it added.

<img width="467" alt="Oma-Github-Repo-Installer panel" src="docs/panel.png" />

Free and open source under the [MIT license](LICENSE). No account, no telemetry.

## Downloads

Grab the latest package from
**[Releases](https://github.com/DanielBeaudryGIThub/Oma-Github-Repo-Installer/releases/latest)**
(`Oma-Github-Repo-Installer-<version>.zip`), or clone this repo. Both contain
the same files.

## Requirements

- Omarchy 4.x on Hyprland (Wayland). Other Quickshell/Hyprland setups may work
  with small path changes.
- `git` and `python3` are used by the `oma-gh` helper; `curl` powers the
  new-release check; `jq` and `gh` are optional (used only for a few
  convenience paths).

## Install

From a release zip:

```bash
cd ~/Downloads
unzip Oma-Github-Repo-Installer-<version>.zip
cd Oma-Github-Repo-Installer-<version>
./install.sh
```

Or from a clone:

```bash
git clone https://github.com/DanielBeaudryGIThub/Oma-Github-Repo-Installer.git
cd Oma-Github-Repo-Installer
./install.sh
```

The installer:

1. copies the plugin and the `oma-gh` helper into `~/.config` / `~/.local`;
2. validates the plugin, adds it to the right side of the Omarchy bar (once),
   and enables it through Omarchy's own plugin manager;
3. adds an **Oma-Github-Repo-Installer** row to the Super+Space menu and
   refreshes the `update.githubapps.*` rows `oma-gh` auto-manages;
4. restarts the Omarchy shell so the widget appears.

The installer is idempotent: re-running it keeps your tracked apps and bar
layout.

### Upgrading from 1.x (GitHub Update)

Run the new `install.sh` — do not uninstall first. It removes the old
`github-update` plugin folder and `zen-gh` helper, moves
`~/.config/omarchy/github-update` to the new state directory, rewrites the bar
entry and the Super+Space row, and leaves every tracked app, link and ignore
list intact.

## Use

- Click the rabbit icon in the bar, or run
  `omarchy-shell oma-github-repo-installer toggle`.
- **Update all / one** — pull everything behind, or right-click a project.
- **Install** — type a GitHub URL or `owner/repo` and press Enter.
- **Search** — type to filter the list; Enter updates, X uninstalls.
- **Open** — left-click a project to open its repository on GitHub.
- **Dirty worktree safe updates** — click the option in the panel to turn it
  on; updates then stash local changes before pulling and restore them after.
  When it is off, updates skip checkouts with local changes.

## CLI

The panel is a thin view over the `oma-gh` helper:

```bash
oma-gh list-json                 # JSON array of tracked apps
oma-gh add <url|owner/repo>      # clone/install a GitHub project
oma-gh update <name|id>          # pull (+build/rescan) one project
oma-gh update --stash <name|id>  # same, but save and restore local changes
oma-gh update-all                # update every project that is behind
oma-gh update-all --stash        # bulk update, stashing dirty checkouts
oma-gh self-check                # JSON: current/latest/available release
oma-gh install <name|id>         # re-run a checkout's install steps
oma-gh remove <name|id>          # forget it (files kept; plugins stay installed)
oma-gh uninstall <name|id>       # revert config, drop defaults/.desktop/checkout/row
oma-gh sync-menu                 # add missing menu rows, prune stale ones
oma-gh get-option stash          # read a saved option
oma-gh set-option stash 1        # save it
```

Tracked state lives in `~/.config/omarchy/oma-github-repo-installer`
(ignored/links, saved options and install transactions for safe rollback).

### Safe updates

`oma-gh update` uses `git pull --ff-only`. If the checkout has uncommitted
changes it refuses by default:

```
!! my-app has local changes; commit them, or run: oma-gh update --stash my-app
```

With `--stash` it runs `git stash push -u`, pulls, rebuilds, then
`git stash pop`. If restoring conflicts, the stash is kept and the exact
recovery command is printed. `update-all` skips dirty checkouts unless
`--stash` is given, so a bulk update never buries work in progress.

## Uninstall

```bash
./uninstall.sh              # keeps your tracked apps and their state
./uninstall.sh --purge      # also removes the tracked-app state
./uninstall.sh --keep-menu  # leave the menu rows in place
```

The uninstaller disables and removes the plugin (including the 1.x ids),
removes `oma-gh`/`zen-gh`, drops the bar entry, and removes the menu rows this
plugin owns.

## Project layout

```
install.sh                                  installer (bar + menu + activation)
uninstall.sh                                remover (keeps state by default)
files/.local/bin/oma-gh                     the helper CLI
files/.config/omarchy/plugins/oma-github-repo-installer/
    manifest.json                           plugin manifest (author, version)
    Panel.qml                               bar widget / panel UI
scripts/package.sh                          builds the release zip in dist/
scripts/release.sh                          bumps version, builds, tags, publishes
docs/panel.png                              panel screenshot used by this README
```

## Security note

Installing a project runs the install command its own documentation names
(`./install.sh`, `make install`, …). That is the point of the tool, but it is
arbitrary code from that repository: only install repos you trust.

## License

MIT — see [LICENSE](LICENSE).
