# Example: detailed continuation prompt
> **Illustrative example** with a synthetic project. Real output varies.

**You:** "Get ChatGPT's recommendation and a detailed prompt for the next steps."

**Behavior:** OpenAI is asked for a prompt addressed to Claude. Claude reads it directly (no copy/paste), compares it with CLAUDE.md, specs and code, and reports what it would adopt or reject. You can say "show the full prompt" at any time.

**Representative prompt skeleton (from OpenAI)**
```
Context: Flask todo API, SQLite, JWT in localStorage (README.md).
Status: auth and CRUD done; no rate limiting; no tests for ownership checks.
Decisions so far: stay on one VM; SQLite retained pending load test.
Objective: harden auth and add ownership checks.
Requirements: functional... non-functional (p95 < 200 ms)...
Constraints: no new infrastructure services.
Steps: 1) add failing ownership tests 2) ... 
Acceptance criteria: ... Testing: run existing suite + new tests.
Security: cookies HttpOnly/SameSite; no secrets in logs.
Change control: small commits; do not push or deploy.
Stop and ask the user if: schema migration needed, a dependency must be added.
```
**Claude's evaluation:** flags that step 4 contradicts the project's "no new dependencies" rule and asks you before proceeding.
