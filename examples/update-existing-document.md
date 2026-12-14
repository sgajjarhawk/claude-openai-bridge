# Example: update an existing document in place
> **Illustrative example** with a synthetic project. Real output varies.

**You:** "Ask ChatGPT to update docs/architecture.md so it covers the new caching layer."

**Behavior:** controlled in-project delivery. Naming the file is the authorization, so Claude does not ask again. It tells you that the current `docs/architecture.md` (after secret screening) is sent to OpenAI as input, Codex writes the revised document in an isolated temp workspace, and Claude runs the helper's `deliver` step for exactly that one file with an explicit update authorization.

**If the file has uncommitted changes:** nothing is written. Claude shows the conflict ("docs/architecture.md has uncommitted changes") and asks. If you approve, your local version is saved to a backup in the run directory before the file is replaced.

**Representative result:**
```
updated=docs/architecture.md
backup_dir=.../openai-consult.XXXX/delivery.YYYY/backup (originals of updated files; removed by cleanup)
repo_integrity=only authorized destinations changed; branch, HEAD, index and unrelated working-tree changes preserved
unrelated_state=preserved (nothing staged, committed, reset or switched)
RESULT: OK
```
Open VS Code Source Control to review the diff of `docs/architecture.md`. Nothing is staged or committed; that stays your decision.
