#!/usr/bin/env bash
# Install the openai-consult skill into the user-level Claude Code skills directory.
set -u
# shellcheck source=common.sh
. "$(dirname "${BASH_SOURCE[0]}")/common.sh"

DEST=""; ASSUME_YES=0
while [ $# -gt 0 ]; do
  case "$1" in
    --dest) DEST="${2:-}"; shift 2;;
    -y|--yes) ASSUME_YES=1; shift;;
    -h|--help)
      say "usage: install.sh [--yes] [--dest SKILLS_DIR]"
      say "  Guided setup: checks Claude Code and Codex CLI, offers to install what is missing and to run"
      say "  'codex login' (ChatGPT sign-in), installs the skill, then verifies everything."
      say "  --yes   pre-approve installing missing prerequisites and launching the official login"
      say "          (required for non-interactive runs; without it nothing external is installed)"
      say "  --dest  skills directory (default: \${CLAUDE_CONFIG_DIR:-~/.claude}/skills)"
      exit 0;;
    *) bad "unknown option: $1"; exit 64;;
  esac
done

# Interactive = a real terminal on stdin. (BRIDGE_INSTALL_FORCE_INTERACTIVE is for tests only.)
INTERACTIVE=0
if [ -t 0 ] || [ "${BRIDGE_INSTALL_FORCE_INTERACTIVE:-}" = 1 ]; then INTERACTIVE=1; fi

# confirm "question" -> 0 if the user consents (--yes, or answered y). Never blocks without a terminal.
confirm() {
  [ $ASSUME_YES -eq 1 ] && { say "  (approved by --yes) $1"; return 0; }
  [ $INTERACTIVE -eq 1 ] || return 1
  local a; printf '  ? %s [y/N] ' "$1" >&2
  read -r a || return 1
  case "$a" in y|Y|yes|YES|Yes) return 0;; *) return 1;; esac
}

step() { say ""; say "== $* =="; }
have() { command -v "$1" >/dev/null 2>&1; }
# Make freshly installed user-level tools visible to THIS script only (profiles are never edited).
refresh_path() {
  hash -r 2>/dev/null
  case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) [ -d "$HOME/.local/bin" ] && PATH="$HOME/.local/bin:$PATH";; esac
  if have npm; then
    local np; np="$(npm prefix -g 2>/dev/null)"
    if [ -n "$np" ]; then
      case ":$PATH:" in *":$np/bin:"*|*":$np:"*) ;; *) [ -d "$np/bin" ] && PATH="$np/bin:$PATH" || { [ -d "$np" ] && PATH="$np:$PATH"; };; esac
    fi
  fi
  export PATH
}
# run_install "description" cmd... : shows the command, runs it, fails clearly
run_install() {
  local d="$1"; shift
  say "  \$ $*"
  if "$@"; then return 0; fi
  bad "$d failed (command above). Fix the error shown and re-run ./scripts/install.sh."; return 1
}
# Downloads an official installer script to a temp file (no blind pipe-to-shell), then runs it.
run_remote_script() { # url description
  local f rc; f="$(mktemp "${TMPDIR:-/tmp}/bridge-installer.XXXXXX")" || { bad "cannot create temp file"; return 1; }
  say "  \$ curl -fsSL $1  (saved to a temp file, then run with bash)"
  if curl -fsSL "$1" -o "$f"; then bash "$f"; rc=$?; else rc=1; fi
  rm -f "$f"
  [ $rc -eq 0 ] || bad "$2 failed. See the official instructions and re-run."
  return $rc
}
npm_prefix_writable() {
  local p; p="$(npm prefix -g 2>/dev/null)" || return 1
  [ -n "$p" ] || return 1
  if [ -d "$p/bin" ]; then [ -w "$p/bin" ]; else [ -w "$p" ]; fi
}

START=$(date +%s)
say "claude-openai-bridge $BRIDGE_VERSION installer (unofficial community integration)"
step "1/5 Detecting your system"
detect_os || exit 1; ok "OS: $OS"
[ "$PLATFORM" = windows ] && say "       (Windows: run this from Git Bash, which Claude Code already requires.)"
PMS=""; for pm in brew apt-get dnf pacman zypper apk winget scoop choco npm; do have "$pm" && PMS="$PMS $pm"; done
ok "Package managers:${PMS:- none found}"
[ $INTERACTIVE -eq 1 ] || say "       (non-interactive: nothing will be installed or launched unless you pass --yes)"

