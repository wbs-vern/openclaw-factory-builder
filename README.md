# openclaw-factory-builder

Create and run **OpenClaw software factories**: multi-agent project teams.

- The **factory** is the whole system (all roles + process).
- The **foreman** is the floor boss agent that talks to you and delegates.

This repository holds the **factory start/bootstrap scripts** used on the OpenClaw host, product planning docs, and startup UX fixes.

Skeleton roles (v0):

| Role | Agent id pattern | Workspace | Responsibility |
|------|------------------|-----------|----------------|
| **Foreman** | `<project>-foreman` | `.../<project>/foreman` | Talks to you, sequences work, delegates |
| **Spec** | `<project>-spec` | `.../spec` | Requirements, acceptance criteria |
| **Implement** | `<project>-implement` | `.../implement` | Build in branches/worktrees |
| **Verify** (includes **test**) | `<project>-verify` | `.../verify` | Independent review + testing |
| **Ship** | `<project>-ship` | `.../ship` | Release only after explicit human approval |

**Triage** is planned but not created by these scripts yet. **Test** is part of **verify** for now.

> Naming note: older factories used `<project>-factory` as the coordinator id and `.../factory` as the workspace. New scripts use **foreman**. `pause-all-factories.sh` still understands the legacy names.

---

## Quick start

On a host with OpenClaw installed and the Gateway running:

```bash
cd /path/to/openclaw-factory-builder

# Fail fast if PATH, the GitHub token, or the gateway is not ready.
./audit-factory-host.sh

export FACTORY_PROJECT=my-project
export FACTORY_GITHUB=owner/my-project          # optional but recommended
export FACTORY_IDEA='One-paragraph product idea'  # optional on first run

# Full bootstrap (agents + identities + delegation + seed)
# Defaults to FACTORY_OPEN_TUI=0 so setup does not block on an interactive TUI.
./run-factory-setup.sh

# After delegation changes:
openclaw gateway restart

# Talk to the foreman (interactive):
cd ~/.openclaw/workspaces/$FACTORY_PROJECT/foreman
openclaw tui --session "agent:${FACTORY_PROJECT}-foreman:main"
```

Or step by step:

```bash
export FACTORY_PROJECT=my-project
./make-factory.sh
./set-identities.sh
./set-factory-agent-md.sh
./configure_delegation.sh
openclaw gateway restart

# Seed once; open TUI yourself when ready
FACTORY_OPEN_TUI=0 FACTORY_GITHUB=owner/repo FACTORY_IDEA='...' ./start-factory.sh
```

### Environment variables

| Variable | Required | Meaning |
|----------|----------|---------|
| `FACTORY_PROJECT` | yes | Project id (workspace + agent prefix) |
| `FACTORY_GITHUB` | no | `owner/repo` or GitHub URL; verified with `gh`. `new-factory` sets this by creating the repo. |
| `FACTORY_IDEA` | no | Starting product idea (inline). Source material for the README, not the README itself. |
| `FACTORY_IDEA_FILE` | no | Starting idea from a file (not both with `FACTORY_IDEA`) |
| `FACTORY_FIRST_STEP` | no | One task the foreman runs after writing the README. Empty skips it. |
| `FACTORY_OPEN_TUI` | no | `1` open TUI after seed (default for `start-factory.sh`); `0` skip. **`run-factory-setup.sh` defaults this to `0`.** |
| `FACTORY_RESEED_COORDINATOR` | no | `1` force re-send init prompt (`FACTORY_RESEED_FOREMAN` also accepted) |
| `FACTORY_GITHUB_REQUIRE_WRITE` | no | `1` require WRITE/MAINTAIN/ADMIN |
| `FACTORY_GITHUB_VISIBILITY` | no | `private` (default) or `public`. Used by `new-factory` when it creates the product repo. |
| `FACTORY_SEED_TIMEOUT` | no | Seconds for the readiness check (default `180`) |
| `FACTORY_KICKOFF_TIMEOUT` | no | Seconds for the README and first-step turn (default `1800`) |

### GitHub account

