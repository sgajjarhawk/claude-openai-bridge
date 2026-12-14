# Troubleshooting

Run `./scripts/verify.sh` first.

| Symptom | Fix |
|---|---|
| Skill not found / `/openai-consult` unknown | Start a **new** Claude Code session. Check `ls ${CLAUDE_CONFIG_DIR:-~/.claude}/skills/openai-consult`. |
| Natural phrasing not recognized | Use `/openai-consult <request>`. |
| `not logged in with ChatGPT` | `codex login` (ChatGPT sign-in). |
| `authenticated with an API key` | `codex logout`, then `codex login` with ChatGPT. The bridge won't use API billing. |
| `unsafe billing override: <VAR>` | Unset that env var (e.g. `unset OPENAI_API_KEY`) or remove the config line named in the message, then retry. |
| Usage/rate limit hint | Wait for your plan's reset. The bridge never switches billing or buys credits. |
| `TIMEOUT` | Process group was terminated; nothing retried. Inspect `stderr_log`, reduce scope or raise `--timeout`, then ask Claude to retry. |
| `codex exec lacks required flag` | Upgrade Codex CLI. |
| Install says "not installed by this project" | A different `openai-consult` exists; rename/move it and re-run. |
| Install says "modified locally" | Your edits are preserved; copy them aside, uninstall, reinstall. |
| `repo_integrity=CHANGED` | Consultant modified files despite the sandbox: check `git status`/`git diff`; don't revert without deciding. |
| Sandbox permission errors in artifact mode | Expected outside the workspace; write only in the temp workspace. Do not use `danger-full-access`. |
| HTML artifact warning (external resources) | The prototype isn't standalone; ask for inline CSS/JS. |
| `RESULT: NEEDS_APPROVAL` after a delivery | A conflict needs your decision: the file already exists, it has uncommitted changes, or the destination changed. Nothing was modified. Read the `conflict=` lines, then tell Claude to proceed (overwrite / overwrite and keep a backup) or to deliver elsewhere. |
| `RESULT: REFUSED` after a delivery | The plan was unsafe or invalid (traversal, protected path such as `.git`/`.github`, symlink, secret-looking name or content, missing file). Nothing was modified. Fix the request; options are never weakened automatically. |
| `RESULT: FAILED` with `rollback=complete` | A write failed (for example a read-only folder or full disk). Everything this delivery did was undone. Fix the cause and ask again. |
| `rollback=INCOMPLETE` / `rollback_manual=` | Rollback could not finish. Do the printed manual steps; originals are in the printed `backup_dir`. Do not delete the run dir until you have checked. |
| `repo_integrity=CHANGED-UNAUTHORIZED` after a delivery | Something other than the authorized files changed while delivering (another tool or editor). The delivery was rolled back; your other changes were left alone. Check `git status` and retry. |
| A `.codex-consult.XXXXXX` file in a destination folder | Leftover temp file from a crashed delivery (power loss, kill -9). Safe to delete after checking its content is not yours. |
| Delivered file is not where I expected | Destinations are relative to the folder Claude runs in; run Claude from the repository root. The output lists the exact paths. |
| Leftover temp folders | `codex-consult cleanup "$TMPDIR/openai-consult.XXXX"`. |
| Windows: `bad interpreter` / `\r: command not found` | CRLF checkout. Re-clone with LF (`git config core.autocrlf false`, or rely on `.gitattributes`). |
| Windows: `codex resolves to a .cmd/.bat shim` | Put the extensionless `codex` shim or `codex.exe` first on PATH; do not use the `.cmd` launcher. |
| Windows: commands not found | Run from Git Bash, not PowerShell/cmd. |
| WSL: `resolves to a Windows binary` | Install Claude Code / Codex inside WSL; remove `/mnt/c/...` entries from WSL PATH if they shadow them. |
| `perl not found` (macOS/Linux/WSL) | Install perl (standard on macOS and most distros). |
| Windows timeout didn't stop a stray process | Only the consultation's own process tree is killed; check Task Manager for leftover `codex`/`node` processes you started. |

