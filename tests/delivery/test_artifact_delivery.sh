#!/usr/bin/env bash
# Deterministic: controlled in-project artifact delivery (`codex-consult deliver`). No Codex, no network.
. "$(dirname "$0")/../lib/harness.sh"
# shellcheck disable=SC2016  # hook bodies are deliberately single-quoted and evaluated later
echo "controlled artifact delivery"
H="$REPO/skills/openai-consult/bin/codex-consult"
export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"; unset CODEX_CONSULT_SOURCE_ONLY
N=0
# mkrun: a synthetic artifact-mode run dir; W = its isolated workspace (evidence/logs/prompt exist and must never be delivered)
mkrun() { N=$((N+1)); R="$T/tmp/openai-consult.t$N"; W="$R/workspace"; mkdir -p "$W/evidence" "$R/logs"
  : > "$R/.openai-consult-marker"; echo "PROMPT-TEXT" > "$R/prompt.txt"; echo "answer" > "$R/last-message.txt"; echo "LOG" > "$R/logs/stdout.log"; echo "EVIDENCE" > "$W/evidence/ev.md"; }
# fresh: a synthetic git repo with committed docs/architecture.md, a.txt, staged.txt
fresh() { P="$T/proj$N"; new_repo "$P"; ( cd "$P" && mkdir -p docs && echo "old arch" > docs/architecture.md && echo a > a.txt && echo s > staged.txt && git add . && git commit -qm base ); }
dv() { ( cd "$P" && "$H" deliver --from "$R" --cwd "$P" "$@" ) > "$T/out.txt" 2>&1; RC=$?; }
snap() { ( cd "$P" && git rev-parse HEAD && git symbolic-ref HEAD && { git status --porcelain=v1 -uall | grep -v -e "$1"; true; } && git diff -- . ":(exclude)$1" && git diff --cached -- . ":(exclude)$1" && git stash list && git tag && git branch -a && git remote ); }
gitclean() { [ -z "$(cd "$P" && git status --porcelain=v1 -uall)" ]; }
out_has() { grep -q -- "$1" "$T/out.txt"; }
hooked() { # hooked 'hook function definitions' deliver-args... : run deliver with test seams overridden
  local defs="$1"; shift
  # shellcheck disable=SC1090
  ( cd "$P" || exit 1; export CODEX_CONSULT_SOURCE_ONLY=1; . "$H"; unset CODEX_CONSULT_SOURCE_ONLY; eval "$defs"; deliver --from "$R" --cwd "$P" "$@" ) > "$T/out.txt" 2>&1; RC=$?; }

# ---------- 1. new file: dry run, then real delivery
mkrun; fresh; echo "# Doc" > "$W/arch2.md"; B="$(snap docs/new)"
dv --file arch2.md=docs/new.md --dry-run
check "dry run reports plan and modifies nothing" bash -c "grep -q '^plan=create docs/new.md' '$T/out.txt' && grep -q PLAN_OK '$T/out.txt' && [ ! -e '$P/docs/new.md' ]"
dv --file arch2.md=docs/new.md
check "new file: exit 0" test $RC -eq 0
check "new file: content delivered" test "$(cat "$P/docs/new.md")" = "# Doc"
check "new file: reported as created" out_has '^created=docs/new.md'
check "new file: visible to git as untracked" bash -c "cd '$P' && git status --porcelain=v1 -uall | grep -q '^?? docs/new.md'"
check "new file: nothing staged by the helper" bash -c "cd '$P' && [ -z \"\$(git diff --cached)\" ]"
check_perm "new file: mode 644" bash -c "[ \"\$(stat -c %a '$P/docs/new.md' 2>/dev/null || stat -f %Lp '$P/docs/new.md')\" = 644 ]"
check "new file: unrelated state preserved" test "$(snap docs/new)" = "$B"
check "new file: no stray temp files" bash -c "[ -z \"\$(find '$P' -name '.codex-consult.*' -not -path '*/.git/*')\" ]"
check "integrity is not reported as unchanged" bash -c "! grep -q 'repo_integrity=unchanged' '$T/out.txt' && grep -q 'repo_integrity=only authorized' '$T/out.txt'"
check "review hint for VS Code" out_has 'Source Control'

