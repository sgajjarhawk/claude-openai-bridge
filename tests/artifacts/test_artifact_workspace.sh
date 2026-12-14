#!/usr/bin/env bash
# Deterministic: artifact-mode workspaces (mock codex). 
. "$(dirname "$0")/../lib/harness.sh"
echo "artifact workspaces (mock codex)"
make_mocks "$T/bin"; export PATH="$T/bin:$PATH"; unset OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE
export CODEX_HOME="$T/codexhome"; mkdir -p "$CODEX_HOME"; export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
H="$REPO/skills/openai-consult/bin/codex-consult"
new_repo "$T/proj"; echo "Make a prototype" > "$T/prompt.txt"; echo "public notes" > "$T/ev1.md"; echo "more" > "$T/ev2.md"
export MOCK_ARGS_LOG="$T/args.log" MOCK_MODE=writefile
before="$(cd "$T/proj" && git status --porcelain; git rev-parse HEAD)"

run_art() { ( cd "$T/proj" && "$H" run --mode artifact --prompt-file "$T/prompt.txt" "$@" ); }
run_art --evidence "$T/ev1.md" --evidence "$T/ev2.md" > "$T/a1.txt" 2>&1; check "artifact run ok" test $? -eq 0
run_art --evidence "$T/ev1.md" > "$T/a2.txt" 2>&1
W1="$(sed -n 's/^workspace=//p' "$T/a1.txt")"; W2="$(sed -n 's/^workspace=//p' "$T/a2.txt")"
check "workspace outside project" bash -c "case '$W1' in '$T/proj'/*) exit 1;; esac"
check "workspaces are unique" test "$W1" != "$W2"
check "concurrent workspaces separated (evidence)" test -f "$W1/evidence/ev2.md" -a ! -e "$W2/evidence/ev2.md"
check_perm "workspace is 700" bash -c "[ \"\$(stat -c %a '$W1' 2>/dev/null || stat -f %Lp '$W1')\" = 700 ]"
check_perm "evidence file is 600" bash -c "[ \"\$(stat -c %a '$W1/evidence/ev1.md' 2>/dev/null || stat -f %Lp '$W1/evidence/ev1.md')\" = 600 ]"
check_perm "logs are 600" bash -c "[ \"\$(stat -c %a '$(dirname "$W1")/logs/stderr.log' 2>/dev/null || stat -f %Lp '$(dirname "$W1")/logs/stderr.log')\" = 600 ]"
check "workspace-write sandbox" contains "$T/args.log" "workspace-write"
check "skip-git-repo-check for temp workspace" contains "$T/args.log" "--skip-git-repo-check"
WANT="$W2"; [ "$IS_WIN" = 1 ] && command -v cygpath >/dev/null 2>&1 && WANT="$(cygpath -m "$W2")"   # on Windows -C is passed as a native path
check "-C points at temp workspace" bash -c "grep -x -A1 -- -C '$T/args.log' | grep -qxF '$WANT'"
check "artifact produced outside repo" test -f "$W1/proto.html"
check "artifact validated and listed" contains "$T/a1.txt" "artifact=$W1/proto.html"
check "project repo untouched" bash -c "[ \"\$(cd '$T/proj' && git status --porcelain; git rev-parse HEAD)\" = '$before' ]"
check "integrity reported" contains "$T/a1.txt" "repo_integrity=unchanged"

# evidence safety
echo "x" > "$T/.env"; echo "k" > "$T/id_rsa"; printf -- '-----BEGIN RSA PRIVATE KEY-----\n' > "$T/leak.txt"; printf 'tok=AKIAABCDEFGHIJKLMNOP\n' > "$T/leak2.txt"
for f in .env id_rsa leak.txt leak2.txt; do check "evidence refused: $f" bash -c "cd '$T/proj'; ! '$H' run --mode artifact --prompt-file '$T/prompt.txt' --evidence '$T/$f'"; done
ln -s "$T/ev1.md" "$T/link.md"; check_posix "symlink evidence refused" bash -c "cd '$T/proj'; ! '$H' run --mode artifact --prompt-file '$T/prompt.txt' --evidence '$T/link.md'"
check_posix "refused evidence leaves no temp dir" bash -c "[ \$(ls '$T/tmp' | wc -l) -eq 2 ]"
check "project tmpdir inside project refused" bash -c "cd '$T/proj'; ! TMPDIR='$T/proj' '$H' run --mode artifact --prompt-file '$T/prompt.txt'"

# repo mutation by consultant is detected
export MOCK_MODE=modifyrepo
( cd "$T/proj" && "$H" run --mode read --prompt-file "$T/prompt.txt" > "$T/m.txt" 2>&1 ); check "repo modification -> nonzero exit" test $? -eq 4
check "repo modification reported" contains "$T/m.txt" "repo_integrity=CHANGED"
finish
