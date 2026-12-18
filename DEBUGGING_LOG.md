# Debugging log

A record of real issues I've diagnosed and fixed while building these labs, newest first. Each entry uses the same five-step structure.

| # | Date | Lab | Symptom (one line) | Root cause (one line) |
| --- | --- | --- | --- | --- |
| _(entries added as I work through the labs)_ | | | | |

---

## Entry template

Copy this block for each new entry.

```markdown
## NNN — <short title>

- **Date:** YYYY-MM-DD
- **Lab / week:** e.g. python/etl (week 5)
- **Tools used:** e.g. VS Code debugger, pdb, Postman, SSMS execution plan, Chrome DevTools

### 1. Symptom
What I saw: exact error text, wrong number, timeout, screenshot.

### 2. Hypotheses
1. Most likely cause, and why
2. Next most likely
3. Outside chance

### 3. Isolation
The steps I took to narrow it down and what each one ruled in or out.

### 4. Root cause and fix
What was actually wrong, and the change I made (link the commit).

### 5. Prevention
The test, validation, log line or alert I added so it can't recur.

### Interview version (30 seconds)
One-paragraph STAR summary.
```