# ---------- 2. multi-file artifact, structure preserved, new directories
mkrun; fresh; mkdir -p "$W/site/js"; echo "<html></html>" > "$W/site/index.html"; echo "x()" > "$W/site/js/app.js"; echo "r" > "$W/readme.md"
dv --to prototypes --file site/index.html --file site/js/app.js
check "multi-file: exit 0" test $RC -eq 0
check "multi-file: structure preserved" bash -c "[ -f '$P/prototypes/site/index.html' ] && [ -f '$P/prototypes/site/js/app.js' ]"
check "multi-file: unlisted workspace files not delivered" bash -c "[ ! -e '$P/prototypes/readme.md' ] && [ ! -e '$P/readme.md' ]"
check "multi-file: both reported" bash -c "grep -q '^created=prototypes/site/index.html' '$T/out.txt' && grep -q '^created=prototypes/site/js/app.js' '$T/out.txt'"

# ---------- 3. nothing is delivered by default; internal/evidence/log/prompt files never delivered
mkrun; fresh; echo ok > "$W/ok.md"; echo "x" > "$W/prompt.txt"
dv; check "no --file: refused" test $RC -eq 2
for f in evidence/ev.md prompt.txt last-message.txt .openai-consult-marker; do
  dv --file "$f=docs/leak.md"; check "internal file refused: $f" test $RC -eq 2
done
dv --file "../prompt.txt=docs/leak.md"; check "prompt via traversal refused" test $RC -eq 2
dv --file "../logs/stdout.log=docs/leak.md"; check "logs via traversal refused" test $RC -eq 2
check "no leak file created" bash -c "[ ! -e '$P/docs/leak.md' ]"
dv --file nosuch.md=docs/x.md; check "missing artifact refused" test $RC -eq 2
dv --file ok.md; check "no destination refused" test $RC -eq 2
rm -rf "$T/notarun"; mkdir "$T/notarun"
( cd "$P" && "$H" deliver --from "$T/notarun" --cwd "$P" --file ok.md=docs/x.md ) >/dev/null 2>&1; check "non-run directory refused" test $? -eq 2
rm "$R/.openai-consult-marker"; dv --file ok.md=docs/x.md; check "run dir without marker refused" test $RC -eq 2

# ---------- 4. secret screening (all-or-nothing: a good file in the same plan is not delivered either)
mkrun; fresh; echo ok > "$W/good.md"; printf 'tok=AKIA%s\n' ABCDEFGHIJKLMNOP > "$W/leak.md"   # assembled at runtime so no credential-shaped literal is stored; echo k > "$W/.env"; echo k > "$W/id_rsa"
dv --file good.md=docs/good.md --file leak.md=docs/leak.md; check "credential content refused" test $RC -eq 2
check "secret failure delivers nothing" bash -c "[ ! -e '$P/docs/good.md' ] && [ ! -e '$P/docs/leak.md' ]"
dv --file .env=docs/env.md; check "secret filename (source) refused" test $RC -eq 2
dv --file good.md=docs/id_rsa; check "secret filename (destination) refused" test $RC -eq 2

