# Architecture

```
You → Claude Code session → skill openai-consult (SKILL.md) → bin/codex-consult → codex exec → OpenAI
                         ←  Claude's independent evaluation  ←  last-message.txt
```

## Components
| Component | Responsibility | Enforcement |
|---|---|---|
| `SKILL.md` | Recognize requests, ask for consent/sanitization, build the prompt, evaluate output, separate facts from claims | **Model instructions** (not guaranteed) |
| `bin/codex-consult` | Preflight, argument construction, timeout, temp dirs, evidence screening, integrity check, cleanup | **Executable code** (tested) |
| `bin/codex-consult deliver` | Validates a delivery plan and copies only the named, screened artifact files from the isolated workspace into the project, all-or-nothing, with backup and rollback; never touches Git state | **Executable code** (tested) |
| `codex exec` | Runs the consultation inside Codex's sandbox | Codex CLI / OS sandbox |
| `scripts/*` | Install, upgrade, verify, uninstall with manifest + hashes | Executable code (tested) |

Why a helper in addition to the skill? macOS has no `timeout`, process-group termination, secret screening and fail-closed auth checks can't be done reliably by prose instructions. The helper is the smallest piece that makes them deterministic.

## Workflows
**Consultation (`--mode read`)**: preflight → fresh `codex exec --ephemeral --sandbox read-only -C <project> -c approval_policy="never" -c model_reasoning_effort=<e> -o last-message.txt -- "<prompt>" </dev/null` in its own process group, stdout/stderr to separate 0600 logs, 600 s cap → compare git HEAD/status before and after → Claude reads `last-message.txt`.

**Artifact (`--mode artifact`)**: same, but `-C` is a fresh `mktemp -d` (0700) outside the project, `--sandbox workspace-write --skip-git-repo-check`, and only explicitly named, screened `--evidence` files are copied in. Outputs are listed and basic-validated (HTML standalone check).

**Controlled delivery (`deliver`)**: runs after an artifact-mode consultation has finished (Codex is not running and is never invoked). Steps: (1) validate the whole plan read-only: run dir and marker, every artifact (relative path, regular file, no symlink, size cap, not evidence/logs/prompt, secret-screened), every destination (relative, no traversal, not protected, no symlink/junction or nested repository in its path, resolves inside the project), overwrite authorization (`--update`) and uncommitted-work conflicts (`--accept-dirty`); (2) print the plan and a `plan_id`; (3) re-validate immediately before the first write so a destination changed in the meantime is caught; (4) snapshot branch, HEAD, index and every dirty path with its content hash; (5) write each file through a temp file in the destination directory and an atomic rename, backing up anything it replaces in the private run dir and logging every created file and directory; (6) verify that only the authorized destinations changed, comparing against the snapshot. Any failure rolls back exactly what this delivery did (restore backups, remove created files and empty directories) without using `git reset`, `checkout` or `stash`. The helper only reads Git; it never stages, commits, branches or switches.

## Trust boundaries
1. User → Claude: trusted instructions. 2. Repo content, OpenAI output: **untrusted data**. 3. Claude → OpenAI: network boundary; consent required. 4. Codex sandbox → filesystem: write restricted; reads not isolated. 5. Isolated workspace → project: crossed only by `deliver`, for named files, after validation; generated content stays untrusted and is never executed.

## Project isolation
Each run is a new ephemeral Codex session bound to one working directory; nothing is stored between runs, and the project holds no state from this tool. Temp run dirs are per-run and unique, so concurrent consultations don't share workspaces.

## Decisions
- Skill + helper instead of MCP/agent/service: no always-on process, nothing to configure per project.
- Codex writes only in the isolated workspace; a separate deterministic step, not the model, writes into the project. This keeps the "Codex cannot modify your repo" guarantee while removing manual copying.
- Fail closed on auth/billing ambiguity; never auto-fix configuration.
- No silent retry after failure; user decides.
- Manifest with SHA-256 per file for upgrade/uninstall safety.
- `perl` (preinstalled on macOS/Linux) provides portable process-group timeouts.

## Test seams
`after_plan_hook` and `after_item_hook` in `bin/codex-consult` are no-ops used only by tests (after sourcing the script with `CODEX_CONSULT_SOURCE_ONLY=1`) to simulate a destination changing mid-delivery and a failure mid-delivery. They are not reachable from the command line.

## Platform layer (cross-platform notes)
One codebase; platform differences are confined to a few functions in `bin/codex-consult` and `scripts/common.sh`:
| Concern | macOS / Linux / WSL | Windows (Git Bash) |
|---|---|---|
| Detection | `uname`, `/proc/version` (WSL) | `MINGW*/MSYS*/CYGWIN*` |
| Timeout | perl: own process group, TERM then KILL | bash watchdog + `taskkill //PID <winpid> //T //F` on our child only |
| Paths given to Codex | as-is | `cygpath -m` for `-C` and `--output-last-message` |
| Launcher guard | WSL: reject `/mnt/*` binaries | reject `.cmd`/`.bat` shims |
| Permissions | 0700/0600 enforced | not enforced (relies on per-user profile temp dir ACLs) |
| Line endings | n/a | `.gitattributes` forces LF |
`CODEX_CONSULT_FORCE_PLATFORM` exists for tests only. Windows logic is unit-tested with stubs on every OS, and the Windows CI job runs a real `taskkill` timeout test (the helper kills the child's MSYS descendants and Windows tree). Real Claude Code + Codex sessions on Windows have not been run.
