# Example: document generation
> **Illustrative example** with a synthetic project. Real output varies.

**You:** "Ask OpenAI to write a one-page runbook for restoring the app from backup."

**Behavior:** artifact mode. Claude passes only sanitized evidence (e.g. a redacted deploy outline) via `--evidence`; Codex works in `$TMPDIR/openai-consult.XXXX/workspace` with `workspace-write`. Claude reports exact paths, reads the file, and checks it against what it can verify. The file is **not** copied into your repo unless you ask.

**Variant, delivered into the project:** "Ask OpenAI to write a restore runbook under `docs/`." Naming the destination authorizes controlled delivery: the runbook is generated in the same isolated workspace, validated, and created as `docs/restore-runbook.md` in your current branch. It then shows up as a new untracked file in VS Code Source Control; nothing is staged or committed. See [usage guide](../docs/usage-guide.md#controlled-in-project-delivery).

**Representative result:** `.../workspace/restore-runbook.md` (1 page), plus Claude's list of steps it could not verify (e.g. "backup bucket name is assumed").