`new-factory` creates the product repository with the OpenClaw managed GitHub connection (`tools.github` in OpenClaw settings), not `~/.config/openclaw/github_token`. That is the account that owns the new repo. Reconnect it under Settings → GitHub → For the system if `gh` cannot see it.

The old token file is only a fallback when the managed connection cannot access an older repository. Scripts never print or commit tokens.

---

## Scripts

Canonical copies live under `scripts/`. Root `*.sh` files are thin wrappers so quick-start commands work from the repo root.

Every script that calls OpenClaw sources `scripts/lib/host-env.sh` so non-interactive shells (tmux, `bash script.sh`) still find `node` and `openclaw` via nvm. Do not copy that PATH block into each script.

`new-factory.sh` is the interactive entrypoint that used to live only in `~/bin/new-factory`. Point the bin command at this repo:

```bash
mkdir -p "$HOME/bin"
ln -sfn "$(pwd)/new-factory.sh" "$HOME/bin/new-factory"
new-factory my-project
```

Run it from a normal shell, not from inside tmux. It refuses a nested session, then audits the host before opening its own. Checkouts go in `~/code/dev` unless `FACTORY_BASE_DIR` is set.

After the project name, Vim asks for two things. Each buffer starts with a `#` line naming it. That line is a label, not part of what you write, and it is dropped on save.

- **Idea.** What the product is. This is not copied into the README.
- **First step.** One task for the foreman. Leave it empty to skip.

`new-factory` creates a private product repository on the logged-in `gh` account (`FACTORY_GITHUB_VISIBILITY=public` for a public one) with a placeholder README. It does not ask for a GitHub URL. An existing repository, or a `FACTORY_GITHUB` value already in `factory-env.sh`, is left unchanged.

After the readiness check, the foreman writes the real README from the idea, pushes it, and then runs the first step if there is one.

It then prints clone instructions:

```bash
git clone git@github.com-wbs:<login>/my-project.git
```

| Script | Purpose |
|--------|---------|
| `audit-factory-host.sh` | Check PATH, GitHub token, gateway token, and that the gateway is installed and running. `run-factory-setup.sh` and `new-factory.sh` run this first. |
| `new-factory.sh` | Interactive launcher: audit, tmux, idea prompt, first-step prompt, create the product GitHub repo with a placeholder README, print the clone command, then `run-factory-setup.sh`. Link it from `~/bin/new-factory`. |
| `scripts/lib/host-env.sh` | Shared PATH/nvm setup sourced by the scripts. Not run directly. |
| `run-factory-setup.sh` | Orchestrates full setup pipeline |
| `make-factory.sh` | Create/reuse agents: foreman, spec, implement, verify, ship |
| `set-identities.sh` | Names, themes, emoji |
| `set-factory-agent-md.sh` | Append foreman role block to `AGENTS.md` (skips if present). Installs the shared email-owner and busybar-status skills. New foremen post a BUSY Bar milestone by default. |
| `configure_delegation.sh` | Allow foreman to spawn workers (`subagents.allowAgents`) |
| `start-factory.sh` | Bind GitHub into `TOOLS.md`, seed foreman once, optional TUI |
| `pause-all-factories.sh` | Emergency stand-down message to every project foreman (legacy `*-factory` too) |
| `migrate-coordinator-to-foreman.sh` | Rename an existing project's `*-factory` coordinator → `*-foreman` |
| `delete-factory.sh` | Retire a factory: move workspace aside, remove agents from `openclaw.json`, leave dirs for manual `rm` |
| `import-factory.sh` | Adopt an existing factory. A project name pulls `workspaces/<project>` from `openclawvm-staging` into a temp dir, imports it, and deletes the temp dir. |

Imported from the host pack `~/.openclaw/.factory-start-code/` (2026-09-04). Canonical copy is this GitHub repository going forward.

---

## Startup usability (seed vs TUI)

If startup looked stuck on seeding, that step is **`openclaw agent` running the model**, not the TUI. It can take a long time with little output.

Separately, when `FACTORY_OPEN_TUI=1`, **`openclaw tui` blocks** until you exit the TUI.

**Mitigations:**