# --- Claude Code --------------------------------------------------------------
step "2/5 Claude Code"
if ! have claude; then
  warn "Claude Code is not installed."
  case "$PLATFORM" in
    windows) CL_DESC="the official installer (PowerShell: irm https://claude.ai/install.ps1 | iex)";;
    *) CL_DESC="the official installer (https://claude.ai/install.sh)";;
  esac
  if confirm "Install Claude Code using $CL_DESC?"; then
    if [ "$PLATFORM" = windows ]; then
      have powershell.exe || { bad "powershell.exe not found; install Claude Code from https://docs.claude.com/en/docs/claude-code/setup"; exit 1; }
      run_install "Claude Code install" powershell.exe -NoProfile -Command "irm https://claude.ai/install.ps1 | iex" || exit 1
    else
      have curl || { bad "curl not found; install Claude Code from https://docs.claude.com/en/docs/claude-code/setup"; exit 1; }
      run_remote_script https://claude.ai/install.sh "Claude Code install" || exit 1
    fi
    refresh_path
    have claude || { bad "Claude Code installed but 'claude' is not on PATH yet. Open a new terminal (or add ~/.local/bin to your PATH) and re-run."; exit 1; }
  else
    bad "Claude Code is required."
    say "       Install it: https://docs.claude.com/en/docs/claude-code/setup"
    [ $INTERACTIVE -eq 1 ] || say "       Or re-run with --yes to let this installer do it: ./scripts/install.sh --yes"
    exit 1
  fi
fi
check_claude || exit 1

# --- Codex CLI ------------------------------------------------------------------
step "3/5 Codex CLI and ChatGPT sign-in"
if ! have codex; then
  warn "Codex CLI is not installed."
  CX_METHOD=""
  if [ "$PLATFORM" = macos ] && have brew; then CX_METHOD=brew
  elif have npm; then
    if npm_prefix_writable; then CX_METHOD=npm
    else warn "npm's global directory ($(npm prefix -g 2>/dev/null)) is not writable by you; not using elevated privileges."
      say "       Point npm at a user directory (npm config set prefix ~/.npm-global) or use another install method, then re-run."; fi
  fi
  case "$CX_METHOD" in
    brew) CX_CMD=(brew install --cask codex);;
    npm)  CX_CMD=(npm install -g @openai/codex);;
    *) bad "No supported install method available (need Homebrew on macOS, or npm/Node.js)."
       say "       Install Codex CLI manually: https://developers.openai.com/codex/cli  then re-run."; exit 1;;
  esac
  if confirm "Install Codex CLI with '${CX_CMD[*]}'?"; then
    run_install "Codex CLI install" "${CX_CMD[@]}" || exit 1
    refresh_path
    have codex || { bad "Codex installed but 'codex' is not on PATH yet. Open a new terminal and re-run."; exit 1; }
  else
    bad "Codex CLI is required."
    say "       Install it: ${CX_CMD[*]}   (docs: https://developers.openai.com/codex/cli)"
    [ $INTERACTIVE -eq 1 ] || say "       Or re-run with --yes to let this installer do it: ./scripts/install.sh --yes"
    exit 1
  fi
fi

run_preflight
# Only offer sign-in when "not logged in" is the sole problem (never when billing overrides / API-key auth are present).
if [ $PF_RC -ne 0 ] && [ "$(printf '%s\n' "$PF_OUT" | grep -c '^FAIL')" -eq 1 ] && printf '%s\n' "$PF_OUT" | grep -q '^FAIL: not logged in'; then
  warn "Codex is not signed in with ChatGPT."
  if [ $INTERACTIVE -ne 1 ]; then
    bad "Sign-in needs a terminal. Run 'codex login' (choose 'Sign in with ChatGPT'), then re-run ./scripts/install.sh."; exit 1
  fi
  if confirm "Launch the official 'codex login' now? Choose 'Sign in with ChatGPT' (never an API key)."; then
    say "  \$ codex login   (complete the sign-in in your browser; this waits until it finishes)"
    codex login || warn "codex login exited with an error; checking status anyway."
    run_preflight
  else
    bad "ChatGPT sign-in is required. Run 'codex login', then re-run ./scripts/install.sh."; exit 1
  fi
fi
print_preflight
if [ $PF_RC -ne 0 ]; then
  say ""; say "  Fix the [FAIL] items above, then re-run ./scripts/install.sh. Nothing was installed."
  exit 1
fi

step "4/5 Installing the skill"
SKILLS="$(resolve_skills_dir "$DEST")"
TARGET="$SKILLS/$SKILL_NAME"
say "Target: $TARGET"