# ---------- 5. overwrite authorization
mkrun; fresh; echo "new arch" > "$W/arch.md"
dv --file arch.md=docs/architecture.md
check "unauthorized overwrite: exit 3 NEEDS_APPROVAL" bash -c "[ $RC -eq 3 ] && grep -q NEEDS_APPROVAL '$T/out.txt' && grep -q '^conflict=docs/architecture.md' '$T/out.txt'"
check "unauthorized overwrite: file untouched" test "$(cat "$P/docs/architecture.md")" = "old arch"
dv --file arch.md=docs/architecture.md --update docs/other.md; check "update for a path not in the plan refused (typo guard)" test $RC -eq 2
B="$(snap docs/architecture.md)"
dv --file arch.md=docs/architecture.md --update docs/architecture.md
check "authorized update: exit 0" test $RC -eq 0
check "authorized update: content replaced" test "$(cat "$P/docs/architecture.md")" = "new arch"
check "authorized update: reported as updated" out_has '^updated=docs/architecture.md'
check "authorized update: shows as unstaged modification in git" bash -c "cd '$P' && git status --porcelain=v1 | grep -q '^ M docs/architecture.md' && [ -z \"\$(git diff --cached)\" ]"
BK="$(sed -n 's/^backup_dir=\([^ ]*\) .*/\1/p' "$T/out.txt")"
check "authorized update: original backed up" test "$(cat "$BK/0")" = "old arch"
check "authorized update: unrelated state preserved" test "$(snap docs/architecture.md)" = "$B"
mkrun; fresh; echo "old arch" > "$W/same.md"; dv --file same.md=docs/architecture.md
check "identical content is skipped without needing --update" bash -c "[ $RC -eq 0 ] && grep -q '^skipped=docs/architecture.md' '$T/out.txt'" && gitclean

# ---------- 6. uncommitted destination conflicts
mkrun; fresh; echo "new arch" > "$W/arch.md"; echo "MY UNSAVED EDITS" > "$P/docs/architecture.md"
dv --file arch.md=docs/architecture.md --update docs/architecture.md
check "unstaged edits: conflict even with --update" bash -c "[ $RC -eq 3 ] && grep -q 'uncommitted' '$T/out.txt'"
check "unstaged edits: file untouched" test "$(cat "$P/docs/architecture.md")" = "MY UNSAVED EDITS"
dv --file arch.md=docs/architecture.md --update docs/architecture.md --accept-dirty docs/architecture.md
BK="$(sed -n 's/^backup_dir=\([^ ]*\) .*/\1/p' "$T/out.txt")"
check "explicit --accept-dirty overwrites" bash -c "[ $RC -eq 0 ] && [ \"\$(cat '$P/docs/architecture.md')\" = 'new arch' ]"
check "uncommitted edits preserved in backup" test "$(cat "$BK/0")" = "MY UNSAVED EDITS"
mkrun; fresh; echo "new arch" > "$W/arch.md"; echo "staged edit" > "$P/docs/architecture.md"; ( cd "$P" && git add docs/architecture.md )
dv --file arch.md=docs/architecture.md --update docs/architecture.md; check "staged edits: conflict" test $RC -eq 3
mkrun; fresh; echo "new" > "$W/n.md"; echo "untracked" > "$P/docs/untracked.md"
dv --file n.md=docs/untracked.md --update docs/untracked.md; check "existing untracked file: conflict" test $RC -eq 3
check "existing untracked file untouched" test "$(cat "$P/docs/untracked.md")" = "untracked"
mkrun; fresh; echo "new" > "$W/n.md"; echo "docs/ign.md" >> "$P/.gitignore"; echo "ignored-local" > "$P/docs/ign.md"
dv --file n.md=docs/ign.md --update docs/ign.md; check "existing ignored file: conflict" test $RC -eq 3

# ---------- 7. unrelated staged / unstaged / untracked changes are preserved
mkrun; fresh; echo "doc" > "$W/d.md"
( cd "$P" && echo "unstaged" >> a.txt && echo "staged" >> staged.txt && git add staged.txt && echo "more unstaged" >> staged.txt && echo u > untracked-other.txt )
B="$(snap docs/d.md)"; BIDX="$(cd "$P" && git ls-files -s | cksum)"
dv --file d.md=docs/d.md
check "unrelated changes: delivery ok" test $RC -eq 0
check "unrelated staged/unstaged/untracked preserved exactly" test "$(snap docs/d.md)" = "$B"
check "index untouched" test "$(cd "$P" && git ls-files -s | cksum)" = "$BIDX"
check "preservation reported" out_has 'unrelated_state=preserved'

