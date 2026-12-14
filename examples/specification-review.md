# Example: specification review
> **Illustrative example** with a synthetic project. Real output varies.

**You:** "Have ChatGPT review spec/requirements.md for gaps and contradictions."

**Behavior:** read-only consultation; prompt asks for numbered findings with file/line citations and marked assumptions.

**Representative output (OpenAI, trimmed)**
1. REQ-4 ("export within 5 s") conflicts with REQ-9 (synchronous PDF rendering, measured at 12 s). Cite: requirements.md:22,41.
2. No requirement covers partial failure of batch import. *(assumption: batches are user-visible)*

**Claude's evaluation:** confirms 1 by reading the lines; marks 2 as an assumption to confirm with you.