# --- conflict detection ---------------------------------------------------
if [ -d "$SKILLS" ]; then
  for other in "$SKILLS"/*/SKILL.md; do
    [ -f "$other" ] || continue
    od="$(dirname "$other")"; [ "$od" = "$TARGET" ] && continue
    if sed -n '1,/^---$/{/^name:[[:space:]]*"\{0,1\}'"$SKILL_NAME"'"\{0,1\}[[:space:]]*$/p;}' "$other" | grep -q .; then
      bad "Another skill ('$od') also declares the name '$SKILL_NAME'. Rename or remove it, then re-run."; exit 1
    fi
  done
fi
CMD_CONFLICT="$(dirname "$SKILLS")/commands/$SKILL_NAME.md"
if [ -e "$CMD_CONFLICT" ]; then bad "Existing slash command $CMD_CONFLICT would conflict with /$SKILL_NAME. Move it, then re-run."; exit 1; fi

ACTION=install
if [ -e "$TARGET" ] || [ -L "$TARGET" ]; then
  if [ -L "$TARGET" ] || [ ! -d "$TARGET" ]; then bad "$TARGET exists and is not a plain directory; not touching it."; exit 1; fi
  if [ ! -f "$TARGET/$MANIFEST" ]; then
    bad "$TARGET exists but was not installed by this project (no $MANIFEST)."
    say "       Move or rename it, then re-run. Nothing was changed."; exit 1; fi
  OLD="$(manifest_version "$TARGET")"
  if MOD="$(manifest_modified "$TARGET")"; then :; else
    bad "Installed files were modified locally: $(echo "$MOD" | tr '\n' ' ')"
    say "       Refusing to overwrite your changes. Save them elsewhere, run scripts/uninstall.sh (it will also ask), then re-run."; exit 1; fi
  SAME=1; for f in "${FILES[@]}"; do
    grep -q "^$(file_sha "$SRC_SKILL/$f")  $f\$" "$TARGET/$MANIFEST" || SAME=0; done
  if [ "$OLD" = "$BRIDGE_VERSION" ] && [ $SAME -eq 1 ]; then
    ok "Already installed at version $BRIDGE_VERSION and unmodified; nothing to do."; ACTION=noop
  else ACTION=upgrade; say "Upgrading $OLD -> $BRIDGE_VERSION (content changed)"; fi
fi

if [ "$ACTION" != noop ]; then
  mkdir -p "$SKILLS" || { bad "cannot create $SKILLS"; exit 1; }
  STAGE="$(mktemp -d "$SKILLS/.openai-consult-stage.XXXXXX")" || { bad "cannot write to $SKILLS"; exit 1; }
  trap 'rm -rf "$STAGE"' EXIT
  mkdir -p "$STAGE/bin"
  for f in "${FILES[@]}"; do cp "$SRC_SKILL/$f" "$STAGE/$f" || { bad "copy failed: $f"; exit 1; }; done
  chmod 755 "$STAGE/bin/codex-consult"; chmod 644 "$STAGE/SKILL.md"
  { echo "version=$BRIDGE_VERSION"; for f in "${FILES[@]}"; do echo "$(file_sha "$STAGE/$f")  $f"; done; } > "$STAGE/$MANIFEST"
  if [ "$ACTION" = upgrade ]; then
    OLDDIR="$SKILLS/.openai-consult-old.$$"
    mv "$TARGET" "$OLDDIR" || { bad "could not move old version aside"; exit 1; }
    if ! mv "$STAGE" "$TARGET"; then mv "$OLDDIR" "$TARGET"; bad "upgrade failed; previous version restored"; exit 1; fi
    rm -rf "$OLDDIR"
  else
    mv "$STAGE" "$TARGET" || { bad "could not move into place"; exit 1; }
  fi
  trap - EXIT
  ok "Installed version $BRIDGE_VERSION"
fi

# --- validate ----------------------------------------------------------------
if MOD="$(manifest_modified "$TARGET")"; then :; else bad "post-install integrity check failed: $MOD"; exit 1; fi
[ -x "$TARGET/bin/codex-consult" ] || { bad "helper not executable"; exit 1; }
head -1 "$TARGET/SKILL.md" | grep -q '^---$' && grep -q "^name: $SKILL_NAME\$" "$TARGET/SKILL.md" || { bad "SKILL.md frontmatter invalid"; exit 1; }
ok "Installed skill validated"

step "5/5 Verifying"
bash "$REPO_ROOT/scripts/verify.sh" --dest "$SKILLS" || { bad "verification failed; see above"; exit 1; }

say ""
say "Done in $(( $(date +%s) - START ))s ($ACTION). Everything is set up. Next steps:"
say "  1. Start a NEW Claude Code session (skills are discovered at session start)."
say "  2. In any project say: \"Get ChatGPT's second opinion on this plan\"  (fallback: /$SKILL_NAME <request>)"
say "  3. Check health anytime: ./scripts/verify.sh"
say "  Billing: included ChatGPT usage is consumed first; purchased credits may be consumed afterward. For subscription-only usage, disable automatic credit reload and make sure you have no purchased credit balance."
if have claude && [ -d "$HOME/.local/bin" ]; then
  case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) say "  Note: add ~/.local/bin to your PATH if 'claude' is not found in new terminals (this installer never edits shell profiles).";; esac
fi
exit 0