# ---------- 8. repository and branch preservation
mkrun; fresh; echo "doc" > "$W/d.md"; ( cd "$P" && git checkout -q -b feature/x )
B="$(snap docs/d.md)"; dv --file d.md=docs/d.md
check "branch preserved" test "$(cd "$P" && git symbolic-ref --short HEAD)" = "feature/x"
check "no commits/branches/stashes/tags/remotes created" test "$(snap docs/d.md)" = "$B"
check "no extra commits created by delivery" test "$(cd "$P" && git rev-list --count --all)" = 2

# ---------- 9. destination changes between validation and delivery
mkrun; fresh; echo "new arch" > "$W/arch.md"; echo b > "$W/b.md"
hooked 'after_plan_hook() { echo "changed behind your back" > docs/architecture.md; }' --file b.md=docs/b.md --file arch.md=docs/architecture.md --update docs/architecture.md
check "changed existing destination: exit 3" bash -c "[ $RC -eq 3 ] && grep -q 'changed between validation and delivery' '$T/out.txt'"
check "changed destination: nothing written (all-or-nothing)" bash -c "[ ! -e '$P/docs/b.md' ] && [ \"\$(cat '$P/docs/architecture.md')\" = 'changed behind your back' ]"
mkrun; fresh; echo b > "$W/b.md"
hooked 'after_plan_hook() { echo "someone else" > docs/b.md; }' --file b.md=docs/b.md
check "destination appeared after validation: exit 3, file untouched" bash -c "[ $RC -eq 3 ] && [ \"\$(cat '$P/docs/b.md')\" = 'someone else' ]"
mkrun; fresh; echo b > "$W/b.md"
hooked 'after_plan_hook() { echo "x" >> a.txt; ( git add a.txt ) ; }' --file b.md=docs/b.md
check "unrelated change during delivery window does not block or get lost" bash -c "[ $RC -eq 0 ] && cd '$P' && git diff --cached --name-only | grep -q '^a.txt$'"
mkrun; fresh; echo "new arch" > "$W/arch.md"
dv --file arch.md=docs/architecture.md --update docs/architecture.md --dry-run; PID="$(sed -n 's/^plan_id=//p' "$T/out.txt")"
echo "edited meanwhile" > "$P/docs/architecture.md"
dv --file arch.md=docs/architecture.md --update docs/architecture.md --accept-dirty docs/architecture.md --expect-plan "$PID"
check "--expect-plan detects a destination changed since review" bash -c "[ $RC -eq 3 ] && grep -q 'changed since this plan' '$T/out.txt' && [ \"\$(cat '$P/docs/architecture.md')\" = 'edited meanwhile' ]"

# ---------- 10. path traversal and unsafe path forms
mkrun; fresh; echo ok > "$W/ok.md"
for d in '../x.md' '/tmp/x.md' 'docs/../../x.md' 'docs\x.md' 'C:/x.md' 'docs//x.md' './x.md' 'docs/./x.md' 'docs/x.md/' '..' 'docs/x.' 'docs/x '; do
  dv --file "ok.md=$d"; check "unsafe destination refused: $d" test $RC -eq 2
done
dv --to .. --file ok.md; check "--to .. refused" test $RC -eq 2
dv --to /tmp --file ok.md; check "--to absolute refused" test $RC -eq 2
check "nothing escaped the project" bash -c "[ ! -e '$T/x.md' ] && [ ! -e '/tmp/x.md' ] && [ ! -e '$P/x.md' ]"

# ---------- 11. protected Git metadata and sensitive project configuration
for d in .git/hooks/pre-commit .git/config .GIT/config docs/.git/x .gitignore .gitattributes .gitmodules .github/workflows/ci.yml .claude/settings.json .codex/config.toml .vscode/tasks.json .env .env.local .ssh/id key.pem; do
  dv --file "ok.md=$d"; check "protected destination refused: $d" test $RC -eq 2
done
check "git metadata untouched" bash -c "cd '$P' && git fsck --no-progress >/dev/null 2>&1 && [ ! -e .git/hooks/pre-commit ]"
mkdir -p "$P/vendor" && ( cd "$P/vendor" && git init -q ); dv --file ok.md=vendor/x.md; check "nested repository refused" test $RC -eq 2
dv --file ok.md=a.txt/x.md; check "file where a directory is needed refused" test $RC -eq 2

