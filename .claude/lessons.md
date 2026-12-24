# Lessons

Mistakes made by the AI, corrections from the user and pitfalls hit in this project, for later sessions. At session start a hook injects the **headings** below as an index (headings only, not bodies); Claude reads an entry's body when it is relevant.

## Rules

- Record entries with `/lesson`, not by hand.
- **If a tool can enforce it, do not only write it here.** Priority: lint / hook / test > a rule in `.claude/rules/` or `.claude/CLAUDE.md` > an entry here. Mark converted entries "enforced".
- Write the heading as "<situation> → <what to do>" on one line; the index shows headings only, so the heading alone must tell whether the entry is relevant.
- Record only lessons that will be reused; not one-off problems.
- `/rules-audit` cleans up periodically: enforced entries may be deleted, stale ones must be.

## Format

```
## <situation> → <what to do>
- Date: YYYY-MM-DD
- What happened: the mistake or the user's correction
- Root cause: why it went wrong
- What to do: the right approach, ideally with a command or code location
- Enforced: by <lint rule / hook / test / rule file> | record only
```

<!-- Entries below; add new entries at the top -->
