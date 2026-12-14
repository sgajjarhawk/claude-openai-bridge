#!/usr/bin/env bash
# Mocked contract tests for skills/openai-consult/bin/codex-consult. Proves wrapper behavior, NOT model compliance.
. "$(dirname "$0")/../lib/harness.sh"
echo "consultation helper (mock codex)"
make_mocks "$T/bin"; export PATH="$T/bin:$PATH"; unset OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE
export CODEX_HOME="$T/codexhome"; mkdir -p "$CODEX_HOME"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
H="$REPO/skills/openai-consult/bin/codex-consult"
new_repo "$T/proj"; echo "Review this" > "$T/prompt.txt"

check "preflight passes with ChatGPT login" "$H" preflight
check "preflight fails: not logged in" bash -c "! MOCK_LOGIN=none '$H' preflight"
check "preflight fails: api key login" bash -c "! MOCK_LOGIN=apikey '$H' preflight"
for v in OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE; do
  check "preflight fails: $v set" bash -c "! env $v=zzz '$H' preflight"
done
check "override value never echoed" bash -c "! OPENAI_API_KEY=topsecret123 '$H' preflight 2>&1 | grep -q topsecret123"
printf 'preferred_auth_method = "apikey"\n' > "$CODEX_HOME/config.toml"
check "preflight fails: config apikey" bash -c "! '$H' preflight"
printf 'model_provider = "azure"\n' > "$CODEX_HOME/config.toml"
check "preflight fails: non-default provider" bash -c "! '$H' preflight"
printf 'model = "x"\nmodel_reasoning_effort = "low"\nmodel_provider = "openai"\n' > "$CODEX_HOME/config.toml"
check "preflight ok: benign config" "$H" preflight
rm "$CODEX_HOME/config.toml"

# argument contract
export MOCK_ARGS_LOG="$T/args.log"
( cd "$T/proj" && "$H" run --mode read --effort high --prompt-file "$T/prompt.txt" > "$T/out.txt" 2>&1 ); rc=$?
check "read run succeeds" test $rc -eq 0
check "RESULT: OK reported" contains "$T/out.txt" "RESULT: OK"
for a in "--sandbox" "read-only" "--ephemeral" '-c' 'approval_policy="never"' 'model_reasoning_effort="high"' "--output-last-message" "Review this"; do
  check "read args contain: $a" contains "$T/args.log" "$a"
done
check "read mode does not use workspace-write" bash -c "! grep -q workspace-write '$T/args.log'"
check "read mode in git repo has no skip-git flag" bash -c "! grep -q -- --skip-git-repo-check '$T/args.log'"
check "stdin is closed (/dev/null)" contains "$T/args.log" "STDIN=empty"
check "cwd is project root" contains "$T/args.log" "PWD=$(cd "$T/proj" && pwd -P)"
check "prompt passed after -- (argv, not stdin)" bash -c "grep -n -x -- '--' '$T/args.log' >/dev/null"
check "separate stdout/stderr logs" bash -c "grep -q stdout-line \"\$(sed -n 's/^stdout_log=//p' '$T/out.txt')\""
check "repo integrity unchanged" contains "$T/out.txt" "repo_integrity=unchanged"
RD="$(sed -n 's/^run_dir=//p' "$T/out.txt")"
check_perm "run dir is 700" bash -c "[ \"\$(stat -c %a '$RD' 2>/dev/null || stat -f %Lp '$RD')\" = 700 ]"
check "cleanup removes run dir" "$H" cleanup "$RD"
check "run dir gone" test ! -e "$RD"
mkdir "$T/tmp/openai-consult.fake"; 
check "cleanup refuses dir without marker" bash -c "! '$H' cleanup '$T/tmp/openai-consult.fake'"
mkdir "$T/other"; touch "$T/other/.openai-consult-marker"
check "cleanup refuses wrongly named dir" bash -c "! '$H' cleanup '$T/other'"

# non-git project
mkdir "$T/plain"; ( cd "$T/plain" && "$H" run --mode read --prompt-file "$T/prompt.txt" >/dev/null 2>&1 )
check "non-git dir gets --skip-git-repo-check" contains "$T/args.log" "--skip-git-repo-check"

# fail-closed: bad auth means codex is never invoked
rm -f "$T/args.log"
( cd "$T/proj" && MOCK_LOGIN=none "$H" run --mode read --prompt-file "$T/prompt.txt" >/dev/null 2>&1 ); check "bad auth aborts run" test $? -eq 2
check "codex not invoked on bad auth" test ! -e "$T/args.log"
( cd "$T/proj" && OPENAI_API_KEY=x "$H" run --mode read --prompt-file "$T/prompt.txt" >/dev/null 2>&1 ); check "billing override aborts run" test $? -eq 2
check "codex not invoked on override" test ! -e "$T/args.log"

# failure handling: no retry, hints
( cd "$T/proj" && MOCK_MODE=fail "$H" run --mode read --prompt-file "$T/prompt.txt" > "$T/f.txt" 2>&1 ); check "codex failure -> nonzero" test $? -ne 0
check "failure reported, no retry" contains "$T/f.txt" "Not retrying"
( cd "$T/proj" && MOCK_MODE=usage "$H" run --mode read --prompt-file "$T/prompt.txt" > "$T/u.txt" 2>&1 )
check "usage limit hint" contains "$T/u.txt" "usage limit"
( cd "$T/proj" && MOCK_MODE=nolimit "$H" run --mode read --prompt-file "$T/prompt.txt" > "$T/n.txt" 2>&1 ); check "empty final message is failure" test $? -ne 0

