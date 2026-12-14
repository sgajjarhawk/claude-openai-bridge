#!/usr/bin/env bash
# Remove only the files this project installed.
set -u
# shellcheck source=common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

DEST=""; YES=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dest) DEST="${2:-}"; shift 2;;
    -y|--yes) YES=1; shift;;
    -h|--help) say "usage: uninstall.sh [--dest SKILLS_DIR] [--yes]"; exit 0;;
    *) bad "unknown option: $1"; exit 64;;
  esac
done
SKILLS="$(resolve_skills_dir "$DEST")"; TARGET="$SKILLS/$SKILL_NAME"

if [ ! -e "$TARGET" ] && [ ! -L "$TARGET" ]; then say "Nothing installed at $TARGET."; exit 0; fi
if [ -L "$TARGET" ] || [ ! -d "$TARGET" ] || [ ! -f "$TARGET/$MANIFEST" ]; then
  bad "$TARGET was not installed by this project (no $MANIFEST). Not removing it."; exit 1; fi

if MOD="$(manifest_modified "$TARGET")"; then :; else
  warn "These files differ from the installed manifest: $(echo "$MOD" | tr '\n' ' ')"
  if [ $YES -ne 1 ]; then
    if [ -t 0 ]; then printf 'Remove anyway? [y/N] '; read -r a; case "$a" in y|Y) ;; *) say "Aborted; nothing removed."; exit 1;; esac
    else bad "modified files and no terminal to confirm; re-run with --yes to force. Nothing removed."; exit 1; fi
  fi
fi

[ ! -L "$TARGET/bin" ] || { bad "$TARGET/bin is a symlink; refusing to remove through it."; exit 1; }
# Remove only the known files, then the directories if empty. Unknown files are preserved.
for f in "${FILES[@]}" "$MANIFEST"; do rm -f "$TARGET/$f"; done
rmdir "$TARGET/bin" 2>/dev/null; rmdir "$TARGET" 2>/dev/null
if [ -d "$TARGET" ]; then warn "Left unrecognized files in $TARGET (not ours):"; find "$TARGET" -mindepth 1 -maxdepth 1 | sed 's/^/         /'
else ok "Removed $TARGET"; fi
say "Temporary consultation folders (\${TMPDIR:-/tmp}/openai-consult.*) are not touched; remove with the skill's 'cleanup' command or manually."
