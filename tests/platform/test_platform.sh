#!/usr/bin/env bash
# Platform logic tests. The Windows paths are exercised with FORCED platform + stubs (taskkill, cygpath):
# they prove our logic, NOT that real Windows behaves identically. Real Windows/WSL coverage = CI only.
. "$(dirname "$0")/../lib/harness.sh"
echo "platform logic (forced-platform + stubs)"
H="$REPO/skills/openai-consult/bin/codex-consult"
make_mocks "$T/bin"; export PATH="$T/bin:$PATH"; unset OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE
export CODEX_HOME="$T/codexhome"; mkdir -p "$CODEX_HOME"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
new_repo "$T/proj"; echo "Review this" > "$T/prompt.txt"

# pure functions
export CODEX_CONSULT_SOURCE_ONLY=1
# shellcheck source=/dev/null
. "$H"
unset CODEX_CONSULT_SOURCE_ONLY
check "uname Darwin -> posix"             test "$(plat_from Darwin '')" = posix
check "uname Linux -> linux"              test "$(plat_from Linux 'Linux version 6.5 gcc')" = linux
check "WSL2 /proc/version -> wsl"         test "$(plat_from Linux 'Linux version 5.15.1-microsoft-standard-WSL2')" = wsl
check "MINGW64 -> windows"                test "$(plat_from MINGW64_NT-10.0-22631 '')" = windows
check "MSYS -> windows"                   test "$(plat_from MSYS_NT-10.0 '')" = windows
check "windows .cmd shim refused"         launcher_problem windows "/c/tools/npm/codex.cmd"
check "windows .BAT shim refused"         launcher_problem windows "/c/x/codex.BAT"
check "windows extensionless shim ok"     bash -c "$(declare -f launcher_problem); ! launcher_problem windows /c/x/codex"
check "windows codex.exe ok"              bash -c "$(declare -f launcher_problem); ! launcher_problem windows /c/x/codex.exe"
check "WSL /mnt/c binary refused"         launcher_problem wsl "/mnt/c/tools/npm/codex"
check "WSL native linux binary ok"        bash -c "$(declare -f launcher_problem); ! launcher_problem wsl /opt/nvm/bin/codex"
check "linux /mnt path not penalized"     bash -c "$(declare -f launcher_problem); ! launcher_problem linux /mnt/tools/codex"

if [ "$IS_WIN" != 1 ]; then
# path conversion for native codex on Windows (stub cygpath)
mkdir "$T/winstub"; cat > "$T/winstub/cygpath" <<'M'
#!/bin/sh
# stub: cygpath -m PATH -> $WINMAP/PATH (a symlink to / so the path stays valid) ; -u strips it
case "$1" in -m) echo "$WINMAP$2";; -u) echo "${2#"$WINMAP"}";; esac
M
chmod +x "$T/winstub/cygpath"; ln -s / "$T/winmap"; export WINMAP="$T/winmap"
export MOCK_ARGS_LOG="$T/wargs.log"
( cd "$T/proj" && PATH="$T/winstub:$PATH" CODEX_CONSULT_FORCE_PLATFORM=windows "$H" run --mode read --timeout 20 --prompt-file "$T/prompt.txt" > "$T/w.txt" 2>&1 ); rc=$?
check "windows(forced) run succeeds via watchdog runner" test $rc -eq 0
check "-C passed as native path"           bash -c "grep -x -A1 -- -C '$T/wargs.log' | grep -q \"^$T/winmap\""
check "--output-last-message native path"  bash -c "grep -x -A1 -- --output-last-message '$T/wargs.log' | grep -q \"^$T/winmap\""
check "non-windows leaves paths alone"     bash -c "! ( cd '$T/proj' && '$H' run --mode read --prompt-file '$T/prompt.txt' >/dev/null 2>&1; grep -q \"^$T/winmap\" '$T/wargs.log' )"
( cd "$T/proj" && MOCK_MODE=fail PATH="$T/winstub:$PATH" CODEX_CONSULT_FORCE_PLATFORM=windows "$H" run --mode read --prompt-file "$T/prompt.txt" > "$T/wf.txt" 2>&1 ); check "windows runner propagates codex failure" test $? -eq 1

