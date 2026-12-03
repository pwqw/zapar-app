---
description: The local Zapar app environment - the web-only Flutter Docker container, Make targets, limits, and the optional host toolchain.
---

# Local development

The supported local environment is a Flutter 3.41.6 **web-only** container. The host has no Flutter,
Dart, Node or Android SDK. Android builds and screenshots are CI-only in every setup.

## 1. The container

`Dockerfile` builds a Flutter 3.41.6 image with the web toolchain. The web target exists so a layer
can be compiled, unit-tested and inspected without an Android device; it is not a product target.

```bash
make build      # build the Flutter web image
make dev        # serve the web build with hot reload on localhost:8080
make shell      # shell inside the container
make stop       # stop the container
make clean      # remove containers and build output
make doctor     # check the environment
```

`make dev` serves the development web build. The audio handler is the stub described in
[`feature-modules.md`](feature-modules.md); playback in the browser is not supported.

## 2. Make targets

| Target | What it does |
|---|---|
| `make build` | Builds the Flutter 3.41.6 web image. |
| `make dev` | Runs the web dev server with the code mounted. |
| `make test` | Regenerates mocks when needed and runs `flutter test`. |
| `make analyze` | `flutter analyze --no-fatal-infos`. |
| `make format` | `dart format`. |
| `make mocks` | `dart run build_runner build --delete-conflicting-outputs`. |
| `make guards` | The Node guard tests and the five guards. |
| `make shell` | Opens a shell in the container. |
| `make clean` | Removes containers and build artifacts. |
| `make doctor` | Audits the Docker/Flutter environment and the worktree. |

The exact flags live in the `Makefile`; the table is the contract, not a second implementation.

## 3. Gates in the container

```bash
make format
make analyze
make test
make guards
docker exec <container> flutter build web --release
```

`docker exec` works by container name and only for the environment's allowlist. If the socket proxy
blocks it, report the block and use CI; do not replace the gate with a static reading. The agent does
not create or recreate containers without asking the human.

## 4. Worktrees

One branch, one worktree. `main` stays in the main checkout; another branch lives under
`/proyectos/zapar/worktrees/app/<slug>` and is resolved by name:

```bash
bash scripts/worktree.sh list
bash scripts/worktree.sh path <branch>
bash scripts/worktree.sh ensure <branch> [base]
bash scripts/worktree.sh remove <branch>
bash scripts/worktree.sh doctor
bash scripts/worktree.sh env
```

`ensure` does not create a branch: create it from `main` first. `doctor` detects duplicate checkouts,
a rebase or merge in progress, and an archive branch used as a base. Anchors are refs, not working
trees; never leave one checked out across a sync.

## 5. Secrets and overrides

- `.env` holds local overrides and is ignored. Never commit it.
- `android/local.properties` and any keystore are ignored. Never commit them.
- Build-time values such as `KOEL_HOST` and `GOOGLE_SERVER_CLIENT_ID` are passed with `--dart-define`
  in CI, not stored in the tree.
- The default host is `https://zap.ar`. `KOEL_HOST` is a development override, not a product setting.
- Play credentials and the signing keystore live in GitHub Actions secrets only.

## 6. Optional host toolchain

Installing Flutter 3.41.6 on the host is optional. It costs roughly 1.5 GB and does not change the
Android story: the SDK and emulator remain absent, so Android builds and screenshots still run in CI.
If the host toolchain is installed, keep it at exactly 3.41.6 and run the same gates; do not let a
local SDK drift from the container and CI.

## 7. Limits

- No Android SDK and no emulator locally.
- No real audio on web.
- No live backend dependency in the test suite.
- No iOS build without macOS; iOS is compiled in CI where a macOS runner is available, and there is no
  App Store delivery.
- The web build is a development surface: do not treat a browser run as a product acceptance test.

## 8. Related pages

- [`testing.md`](testing.md): the full gate list and the CI-only matrix.
- [`release-playstore.md`](release-playstore.md): what happens after the gates.
- [`cross-repo.md`](cross-repo.md): when the work needs the backend.
