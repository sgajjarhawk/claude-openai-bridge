#!/usr/bin/env bash
# Deterministic: guided onboarding (consent, prerequisite install, login, non-interactive safety). All CLIs are mocks.
. "$(dirname "$0")/../lib/harness.sh"
echo "guided onboarding"
exec </dev/null
unset OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE
I="$REPO/scripts/install.sh"
BASE="/usr/bin:/bin"
export CODEX_HOME="$T/codexhome"; mkdir -p "$CODEX_HOME"
export HOME="$T/home"; mkdir -p "$HOME"   # installers must not touch the real home

# Fake "world" builders. FULL has claude+codex; CLAUDEONLY lacks codex; BARE has neither.
mk() { mkdir -p "$1"; }
make_mocks "$T/full"; mk "$T/claudeonly"; cp "$T/full/claude" "$T/claudeonly/"; mk "$T/bare"
# mock npm: "installs" codex into a dir it reports as its global prefix
mk "$T/npmprefix/bin"; cp "$T/full/codex" "$T/npmprefix/codex.src"
cat > "$T/bare/npm" <<M
#!/bin/sh
case "\$1" in
  prefix) echo "$T/npmprefix";;
  install) echo "\$@" >> "$T/npm.log"; cp "$T/npmprefix/codex.src" "$T/npmprefix/bin/codex"; chmod +x "$T/npmprefix/bin/codex";;
esac
M
chmod +x "$T/bare/npm"
cp "$T/bare/npm" "$T/claudeonly/npm"
# mock curl: "downloads" an installer script that creates claude under ~/.local/bin
cat > "$T/bare/curl" <<M
#!/bin/bash
echo "\$@" >> "$T/curl.log"
out=""; prev=""; for a in "\$@"; do [ "\$prev" = "-o" ] && out="\$a"; prev="\$a"; done
printf '#!/bin/bash\nmkdir -p "\$HOME/.local/bin"; cp "$T/full/claude" "\$HOME/.local/bin/claude"\n' > "\$out"
M
chmod +x "$T/bare/curl"

D="$T/skills"
run() { PATH="$1:$BASE" "${@:2}"; }

# --- non-interactive: never installs, never hangs, says how to proceed
check "no tty, codex missing: fails" bash -c "! PATH='$T/claudeonly:$BASE' '$I' --dest '$D/a'"
check "no tty: nothing external installed" test ! -e "$T/npm.log"
check "no tty: suggests --yes" bash -c "PATH='$T/claudeonly:$BASE' '$I' --dest '$D/a' 2>&1 | grep -q -- '--yes'"
check "no tty, claude missing: fails" bash -c "! PATH='$T/bare:$BASE' '$I' --dest '$D/a'"
check "no tty: no download attempted" test ! -e "$T/curl.log"
check "nothing installed on failure" test ! -e "$D/a"

# --- interactive, declined
check "declining install fails cleanly" bash -c "! echo n | BRIDGE_INSTALL_FORCE_INTERACTIVE=1 PATH='$T/claudeonly:$BASE' '$I' --dest '$D/b'"
check "declined: npm install not run" test ! -e "$T/npm.log"

# --- interactive, consented: codex installed via npm, then logged in
export MOCK_LOGIN_LOG="$T/login.log"
rm -f "$CODEX_HOME/.mock_login"
check "consent -> installs codex + login + skill" bash -c "printf 'y\ny\n' | BRIDGE_INSTALL_FORCE_INTERACTIVE=1 MOCK_LOGIN=none PATH='$T/claudeonly:$BASE' '$I' --dest '$D/c'"
check "npm install used official package" contains "$T/npm.log" "@openai/codex"
check "codex login launched" contains "$T/login.log" "login-invoked"
check "skill installed" test -f "$D/c/openai-consult/SKILL.md"
check "re-run skips everything satisfied" bash -c "PATH='$T/npmprefix/bin:$T/claudeonly:$BASE' '$I' --dest '$D/c' 2>&1 | grep -q 'nothing to do'"

# --- login: declined, failed, non-interactive
rm -f "$T/login.log" "$CODEX_HOME/.mock_login"
check "login declined fails" bash -c "! echo n | BRIDGE_INSTALL_FORCE_INTERACTIVE=1 MOCK_LOGIN=none PATH='$T/full:$BASE' '$I' --dest '$D/d'"
check "login declined: login not run" test ! -e "$T/login.log"
check "login needs a terminal (no tty) -> fails w/o launching" bash -c "! MOCK_LOGIN=none PATH='$T/full:$BASE' '$I' --yes --dest '$D/d'"
check "login not launched without tty even with --yes" test ! -e "$T/login.log"
check "login that does not authenticate fails" bash -c "! echo y | BRIDGE_INSTALL_FORCE_INTERACTIVE=1 MOCK_LOGIN=none MOCK_LOGIN_FAIL=1 PATH='$T/full:$BASE' '$I' --dest '$D/d'"
check "no skill after failed login" test ! -e "$D/d"

# --- safeguards preserved: never offer login to 'fix' API-key auth or billing overrides
rm -f "$T/login.log" "$CODEX_HOME/.mock_login"
check "api-key auth not 'fixed' by login" bash -c "! echo y | BRIDGE_INSTALL_FORCE_INTERACTIVE=1 MOCK_LOGIN=apikey PATH='$T/full:$BASE' '$I' --dest '$D/e'"
check "billing env not 'fixed' by login" bash -c "! echo y | BRIDGE_INSTALL_FORCE_INTERACTIVE=1 OPENAI_API_KEY=x PATH='$T/full:$BASE' '$I' --dest '$D/e'"
check "login never launched in those cases" test ! -e "$T/login.log"

# --- --yes installs prerequisites non-interactively (claude via official script, codex via npm)
rm -f "$T/npm.log" "$T/curl.log" "$T/npmprefix/bin/codex"; rm -rf "$HOME/.local"
export MOCK_LOGIN=chatgpt
check "--yes installs claude + codex + skill" bash -c "CODEX_CONSULT_FORCE_PLATFORM=linux PATH='$T/bare:$BASE' '$I' --yes --dest '$D/f'"
check "claude fetched from official URL" contains "$T/curl.log" "https://claude.ai/install.sh"
check "codex installed by npm" contains "$T/npm.log" "@openai/codex"
check "skill installed with --yes" test -f "$D/f/openai-consult/SKILL.md"
check "no shell profile created/modified" bash -c "! ls -A '$HOME' | grep -Eq '^\.(bash|zsh|profile)'"

# --- unwritable npm prefix: refuse without elevation
mk "$T/ro/bin"; chmod 555 "$T/ro/bin" "$T/ro"
sed "s#$T/npmprefix#$T/ro#" "$T/bare/npm" > "$T/claudeonly/npm"; chmod +x "$T/claudeonly/npm"
check_perm "unwritable npm prefix: no elevation, fails" bash -c "! PATH='$T/claudeonly:$BASE' '$I' --yes --dest '$D/g'"
chmod 755 "$T/ro" "$T/ro/bin"
finish
