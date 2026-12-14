# Example: architecture review
> **Illustrative example** with a synthetic project. Real output varies.

**You:** "Before I build this, get ChatGPT's second opinion on the architecture in docs/design.md."

**Behavior:** Claude says what it will send (design.md, task), runs preflight, runs a read-only consultation (`medium` effort), then verifies claims against the repo.

**Representative report**
- *Verified:* design.md specifies one SQLite file shared by all workers (line 14).
- *OpenAI recommends:* short transactions + bounded lock timeout; load-test before choosing a different database.
- *Unverified:* OpenAI's claim about a specific SQLite release behavior.
- *I disagree:* its suggestion of a message queue is premature for the stated load.
- *Decisions for you:* accept the load-test step? Expected peak writes/sec?

Nothing is edited until you say so.
