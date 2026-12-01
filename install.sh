#!/usr/bin/env bash
# Oma-Github-Repo-Installer — install / restore into the current Omarchy session.
#
# Copies the bar plugin and the `oma-gh` helper, wires the widget into the bar
# and the Super+Space menu, then refreshes the menu rows it auto-manages.
# Safe to run again: existing entries are preserved and a 1.x install
# (`github-update` / `dbeaudry.zengithubupdate`, `zen-gh`) is migrated in place.
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ID="oma-github-repo-installer"
LEGACY_IDS=("github-update" "dbeaudry.zengithubupdate")
OLD_BIN="zen-gh"
NEW_BIN="oma-gh"
STATE_DIR="$HOME/.config/omarchy/$PLUGIN_ID"
LEGACY_STATE="$HOME/.config/omarchy/github-update"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
MENU_FILE="$HOME/.config/omarchy/extensions/omarchy-menu.jsonc"
MENU_KEY="$PLUGIN_ID"
LEGACY_MENU_KEYS=("github-update" "dbeaudry.zengithubupdate")

say() { printf '  %s\n' "$*"; }

echo "Oma-Github-Repo-Installer — installing from $HERE"

# --- requirements ---------------------------------------------------------
command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 is required." >&2; exit 1; }
command -v git >/dev/null 2>&1 || { echo "ERROR: git is required." >&2; exit 1; }

# --- migrate a 1.x install -------------------------------------------------
# Drop the old plugin folders before the new one is discovered, so the shell
# does not keep loading a duplicate widget under the old id.
for legacy in "${LEGACY_IDS[@]}"; do
  if [ -d "$HOME/.config/omarchy/plugins/$legacy" ]; then
    rm -rf "$HOME/.config/omarchy/plugins/$legacy"
    say "removed legacy plugin folder ($legacy)"
  fi
done

if [ -d "$LEGACY_STATE" ] && [ ! -e "$STATE_DIR" ]; then
  mv "$LEGACY_STATE" "$STATE_DIR"
  say "moved tracked state to ~/.config/omarchy/$PLUGIN_ID"
fi

if [ -e "$HOME/.local/bin/$OLD_BIN" ]; then
  rm -f "$HOME/.local/bin/$OLD_BIN"
  say "removed the old $OLD_BIN helper"
fi

# --- files ----------------------------------------------------------------
install -d "$HOME/.local/bin" \
           "$HOME/.config/omarchy/plugins/$PLUGIN_ID"

install -m 755 "$HERE/files/.local/bin/$NEW_BIN" "$HOME/.local/bin/$NEW_BIN"
install -m 644 "$HERE/files/.config/omarchy/plugins/$PLUGIN_ID/manifest.json" \
               "$HOME/.config/omarchy/plugins/$PLUGIN_ID/manifest.json"
install -m 644 "$HERE/files/.config/omarchy/plugins/$PLUGIN_ID/Panel.qml" \
               "$HOME/.config/omarchy/plugins/$PLUGIN_ID/Panel.qml"

# Validate before the shell ever sees the folder; a malformed manifest would
# otherwise leave an installed-but-never-loaded widget behind.
if command -v omarchy-plugin-validate >/dev/null 2>&1; then
  if ! omarchy-plugin-validate "$HOME/.config/omarchy/plugins/$PLUGIN_ID" >/dev/null 2>&1; then
    echo "ERROR: the plugin failed validation; not activating it." >&2
    exit 1
  fi
  say "plugin validation passed"
fi

# --- bar widget -----------------------------------------------------------
if [ -f "$SHELL_JSON" ]; then
  python3 - "$SHELL_JSON" "$PLUGIN_ID" "${LEGACY_IDS[@]}" <<'PY'
import json, sys

path, plugin, *legacy_ids = sys.argv[1:]
legacy = set(legacy_ids)
with open(path) as fh:
    data = json.load(fh)
