# shellcheck shell=bash
# Minimal test harness + mock claude/codex CLIs. Sourced by each test file.
# shellcheck disable=SC2034
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
PASS=0; FAILN=0
T="$(mktemp -d "${TMPDIR:-/tmp}/bridge-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT
check() { # check "name" cmd...
  local n="$1"; shift
  if "$@" >/dev/null 2>&1; then PASS=$((PASS+1)); echo "  ok   $n"; else FAILN=$((FAILN+1)); echo "  FAIL $n"; fi
}
contains() { grep -qF -- "$2" "$1"; }
IS_WIN=0; case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) IS_WIN=1;; esac
# check_perm: POSIX permission bits are not enforced on Windows (NTFS ACLs), so skip there
# check_posix: for tests that need real POSIX symlinks/modes/stubs (Git Bash copies on `ln -s`)
check_posix() { check_perm "$@"; }
check_perm() { if [ "$IS_WIN" = 1 ]; then echo "  skip (windows) $1"; else check "$@"; fi; }
finish() { echo "  -> $PASS passed, $FAILN failed"; [ $FAILN -eq 0 ]; }

# make_mocks DIR : creates mock `claude` and `codex` in DIR. Behavior via env:
#  MOCK_LOGIN = chatgpt (default) | apikey | none ; MOCK_MODE = ok | fail | hang | nolimit | writefile | modifyrepo | usage
#  MOCK_ARGS_LOG = file receiving codex exec argv (one per line) and stdin state
mode() { stat -c %a "$1" 2>/dev/null || stat -f %Lp "$1"; }  # GNU first, then BSD
make_mocks() {
  mkdir -p "$1"
  cat > "$1/claude" <<'M'
#!/bin/sh
echo "2.1.0 (Claude Code)"
M
  cat > "$1/codex" <<'M'
#!/bin/bash
case "$1" in
  --version) echo "codex-cli 0.0.0-mock"; exit 0;;
  login)
    if [ "${2:-}" != status ]; then  # plain `codex login`: simulate completing ChatGPT sign-in
      [ -n "${MOCK_LOGIN_LOG:-}" ] && echo "login-invoked" >> "$MOCK_LOGIN_LOG"
      [ "${MOCK_LOGIN_FAIL:-}" = 1 ] && exit 1
      mkdir -p "${CODEX_HOME:-/nonexistent}" 2>/dev/null && echo chatgpt > "${CODEX_HOME:-/nonexistent}/.mock_login"; exit 0
    fi
    [ -f "${CODEX_HOME:-/nonexistent}/.mock_login" ] && MOCK_LOGIN="$(cat "$CODEX_HOME/.mock_login")"
    case "${MOCK_LOGIN:-chatgpt}" in chatgpt) echo "Logged in using ChatGPT";; apikey) echo "Logged in using an API key - sk-xxxx";; *) echo "Not logged in"; exit 1;; esac; exit 0;;
  exec)
    if [ "$2" = "--help" ]; then echo "--sandbox --skip-git-repo-check --cd --ephemeral --output-last-message --config"; exit 0; fi
    shift
    if [ -n "${MOCK_ARGS_LOG:-}" ]; then
      printf '%s\n' "$@" > "$MOCK_ARGS_LOG"
      if [ -t 0 ]; then echo "STDIN=tty" >> "$MOCK_ARGS_LOG"; else
        if [ "$(readlink /dev/fd/0 2>/dev/null)" = "/dev/null" ] || [ -z "$(head -c1 2>/dev/null)" ]; then echo "STDIN=empty" >> "$MOCK_ARGS_LOG"; else echo "STDIN=data" >> "$MOCK_ARGS_LOG"; fi; fi
      echo "PWD=$(pwd -P)" >> "$MOCK_ARGS_LOG"
    fi
    out=""; cd_="."; prev=""
    for a in "$@"; do [ "$prev" = "--output-last-message" ] && out="$a"; [ "$prev" = "-C" ] && cd_="$a"; prev="$a"; done
    case "${MOCK_MODE:-ok}" in
      hang) sleep 300 & echo $! > "${MOCK_PIDFILE:-/dev/null}"; sleep 300; exit 0;;
      fail) echo "boom" >&2; exit 1;;
      usage) echo "You have hit your usage limit" >&2; exit 1;;
      nolimit) : ;;
      writefile) printf '<!doctype html><html><body>hi</body></html>' > "$cd_/proto.html"; echo done > "$out"; exit 0;;
      modifyrepo) echo x >> "$cd_/tracked.txt"; echo done > "$out"; exit 0;;
    esac
    [ "${MOCK_MODE:-ok}" = nolimit ] || echo "mock opinion" > "$out"
    echo "stdout-line"; exit 0;;
esac
M
  chmod +x "$1/claude" "$1/codex"
}
# new_repo DIR : tiny synthetic git repo
new_repo() {
  mkdir -p "$1"; ( cd "$1" && git init -q && git config user.email t@example.invalid && git config user.name t \
    && echo one > tracked.txt && git add . && git commit -qm init )
}