# ---------- 12. symlinks (POSIX; Windows junction handling is verified only by the path-resolution check, see docs)
if [ "$IS_WIN" = 0 ]; then
  mkrun; fresh; echo ok > "$W/ok.md"; mkdir -p "$T/outside"; echo precious > "$T/outside/target.txt"
  ln -s "$T/outside" "$P/linkdir"; dv --file ok.md=linkdir/x.md
  check "symlinked destination directory refused" bash -c "[ $RC -eq 2 ] && [ ! -e '$T/outside/x.md' ]"
  ln -s "$T/outside/target.txt" "$P/docs/lnk.md"; dv --file ok.md=docs/lnk.md --update docs/lnk.md --accept-dirty docs/lnk.md
  check "symlinked destination file refused, target intact" bash -c "[ $RC -eq 2 ] && [ \"\$(cat '$T/outside/target.txt')\" = precious ]"
  ln -s "$T/outside/target.txt" "$W/srclink.md"; dv --file srclink.md=docs/s.md
  check "symlinked artifact source refused" bash -c "[ $RC -eq 2 ] && [ ! -e '$P/docs/s.md' ]"
  mkdir -p "$W/sub"; ln -s "$T/outside" "$W/sub/d"; dv --file sub/d/target.txt=docs/s2.md
  check "artifact reached through symlinked directory refused" bash -c "[ $RC -eq 2 ] && [ ! -e '$P/docs/s2.md' ]"
  mkfifo "$W/fifo" 2>/dev/null && { dv --file fifo=docs/f.md; check "special file artifact refused" test $RC -eq 2; }
  mkdir -p "$P/real"; ln -s "$P/real" "$P/inproj"; dv --file ok.md=inproj/x.md
  check "symlink even inside the project refused" bash -c "[ $RC -eq 2 ] && [ ! -e '$P/real/x.md' ]"
else echo "  skip (windows) symlink delivery tests"; fi

# ---------- 13. rollback on failure (never uses git)
mkrun; fresh; echo "new arch" > "$W/arch.md"; echo n1 > "$W/n1.md"; echo n2 > "$W/n2.md"
B="$(snap newdir)"
hooked 'after_item_hook() { [ "$1" = 2 ] && return 1; return 0; }' --file n1.md=newdir/n1.md --file arch.md=docs/architecture.md --file n2.md=newdir/sub/n2.md --update docs/architecture.md
check "failure: exit 6 with rollback=complete" bash -c "[ $RC -eq 6 ] && grep -q 'rollback=complete' '$T/out.txt' && grep -q 'RESULT: FAILED' '$T/out.txt'"
check "rollback: created files and directories removed" bash -c "[ ! -e '$P/newdir' ]"
check "rollback: updated file restored byte-for-byte" bash -c "[ \"\$(cat '$P/docs/architecture.md')\" = 'old arch' ]"
check "rollback: working tree clean again" gitclean
check "rollback: repository state identical" test "$(snap newdir)" = "$B"
check "rollback: no temp files left" bash -c "[ -z \"\$(find '$P' -name '.codex-consult.*' -not -path '*/.git/*')\" ]"
mkrun; fresh; echo "new arch" > "$W/arch.md"; echo "MY EDITS" > "$P/docs/architecture.md"; echo n1 > "$W/n1.md"
hooked 'after_item_hook() { [ "$1" = 1 ] && return 1; return 0; }' --file n1.md=d2/n1.md --file arch.md=docs/architecture.md --update docs/architecture.md --accept-dirty docs/architecture.md
check "rollback restores accepted-dirty edits exactly" bash -c "[ $RC -eq 6 ] && [ \"\$(cat '$P/docs/architecture.md')\" = 'MY EDITS' ] && [ ! -e '$P/d2' ]"
if [ "$IS_WIN" = 0 ] && [ "$(id -u)" != 0 ]; then
  mkrun; fresh; echo a > "$W/a.md"; echo b > "$W/b.md"; chmod 555 "$P/docs"
  dv --file a.md=newd/a.md --file b.md=docs/b.md
  check "real write failure: rolled back" bash -c "[ $RC -eq 6 ] && grep -q 'rollback=complete' '$T/out.txt' && [ ! -e '$P/newd' ]"
  chmod 755 "$P/docs"