layout = data.setdefault("bar", {}).setdefault("layout", {})
changed = False
for side in ("left", "center", "centerBegin", "centerEnd", "right"):
    entries = layout.get(side) or []
    rebuilt = []
    side_changed = False
    for e in entries:
        if isinstance(e, dict) and e.get("id") in legacy:
            if side == "right":
                rebuilt.append({"id": plugin})
            side_changed = True
            continue
        rebuilt.append(e)
    if side_changed:
        layout[side] = rebuilt
        changed = True
        print(f"  migrated legacy bar entry on {side}")
right = layout.setdefault("right", [])
if not any(isinstance(e, dict) and e.get("id") == plugin for e in right):
    right.append({"id": plugin})
    changed = True
    print(f"  added {plugin} to the bar (right side)")
if changed:
    with open(path, "w") as fh:
        json.dump(data, fh, indent=2)
        fh.write("\n")
PY
else
  say "no shell.json found — add { \"id\": \"$PLUGIN_ID\" } to bar.layout.right yourself"
fi

# --- main menu entry ------------------------------------------------------
if [ -f "$MENU_FILE" ]; then
  python3 - "$MENU_FILE" "$MENU_KEY" "$PLUGIN_ID" "${LEGACY_MENU_KEYS[@]}" <<'PY'
import json, re, sys, time, shutil

path, key, plugin, *legacy_keys = sys.argv[1:]
legacy = set(legacy_keys)
value = {
    "icon": "\U000F0907",
    "label": "Oma-Github-Repo-Installer",
    "aliases": ["oma", "github", "repos", "installer", "github-update",
                "oma github repo installer"],
    "description": "Track, install and update GitHub repos",
    "action": "omarchy-shell %s toggle" % plugin,
}
rendered = json.dumps(value, ensure_ascii=False, indent=2).splitlines()
row_block = '  "%s": %s' % (key, rendered[0])
row_block += "".join("\n  " + ln for ln in rendered[1:])

key_re = re.compile(r'^  "((?:[^"\\]|\\.)+)"\s*:')

def brace_delta(line):
    # Braces inside strings do not count.
    stripped = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
    return (stripped.count("{") + stripped.count("[")
            - stripped.count("}") - stripped.count("]"))

try:
    text = open(path).read()
except OSError:
    text = "{\n}\n"

lines = text.split("\n")

# 1. Drop orphaned continuation lines left behind by older line-based row
#    replacement (a one-line row followed by the tail of a multi-line row).
clean = []
i = 0
while i < len(lines):
    ln = lines[i]
    m = key_re.match(ln)
    if m and "{" in ln[m.end():] and brace_delta(ln) == 0:
        clean.append(ln.rstrip().rstrip(","))
        i += 1
        while i < len(lines):
            nxt = lines[i]
            if key_re.match(nxt) or nxt.strip() in ("}", "{"):
                break
            i += 1
        continue
    clean.append(ln)
    i += 1

# 2. Collect each top-level entry as a complete block.
start = next((i for i, l in enumerate(clean) if l.strip() == "{"), None)
end = max((i for i, l in enumerate(clean) if l.strip() == "}"), default=None)
if start is None or end is None:
    rebuilt, header = [row_block], "{\n"
else:
    blocks = []
    i = start + 1
    while i < end:
        m = key_re.match(clean[i])
        if not m:
            i += 1
            continue
        block = [clean[i]]
        depth = brace_delta(clean[i])
        i += 1
        while i < end and depth > 0:
            block.append(clean[i])
            depth += brace_delta(clean[i])
            i += 1
        blocks.append((m.group(1), "\n".join(block).rstrip().rstrip(",")))

    rebuilt, placed = [], False
    for bkey, btext in blocks:
        if bkey in legacy or bkey == key:
            if not placed:
                rebuilt.append(row_block)
                placed = True
            continue
        # 1.x auto-generated rows call zen-gh; sync-menu recreates the live
        # ones with oma-gh after this installer finishes.
        if (bkey.startswith("update.githubapps.")
                and re.search(r'"action"\s*:\s*"zen-gh update ', btext)):
            continue
        rebuilt.append(btext)
    if not placed:
        rebuilt.append(row_block)
    first_key = next((i for i in range(start + 1, end) if key_re.match(clean[i])), end)
    preamble = "\n".join(clean[start + 1:first_key]).strip("\n")
    header = "\n".join(clean[:start + 1]) + ("\n" + preamble if preamble else "") + "\n"

