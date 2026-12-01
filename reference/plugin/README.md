# SEO Cluster Writer

Writes SEO articles for {FORUM_ROOT} with live keyword data, web research and fact-checking, built around the "SEO topical cluster writer, v3" prompt. Two modes:

- **Pillar mode:** you give a pillar URL; Claude plans a cluster from DataForSEO data and writes it one article at a time.
- **Autopilot:** Claude picks up to 4 articles a day from your Search Console data, checks them for cannibalization, links them into the forum, and keeps a ledger so daily runs never repeat. Uses DataForSEO when it has credit and Search Console alone when it doesn't.

## Setup (Claude desktop app recommended)

1. **DataForSEO** (optional for autopilot): sign up at dataforseo.com, add credit, then in Claude open Customize → Connectors → Add custom connector, paste `https://mcp.dataforseo.com/mcp`, and sign in.
2. **Search Console** through the Windsor.ai connector, property {GSC_PROPERTY}. A paid Windsor plan gives 90 days of data; the trial gives 28.
3. **Claude Docs** connector on (for the ledger sheet).
4. **Web search and web fetch** on.
5. Run in the **Claude desktop app** so the in-app browser can search the forum. On the web, Claude uses site: searches instead.

## Autopilot

Say **autopilot** (or "daily run", or "use fallback"). Claude then:

1. Checks the ledger: which past articles are live on the forum, and how their linked pages rank now.
2. Fills up to 4 slots from a ladder: support articles for pages ranking 8–30, then 31–50, then gap articles for searches no page answers well, then expansion articles around pages already in the top 7. One article per topic group per run.
3. Checks every target for cannibalization (ledger, Search Console, forum search, site: search).
4. Proposes the plan and waits for your approval, then writes one article per "next".

Link limits keep it natural at daily volume: a page gets at most one new article every 7 days and 4 in 30 days; support articles for one page are 14+ days apart, 3 per round, then the page rests until 8 weeks after its first support, after which it graduates, gets a second round, or retires. Anchors rotate and never repeat for a page.

The **Fallback run ledger** ({LEDGER_URL}) is maintained by Claude alone.

Quality comes first: every article passes an information gain audit against what readers have already seen (top results, People Also Ask and your own pages), Claude skips a slot rather than write a thin or overlapping article, and runs throttle to 2 articles if new articles stop getting indexed.

## Pillar mode

1. Give your pillar URL and existing article URLs (or "none"), and say "go". Location defaults to the US.
2. Review the plan (check the volumes and difficulty scores), approve or edit it, then say "next" for each article.
3. Ask for a "handover" on clusters over about 4 articles, and a "clean copy" to publish.

## Contents

- `skills/seo-cluster/SKILL.md`: both modes
- `skills/seo-cluster/references/v3-prompt.md`: the v3 prompt, unchanged
- `skills/seo-cluster/references/autopilot.md`: autopilot rules, ledger, link limits, edge cases
- `skills/seo-cluster/scripts/check_article.py`: rule checker run on every draft (word count, structure, links, bold, punctuation, banned words and patterns, rhythm, reading level)
- `skills/seo-cluster/references/info-gain.md`: clean-room information gain audit (both modes)
- `skills/seo-cluster/references/natural-keywords.md`: turning raw queries into natural language
- `skills/seo-cluster/references/ranking-craft.md`: SERP matching, entity coverage, snippets, publishing notes

## Placeholders in this copy

This copy of the plugin files keeps the original logic. The repository must not
identify the owner's sites (ADR-0019), so these tokens replace real values.
The real values live in encrypted settings outside the repository.

| Token | Meaning |
|---|---|
| `{SITE_DOMAIN}` | The site's domain |
| `{FORUM_ROOT}` | The forum's root URL, with a trailing slash |
| `{FORUM_HOST_PATH}` | The forum host and path without the scheme, for `site:` searches |
| `{GSC_PROPERTY}` | The Search Console property |
| `{LEDGER_URL}` | The link to the ledger sheet |
| `{OTHER_OWNED_HOSTS}` | Other hosts of the owner's that count as existing content |
| `{OTHER_OWNED_DOMAINS}` | Other owned domains to skip as targets |
| `{STARTING_TOPIC_GROUPS}` | The starting list of topic groups |

The script `skills/seo-cluster/scripts/check_article.py` is a reference file
only. It isn't runnable as-is, because its default forum root and one test
use the literal placeholder, and Meanders never runs Python.
