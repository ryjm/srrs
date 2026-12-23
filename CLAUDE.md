# Project Instructions for AI Agents

This file provides instructions and context for AI coding agents working on this project.

## Beads issue tracking

Use `br` (beads_rust) for shared tasks, blockers and follow-up work. Do not maintain a separate TODO list. Use `--json` for programmatic output.

```bash
br ready
br show <id>
br update <id> --claim
br close <id> --reason "Completed"
```

Each checkout has a local SQLite database. Git shares `.beads/issues.jsonl`. After pulling changes, run `br sync --import-only` with no pending local issue changes. After updating issues, run `br sync --flush-only` and review the JSONL diff. Only when authorized, stage `.beads/issues.jsonl` and commit it explicitly. `br` never commits or pushes.

At handoff, report changed files, checks, issue status and any sync errors. Do not commit or push without explicit permission.


## Build & Test

Seer is an Urbit desk under `desk/`; there is no build step. A development
ship mounts the desk and Clay compiles it on commit:

```bash
rsync -a desk/ /path/to/pier/seer/        # copy the desk into the mount
```

```hoon
|commit %seer                             # compile and reload the agent
-test /=seer=/tests ~                     # run the desk tests
```

The MCP alignment canary in `tools/` is plain Node (no dependencies):

```bash
node --test tools/check-ship-alignment.test.mjs                 # hermetic tests
SEER_MCP_URL=http://127.0.0.1:8080/mcp SEER_MCP_COOKIE='urbauth-~sampel=...' \
  node tools/check-ship-alignment.mjs                           # live ship check
```

Compiling `desk/app/seer.hoon` takes about 25 seconds on a dev ship; check one
file at a time rather than rebuilding everything after every edit.

## Architecture Overview

`%seer` (`desk/app/seer.hoon`) is a single Gall agent that owns library state,
review scheduling, evidence snapshots, work records, receipts, and provider
accounts. It serves a server-rendered HTMX interface (`desk/app/seer/index.hoon`)
whose POST routes decode into the same typed `action` union used everywhere
else; MCP tool and prompt definitions (`desk/lib/seer-mcp.hoon`) run as threads
that poke that union and scry bounded JSON reads (`desk/lib/seer-read.hoon`).
Provider sign-in, token renewal, generation, catalog discovery, and web source
fetching are ship-native: the agent issues Iris requests with attempt-scoped
wires and Behn deadlines (`desk/lib/seer-net.hoon`, `desk/lib/seer-oauth.hoon`),
so there is no external worker process. Types live in `desk/sur/seer.hoon`;
validators and packet builders in `desk/lib/seer.hoon`, `seer-evidence.hoon`,
`seer-effects.hoon`, and `seer-learning.hoon`.

## Conventions & Patterns

- When `seer-state` changes, add a new save tag, keep the previous mold,
  migrate it in `on-load`, and test loading the old save. Do not reset
  recognized saves. See [Develop Seer](README.md#develop-seer) for recovery
  from an unrecognized save. The MCP schema version is independent.
- Every mutation, from the browser or MCP, is a `command` with an epoch,
  operation id, and digest, and produces a receipt; do not add side doors.
- Tool names, parameters, and the orientation's capability fields are a
  contract: change `desk/lib/seer-mcp.hoon`, `tools/seer-tool-contract.json`,
  and the README together, then run the canary.
- Track work with `br` (Beads); use `br ready` to find actionable work.
- README claims describe shipped behavior only; SYSTEM_DESIGN.md holds the
  design rationale.
