# Architecture decision records

Each file records one significant decision. Copy `0000-template.md` for a new
one. An accepted ADR changes only by a new ADR that supersedes it.

## Index

| ADR | Decision |
|---|---|
| 0001 | First release scope and phase order |
| 0002 | Release gates six and seven |
| 0003 | Interim ranking gate and agent-made labels |
| 0004 | Pull-based forum sync |
| 0005 | Meanders does not use DataForSEO |
| 0006 | Meanders never publishes articles |
| 0007 | The second project is out of scope |
| 0008 | mcp-remote bridge for Windows |
| 0009 | OpenSearch is the only vector store |
| 0010 | Apache AGE for the knowledge graph |
| 0011 | Docker Engine with Testcontainers and seven-day pruning |
| 0012 | Source Sans 3 as the interface font |
| 0013 | Drive layout and external backups |
| 0014 | Patent research starts with the family list |
| 0015 | Review skills and hooks before specification approval |
| 0016 | Process decisions for part 17 |

## Where these decisions supersede the brief

The brief in `docs/handoff-brief.md` is an input document and is not edited.
Where an ADR changes it, the ADR wins.

| Brief text | Superseded by |
|---|---|
| Postgres 19 "with pgvector" (topology); pgvector open point | ADR-0009 |
| Knowledge graph on Postgres tables plus JGraphT; open AGE point | ADR-0010 |
| DataForSEO ownership; module 6 "and DataForSEO"; gaps 20 and 54 | ADR-0005 |
| Publishing path (gap 5); open question 6 | ADR-0006 |
| "Decided: all 96 gaps" | ADR-0005 (gaps 20 and 54 withdrawn) |
| Open questions 1 to 14 | ADR-0001 to ADR-0014 |
| Release gates 6 and 7 | ADR-0002 |
