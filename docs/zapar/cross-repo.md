---
description: How to read, edit, verify and push the Zapar backend from the app session - preflight, backups, layer rules, gates, push and the return to app.
---

# Working in `../web`

`/proyectos/zapar/web` is the Laravel backend (`pwqw/zapar`). It is readable at any time and editable
only for an item in [`backend-gaps.md`](backend-gaps.md) or a new backend need that an app layer
discovers and that is written into the runbook first.

The session stays rooted in `/proyectos/zapar/app`. Do not move it to `web` and do not open a second
work session there. Use absolute paths or `git -C /proyectos/zapar/web`.

## 1. Access rules

| Operation | Allowed | Condition |
|---|---|---|
| Read code, docs, git and the running API | Always | — |
| Edit `web` for a declared item | Yes | The item exists in `backend-gaps.md` and the contract is written down. |
| Add a new backend need | Yes | Document it in `backend-gaps.md` before touching code. |
| Add a layer at the tip of the `web` stack | Yes | One layer, one commit, page and ledgers updated. |
| Rewrite an existing `web` layer | Human approval only | Bundle and verified replay; C2 is discarded, so no rewrite is planned. |
| Push `web main` | Yes | All `web` gates green; no tag and no deploy. |
| Create a tag or deploy `web` | No | The human does it. |
| Opportunistic refactor or unrequested product change | No | Stop and ask. |

`web/AGENTS.md` and `web/docs/zapar/` govern while working inside `web`. This page only coordinates
the visit; it never overrides a backend rule. The `web` skills (`zapar-feature-branch`,
`zapar-verification`, and `zapar-migration-safety` for a migration) are loaded before editing.

## 2. Preflight

Run all of it before the first edit. A dirty tree, a rebase in progress or a moved `main` stops the
visit.

```bash
git -C /proyectos/zapar/web status --short
git -C /proyectos/zapar/web branch --show-current
git -C /proyectos/zapar/web rev-parse HEAD
git -C /proyectos/zapar/web log --oneline -3
(cd /proyectos/zapar/web && bash scripts/worktree.sh doctor)
```

Read the current state instead of trusting an old SHA:

```bash
sed -n '1,80p' /proyectos/zapar/web/docs/zapar/layers.json
sed -n '1,80p' /proyectos/zapar/web/docs/zapar/mapping.md
git -C /proyectos/zapar/web tag --list 'zapar_v*' | tail
```

The contract recorded in `api-contract.md` names `8b25f4ce1fdbfc5b02ed85bf24d4384438181b3a` as its
snapshot. It is a base, not a promise that `web main` still sits there.

## 3. Backups before a rewrite

A normal new layer at the tip needs no history rewrite. A rewrite — even an approved one — needs a
bundle and a refs file before anything is changed:

```bash
mkdir -p /proyectos/zapar/rehearsal
git -C /proyectos/zapar/web bundle create \
  /proyectos/zapar/rehearsal/zapar-web-pre-<item>-2026-12-03.bundle --all
git -C /proyectos/zapar/web show-ref \
  > /proyectos/zapar/rehearsal/zapar-web-pre-<item>-2026-12-03-refs.txt
```

Never force-push a rewrite without the explicit human authorization that accompanies the bundle.

## 4. Placing the change

1. **Read the current stack.** The layer count and the anchors come from `web/docs/zapar/layers.json`
   and `layers.upstream.json`, not from memory.
2. **A new capability is a new layer** at the top of the stack, with its page in
   `web/docs/zapar/features/`, its provider, routes, migrations and tests.
3. **A behavior change belongs to the layer that owns it.** Rewrite that layer and replay the layers
   above it; the target tree is the old tip plus the intended change.
4. **One layer is one commit**, with a local `feat/*` anchor, no merge and no second commit.
5. **Migrations are non-destructive**, portable across MySQL, SQLite and PostgreSQL, and carry a
   `down()`. Load the migration-safety skill.
6. **The contract is written before the app consumes it.** Endpoints, request fields, response
   fields, status codes and error codes.

Do not copy the old mobile branch or any app code into `web`. Do not invent an endpoint to unblock a
screen.

## 5. Gates and push

Run the full backend gate set from the `web` worktree or its development container:

```bash
composer cs
composer lint
composer analyze
composer test
pnpm run check
pnpm run typecheck
pnpm test
pnpm run build
pnpm run guard:all
pnpm run test:guards
```

The Docker equivalents are `make test` (frontend then backend) and `make test-guards`. If the
container is unavailable, report the block; do not replace a gate with static reading.

Update, in the same commit:

- the item's page in `web/docs/zapar/features/`;
- `web/docs/zapar/layers.json` and `web/docs/zapar/layers.upstream.json`;
- `web/docs/environment-variables.md` when a variable is added or changed;
- the module's `guard/endpoints.json` when it owns critical endpoints.

Push only with every gate green:

```bash
git -C /proyectos/zapar/web push origin main
```

No tag. No deploy. No Play or server action. The human creates the `web` tag when the app release that
uses the item is ready.

## 6. Returning to the app

Immediately after the push:

1. Record the new `web main` SHA.
2. Update `api-contract.md` with the SHA, the exact endpoint paths, request and response fields,
   status codes, error codes and any `/api/data` flag.
3. Update `delivery.md`: mark the backend item available.
4. Only then implement or unlock the app layer that consumes it.
5. If the item ships in a release, confirm that the human deployed the `web` tag; a merged item is not
   a deployed item.

```text
app layer blocked
   |
   v
document the need in backend-gaps.md
   |
   v
preflight -> implement in web -> gates -> push main
   |
   v
record SHA in api-contract.md -> unlock the app layer
   |
   v
human tags and deploys web before the app release
```

## 7. If `web` cannot be tested

When the backend containers or environment are down, the item stays pending. Report the exact block,
continue with app layers that do not depend on it, and do not claim a static reading is a test. The
stack stops at the layer that needs the item; it does not jump over it.
