# Cross-part conflicts

Conflicts that one agent found in a part owned by another. The lead agent resolves them.

| Part | Other part | Conflict | Suggested fix |
|---|---|---|---|
| 9, 2, 5, 8 | Method records C6.9, C13.1, C13.4, C18.10, C19.2–C19.4, C19.6–C19.9, C20.5 | The method records name settings that parts 9, 2, 5 and 8 own, with different names or ranges | Keep the records' names for now and align before the method code (ADR-0084); tracked in part 18 |

All earlier conflicts were resolved in the closing pass; the method setting
ownership row is open under ADR-0084 and part 18.