1. `run-factory-setup.sh` defaults `FACTORY_OPEN_TUI=0`.
2. `start-factory.sh` prints clearer progress/timeout messaging during seed.
3. Seed marker is written only after a successful seed.
4. Issue write-up: [`docs/issues/FM-0100-seed-hang-usability.md`](docs/issues/FM-0100-seed-hang-usability.md)

---

## Layout on the OpenClaw host

After setup for `FACTORY_PROJECT=my-project`:

```text
~/.openclaw/workspaces/my-project/
  foreman/     foreman workspace (floor boss)
  spec/
  implement/
  verify/
  ship/

Agents:
  my-project-foreman
  my-project-spec
  my-project-implement
  my-project-verify
  my-project-ship
```

Product code still lives in **your product git repo** (often attached via `FACTORY_GITHUB`). This maker repo is about **factory tooling and process**.

---

## Safety defaults

- No cron / unsolicited background work unless you explicitly enable it.
- Foreman should ask (or be told) before spawning workers.
- No ship/publish without **explicit** human approval.
- Never commit secrets, tokens, or private credentials.
- Verify is independent of implement; testing lives under verify for v0.

---

## Import an existing factory

Use this when the factory already exists on another machine. From this host, a project name is enough: the script pulls `openclawvm-staging:workspaces/<project>` (read-only rrsync rooted at `~/.openclaw`) into a temp dir, imports it, and deletes the temp dir.

Role workspaces are copied. Chats, agent sqlite, tokens, virtualenvs (`.venv`, `venv`), and the other host's `openclaw.json` stay behind. Agents are registered here with paths on this machine. An existing agent that already points somewhere else is not retargeted.

The product codebase is cloned into `~/code/dev/<repo>`. The clone uses the token in `~/.config/openclaw/github_token` (one line, mode `600`, never committed). Staging SSH cannot read `~/code` on the other machine.

By default the import clones `https://github.com/rpgrimm/<project>.git` with `~/.config/openclaw/github_token`, then creates a private `https://github.com/wbs-vern/<project>.git` and pushes to it with the gateway's GitHub login (`wbs-vern`). The local `origin` is the `wbs-vern` repo. `rpgrimm/<project>` stays as `upstream`. The factory seed marker is updated to `wbs-vern/<project>`.

`FACTORY_IMPORT_SKIP_PUSH=1` clones only. `FACTORY_IMPORT_SKIP_CODE=1` skips both. If the factory is already imported, `FACTORY_IMPORT_CODE_ONLY=1` does the clone and push and does not touch the workspaces.

```bash
# Preview, then import from the staging VM. Nothing is copied by hand.
FACTORY_IMPORT_DRY_RUN=1 ./import-factory.sh my-project
./import-factory.sh my-project

openclaw gateway restart

# Or import a tree you already have locally:
FACTORY_PROJECT=my-project \
FACTORY_IMPORT_SRC=/path/to/my-project \
./import-factory.sh
```

| Variable | Default | Meaning |
|----------|---------|---------|
| `FACTORY_PROJECT` | argument, or source directory name | Destination project id / agent prefix. |
| `FACTORY_IMPORT_SRC` |  | Local project workspace root. When set, SSH is not used. |
| `FACTORY_IMPORT_SSH` | `openclawvm-staging` when only a project name is given | `user@host`. Do not set both SRC and SSH. |
| `FACTORY_IMPORT_REMOTE` | `workspaces/$FACTORY_PROJECT` on staging; `~/.openclaw/workspaces/$FACTORY_PROJECT` on other hosts | Remote path. Staging's rrsync root is already `~/.openclaw`. A custom value is literal (`~` is not expanded). |
| `FACTORY_IMPORT_DRY_RUN` | `0` | `1` print the plan only. The download still uses a temp dir, then deletes it. |
| `FACTORY_IMPORT_FORCE` | `0` | `1` allow merging into an existing destination, and allow importing `openclaw-factory-builder` itself. Never retargets an agent. |
| `FACTORY_IMPORT_MAP_LEGACY` | `1` | Copy legacy `factory/` to `foreman/` when `foreman/` is absent. |
| `FACTORY_IMPORT_SKIP_CODE` | `0` | `1` do not clone the product repo. |
| `FACTORY_IMPORT_CODE_ONLY` | `0` | `1` only clone the product repo for a factory already imported here. |
| `FACTORY_BASE_DIR` | `~/code/dev` | Parent directory for the product clone. |
| `FACTORY_GITHUB` |  | `owner/repo` source override. Wins over `FACTORY_IMPORT_CODE_OWNER`. |
| `FACTORY_IMPORT_CODE_OWNER` | `rpgrimm` | Clone `https://github.com/<owner>/<project>.git` with `github_token`. |
| `FACTORY_IMPORT_PUSH_OWNER` | `wbs-vern` | Create and push `https://github.com/<owner>/<project>.git` with the gateway GitHub login. |
| `FACTORY_IMPORT_SKIP_PUSH` | `0` | `1` clone only. Do not create or push. |

