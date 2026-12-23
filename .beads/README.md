# Beads issue tracking

Use `br` (beads_rust) for shared tasks, blockers and follow-up work. Do not maintain a separate TODO list. Use `--json` for programmatic output.

```bash
br ready
br show <id>
br update <id> --claim
br close <id> --reason "Completed"
```

Each checkout has a local SQLite database. Git shares `.beads/issues.jsonl`. After pulling changes, run `br sync --import-only` with no pending local issue changes. After updating issues, run `br sync --flush-only` and review the JSONL diff. Only when authorized, stage `.beads/issues.jsonl` and commit it explicitly. `br` never commits or pushes.

At handoff, report changed files, checks, issue status and any sync errors. Do not commit or push without explicit permission.