# 3. Keep the file's comment header, and never leave an unparseable menu.
def jsonc(text):
    out, i, in_str, esc = [], 0, False, False
    while i < len(text):
        c = text[i]
        if in_str:
            out.append(c)
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if text.startswith("//", i):
            j = text.find("\n", i)
            i = len(text) if j == -1 else j
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            i = len(text) if j == -1 else j + 2
            continue
        out.append(c)
        i += 1
    return re.sub(r",(\s*[}\]])", r"\1", "".join(out))

out = header + ",\n".join(rebuilt) + "\n}\n"
try:
    json.loads(jsonc(out))
except ValueError as exc:
    sys.exit("refusing to write an invalid menu: %s" % exc)

if out != text:
    shutil.copy2(path, path + ".bak." + str(int(time.time())))
    with open(path, "w") as fh:
        fh.write(out)
    print("  updated the main menu (Oma-Github-Repo-Installer row)")
else:
    print("  main menu already set up (Oma-Github-Repo-Installer row)")
PY
else
  say "no menu file found — skip the Super+Space entry"
fi

# --- activate the plugin ---------------------------------------------------
# Listing it in the bar is not activation: the shell keeps its own enabled
# record. Use Omarchy's own enable command (idempotent) and verify the result,
# which is what makes a fresh install appear instead of silently doing nothing.
rescan_plugins() {
  command -v omarchy-shell >/dev/null 2>&1 &&
    omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
}

if command -v omarchy-plugin-enable >/dev/null 2>&1; then
  rescan_plugins
  enabled=""
  for attempt in 1 2 3; do
    if omarchy-plugin-enable "$PLUGIN_ID" --section right >/dev/null 2>&1; then
      # The command can return 0 before the shell has picked the plugin up;
      # confirm the state the shell will actually boot with.
      if command -v omarchy-plugin-list >/dev/null 2>&1 &&
         command -v jq >/dev/null 2>&1; then
        if omarchy-plugin-list --json 2>/dev/null |
           jq -e --arg id "$PLUGIN_ID" 'any(.[]; .id == $id and .enabled == true)' >/dev/null 2>&1; then
          enabled="yes"
          break
        fi
      else
        enabled="yes"
        break
      fi
    fi
    rescan_plugins
    sleep 0.2
  done
  if [ "$enabled" = "yes" ]; then
    say "enabled $PLUGIN_ID"
  else
    say "installed, but not confirmed active — run: omarchy plugin enable $PLUGIN_ID"
  fi
else
  say "omarchy-plugin-enable is unavailable — enable later: omarchy plugin enable $PLUGIN_ID"
fi

# --- refresh the auto-managed update.githubapps.* rows ---------------------
# Call the just-installed helper by absolute path: ~/.local/bin is often absent
# from the PATH of a non-interactive install shell.
if [ -x "$HOME/.local/bin/$NEW_BIN" ]; then
  "$HOME/.local/bin/$NEW_BIN" sync-menu >/dev/null 2>&1 || true
fi

# --- shell reload ---------------------------------------------------------
if command -v omarchy >/dev/null 2>&1; then
  say "restarting the Omarchy shell"
  omarchy restart shell >/dev/null 2>&1 || true
fi

echo
echo "Done. Look for the rabbit icon on the right side of the bar,"
echo "or press Super+Space and type 'oma repo'."
echo "If the widget is missing, run: omarchy restart shell"
