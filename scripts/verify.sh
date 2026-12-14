#!/usr/bin/env bash
# Health check. Does NOT perform a model consultation.
set -u
# shellcheck source=common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"
DEST=""
while [ $# -gt 0 ]; do case "$1" in --dest) DEST="${2:-}"; shift 2;; *) bad "unknown option: $1"; exit 64;; esac; done
SKILLS="$(resolve_skills_dir "$DEST")"; TARGET="$SKILLS/$SKILL_NAME"
fail=0
say "claude-openai-bridge verify"
detect_os && ok "OS: $OS" || fail=1
check_claude || fail=1
check_codex || fail=1
if [ ! -f "$TARGET/$MANIFEST" ]; then bad "skill not installed at $TARGET (run ./scripts/install.sh)"; fail=1
else
  ok "installed version: $(manifest_version "$TARGET") (repo: $BRIDGE_VERSION)"
  if MOD="$(manifest_modified "$TARGET")"; then ok "file integrity matches manifest"; else bad "modified/missing: $(echo "$MOD" | tr '\n' ' ')"; fail=1; fi
  [ -x "$TARGET/bin/codex-consult" ] && ok "helper executable" || { bad "helper not executable"; fail=1; }
  perms="$(ls -ld "$TARGET" | cut -c1-10)"; case "$perms" in ????????w?) bad "skill dir is world-writable"; fail=1;; *) ok "permissions sane ($perms)";; esac
fi
[ $fail -eq 0 ] && say "ALL CHECKS PASSED" || say "CHECKS FAILED"
exit $fail
