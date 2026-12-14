# Security and isolation

## Enforced by code (tested with mocks; see `tests/`)
- Preflight must pass or Codex is never called: `codex login status` = ChatGPT; no `OPENAI_API_KEY`, `CODEX_API_KEY`, `OPENAI_BASE_URL`, `OPENAI_API_BASE`, `AZURE_OPENAI_API_KEY`, org vars; no `preferred_auth_method=apikey`, non-default `model_provider`, `openai_base_url` in Codex config. Values are never printed. The helper never reads `auth.json`.
- `codex exec --ephemeral`, fresh session each time, `approval_policy="never"`, `--sandbox read-only` (consult) or `workspace-write` in a temp dir (artifact), prompt as argv after `--`, stdin `/dev/null`, separate 0600 logs.
- Timeout (default 600 s) kills the consultation's process group (TERM, then KILL); other processes are untouched.
- Temp dirs `0700`, files `0600`, unique per run, refused if inside the project.
- Evidence files: regular files only, no symlinks, size cap 1 MiB, refused if the name looks secret (`.env`, keys, credentials…) or content matches common key/token patterns (a heuristic, not a DLP).
- Git HEAD/status compared before and after; any change → exit 4 and a `CHANGED` report.
- **Controlled delivery (`deliver`)**, tested with synthetic repositories: Codex never receives write access to the project; only files you name are copied, from the run's isolated workspace and never from `evidence/`, logs, the prompt or run metadata; every path is validated before any write (relative only, no traversal, no symlinks/junction-style redirection, no nested repositories, resolved inside the project); Git metadata and tool/CI configuration are protected; artifacts are secret-screened by name and content; existing files are replaced only with explicit `--update`, and files with uncommitted changes only with explicit `--accept-dirty` (a backup is kept); destinations are re-validated immediately before writing; writes use temp file plus atomic rename; failures roll back exactly what the delivery did without `git reset/checkout/stash`; branch, HEAD, index and unrelated dirty paths are verified unchanged afterwards (`CHANGED-UNAUTHORIZED` triggers rollback). Delivery never stages, commits, branches or switches, and never executes generated files.
- Installer: no sudo, no profile edits, no overwrite of foreign or user-modified files.

## Depends on model compliance (not guaranteed)
Asking consent before sending context, avoiding secrets in prompts, treating OpenAI output as untrusted, not executing suggested commands, independent verification, not modifying files without approval. A prompt-injected repo file could try to subvert these; review what Claude proposes.

## Limits you must know
- **Read-only ≠ read-isolated.** The Codex read-only sandbox blocks writes, but Codex can still read files beyond your project that your OS user can read. For sensitive work use artifact mode with a sanitized evidence package.
- **Project context is transmitted to OpenAI.** Both Claude Code and Codex may keep normal service-side and local histories (`~/.claude`, `~/.codex`); `--ephemeral` reduces Codex session files only. The helper's own logs/prompt (in `$TMPDIR/openai-consult.*`) persist until you run `codex-consult cleanup <run_dir>`.
- Descendants that deliberately create a new session/process group could survive a timeout kill.
- The helper cannot verify account billing semantics (plan limits, credits, org policies); it only checks local auth mode and overrides. Usage-limit errors are reported, never worked around.
- Secret screening is pattern-based and can miss things, for evidence and for delivered artifacts.
- **Delivery limits.** The check-then-write sequence is not atomic across processes: a process that changes a destination in the few milliseconds between the final re-validation and the rename can still win; the post-delivery verification and per-file backups bound the damage but cannot prevent it. Rollback is best-effort if the disk fails or another process interferes mid-rollback; in that case the helper prints `rollback=INCOMPLETE` and the exact `rollback_manual=` steps and keeps the backups. Files whose content you did not review are untrusted: they are never executed by the helper, but opening a generated HTML file in a browser or running a generated script is your decision. The "unrelated state preserved" check covers paths Git reports as modified or untracked; ignored files are not part of it. Destination checks use the project root you run from; run from the repository root.
- Authorization/terms for using ChatGPT sign-in with Codex automation are OpenAI's to define; review current terms yourself.

