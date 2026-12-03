# Documentation pages

Every Markdown page under `docs/`, including `docs/zapar/`, starts with YAML frontmatter that carries
a single-line `description:`. This file is the rule, not a doc page, and is the only exception.

```markdown
---
description: One sentence that says what the page covers.
---

# Title
```

- The description is one line, in English, and summarizes the page, not the stack.
- Keep it a sentence; no trailing period is required, but be consistent within the page.
- Every page under `docs/zapar/` is linked from `docs/zapar/README.md`.
- Relative links stay relative (`workflow.md`, `features/00-base.md`) and must resolve.
- The check is the Node guard, not a shell one-liner:

```bash
node scripts/guards/agentic-docs-guard.mjs
```

The guard verifies frontmatter, the description field and every `docs/zapar/` reference in
`AGENTS.md`. It runs in `make guards`, `pipeline.yml` and the release validation. A page without a
description fails the gate.
