# Getting started

## One command

```bash
git clone https://github.com/sgajjarhawk/claude-openai-bridge.git
cd claude-openai-bridge && ./scripts/install.sh
```
The installer walks through five steps and skips any already satisfied: (1) detect OS and package managers; (2) Claude Code (2.x), offering the official installer if missing; (3) Codex CLI, offering `brew install --cask codex` (macOS) or `npm install -g @openai/codex` if missing, then ChatGPT sign-in, offering the official `codex login` if you are not signed in; (4) install the skill; (5) run `verify.sh`. Every external install and the login launch require your consent (`y` at the prompt).

- **Non-interactive** (CI, piped, no terminal): never prompts and never installs. Missing prerequisites produce a clear error. `--yes` pre-approves installing missing prerequisites; `codex login` still requires a terminal.
- **Never:** API keys, purchasing credits, `sudo`/elevation (if npm's global directory isn't writable it stops and tells you), or editing shell profiles (if `~/.local/bin` isn't on your PATH it tells you; it doesn't change it).
- **Safeguards unchanged:** API-key auth, billing environment overrides and unsafe config are refused, and login is never offered as a "fix" for them.
- Manual alternative: install Claude Code and Codex yourself, run `codex login` ("Sign in with ChatGPT"; check with `codex login status`), then run the installer. Custom config dir: `CLAUDE_CONFIG_DIR`; test install: `./scripts/install.sh --dest /some/dir/skills`.

**Next:** open a new Claude Code session (existing sessions won't see a new skill) in any project and try: *"Get ChatGPT's second opinion on my plan in README.md."*
   Fallback: `/openai-consult review the plan in README.md`.
Claude will tell you what it's sending, run the consultation (typically 30-120 s), and report verified facts, disagreements, risks and decisions for you. Ask "show me ChatGPT's full response" to see it verbatim.

## Before your first consultation: credits
Included ChatGPT usage is consumed first; purchased credits may be consumed afterward. If you want subscription-only usage, disable automatic credit reload and ensure you have no purchased credit balance (ChatGPT Settings > Usage). See the README billing section.

## Platform notes
Same three commands everywhere (`git clone`, `cd`, `./scripts/install.sh`); no project-level setup.
- **macOS (Apple Silicon/Intel), Linux:** nothing extra.
- **Windows native:** install [Git for Windows](https://git-scm.com/download/win) (Claude Code requires it), run the installer **from Git Bash** (it can install Claude Code via the official PowerShell installer and Codex via npm, which needs Node.js). Keep the repo clone's line endings as LF (the repo ships a `.gitattributes`). The installer puts the skill in `%USERPROFILE%\.claude\skills`. If `codex` resolves to a `.cmd`/`.bat` shim the helper refuses to run (cmd.exe re-parses prompt text); use the extensionless `codex` shell shim or `codex.exe`.
- **WSL:** run all of it inside your WSL distro, with Claude Code and Codex installed *inside* WSL. Windows-side binaries (`/mnt/c/...`) are rejected.
- Prerequisite auto-install is mock-tested on every CI platform, but only the macOS flow has been exercised against the real vendor installers; on Linux, Windows and WSL treat it as experimental and fall back to the manual alternative if it fails.
- Status of each platform: see the README matrix. Linux, Intel macOS and Windows pass the mock-CLI CI suite; only macOS (Apple Silicon) has had real sessions; WSL is untested.

## Removing
`./scripts/uninstall.sh`; temp consultation folders live under `$TMPDIR/openai-consult.*`.
