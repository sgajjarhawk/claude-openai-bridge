# Usage guide

## Invocation
Natural phrasing such as "ask ChatGPT what it thinks", "get a second opinion from OpenAI", "have ChatGPT challenge this plan", "ask OpenAI to design the UI" should activate the skill. Recognition is up to the model; if it doesn't trigger, use `/openai-consult <request>`. Claude won't consult OpenAI during unrelated work.

## Scenarios
- **Architecture / spec / plan / security / performance / code-quality review, troubleshooting, UI/UX advice**: read-only consultation.
- **Critique of Claude's own recommendation**: say "have ChatGPT critique your plan"; Claude includes its plan in the prompt.
- **Detailed continuation prompt**: "ask ChatGPT for a detailed prompt for the next steps." OpenAI drafts it (context, status, decisions, requirements, constraints, steps, acceptance criteria, tests, security, change control, stopping conditions, approvals). Claude receives it directly, checks it against your CLAUDE.md/specs/code, and tells you what it would adopt or reject. Ask to "show the full prompt" any time. Claude proceeds only within scope you've authorized.
- **Artifacts** (standalone HTML/CSS/JS prototypes, documents, other files Codex can write): created in a private temp workspace outside your repo; Claude reports exact paths and checks them. They are delivered into your project only when you name a destination (below). Image generation or native ChatGPT artifacts are not supported.

## Controlled in-project delivery
There are three workflows. Say which one you want in plain language:

| You say | What happens |
|---|---|
| "Ask ChatGPT to review our architecture." | **Read-only consultation.** Nothing is written. |
| "Ask ChatGPT to generate a prototype without modifying my project." | **Isolated artifact.** Files stay in the temp workspace; Claude reports the paths. |
| "Ask ChatGPT to create an architecture document under `docs/`." | **Delivery.** Generated in isolation, validated, then created under `docs/` in your current repo and branch. |
| "Ask ChatGPT to create an interactive dashboard under `prototypes/`." | **Delivery** of every file of the dashboard under `prototypes/`, directory structure preserved. |
| "Ask ChatGPT to update `docs/architecture.md`." | **Delivery with update.** The existing file is sent as input, the revision is generated in isolation and only that file is replaced. |

**Authorization.** Naming a destination in your request is the authorization to create or update that destination; Claude does not ask again. If the destination or permission to overwrite is unclear, Claude asks first. Nothing is delivered that you did not ask for, and the consultation's prompt, logs, evidence and run metadata are never delivered.

**Overwrites.** Creating new files never needs more than the request. Replacing an existing file needs you to have asked for that update. Replacing a file that already has uncommitted changes (modified, staged, untracked or ignored, or any existing file in a folder that is not a Git repository) is a conflict: Claude shows it and waits for your explicit approval. Your uncommitted version is saved to a backup in the run directory first. If a destination changes between validation and delivery, nothing is written and Claude reports it.

**Safety.** Delivery is all-or-nothing and is rolled back if any step fails. It refuses paths that leave the project, symlinks, nested repositories, Git metadata (`.git*`) and tool/CI configuration (`.github`, `.claude`, `.codex`, `.vscode`, ...), secret-like names and anything that looks like a credential. It never stages, commits, resets, stashes, creates or switches branches, and never runs generated files. Unrelated staged and unstaged changes are verified to be unchanged.

**Review.** Delivered files show up in VS Code Source Control (new files as untracked "U", updated files as modified "M") and in `git status` / `git diff`. Stage and commit them yourself when you are happy; to discard a delivered new file or an update, use your normal VS Code/Git discard. Backups of replaced files are in the run directory until you run `codex-consult cleanup`.

**Helper interface** (Claude runs this for you; shown for transparency):
```bash
codex-consult deliver --from <run_dir> --cwd "$PWD" \
  --file <workspace-file>[=<project-relative-destination>] ...   # required, repeatable; nothing is delivered by default
  [--to <dir>]               # destination folder for --file entries without =DEST (structure preserved)
  [--update <dest>] ...      # authorize replacing this existing file
  [--accept-dirty <dest>] ...# authorize replacing a file that has uncommitted changes
  [--dry-run] [--expect-plan <plan_id>]
```
Exit codes: `0` OK, `2` REFUSED (nothing modified), `3` NEEDS_APPROVAL (nothing modified), `6` FAILED (rolled back). Output lines include `created=`, `updated=`, `skipped=`, `conflict=`, `backup_dir=`, `repo_integrity=` and `RESULT:`.

## Reasoning effort and time
`medium` by default; `high` for hard architecture/security/design. Cap is 600 s (`CODEX_CONSULT_TIMEOUT` or `--timeout`). Requests that exceed it are terminated, reported, and **not** retried until you decide.

## Human approval
Consultation authorizes nothing else. Claude reports: verified facts, unverified claims, assumptions, recommendations, disagreements, risks, decisions for you.

## Sensitive projects
Tell Claude "use a sanitized evidence package"; it will pass only chosen excerpts in an artifact-mode workspace instead of letting Codex read the repo.