## Billing: what the helper can and cannot do
Can (code, tested): refuse to run unless `codex login status` reports ChatGPT auth; refuse if API-key/base-URL environment variables or Codex config overrides are present (names reported, values never printed). Verified locally: `codex login status` still prints "Logged in using ChatGPT" when `OPENAI_API_KEY`/`CODEX_API_KEY` are set, so the status alone is **not** proof of billing mode; the environment check is what closes that gap. Which credential wins when both exist is not stated in OpenAI's docs, hence fail-closed.

Cannot: see or control account-level behavior. Per OpenAI's [credits article](https://help.openai.com/en/articles/12642688-using-credits-for-flexible-usage-in-chatgpt-personal-plans) (retrieved 2026-12-13):
- Included plan usage is used first; "after you hit plan limits, usage draws from your credit balance". Codex is a supported feature, and these are not API credits.
- Where available, **automatic reload** (enabled in Settings > Usage in ChatGPT or Usage & Billing in the Codex app) buys credits automatically when the balance falls below a minimum you set, charged to the default payment method; an optional monthly maximum spend applies to automatic reloads only.
- Existing purchased credits "can be used automatically" once the allowance is exhausted. The article describes no setting that stops existing credits being used, and a saved "ask me before using credits" instruction adds no billing approval step. Purchased credits expire 12 months after purchase (some regions differ).
- Availability, spending limits and eligibility vary by account, region and plan.

For subscription-only usage you must: (1) disable automatic reload; (2) check your credit balance (Settings > Usage / Usage & Billing), since existing credits can still be consumed; (3) wait for your allowance to reset when it is exhausted instead of adding credits. The only way to rule out credit consumption entirely is a zero credit balance with reload off. The helper never enables paid fallback, never buys credits, and cannot read your balance or settings. **No guarantee of zero additional cost is made.** It also cannot see Codex config in profiles or managed/admin layers beyond `config.toml`.

## Platform-specific limits
- **Windows:** POSIX modes (0700/0600) are not enforced; privacy of temp files relies on your per-user profile/temp ACLs. Timeout kills the child's Windows process tree via `taskkill`; unrelated processes are untouched, but this path is verified only by stubs and experimental CI.
- **Delivery on Windows:** symlink refusal is tested on POSIX only (Git Bash copies on `ln -s`, so those tests are skipped there). Junctions are caught by resolving every existing path component and requiring it to equal the expected project path, a check that runs on every platform but has not been exercised against real NTFS junctions. Windows path rules (reserved names, short 8.3 names, trailing dots/spaces) are handled by conservative rejection (`.git*`, `git~*`, trailing `.`/space, `:`, `\`), not by emulating Windows normalization.
- **WSL/Windows-side binaries** are rejected because sandbox and path semantics differ.
- Codex's own sandbox behavior on native Windows is OpenAI's; this project cannot vouch for it.

## Other known limits
- The prompt is passed as a command-line argument (as designed), so it is visible to other local users via `ps` while Codex runs. Don't consult on a shared multi-user host with sensitive content.
- Repo integrity compares git HEAD and `git status` (tracked + untracked, not ignored files). For in-project delivery the helper instead verifies that only the authorized destinations changed and says so; it never reports `repo_integrity=unchanged` after an intentional modification.
- The helper refuses `/` and `$HOME` as the project root (to avoid exposing a whole home directory).

## Terms and branding (review dated 2026-12-13; not legal advice)
- Anthropic's Claude Code legal page allows saying in plain text that a product runs Claude Code, but forbids using "the Claude Code or Anthropic names or logos as part of your own product, feature, or company name" or implying endorsement. This project does not touch Anthropic credentials (it only installs a skill file).
- OpenAI's brand guidelines forbid GPT in app/product names and model names in app titles, require not implying endorsement, and say marks may be used only per the guidelines.
- OpenAI's Codex docs recommend API keys for programmatic CI workflows and say not to use ChatGPT-managed auth for public/open-source repositories. This project's CI uses no credentials; local use is user-initiated with the user's own login. Whether OpenAI's terms regard that as acceptable is the user's responsibility to confirm.
Sources: code.claude.com/docs/en/legal-and-compliance, openai.com/brand, the Codex non-interactive docs and the credits article above. Policies change; re-check before relying on them. Vendor names are used descriptively; no logos; no endorsement is implied.
