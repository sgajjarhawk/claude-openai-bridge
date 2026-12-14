# Security policy

## Scope and boundaries
See [docs/security-and-isolation.md](docs/security-and-isolation.md). In short: code enforces auth/billing preflight, sandbox flags, timeouts, private temp dirs and evidence screening; the skill's *instructions* (consent, independent evaluation, no auto-execution) depend on model compliance and are not guaranteed. A read-only sandbox is **not** read isolation.

## Supported versions
Only the latest 1.x release.

## Reporting a vulnerability
Use GitHub's private vulnerability reporting ("Security" tab → "Report a vulnerability") on this repository. Do not open public issues for vulnerabilities. Please include version, OS, steps and impact. Expect an acknowledgement within a reasonable time; this is a volunteer project with no SLA.