Details: [`docs/issues/FM-0103-import-factory.md`](docs/issues/FM-0103-import-factory.md).

---

## Delete / retire a factory

Renaming `~/.openclaw/workspaces/<project>` is **not** enough. Agent ids stay in `openclaw.json` (`agents.list`), under `~/.openclaw/agents/`, and often in other agents' `subagents.allowAgents`.

Also: plain `openclaw agents delete` will try to **trash the workspace**. For a factory teardown we want the opposite default — keep the tree, scrub config.

```bash
# Preview
FACTORY_PROJECT=my-project FACTORY_DELETE_DRY_RUN=1 ./delete-factory.sh

# Retire: move workspace to my-project.deleted-<timestamp>, remove agents from config
FACTORY_PROJECT=my-project ./delete-factory.sh

# If you already moved the tree (e.g. my-project.fail0):
FACTORY_PROJECT=my-project FACTORY_DELETE_SUFFIX=.fail0 ./delete-factory.sh

openclaw gateway restart
# Remove aside dirs yourself when ready — the script never rm -rf's the project tree.
```

| Variable | Default | Meaning |
|----------|---------|---------|
| `FACTORY_PROJECT` | required | Project id / agent prefix |
| `FACTORY_DELETE_SUFFIX` | `.deleted-<timestamp>` | Suffix for aside workspace + agent state dirs |
| `FACTORY_DELETE_DRY_RUN` | `0` | `1` print actions only |
| `FACTORY_WORKSPACE_SRC` | auto | Explicit path if the tree was already moved |
| `FACTORY_DELETE_KEEP_AGENTS_STATE` | `1` | Move `~/.openclaw/agents/<id>` aside instead of letting delete trash it |
| `FACTORY_DELETE_MOVE_WORKTREES` | `1` | Also aside `~/.openclaw/factory-worktrees/<project>` when present |
| `FACTORY_DELETE_FORCE` | `0` | Required to delete `openclaw-factory-builder` itself |

Details: [`docs/issues/FM-0102-delete-factory.md`](docs/issues/FM-0102-delete-factory.md).

---

## Docs in this repo

- [`docs/CURRENT_STATE.md`](docs/CURRENT_STATE.md) — inventory of what existed on first planning day
- [`docs/PRODUCT_PLAN.md`](docs/PRODUCT_PLAN.md) — draft product plan
- [`docs/BACKLOG.md`](docs/BACKLOG.md) — prioritized backlog
- [`docs/STATUS.md`](docs/STATUS.md) — short status snapshot
- [`docs/issues/FM-0100-seed-hang-usability.md`](docs/issues/FM-0100-seed-hang-usability.md) — seed/TUI hang
- [`docs/issues/FM-0101-rename-factory-to-foreman.md`](docs/issues/FM-0101-rename-factory-to-foreman.md) — coordinator rename
- [`docs/issues/FM-0102-delete-factory.md`](docs/issues/FM-0102-delete-factory.md) — retire/delete factory (config scrub + move aside)
- [`docs/issues/FM-0103-import-factory.md`](docs/issues/FM-0103-import-factory.md) — import a factory workspace from another machine

---

## Status

Early. Scripts are real and used on the OpenClaw host; this repo is the versioned home. Richer factory templates (`.factory/` contracts, triage role, upgrade tooling) are on the backlog. We improve this maker the same way it will improve other factories: small slices, explicit approval to publish.