# watchdog timeout with stub taskkill (records args, kills our child tree)
mkdir "$T/tk"; cat > "$T/tk/taskkill" <<'M'
#!/bin/bash
echo "$@" > "$TK_LOG"
pid="$2"; pkill -KILL -P "$pid" 2>/dev/null; kill -KILL "$pid" 2>/dev/null; exit 0
M
chmod +x "$T/tk/taskkill"; export TK_LOG="$T/tk.log"
sleep 300 & BY=$!
export MOCK_PIDFILE="$T/kid"
s=$(date +%s); ( cd "$T/proj" && PATH="$T/tk:$PATH" CODEX_CONSULT_FORCE_PLATFORM=windows MOCK_MODE=hang "$H" run --mode read --timeout 2 --prompt-file "$T/prompt.txt" > "$T/wt.txt" 2>&1 ); rc=$?; e=$(( $(date +%s)-s ))
check "windows watchdog: timeout 124"          test $rc -eq 124
check "windows watchdog: prompt (<15s)"        test $e -lt 15
check "windows watchdog: TIMEOUT reported"     contains "$T/wt.txt" "TIMEOUT"
check "taskkill invoked with //T //F //PID"    bash -c "grep -q -e '//PID' -e '//T' '$T/tk.log' && grep -q '//F' '$T/tk.log' && grep -q '//T' '$T/tk.log'"
sleep 0.5
check "windows watchdog: child tree gone"      bash -c "! kill -0 \$(cat '$T/kid') 2>/dev/null"
check "windows watchdog: bystander alive"      kill -0 $BY
kill $BY 2>/dev/null
else echo "  (stub-based Windows tests skipped on real Windows; REAL block below runs instead)"; fi

# REAL Windows only (Git Bash on CI): real taskkill path with a harmless sleeping mock
if [ "$IS_WIN" = 1 ]; then
  export MOCK_PIDFILE="$T/realkid"
  ( cd "$T/proj" && MOCK_MODE=hang "$H" run --mode read --timeout 3 --prompt-file "$T/prompt.txt" > "$T/real.txt" 2>&1 ); check "REAL windows: timeout 124" test $? -eq 124
  sleep 2
  check "REAL windows: hung child terminated" bash -c "! kill -0 \$(cat '$T/realkid') 2>/dev/null"
  ( cd "$T/proj" && "$H" run --mode read --prompt-file "$T/prompt.txt" > "$T/realok.txt" 2>&1 ); check "REAL windows: normal run OK" test $? -eq 0
fi
# installer platform detection / guards
I="$REPO/scripts/install.sh"
CODEX_CONSULT_FORCE_PLATFORM=windows "$I" --dest "$T/s1" > "$T/i1.txt" 2>&1
check "installer: windows note shown"  contains "$T/i1.txt" "Git Bash"
check "installer: windows install works" test -f "$T/s1/openai-consult/SKILL.md"
CODEX_CONSULT_FORCE_PLATFORM=wsl "$I" --dest "$T/s2" > "$T/i2.txt" 2>&1
check "installer: WSL accepted"        contains "$T/i2.txt" "WSL"
check "installer: bogus platform refused" bash -c "! CODEX_CONSULT_FORCE_PLATFORM=beos '$I' --dest '$T/s3'"
check "uninstall after windows install" "$REPO/scripts/uninstall.sh" --dest "$T/s1"

# repository: line endings must be LF (CRLF would break bash on Windows checkouts)
check ".gitattributes enforces LF"     grep -q 'eol=lf' "$REPO/.gitattributes"
check "no CR in scripts/skill/tests"   bash -c "! grep -rIl \$'\\r' '$REPO/scripts' '$REPO/skills' '$REPO/tests'"
finish
