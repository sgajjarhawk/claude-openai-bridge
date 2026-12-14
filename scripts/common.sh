# shellcheck shell=bash
# Shared helpers for install.sh / uninstall.sh / verify.sh. Sourced, not executed.
SKILL_NAME="openai-consult"
MANIFEST=".bridge-manifest"
# shellcheck disable=SC2034
FILES=("SKILL.md" "bin/codex-consult")

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
SRC_SKILL="$REPO_ROOT/skills/$SKILL_NAME"
# shellcheck disable=SC2034
BRIDGE_VERSION="$(tr -d '[:space:]' < "$REPO_ROOT/VERSION")"

say()  { printf '%s\n' "$*"; }
ok()   { printf '  [ok]   %s\n' "$*"; }
warn() { printf '  [warn] %s\n' "$*" >&2; }
bad()  { printf '  [FAIL] %s\n' "$*" >&2; }

file_sha() { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | cut -d' ' -f1; else sha256sum "$1" | cut -d' ' -f1; fi; }

# resolve_skills_dir [explicit]  -> prints skills directory
resolve_skills_dir() {
  if [ -n "${1:-}" ]; then printf '%s' "$1"
  elif [ -n "${CLAUDE_BRIDGE_SKILLS_DIR:-}" ]; then printf '%s' "$CLAUDE_BRIDGE_SKILLS_DIR"
  else printf '%s/skills' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"; fi
}

# Platform: macOS | Linux | WSL | Windows (Git Bash). CODEX_CONSULT_FORCE_PLATFORM is for tests only.
detect_os() {
  local p; p="${CODEX_CONSULT_FORCE_PLATFORM:-}"
  if [ -z "$p" ]; then
    case "$(uname -s)" in
      Darwin) p=macos;;
      MINGW*|MSYS*|CYGWIN*) p=windows;;
      Linux) if grep -qi microsoft /proc/version 2>/dev/null; then p=wsl; else p=linux; fi;;
      *) p="";;
    esac
  fi
  case "$p" in
    macos|posix) OS=macOS;; linux) OS=Linux;; wsl) OS="WSL (Linux)";; windows) OS="Windows (Git Bash)";;
    *) OS="$(uname -s)"; bad "Unsupported OS '$OS'. Supported: macOS, Linux, WSL, Windows via Git Bash (see docs/getting-started.md)."; return 1;;
  esac
  PLATFORM="$p"
}

check_claude() {
  if ! command -v claude >/dev/null 2>&1; then
    bad "Claude Code not found on PATH."
    say "       Install: https://docs.claude.com/en/docs/claude-code/setup"; return 1
  fi
  if [ "${PLATFORM:-}" = wsl ] && case "$(command -v claude)" in /mnt/*) true;; *) false;; esac; then
    bad "claude resolves to a Windows binary ($(command -v claude)) inside WSL. Install Claude Code inside WSL."; return 1; fi
  local v major; v="$(claude --version 2>/dev/null | head -1)"
  major="$(printf '%s' "$v" | sed -n 's/^[^0-9]*\([0-9]\{1,\}\)\..*/\1/p')"
  if [ -z "$major" ]; then warn "Could not parse Claude Code version ('$v'); continuing."
  elif [ "$major" -lt 2 ]; then bad "Claude Code $v is too old; user-level skills need 2.x or newer."; return 1
  else ok "Claude Code: $v"; fi
}

# run_preflight: runs the helper's preflight; sets PF_OUT / PF_RC (prints nothing)
run_preflight() { PF_OUT="$(bash "$SRC_SKILL/bin/codex-consult" preflight 2>&1)"; PF_RC=$?; }
print_preflight() { printf '%s\n' "$PF_OUT" | sed 's/^OK: /  [ok]   /; s/^FAIL: /  [FAIL] /'; }

check_codex() { # uses the helper shipped in this repo; prints its OK/FAIL lines
  run_preflight; print_preflight
  if [ $PF_RC -ne 0 ]; then
    say ""
    say "  Codex CLI setup (official docs: https://developers.openai.com/codex/cli):"
    say "    install:       npm install -g @openai/codex   (or on macOS: brew install --cask codex)"
    say "    authenticate:  codex login    (choose 'Sign in with ChatGPT'; never use an API key)"
    say "    or re-run ./scripts/install.sh, which can do both after asking you."
  fi
  return $PF_RC
}

# manifest_version DIR -> prints version or empty
manifest_version() { sed -n 's/^version=//p' "$1/$MANIFEST" 2>/dev/null | head -1; }

# manifest_modified DIR -> prints names of files whose hash differs from manifest; returns 0 if all intact
manifest_modified() {
  local d="$1" bad_=0 h rel
  while read -r h rel; do
    [ -n "$rel" ] || continue
    if [ ! -f "$d/$rel" ] || [ "$(file_sha "$d/$rel")" != "$h" ]; then echo "$rel"; bad_=1; fi
  done < <(grep -v '^version=' "$d/$MANIFEST" 2>/dev/null)
  return $bad_
}
