# Agent Instructions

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

## Non-Interactive Shell Commands

**ALWAYS use non-interactive flags** with file operations to avoid hanging on confirmation prompts.

Shell commands like `cp`, `mv`, and `rm` may be aliased to include `-i` (interactive) mode on some systems, causing the agent to hang indefinitely waiting for y/n input.

**Use these forms instead:**
```bash
# Force overwrite without prompting
cp -f source dest           # NOT: cp source dest
mv -f source dest           # NOT: mv source dest
rm -f file                  # NOT: rm file

# For recursive operations
rm -rf directory            # NOT: rm -r directory
cp -rf source dest          # NOT: cp -r source dest
```

**Other commands that may prompt:**
- `scp` - use `-o BatchMode=yes` for non-interactive
- `ssh` - use `-o BatchMode=yes` to fail instead of prompting
- `apt-get` - use `-y` flag
- `brew` - use `HOMEBREW_NO_AUTO_UPDATE=1` env var
