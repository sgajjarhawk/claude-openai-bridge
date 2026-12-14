# Contributing

Small, focused PRs welcome. This project deliberately stays small: one skill file, one helper, three scripts.

```bash
bash tests/run_all.sh          # all deterministic tests; no credentials or network needed
shellcheck -s bash scripts/*.sh skills/openai-consult/bin/codex-consult   # if installed
```

Rules
- Tests use mock `claude`/`codex` (see `tests/lib/harness.sh`). Never add tests that need real credentials or live model calls to CI.
- Don't weaken a safeguard (sandbox, preflight, secret screening, timeouts) without updating `docs/security-and-isolation.md`.
- Keep macOS bash 3.2 compatibility and Git Bash (MSYS) compatibility; platform branching lives only in the helper's platform functions and `scripts/common.sh`. Add a `tests/platform` test for any new branch (use `CODEX_CONSULT_FORCE_PLATFORM` + stubs). No sudo, no shell-profile edits, no new runtime dependencies.
- Use synthetic examples only; no private code, paths or transcripts.
- Bump `VERSION`, `CHANGELOG.md` and `BRIDGE_VERSION` in the helper together (a test checks they agree).
