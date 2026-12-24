---
name: lesson
description: Record a reusable lesson (a mistake by the AI, a correction from the user, a pitfall) in .claude/lessons.md, and decide whether it can become a lint rule, hook, test or rule.
when_to_use: After the user corrects you; when the same problem happens a second time; after finding a non-obvious root cause; when the user says "write this down / don't do that again".
argument-hint: "[what to record; empty means summarize from this conversation]"
allowed-tools: Read, Grep, Edit, Write
---

# Record a lesson: $ARGUMENTS

1. **Is it worth recording?** Only if it will come up again in similar situations. Do not record one-off typos or general knowledge unrelated to this project, and tell the user why.
2. **Deduplicate**: search `.claude/lessons.md` for a similar entry. If there is one, extend or correct it instead of adding a new one.
3. **Can it be enforced?** Choose the highest level that works:
   - a lint rule, a hook (`.claude/hooks/`) or a test: for mistakes that can be detected mechanically
   - a rule in `.claude/rules/*.md` or `.claude/CLAUDE.md`: for conventions that need judgement but have a clear scope
   - an entry in `.claude/lessons.md` only: for experience that needs context to understand

   Show the user the exact change to lint, hooks or rules and get confirmation before making it.
4. **Write the entry** in the format of `.claude/lessons.md`, at the top of the entries. The heading is one line, "<situation> → <what to do>"; "What happened" and "Root cause" state facts, not platitudes.
5. **Report** what was recorded and where it was enforced.