if [ "$IS_WIN" = 1 ]; then echo "  (posix process-group tests skipped on Windows; see test_platform.sh)"; finish; exit $?; fi
# timeout kills only the consultation group
sleep 300 & BYSTANDER=$!
export MOCK_PIDFILE="$T/childpid"
s=$(date +%s); ( cd "$T/proj" && MOCK_MODE=hang "$H" run --mode read --timeout 2 --prompt-file "$T/prompt.txt" > "$T/t.txt" 2>&1 ); rc=$?; e=$(( $(date +%s)-s ))
check "timeout exit code 124" test $rc -eq 124
check "timeout enforced promptly (<15s)" test $e -lt 15
check "timeout reported" contains "$T/t.txt" "TIMEOUT"
sleep 0.5
check "hung grandchild terminated" bash -c "! kill -0 \$(cat '$T/childpid') 2>/dev/null"
check "unrelated process survived" kill -0 $BYSTANDER
kill $BYSTANDER 2>/dev/null
check "invalid options rejected" bash -c "! '$H' run --mode bogus --prompt-file '$T/prompt.txt'"
check "invalid timeout rejected" bash -c "! '$H' run --mode read --timeout abc --prompt-file '$T/prompt.txt'"

# --- real process-tree termination (harmless sleeps; no model usage) ---
mkdir "$T/treebin"; cp "$T/bin/claude" "$T/treebin/"
cat > "$T/treebin/codex" <<'M'
#!/bin/bash
case "$1" in
  --version) echo "codex-cli mock"; exit 0;;
  login) echo "Logged in using ChatGPT"; exit 0;;
  exec) [ "$2" = "--help" ] && { echo "--sandbox --skip-git-repo-check --cd --ephemeral --output-last-message --config"; exit 0; }
    # tree: child (ignores TERM) -> grandchild; plus a sibling in a subshell
    ( trap '' TERM; sleep 300 & echo $! >> "$TREE_PIDS"; sleep 300 ) &
    echo $! >> "$TREE_PIDS"
    ( sleep 300 & echo $! >> "$TREE_PIDS"; wait ) &
    if [ "${TREE_EXIT:-hang}" = normal ]; then echo ok > "$(echo "$@" | sed 's/.*--output-last-message \([^ ]*\).*/\1/')"; exit 0; fi
    sleep 300;;
esac
M
chmod +x "$T/treebin/codex"
export TREE_PIDS="$T/tree.pids"; : > "$TREE_PIDS"
sleep 300 & BYST2=$!
( cd "$T/proj" && PATH="$T/treebin:$PATH" "$H" run --mode read --timeout 2 --prompt-file "$T/prompt.txt" > "$T/tree.txt" 2>&1 ); rc=$?
check "tree: timeout 124" test $rc -eq 124
sleep 1
alive=0; for p in $(cat "$TREE_PIDS"); do kill -0 "$p" 2>/dev/null && alive=$((alive+1)); done
check "tree: all descendants dead (incl. TERM-ignoring child)" test "$alive" -eq 0
check "tree: recorded >=3 descendants" test "$(wc -l < "$TREE_PIDS")" -ge 3
check "tree: unrelated bystander alive" kill -0 $BYST2
# normal exit must also reap stragglers left in the group
: > "$TREE_PIDS"
( cd "$T/proj" && TREE_EXIT=normal PATH="$T/treebin:$PATH" "$H" run --mode read --timeout 20 --prompt-file "$T/prompt.txt" > "$T/tree2.txt" 2>&1 )
sleep 1; alive=0; for p in $(cat "$TREE_PIDS"); do kill -0 "$p" 2>/dev/null && alive=$((alive+1)); done
check "tree: stragglers reaped after normal exit" test "$alive" -eq 0
check "tree: bystander still alive" kill -0 $BYST2
kill $BYST2 2>/dev/null

# --- new hardening checks ---
mkdir -p "$T/real tmp"; ln -s "$T/real tmp" "$T/tmplink"
check "artifact refuses workspace under project even via symlinked TMPDIR" bash -c "cd '$T/proj'; mkdir -p tmpd; ! TMPDIR='$T/tmplink/../proj/tmpd' '$H' run --mode artifact --prompt-file '$T/prompt.txt'"
check "refuses \$HOME as project root" bash -c "cd '$HOME'; ! '$H' run --mode read --prompt-file '$T/prompt.txt'"
mkdir "$T/tmp/openai-consult.link"; : > "$T/tmp/openai-consult.link/.openai-consult-marker"
ln -s "$T/tmp/openai-consult.link" "$T/tmp/openai-consult.sym"
check "cleanup refuses symlink even with trailing slash" bash -c "! '$H' cleanup '$T/tmp/openai-consult.sym/'"
check "symlink target survived" test -f "$T/tmp/openai-consult.link/.openai-consult-marker"
check "cleanup accepts real dir with trailing slash" "$H" cleanup "$T/tmp/openai-consult.link/"
check "prompt with leading dash and shell metachars passed verbatim" bash -c "cd '$T/proj'; printf -- '-x; \$(touch $T/pwned) \`id\` \"q\"' > '$T/inj.txt'; MOCK_ARGS_LOG='$T/inj.log' '$H' run --mode read --prompt-file '$T/inj.txt' >/dev/null 2>&1; grep -qF -- '\$(touch $T/pwned)' '$T/inj.log' && [ ! -e '$T/pwned' ]"
finish
