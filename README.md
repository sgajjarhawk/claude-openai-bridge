# Claude OpenAI Bridge

A skill for Claude Code that gets a second opinion from ChatGPT without leaving your session. Install once; in any project, say *"get ChatGPT's opinion on this plan"* and Claude consults OpenAI through the official Codex CLI, **independently checks the answer**, and brings it back to you.

> **Unofficial community project.** Not affiliated with, endorsed by, or sponsored by Anthropic or OpenAI. The name uses vendor names only to describe what it connects. It works with Claude Code and the OpenAI Codex CLI; those names are used only to describe compatibility, and no logos are used. All trademarks belong to their owners.

## Quick start

```bash
git clone https://github.com/sgajjarhawk/claude-openai-bridge.git
cd claude-openai-bridge
./scripts/install.sh      # guided: checks, offers to install what's missing, signs in, installs, verifies
```
The installer detects your OS and package managers, and **asks before** installing anything external (Claude Code via its official installer; Codex CLI via `brew install --cask codex` on macOS or `npm install -g @openai/codex`). If ChatGPT sign-in is missing it offers to launch the official `codex login` and waits for it. Steps already satisfied are skipped; existing installs, logins and unrelated config are never touched, no API keys are used, no `sudo`, and shell profiles are never edited. Without a terminal it never prompts or installs: it prints what to do (add `--yes` to pre-approve installing prerequisites; sign-in always needs a terminal).

Then start a **new** Claude Code session and ask naturally. No per-project setup.

