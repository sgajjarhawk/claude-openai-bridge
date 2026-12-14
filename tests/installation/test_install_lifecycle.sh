#!/usr/bin/env bash
# Deterministic: install/upgrade/conflict/uninstall lifecycle against an isolated destination with mock CLIs.
. "$(dirname "$0")/../lib/harness.sh"
echo "installation lifecycle"
exec </dev/null   # installer must never wait on a terminal in tests
make_mocks "$T/bin"; export PATH="$T/bin:$PATH"; unset OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE
export CODEX_HOME="$T/codexhome"; mkdir -p "$CODEX_HOME"
I="$REPO/scripts/install.sh"; U="$REPO/scripts/uninstall.sh"; V="$REPO/scripts/verify.sh"

D="$T/with space/skills"
check "clean install succeeds" "$I" --dest "$D"
check "SKILL.md installed (path with spaces)" test -f "$D/openai-consult/SKILL.md"
check "helper installed executable" test -x "$D/openai-consult/bin/codex-consult"
check "manifest written with version" contains "$D/openai-consult/.bridge-manifest" "version=$(cat "$REPO/VERSION")"
check "no stage dirs left behind" bash -c "! ls -A '$D' | grep -q stage"
check "repeat install is idempotent" bash -c "'$I' --dest '$D' | grep -q 'nothing to do'"
check "verify passes" "$V" --dest "$D"

# upgrade: simulate older installed version with intact hashes
sed -i.bak 's/^version=.*/version=0.9.0/' "$D/openai-consult/.bridge-manifest" && rm "$D/openai-consult/.bridge-manifest.bak"
check "upgrade from older version" bash -c "'$I' --dest '$D' | grep -q 'Upgrading 0.9.0'"
check "upgraded manifest is current" contains "$D/openai-consult/.bridge-manifest" "version=$(cat "$REPO/VERSION")"

# same version string but changed source content must still upgrade (copy repo to simulate)
RC="$T/repocopy"; mkdir -p "$RC"; cp -R "$REPO/scripts" "$REPO/skills" "$REPO/VERSION" "$RC/"; echo "# newer" >> "$RC/skills/openai-consult/SKILL.md"
check "same version, changed content -> upgrades" bash -c "'$RC/scripts/install.sh' --dest '$D' | grep -q 'content changed'"
check "new content installed" contains "$D/openai-consult/SKILL.md" "# newer"
"$I" --dest "$D" >/dev/null
# modified-file protection
echo "# user edit" >> "$D/openai-consult/SKILL.md"
check "refuses to overwrite modified install" bash -c "! '$I' --dest '$D'"
check "user edit preserved" contains "$D/openai-consult/SKILL.md" "# user edit"
check "verify flags modification" bash -c "! '$V' --dest '$D'"
check "uninstall without tty/--yes refuses modified" bash -c "! '$U' --dest '$D' </dev/null"
check "user edit still preserved" contains "$D/openai-consult/SKILL.md" "# user edit"

# unrelated files preserved on uninstall
mkdir -p "$D/other-skill"; echo keep > "$D/other-skill/SKILL.md"; echo keep > "$D/openai-consult/my-notes.txt"
check "forced uninstall works" "$U" --dest "$D" --yes
check "unrelated skill preserved" test -f "$D/other-skill/SKILL.md"
check "unknown file inside our dir preserved" test -f "$D/openai-consult/my-notes.txt"
check "our files removed" test ! -e "$D/openai-consult/SKILL.md"

# clean uninstall
D2="$T/skills2"; "$I" --dest "$D2" >/dev/null
check "clean uninstall" "$U" --dest "$D2"
check "dir removed entirely" test ! -e "$D2/openai-consult"
check "uninstall when absent is a no-op" "$U" --dest "$D2"

# conflicts
D3="$T/skills3"; mkdir -p "$D3/openai-consult"; echo mine > "$D3/openai-consult/SKILL.md"
check "refuses foreign dir of same name" bash -c "! '$I' --dest '$D3'"
check "foreign file untouched" contains "$D3/openai-consult/SKILL.md" "mine"
check "uninstall refuses foreign dir" bash -c "! '$U' --dest '$D3' --yes"
check "foreign file survives uninstall attempt" contains "$D3/openai-consult/SKILL.md" "mine"
D4="$T/skills4"; mkdir -p "$D4/someother"; printf -- '---\nname: openai-consult\ndescription: x\n---\n' > "$D4/someother/SKILL.md"
check "refuses name conflict in other skill dir" bash -c "! '$I' --dest '$D4'"
D5="$T/cfg5/skills"; mkdir -p "$T/cfg5/commands"; echo x > "$T/cfg5/commands/openai-consult.md"
check "refuses conflicting slash command" bash -c "! '$I' --dest '$D5'"
D6="$T/skills6"; mkdir -p "$D6"; ln -s "$T" "$D6/openai-consult"
check "refuses symlink target" bash -c "! '$I' --dest '$D6'"

# CLAUDE_CONFIG_DIR respected
CLAUDE_CONFIG_DIR="$T/cc" "$I" >/dev/null
check "CLAUDE_CONFIG_DIR respected" test -f "$T/cc/skills/openai-consult/SKILL.md"

# missing prerequisites
NOCLAUDE="$T/nobin"; mkdir -p "$NOCLAUDE"; cp "$T/bin/codex" "$NOCLAUDE/"
check "missing claude fails" bash -c "! PATH='$NOCLAUDE:/usr/bin:/bin' '$I' --dest '$T/s7'"
NOCODEX="$T/nobin2"; mkdir -p "$NOCODEX"; cp "$T/bin/claude" "$NOCODEX/"
check "missing codex fails" bash -c "! PATH='$NOCODEX:/usr/bin:/bin' '$I' --dest '$T/s8'"
check "nothing installed when prereqs missing" test ! -e "$T/s7" -a ! -e "$T/s8"
check "failed install prints instructions" bash -c "PATH='$NOCODEX:/usr/bin:/bin' '$I' --dest '$T/s8' 2>&1 | grep -q 'developers.openai.com/codex/cli'"
check "auth failure blocks install" bash -c "! MOCK_LOGIN=none '$I' --dest '$T/s9'"
check "api-key auth blocks install" bash -c "! MOCK_LOGIN=apikey '$I' --dest '$T/s9'"
check "billing env blocks install" bash -c "! OPENAI_API_KEY=x '$I' --dest '$T/s9'"
check "no install on failure" test ! -e "$T/s9"
check "installer never prints key value" bash -c "! OPENAI_API_KEY=supersecretvalue '$I' --dest '$T/s9' 2>&1 | grep -q supersecretvalue"
check "version file matches helper" bash -c "[ \"\$(cat '$REPO/VERSION')\" = \"\$(bash '$REPO/skills/openai-consult/bin/codex-consult' version)\" ]"
finish
