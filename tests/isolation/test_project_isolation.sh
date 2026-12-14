#!/usr/bin/env bash
# Deterministic: each run is bound to one project, sessions are not reused, unrelated config untouched.
# Does NOT prove OS-level read isolation (a read-only sandbox can still read other paths).
. "$(dirname "$0")/../lib/harness.sh"
echo "project isolation (mock codex)"
make_mocks "$T/bin"; export PATH="$T/bin:$PATH"; unset OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE
export CODEX_HOME="$T/codexhome"; mkdir -p "$CODEX_HOME"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
H="$REPO/skills/openai-consult/bin/codex-consult"
new_repo "$T/projA"; new_repo "$T/projB"; echo "PROJECT-A-SECRET-MARKER" > "$T/projA/a.txt"; echo "PROJECT-B-ONLY" > "$T/projB/b.txt"
( cd "$T/projA" && git add . && git commit -qm a ); ( cd "$T/projB" && git add . && git commit -qm b )
echo "question A" > "$T/pa.txt"; echo "question B" > "$T/pb.txt"
export MOCK_ARGS_LOG="$T/argsA.log"; ( cd "$T/projA" && "$H" run --mode read --prompt-file "$T/pa.txt" > "$T/ra.txt" 2>&1 )
export MOCK_ARGS_LOG="$T/argsB.log"; ( cd "$T/projB" && "$H" run --mode read --prompt-file "$T/pb.txt" > "$T/rb.txt" 2>&1 )
check "A bound to project A" contains "$T/argsA.log" "PWD=$(cd "$T/projA" && pwd -P)"
check "B bound to project B" contains "$T/argsB.log" "PWD=$(cd "$T/projB" && pwd -P)"
check "B invocation has no A prompt" bash -c "! grep -q 'question A' '$T/argsB.log'"
check "no session reuse flags (resume/--last)" bash -c "! grep -Eq 'resume|--last|fork' '$T/argsA.log' '$T/argsB.log'"
check "every run is --ephemeral (no persisted session)" bash -c "grep -q -- --ephemeral '$T/argsA.log' && grep -q -- --ephemeral '$T/argsB.log'"
check "separate run dirs per project" bash -c "[ \"\$(sed -n 's/^run_dir=//p' '$T/ra.txt')\" != \"\$(sed -n 's/^run_dir=//p' '$T/rb.txt')\" ]"
check "no shared knowledge store written in HOME-style dirs" bash -c "[ -z \"\$(find '$CODEX_HOME' -type f 2>/dev/null)\" ]"
check "project A repo unchanged" contains "$T/ra.txt" "repo_integrity=unchanged"
check "project B repo unchanged" contains "$T/rb.txt" "repo_integrity=unchanged"

# installer preserves unrelated config
SK="$T/skills"; mkdir -p "$SK/keep" "$T/commands"; echo A > "$SK/keep/SKILL.md"; echo '{"x":1}' > "$T/settings.json"; echo C > "$T/commands/mine.md"
sum() { find "$T" -path "$SK/openai-consult" -prune -o \( -path "$SK/keep/*" -o -name settings.json -o -path "$T/commands/*" \) -type f -exec shasum {} + | sort; }
b="$(sum)"; "$REPO/scripts/install.sh" --dest "$SK" >/dev/null 2>&1; "$REPO/scripts/uninstall.sh" --dest "$SK" >/dev/null 2>&1
check "unrelated skills/settings/commands byte-identical after install+uninstall" test "$b" = "$(sum)"
check "installed helper has no project-specific state" bash -c "! grep -rq 'projA\|projB' '$REPO/skills'"
finish