**Prerequisites:** [Claude Code](https://docs.claude.com/en/docs/claude-code/setup) 2.x, [Codex CLI](https://developers.openai.com/codex/cli) signed in with **ChatGPT** (`codex login`), `bash`, `git`, and `perl` (macOS/Linux/WSL). Windows: run everything from Git Bash. See the [platform matrix](#platforms).

## Use it

| Say | What happens |
|---|---|
| "Get ChatGPT's second opinion on this architecture." | Read-only consultation → Claude verifies and reports |
| "Have OpenAI challenge my implementation plan." | Critique, with Claude's agreements/disagreements |
| "Ask ChatGPT for a detailed prompt for the next steps." | OpenAI writes a full continuation prompt; Claude evaluates it against your real project |
| "Have ChatGPT generate an interactive prototype / a document." | Files made in a private temp workspace **outside** your repo; nothing touches your project |
| "Ask ChatGPT to create an architecture document under `docs/`." | Generated in isolation, then **delivered into your current repo** by a deterministic, validated step; review it in VS Code Source Control |
| "Ask ChatGPT to update `docs/architecture.md`." | The existing file is the input; only that authorized file is updated, with a backup and rollback |
| `/openai-consult <request>` | Explicit fallback if natural phrasing isn't picked up |

### Three workflows
1. **Read-only consultation**: opinions, reviews, critiques, continuation prompts. Nothing is written.
2. **Isolated artifact generation**: ChatGPT writes files in a temporary workspace outside your repo. Nothing is copied unless you ask.
3. **Controlled in-project delivery**: when you name a destination ("under `docs/`", "update `docs/architecture.md`"), the helper validates the generated files and delivers exactly those into your current branch, so they appear in VS Code Source Control and `git diff`. Codex never writes to your repository; the delivery step does, all-or-nothing, and never stages, commits, switches branches or touches uncommitted work without your explicit approval. See the [usage guide](docs/usage-guide.md#controlled-in-project-delivery).

Natural-language triggering is model-dependent, not guaranteed; the slash command is the reliable path. Claude never consults OpenAI unprompted, never runs OpenAI's suggested commands, and never edits your files just because OpenAI recommended it. See [usage guide](docs/usage-guide.md) and [examples](examples/).

## How it works

![How it works: You, Claude Code, the openai-consult skill, the codex-consult helper, Codex CLI and OpenAI, with the return path through Claude's independent evaluation](docs/how-it-works.svg)

```mermaid
flowchart LR
  U[You] --> C[Claude Code session]
  C -->|skill: openai-consult| H[codex-consult helper]
  H -->|preflight: ChatGPT auth, no billing overrides| X[codex exec<br/>sandboxed, 600s cap]
  X -->|context sent with consent| O[OpenAI]
  O --> X -->|untrusted last-message.txt| H --> C
  C -->|verified facts / disagreements / risks| U
  U -->|approves scope| C
  X -.->|artifact mode: files in temp workspace outside repo| W[Isolated workspace]
  W -.->|deliver: validate, all-or-nothing, rollback| R[Your repo, current branch]
```
Solid path: read-only consultation. Dotted path: artifact generation and controlled delivery, used only when you name a destination. Codex never writes to your repo; the `deliver` step does, for named files only, and never stages or commits. One skill file + one helper script. No MCP server, daemon, database or API key. Details: [architecture](docs/architecture.md).

## Authentication and billing
Uses your existing ChatGPT sign-in via the official Codex CLI. The helper **fails closed** if `codex login status` isn't "Logged in using ChatGPT", or if API-key/base-URL overrides are present (env or Codex config). It never reads or prints credentials. Plan eligibility, usage limits and any account-level billing behavior depend on your account and OpenAI's current terms, which this project can't verify or control. No unlimited-usage or zero-cost claim is made.

## Billing: read this if you want subscription-only usage
This tool signs in with your ChatGPT account via the Codex CLI and refuses API-key setups, but **it cannot control account-level credits**. Per OpenAI's [credits article](https://help.openai.com/en/articles/12642688-using-credits-for-flexible-usage-in-chatgpt-personal-plans), your plan's included usage is used first; after you hit plan limits, usage draws from your credit balance, and where *automatic reload* is available and turned on, more credits can be bought automatically. To avoid additional charges:
1. Turn **automatic reload off** (Settings > Usage in ChatGPT, or Usage & Billing in the Codex app).
2. Check your **credit balance** there; existing purchased credits may be used automatically once your allowance is exhausted.
3. When your allowance is used up, **wait for it to reset** rather than adding credits.

The installer prints the same summary. The guided onboarding (install, Codex install, ChatGPT browser login, first consultation) was validated end to end on real macOS; see the [CHANGELOG](CHANGELOG.md).

No guarantee of zero additional cost is made; details in [security and isolation](docs/security-and-isolation.md#billing-what-the-helper-can-and-cannot-do).

## Security, in one paragraph
Selected project context **is sent to OpenAI**. Read-only mode uses Codex's read-only sandbox, which prevents writes but is **not read isolation**; artifact mode uses a sanitized temp workspace instead. In-project delivery copies only files you named, after validating paths, secrets and symlinks, and refuses protected paths such as `.git/`. Code enforces sandbox flags, timeouts, temp-dir permissions, secret screening of evidence and delivered files, and the delivery safeguards; consent, independent evaluation and "don't auto-execute" are model-followed instructions. Read [security and isolation](docs/security-and-isolation.md) before using on sensitive code.

## Lifecycle
```bash
./scripts/verify.sh       # health check; no model call
git pull && ./scripts/install.sh    # safe upgrade; refuses if you edited the installed files
./scripts/uninstall.sh    # removes only files it installed
```
Installs to `${CLAUDE_CONFIG_DIR:-~/.claude}/skills/openai-consult`.

## Platforms
Support is described in four separate levels, because they are not the same thing:

| Platform | Implemented | Tested locally | CI-verified (mock CLIs) | Live end-to-end with real CLIs |
|---|---|---|---|---|
| macOS, Apple Silicon | yes | **yes** | **yes** (macos-latest) | **yes** |
| macOS, Intel | yes | no | **yes** (macos-15-intel) | no |
| Linux | yes | no | **yes** (ubuntu-latest) | no |
| Windows native (Git Bash) | yes | no | **yes** (windows-latest, incl. a real `taskkill` timeout test) | no |
| WSL | yes (Linux path + guards) | no | no (no WSL CI job) | no |

What "CI-verified" means: the deterministic suite (mock `claude`/`codex`, no credentials, no model calls) runs on that runner in this repository's GitHub Actions workflow. It does **not** mean a real Claude Code + Codex session was run there. Only macOS on Apple Silicon has had real sessions, so all other platforms are **experimental**; WSL is **untested**. On Windows, POSIX permission-bit checks and symlink-evidence refusal are skipped in CI, and the helper's temp-file privacy relies on per-user ACLs. Windows requires Git for Windows (Git Bash), which Claude Code itself uses; PowerShell/cmd-only setups are unsupported. On WSL, install Claude Code and Codex *inside* WSL (Windows binaries via `/mnt/c` are rejected).

## More
[Getting started](docs/getting-started.md) · [Usage](docs/usage-guide.md) · [Troubleshooting](docs/troubleshooting.md) · [Contributing](CONTRIBUTING.md) · [Security policy](SECURITY.md) · [MIT License](LICENSE)
