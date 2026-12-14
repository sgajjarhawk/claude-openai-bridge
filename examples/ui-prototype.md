# Example: interactive UI prototype
> **Illustrative example** with a synthetic project. Real output varies.

**You:** "Have ChatGPT generate an interactive prototype of the settings screen."

**Behavior:** artifact mode, standalone HTML/CSS/JS (no external resources; the helper warns if there are). Claude reports the path (`.../workspace/index.html`), validates it (and can open it in an available browser tool), and summarizes UX decisions and issues. Native ChatGPT image generation isn't available through this integration.

**Variant, delivered into the project:** "Ask ChatGPT to create an interactive dashboard under `prototypes/`." Every file of the prototype is delivered under `prototypes/` with its folder structure, validated first (no credentials, no symlinks, no external resources flagged). Claude does not open or run it for you unless you ask. Use "without modifying my project" to keep the isolated behavior.

**Representative result:** one `index.html`, `artifact_warning` absent, Claude notes keyboard focus order is missing and asks whether to port the design into your framework.