else echo "  skip (windows/root) read-only directory failure test"; fi
mkrun; fresh; echo z > "$W/z.md"
hooked 'after_item_hook() { echo "concurrent" >> "$P/a.txt"; return 0; }' --file z.md=docs/z.md
check "unauthorized change detected, delivery rolled back, unrelated edit left alone" bash -c "[ $RC -eq 6 ] && grep -q 'CHANGED-UNAUTHORIZED' '$T/out.txt' && [ ! -e '$P/docs/z.md' ] && grep -q concurrent '$P/a.txt'"

# ---------- 14. not a git repository
mkrun; P="$T/plain$N"; mkdir -p "$P"; echo "existing" > "$P/x.md"; echo new > "$W/n.md"
dv --file n.md=out/new.md; check "non-git: new file delivered, integrity not claimed" bash -c "[ $RC -eq 0 ] && grep -q 'not verified' '$T/out.txt' && [ -f '$P/out/new.md' ]"
dv --file n.md=x.md --update x.md; check "non-git: existing file needs --accept-dirty" test $RC -eq 3
dv --file n.md=x.md --update x.md --accept-dirty x.md; check "non-git: explicit approval overwrites" bash -c "[ $RC -eq 0 ] && [ \"\$(cat '$P/x.md')\" = new ]"

# ---------- 15. HTML warning, and end-to-end with the mock Codex (isolated run, then delivery)
mkrun; fresh; printf '<html><script src="https://cdn.example.invalid/x.js"></script></html>' > "$W/p.html"; dv --file p.html=prototypes/p.html
check "external-resource warning surfaced" bash -c "[ $RC -eq 0 ] && grep -q 'artifact_warning=p.html' '$T/out.txt'"
make_mocks "$T/bin"; export PATH="$T/bin:$PATH"; unset OPENAI_API_KEY CODEX_API_KEY OPENAI_BASE_URL OPENAI_API_BASE
export CODEX_HOME="$T/codexhome"; mkdir -p "$CODEX_HOME"; export MOCK_MODE=writefile
new_repo "$T/e2e"; echo "Make a prototype" > "$T/prompt.txt"; B="$(cd "$T/e2e" && git status --porcelain; git rev-parse HEAD)"
( cd "$T/e2e" && "$H" run --mode artifact --prompt-file "$T/prompt.txt" ) > "$T/e2e.txt" 2>&1
check "isolated run still leaves the project untouched" bash -c "grep -q 'repo_integrity=unchanged' '$T/e2e.txt' && [ \"\$(cd '$T/e2e' && git status --porcelain; git rev-parse HEAD)\" = '$B' ]"
RUN="$(sed -n 's/^run_dir=//p' "$T/e2e.txt")"
( cd "$T/e2e" && "$H" deliver --from "$RUN" --cwd "$T/e2e" --file proto.html=prototypes/proto.html ) > "$T/e2e2.txt" 2>&1
check "run then deliver: file lands in the working repo" bash -c "grep -q '^created=prototypes/proto.html' '$T/e2e2.txt' && [ -f '$T/e2e/prototypes/proto.html' ]"
check "run then deliver: Git sees only the delivered file" bash -c "[ \"\$(cd '$T/e2e' && git status --porcelain=v1 -uall)\" = '?? prototypes/proto.html' ]"
check "internal run files stay in the run dir" bash -c "[ ! -e '$T/e2e/prompt.txt' ] && [ ! -e '$T/e2e/last-message.txt' ] && [ -f '$RUN/prompt.txt' ]"
check "cleanup removes the run dir including backups" bash -c "'$H' cleanup '$RUN' && [ ! -e '$RUN' ]"
finish
