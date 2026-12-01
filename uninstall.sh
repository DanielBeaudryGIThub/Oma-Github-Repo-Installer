#!/usr/bin/env bash
# Oma-Github-Repo-Installer — remove the plugin and the oma-gh helper.
#
# The tracked app state (~/.config/omarchy/oma-github-repo-installer) is kept
# unless you pass --purge, so a reinstall keeps your ignored/links/transactions.
# The menu rows this plugin owns are removed too (pass --keep-menu to keep them).
set -euo pipefail

PLUGIN_ID="oma-github-repo-installer"
LEGACY_IDS=("github-update" "dbeaudry.zengithubupdate")
BIN="oma-gh"
OLD_BIN="zen-gh"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
MENU_FILE="$HOME/.config/omarchy/extensions/omarchy-menu.jsonc"
PURGE=0
KEEP_MENU=0

for arg in "$@"; do
  case "$arg" in
    --purge) PURGE=1 ;;
    --keep-menu) KEEP_MENU=1 ;;
    -h|--help)
      echo "usage: ./uninstall.sh [--purge] [--keep-menu]"
      exit 0
      ;;
    *)
      echo "unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

echo "Oma-Github-Repo-Installer — uninstalling"

# Disable before deleting the folder: a running shell otherwise keeps a stale
# enabled record and boots with a widget whose files no longer exist.
for id in "$PLUGIN_ID" "${LEGACY_IDS[@]}"; do
  [ -d "$HOME/.config/omarchy/plugins/$id" ] || continue
  if command -v omarchy-plugin-remove >/dev/null 2>&1; then
    omarchy-plugin-remove "$id" --yes >/dev/null 2>&1 || true
  elif command -v omarchy-plugin-enable >/dev/null 2>&1; then
    omarchy-shell shell setPluginEnabled "$id" false >/dev/null 2>&1 || true
  fi
  rm -rf "$HOME/.config/omarchy/plugins/$id"
done

rm -f "$HOME/.local/bin/$BIN" "$HOME/.local/bin/$OLD_BIN"

if [ "$PURGE" = 1 ]; then
  rm -rf "$HOME/.config/omarchy/$PLUGIN_ID" "$HOME/.config/omarchy/github-update"
  echo "  removed tracked state"
else
  echo "  kept tracked state: ~/.config/omarchy/$PLUGIN_ID"
fi

if [ -f "$SHELL_JSON" ]; then
  python3 - "$SHELL_JSON" "$PLUGIN_ID" "${LEGACY_IDS[@]}" <<'PY'
import json, sys

path, plugin, *legacy_ids = sys.argv[1:]
ids = {plugin, *legacy_ids}
with open(path) as fh:
    data = json.load(fh)
layout = data.get("bar", {}).get("layout", {})
removed = False
for side in ("left", "center", "centerBegin", "centerEnd", "right"):
    entries = layout.get(side) or []
    kept = [e for e in entries
            if not (isinstance(e, dict) and e.get("id") in ids)]
    if len(kept) != len(entries):
        layout[side] = kept
        removed = True
if removed:
    with open(path, "w") as fh:
        json.dump(data, fh, indent=2)
        fh.write("\n")
    print("  removed the bar entry")
else:
    print("  no bar entry to remove")
PY
fi

if [ "$KEEP_MENU" = 0 ] && [ -f "$MENU_FILE" ]; then
  python3 - "$MENU_FILE" "$PLUGIN_ID" "${LEGACY_IDS[@]}" <<'PY'
import json, re, shutil, sys, time

path, plugin, *legacy_ids = sys.argv[1:]
owned = {plugin, *legacy_ids}
key_re = re.compile(r'^  "((?:[^"\\]|\\.)+)"\s*:')
action_re = re.compile(r'"action"\s*:\s*"(?:oma-gh|zen-gh) update ')

def delta(line):
    s = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
    return s.count("{") + s.count("[") - s.count("}") - s.count("]")

lines = open(path).read().split("\n")

# A one-line row followed by the tail of an older multi-line row is orphaned
# junk from a previous line-based edit; drop the tail before collecting blocks.
clean, i = [], 0
while i < len(lines):
    ln = lines[i]
    m = key_re.match(ln)
    if m and "{" in ln[m.end():] and delta(ln) == 0:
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

start = next((i for i, l in enumerate(clean) if l.strip() == "{"), None)
end = max((i for i, l in enumerate(clean) if l.strip() == "}"), default=None)

if start is None or end is None:
    print("  no menu rows to remove")
    raise SystemExit(0)

blocks, removed, i = [], 0, start + 1
while i < end:
    m = key_re.match(clean[i])
    if not m:
        i += 1
        continue
    block = [clean[i]]
    depth = delta(clean[i])
    i += 1
    while i < end and depth > 0:
        block.append(clean[i])
        depth += delta(clean[i])
        i += 1
    text = "\n".join(block).rstrip().rstrip(",")
    key = m.group(1)
    # Our own row(s), plus the per-project rows this plugin generated (both the
    # current and the 1.x action). Curated rows with other actions are kept.
    if key in owned or (key.startswith("update.githubapps.") and action_re.search(text)):
        removed += 1
        continue
    blocks.append(text)

if not removed:
    print("  no menu rows to remove")
    raise SystemExit(0)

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

first_key = next((i for i in range(start + 1, end) if key_re.match(clean[i])), end)
preamble = "\n".join(clean[start + 1:first_key]).strip("\n")
header = "\n".join(clean[:start + 1]) + ("\n" + preamble if preamble else "") + "\n"
out = header + ",\n".join(blocks) + "\n}\n"
json.loads(jsonc(out))  # never write an unparseable menu
shutil.copyfile(path, path + ".bak." + str(int(time.time())))
open(path, "w").write(out)
print("  removed %d menu row(s)" % removed)
PY
fi
if command -v omarchy >/dev/null 2>&1; then
  omarchy restart shell >/dev/null 2>&1 || true
fi

echo "Done."
