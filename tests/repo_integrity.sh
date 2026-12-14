#!/usr/bin/env bash
# Repository checks: required files exist, skill frontmatter is valid, version consistent, public-content hygiene.
. "$(dirname "$0")/lib/harness.sh"
echo "repository integrity"
cd "$REPO" || exit 1
for f in README.md LICENSE CHANGELOG.md CONTRIBUTING.md SECURITY.md .gitignore VERSION skills/openai-consult/SKILL.md skills/openai-consult/bin/codex-consult scripts/install.sh scripts/uninstall.sh scripts/verify.sh docs/architecture.md docs/getting-started.md docs/usage-guide.md docs/security-and-isolation.md docs/troubleshooting.md examples/architecture-review.md examples/specification-review.md examples/continuation-prompt.md examples/document-generation.md examples/ui-prototype.md .github/workflows/ci.yml; do
  check "exists: $f" test -s "$f"; done
S=skills/openai-consult/SKILL.md
check "frontmatter name" grep -q '^name: openai-consult$' $S
check "frontmatter description present" grep -q '^description: .\{80,\}' $S
check "frontmatter opens on line 1" bash -c "[ \"\$(head -1 $S)\" = --- ]"
check "scripts executable" test -x scripts/install.sh -a -x scripts/uninstall.sh -a -x scripts/verify.sh -a -x skills/openai-consult/bin/codex-consult
check "CHANGELOG mentions version" grep -q "$(cat VERSION)" CHANGELOG.md
check "SKILL.md mentions version" grep -q "v$(cat VERSION)" $S
check "no personal home paths in tracked content" bash -c "! grep -rIl --exclude-dir=.git --exclude=repo_integrity.sh --exclude-dir=.release -e '/Users/[a-z]' -e '/home/[a-z]*/' . "
check "no credential-looking strings" bash -c "! grep -rIlE --exclude-dir=.git --exclude=harness.sh --exclude=test_artifact_workspace.sh --exclude=repo_integrity.sh --exclude-dir=.release -e 'sk-[A-Za-z0-9_-]{20,}' -e 'AKIA[0-9A-Z]{16}' -e 'BEGIN [A-Z ]*PRIVATE KEY' ."
check "no sudo or profile edits in scripts" bash -c "! grep -nE '(^|[[:space:];|&])sudo[[:space:]]|\.(bashrc|zshrc|profile|zprofile)' scripts/*.sh"
finish
