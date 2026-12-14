# Changelog

## [1.0.0] - Initial release

First public release. Unofficial community integration; not affiliated with or endorsed by Anthropic or OpenAI.

### Added
- `openai-consult` user-level Claude Code skill, usable by natural-language request or explicitly via `/openai-consult`.
- `codex-consult` helper: fail-closed preflight (ChatGPT sign-in and billing-override checks), read-only and artifact modes, portable process-group timeout (default 600 s), private temp workspaces, evidence secret screening, and a repository-integrity check.
- Controlled in-project artifact delivery (`codex-consult deliver`): after an isolated artifact run, files you explicitly named are validated and delivered into the current repository and branch, so they appear in VS Code Source Control and `git diff`. Codex still never writes to the project. The whole plan is validated before any write; delivery is all-or-nothing with backup and rollback (no `git reset/checkout/stash`); it refuses path traversal, symlinks, nested repositories, Git metadata and tool/CI configuration, secret-like files and content; existing files are replaced only with explicit authorization, and uncommitted changes only with separate explicit approval; unrelated staged, unstaged and untracked work is verified preserved; nothing is staged, committed or branched.
- Guided installer (`scripts/install.sh`): detects the OS and package managers, offers, with your consent, to install Claude Code and Codex CLI via their official methods and to run the official `codex login` browser sign-in, then installs the skill and runs `scripts/verify.sh`. `--yes` pre-approves prerequisite installs; non-interactive runs never prompt or install. No API keys, elevation or shell-profile edits.
- `scripts/uninstall.sh` and `scripts/verify.sh`, with a hash manifest for safe upgrade and uninstall (user-modified or foreign files are never overwritten or removed).
- Deterministic shell test suite using mock `claude`/`codex` CLIs (no credentials, network or model calls), ShellCheck, and GitHub Actions on Linux, macOS (Apple Silicon and Intel) and Windows (Git Bash).
- Documentation covering billing (included usage, purchased credits and automatic reload), security boundaries and known limitations.

### Validation
- Live end-to-end on macOS (Apple Silicon) with real Claude Code and Codex CLI: guided installation, Codex CLI installation, ChatGPT browser sign-in, skill discovery in a fresh session, natural-language and explicit consultations, a continuation-prompt request, and an artifact-mode run.
- Controlled in-project delivery was also validated live end to end on macOS (Apple Silicon) with real Claude Code and Codex CLI sessions, and is covered by deterministic tests on synthetic repositories. Symlink handling is tested on POSIX only; Windows junction handling and WSL are unverified.
- Linux, macOS Intel and Windows (Git Bash) are covered by the mock-CLI test suite in CI only; they have not been run against real Claude Code and Codex sessions. WSL is implemented but untested.
