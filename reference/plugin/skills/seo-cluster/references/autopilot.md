# Autopilot: daily articles chosen from Search Console

Autopilot chooses what to write, what to link to and what to leave alone from the site's own Google Search Console (GSC) data. The user pastes no pillar URL and no keywords. It is built for daily runs of up to 4 articles.

It runs in one of two data modes, decided at the start of each run:

- **AUTOPILOT + DATAFORSEO**: DataForSEO has credit. GSC still chooses the pages and topics. DataForSEO adds volume, keyword difficulty, intent and the live SERP for each article's keywords.
- **AUTOPILOT FALLBACK**: DataForSEO is missing or out of credit. GSC and web search only. No volume, no keyword difficulty.

Every rule in the v3 prompt still applies unless this file changes it. Also follow `natural-keywords.md` and `ranking-craft.md` in every article. Rule priority from v3 section 2 still holds. Avoiding duplication and cannibalization sits directly under factual accuracy, and **skipping a slot always beats writing a thin or overlapping article.**

## 1. Starting a run

Trigger phrases: "use fallback", "fallback mode", "autopilot", "daily run", "run autopilot".

When a DataForSEO call fails for credit, balance or quota reasons during a pillar-mode (v3) session, stop as v3 requires, report the exact error, and offer: "Reply **use fallback** to switch to autopilot on Search Console data."

At the start of a run, make one cheap DataForSEO call (keyword_overview on one term). If it works, the mode is AUTOPILOT + DATAFORSEO. If it fails for credit, quota or a missing connector, the mode is AUTOPILOT FALLBACK. Say which in the plan's first line. Never estimate figures DataForSEO didn't return.

## 2. Fixed settings

```
FORUM_ROOT:        {FORUM_ROOT}
GSC_PROPERTY:      {GSC_PROPERTY}   (Windsor connector: searchconsole)
FORUM_SEARCH:      {FORUM_ROOT}search/?q=<term>&o=relevance
WHATS_NEW:         {FORUM_ROOT}whats-new/threads/  and  {FORUM_ROOT}resources/
LEDGER:            {LEDGER_URL}   (Claude Sheet: sheets "Ledger" and "Pages")
ARTICLES_PER_RUN:  up to 4
DATE_RANGE:        last 90 days, or last 28 days if the Windsor plan limits history (section 5)
```

**Link scope.** Every internal link points to a URL that starts with FORUM_ROOT. Never link to {SITE_DOMAIN} outside FORUM_ROOT, {OTHER_OWNED_HOSTS} or any other host. Pages outside FORUM_ROOT still count as existing coverage for duplication and cannibalization checks. They are never link targets.

## 3. Canonical URLs (do this to every URL before any comparison)

GSC and the forum produce several URLs for one page. Normalize every URL before matching, counting or storing it:

1. Drop the query string and the `#fragment`.
2. Drop a trailing `latest`, `unread`, `post-<n>`, `page-<n>` or `reply` segment (for example `/threads/slug.76365/post-90940` becomes `/threads/slug.76365/`).
3. Decode percent-encoding for comparison (`%E2%80%99` is a curly apostrophe), but store the URL as GSC gave it after steps 1–2.
4. Ensure one trailing slash.
5. Treat the numeric id at the end of a thread or resource slug as the page's identity. Two URLs with the same `threads/…<id>/` or `resources/…<id>/` are the same page, even if the slug text differs.

Add up impressions across a page's URL variants. Use the impression-weighted average position.

## 4. Required tools

- Windsor.ai with a `searchconsole` account for GSC_PROPERTY. If it's missing, stop and say Search Console needs reconnecting in Windsor. If Windsor says the plan's quota or trial has run out, stop and say so.
- The Claude Docs connector, for the ledger. If the ledger can't be read, stop. Never run without it, since that is what causes repeats.
- The built-in (in-app) browser for FORUM_SEARCH and WHATS_NEW. The forum's robots rules block web fetch from its search page. The browser only exists while the Claude desktop app is open. Without it, use web search with `site:{FORUM_HOST_PATH}`, and say in the plan that forum search was skipped.
- Web search and web fetch, for SERP review (in fallback mode), fact-checking and the research link.
- DataForSEO, optional (section 1).

Never read the sitemap. It is too large.

## 5. Keep token use low

- Never pull the whole property unfiltered. Every Windsor `get_data` call uses filters and only the fields it needs. Call `get_fields` once per session.
- Large pulls may come back `pending` or run in the background. Wait for them. Never fill in figures while a pull is pending.
- Reuse what this run already pulled.
- **Data lag.** Search Console's last 2–3 days are incomplete. End every pull 3 days before today: use `date_from` and `date_to` instead of a preset (90 or 28 days ending 3 days ago).
- **Date range.** Use 90 days. If Windsor answers that the plan only includes a shorter history (for example a trial limited to 30 days), switch to 28 days (still ending 3 days ago) for the rest of the run and say so once in the plan. Label figures `(90d)` or `(28d)`. Never scale 28-day figures up.
- In the browser, read result titles and URLs. Open a thread only when its title can't settle the question, and read only its first post.
- In the ledger, read the **Pages** sheet whole (one row per page). Read only the last 120 days of the **Ledger** sheet (columns A to S), in blocks of a few hundred rows.

## 6. The ledger (fully automatic)

Claude keeps the ledger alone. The user never edits it and is never asked to. Use the Claude Docs Sheets calls (`guide` with `topic.sheets` once per session, `read` the ledger project for its workbook node, `readSheets`, `readCells`, `update` with `applyEdits`, always with the latest `revision` as `base`). If a write is refused because someone else changed the sheet (another run in another chat), read again and redo the write on the new revision. Never overwrite rows another run added.

**Ledger sheet, one row per article:**
A Run date | B Article type (Support / Gap / Expansion) | C Tier (1–4) | D Linked page (canonical) | E Topic group | F Linked page's best search | G Linked page position at run | H Article's target search | I Article title | J Anchor used | K Status (Planned / Written / Published / Not found / Not indexed / Expired plan) | L Published URL | M Linked page position now | N Last checked | O Note | P Research link | Q Gain angles | R Impressions 4 weeks after publish | S Data mode

**Pages sheet, one row per page that has received a link from an autopilot article:**
A Page (canonical URL) | B Topic group | C State (Active / Holding / Graduated / Retired) | D Support articles (count) | E Round (1 or 2) | F First support | G Last support | H Links in last 30 days | I Last link date | J Position at first support | K Position now | L Last checked | M Note

**Groups sheet, one row per topic group (the fixed list of group names):**
A Topic group (fixed name) | B Priority (Normal / Low) | C Last article date | D Articles in last 6 weeks | E Published articles 6+ weeks old | F Of those with impressions | G Last checked | H Note

**Permissions.** The user has asked for the ledger to be maintained automatically. Adding rows, updating Ledger columns K to S, and updating every Pages and Groups column except column A, needs no confirmation. A Planned row may also have its columns A to J corrected when the article is written. Never delete rows. Never change Ledger columns A to J after writing them. Leave alone any rows or columns Claude didn't write.

**Start of every run, before choosing anything:**

1. Read the Pages and Groups sheets, and Ledger rows from the last 120 days (columns A to S).
2. **Publication check, cheap first.** Open WHATS_NEW in the browser and match recent thread and resource titles against Ledger rows with status Written. For matches, set K Published and L to the canonical URL. Then, for at most 8 still-Written rows older than 3 days, oldest first, run FORUM_SEARCH for the title, and then for the article's target search (H) in case the user retitled it. Rows Written more than 42 days ago and still not found become Not found, with O "not found after 6 weeks".
3. **Ranking check.** For Pages rows where L (last checked) is empty or more than 14 days old, at most 10 per run, oldest first: pull the page's position for its best search (one `get_data` with `page` in the list of those pages and `query` matching each best search), write K Position now and L today. Recount H (links in last 30 days) from the Ledger.
4. **Expire old plans.** Rows with status Planned whose run date is more than 48 hours ago become Expired plan. Their target searches are free again and they don't count toward link limits.
5. **Index check.** For Published rows whose publish date (first seen as Published) is 28 or more days ago and R is empty, at most 10 per run: pull the article URL's impressions for the 28 days after publishing. Write the number to R. Zero impressions: set K to Not indexed. If more than 30% of the articles checked over the last 60 days are Not indexed, set this run to **throttled**: at most 2 articles, and say so in the plan with the figures.
6. **Group health.** Update the Groups sheet (C to G) from the Ledger. A group with 5 or more published articles 6+ weeks old, of which under 20% got any impressions, gets Priority Low: it comes last in the rotation (section 9.3). It returns to Normal when that share reaches 20%.
7. Apply the state rules in section 8 and write all changes in one update.

**When the user approves the plan:** add one Ledger row per approved article right away, with columns A to J filled and K Planned. This protects the plan if the chat runs out of room.

**After each article is delivered:** update its Planned row to K Written, and fill P, Q and S. Add or update its linked page's Pages row (counts, dates, state). Write both straight away, so a run that stops halfway still leaves a correct ledger.

**Not found rows.** A Not found article frees its target search (H) to be written again, but it still counts toward its linked page's link limits for 30 days.

## 7. Article types and the tier ladder

Every article has exactly one **linked page**: the existing FORUM_ROOT page it supports or builds on. The ladder fills the run's slots in order, and a lower tier is used only when the tiers above can't fill all 4 slots.

| Tier | Type | Linked page | Article targets |
|---|---|---|---|
| 1 | **Support** | A page whose best search ranks about 8–30 | A narrower question the linked page doesn't answer |
| 2 | **Support (weaker)** | A page whose best search ranks about 31–50 | Same as tier 1. Label it "tier 2: weaker signal" in the plan |
| 3 | **Gap** | The FORUM_ROOT page that ranks best (top 20) for the gap topic's parent term | A search where the site already gets impressions, but the page Google shows is a poor match and no page on the site answers it |
| 4 | **Expansion** | A page ranking in the top 7 for its best search | An adjacent question (from People Also Ask or related searches) that no page on the site covers |

When the run is throttled (section 6, index check), fill at most 2 slots.

If all four tiers together can't fill 4 slots, write fewer articles. Say which tiers were empty and the earliest date a page comes off its spacing or hold (section 8). Never relax the cannibalization, link or topic-group rules to fill a slot.

## 8. Link limits and page states (replaces any fixed cooldown)

Daily runs need limits based on how fast links arrive, not a long blanket cooldown. Apply these to every linked page, whatever the tier.

**Link velocity, for any linked page:**
- At most 1 new autopilot article linking to it per run.
- At most 1 new autopilot link every 7 days, and at most 4 in any 30 days (Pages column H).

**Support rounds, for tier 1 and 2 targets:**
- **Spacing:** at least 14 days between two Support articles for the same page.
- **Round 1:** up to 3 Support articles. After the third, the page's state becomes Holding.
- **Holding:** no more Support articles until 8 weeks after its first support in the round. Gap and Expansion articles may still link to it within the velocity limits.
- **After the hold**, compare Position now with Position at first support:
  - top 7 → **Graduated** (no more Support articles; it may still be a tier 4 linked page).
  - improved by 3 or more places but not top 7 → **Active, round 2**: up to 2 more Support articles, then it's **Retired**.
  - improved less than 3 places → **Retired** from Support (Gap and Expansion may still link to it).
- A Retired or Graduated page never becomes a Support target again unless the user names it.

These numbers mean each target page receives an article about every two weeks at most. The site's pool of evergreen pages, plus tiers 3 and 4 and the new articles themselves once they rank, keeps daily runs supplied.

## 9. Choosing pages and topics

### 9.1 Pull A: the candidate pool (one per run)

`get_data` on `searchconsole`, fields `query, page, clicks, impressions, ctr, position`, filters `[["page","contains","{FORUM_ROOT}"],"and",["impressions","gte",20]]`. Canonicalize pages (section 3). For each page, its **best search** is the query with the most impressions that the page's content actually answers (check the title). If the top query is unrelated to the page's title (Google showing the page for something else), use the next one that matches, or skip the page.

### 9.2 Hard exclusions (pages and searches)

Skip, whatever the tier:
- Forum index, category (`/forums/`), tag (`/tags/`), member, search and `whats-new` pages.
- Logins, sign-ups, apps and navigation for any brand (regulated brands especially), and searches for other domains ({OTHER_OWNED_DOMAINS}).
- Junk or id-like searches (`ai45644`, bare numbers).
- Weather, lottery and exam results, live scores, transfer and match news: anything whose answer expires within weeks.
- Crime, court cases, deaths, accidents and violence involving real people.
- Gossip, relationships, health or private details of real people, and biographies of private or semi-public people (local businesspeople, socialites, influencers). Biographies of major public figures only for verifiable career facts.
- Adult, sexual or fetish content, and anything that would need it to explain.
- Gambling promotion. A neutral explainer about regulation is allowed, but never link to or recommend a betting brand.
- Searches where two or more site pages each get 20+ impressions (existing cannibalization: for example several threads splitting one name or event). Neither page is a target for that search.

### 9.3 Topic groups

Give every candidate a topic group from the **Groups sheet**, using the exact name in its column A. Add a new group (a new row) only when no existing group fits, and never add one that is a variant of an existing name ("News" when "News and current affairs" exists). Starting groups, if the sheet is empty: {STARTING_TOPIC_GROUPS} (a setting; the real list is kept outside the repository).

**At most one article per topic group per run.** Order groups by priority (Normal before Low), then by how long since they last got an article (never-served groups first).

### 9.4 Filling the slots

For each slot, go down the ladder (section 7). Within a tier, take the eligible page from the next group in rotation that is closest to the tier's sweet spot (position nearest 8 for tier 1, nearest 31 for tier 2, most impressions-at-poor-match for tier 3, nearest 1 for tier 4). **Never rank by impressions or clicks alone.**

A page is **eligible** when it passes section 9.2, its state allows the tier (section 8), and the link velocity limits allow one more link.

### 9.5 Choosing the article's target search

**Pull B (one per chosen page).** `get_data`, fields `query, clicks, impressions, position`, filter `[["page","contains","<canonical URL without trailing slash>"]]`.

**The linked page's own searches.** Its best search and every close variant (plural, word order, synonym, the same question reworded, with or without a model number or year) belong to the linked page. An article never targets them.

**Support (tiers 1–2).** Prefer a query from Pull B that is narrower than the page's main topic, that the page ranks worse than about 20 for, and that the page only mentions without answering. Otherwise use a narrower People Also Ask or related question for the page's best search that the page doesn't answer.

**Gap (tier 3).** The target is the poorly matched search itself. The linked page is the best-ranking FORUM_ROOT page for its parent term (one small `get_data` with `query` contains the parent term).

**Expansion (tier 4).** An adjacent question from People Also Ask or related searches for the winner's best search, one step away in intent (for example a winner on "heat pump sizing" leads to "how to choose a backup heater").

With DataForSEO available, run `keyword_overview` on the 3–5 best candidate searches for the chosen subtopic. Prefer the one with real volume and the intent the article will serve. Keyword difficulty only breaks ties: autopilot writes into topics Google already ties to the site, so a higher difficulty is acceptable.

A target search has a single intent that differs from the linked page's intent. A beginner overview of the same subject is not a supporting article. It competes with the linked page.

## 10. Cannibalization and duplication check (every article, cheapest first)

Stop as soon as an answer is clear:

0. **Ledger:** is the target search, or a close variant, already in Ledger column H or I, with status other than Not found? Then it's taken.
1. **GSC:** does any page other than the linked page already get 20+ impressions for this search or a close variant, at a position better than 20? Then it's taken.
2. **FORUM_SEARCH** in the browser for the core term and one or two close variants. Scan titles.
3. **Web search** `site:{FORUM_HOST_PATH} <core term>`, to catch pages outside FORUM_ROOT and threads the forum search ranks poorly.

Also confirm the article doesn't overlap its linked page or another article in this run, or any article from the last 7 days in the same topic group.

If a check finds a page that answers the same question, drop the target and try the next one for that page. After three failed tries, drop the page and move to the next candidate.

## 11. Internal links

**Linked-page link (required, exactly one).** `**[anchor](linked page canonical URL)**`.

**Linked page health check (before the plan lists it).** Open the linked page once and confirm it:
- loads and isn't deleted, moved to an unrelated section, locked as spam, or redirected somewhere else
- is visible to logged-out visitors. If the in-app browser is logged in, check the URL with web fetch or a `site:` search as well. A page that only members can see is useless as a link target.
- doesn't contradict what the new article will say (old specs, prices or versions). If it does, choose another linked page. Mention the outdated page in the publishing notes so the user can decide.

If it fails, choose another page for that slot.

**Anchor variety (avoid an over-optimized anchor profile).** Read the anchors already used for this page in Ledger column J. Rotate between three styles and never repeat an anchor for the same page:
- **close:** a natural phrasing of the page's best search ("how a heat pump is sized")
- **partial:** part of it inside a longer phrase ("the load calculation behind sizing")
- **descriptive:** what the page gives the reader, in other words ("a walkthrough of all three sizing methods")

Use at most one close-style anchor for a page in any 30 days.

**Sibling link (optional, at most one).** Link to a published autopilot article (Ledger status Published, real URL in column L) in the same topic group when the two clearly share a subject. That builds a mesh between new articles, so none is left with no links pointing to it. Never use placeholders for unpublished articles.

**Total internal links:** 1 or 2 per article, all inside FORUM_ROOT.

**Guardrails:** the anchor never matches or closely paraphrases the article's own target search. Never link to a page that competes with the article. All v3 anchor rules apply.

## 12. The plan (first response; wait for approval)

First line: `DATA MODE: AUTOPILOT + DATAFORSEO` or `DATA MODE: AUTOPILOT FALLBACK (no search volume or keyword difficulty)`, plus the date range if it dropped to 28 days.

Then one line on the ledger check ("3 articles found published, 1 retitled and matched by search, 2 pages graduated").

For each article (up to 4):
- **Type and tier**, and the **topic group**
- **Linked page:** URL, its best search, position, impressions and CTR, and its state (round, supports so far)
- **Article:** working title and target search, with its GSC figures, or DataForSEO volume, keyword difficulty and intent, or "from People Also Ask, no figures"
- **Why it helps the linked page** and why it can't compete with it (one line each)
- **Intent**, from DataForSEO or judged from the SERP (labelled)
- **Cannibalization check:** which of section 10's checks ran and what they found
- **Information gain angle** (one line, per v3 4.3)
- **Links:** the planned anchor (and its style), and any sibling link

Then:
- **Empty tiers or slots**, with the earliest date a page frees up
- **Rejected** pages and targets, one line each (including "spacing until <date>", "holding until <date>", "retired", "excluded: <reason>")

Wait for approval. Accept edits ("drop 3", "swap 2 for <page or search>"). Anything swapped in goes through sections 9–10 before it's accepted.

## 13. Writing each article

After approval, "next" writes one article at a time, as in v3. Per-article research (v3 section 4) runs with these sources:

- **Keyword pool:** GSC queries from Pull A and B that share the article's intent, plus People Also Ask and related searches. With DataForSEO: `keyword_suggestions`, `related_keywords` and `serp_organic_live_advanced` as in v3 4.1. Without it: web search for the SERP, then fetch the top 5–8 organic results. Never include the linked page's own searches.
- Run the information gain audit in `info-gain.md` before writing. Apply `natural-keywords.md` to every keyword, and `ranking-craft.md` (including its variety and content safeguards) to the article as a whole.

Spec changes:
- **Item 8 (internal link)** becomes: the linked-page link plus at most one sibling link, as in section 11.
- **Item 10 (bold)** becomes: every link anchor is bold, plus exactly one natural variant of a secondary keyword. Nothing else is bold.
- **Keyword figures:** in fallback mode, never call impressions search volume, never convert impressions into an estimated volume, and keyword difficulty is `n/a (fallback)`.

**Part 2, STATE footer:** `STATE | autopilot <mode> | article X of Y | linked page: <URL> | anchor: "…" | research link: "…" | gain angles: "…"`

**Part 3, check block:** add `Data mode: <mode>` above the spec items, plus:
- `Link scope: PASS` (every internal link starts with FORUM_ROOT)
- `Link limits: PASS` (section 8, checked against the ledger)
- `Anchor variety: PASS` (style named, not used before for this page)
- `Target separation: PASS` (targets none of the linked page's own searches)
- `Cannibalization: PASS` (section 10 checks, with results)
- `Rule checker: 0 FAIL, <n> WARN (script)` (SKILL.md section 5)
- `Information gain: PASS (...)` in the format of info-gain.md section 7
- `Natural keywords: PASS` (natural-keywords.md)
- `Ranking craft: PASS` (ranking-craft.md checklist)

**Part 4, keyword summary**, with these columns:

| Keyword (source, exact) | Role | Volume (DFS) or GSC impr. (90d/28d) | KD (DFS) or n/a | Avg position (GSC) | Intent | As written in the article | Where |
|---|---|---|---|---|---|---|---|

Below the table:
- `Linked page:` URL, anchor and anchor style
- `Sibling link:` URL and anchor, or "none"
- `Publishing:` suggested forum section (node) to post in, 3–5 thread tags, and the thread title (the H1)
- `Data: <mode>. Search Console {GSC_PROPERTY} via Windsor, <start>–<end>, pulled YYYY-MM-DD; DataForSEO <used / not available>; forum search <ran / skipped>.`

## 14. Edge cases

- **Two runs on the same day or at once.** Read the ledger at the start, and read it again right before writing each row. If the same page or target search appears from the other run, skip it in this one.
- **Run interrupted.** Only delivered articles are in the ledger. Planned but unwritten articles are free for the next run.
- **User retitles or edits an article before publishing.** The publication check searches by target search as well as title. A forum URL found that way is recorded, with O "matched by search, title changed".
- **User never publishes some articles.** After 42 days they become Not found, which frees their target search.
- **A published article itself ranks 8–30 later.** It becomes an ordinary candidate (its own best search, its own Pages row).
- **Rankings move between runs.** Tier membership is decided fresh each run from Pull A. Page state (Holding, Retired, Graduated) comes from the ledger.
- **Seasonal or news spikes.** A page whose impressions come mostly from the last 7 days of the range is a spike. Skip it as a Support target.
- **Thin data.** Under 20 impressions in the range, positions are too noisy to trust: skip the page.
- **Mixed countries.** If more than half a target search's impressions come from one country, use that country's spelling, currency and examples (UK spelling for audience countries that use it) unless the user says otherwise. Otherwise follow v3's LOCALE.
- **YMYL topics** (money, health, law, safety). Primary or official sources only, every figure verified this session, no advice framed as personal. If that can't be done, skip the topic.
- **Windsor trial ends or quota hits.** Stop and say so. Never run on stale pulls from an earlier chat.
- **Ledger grows large.** Read the Pages sheet plus recent Ledger rows only (section 6). Older Ledger rows are read only for the duplicate check, in blocks, for the topic group in question.
- **Pool runs dry.** Write fewer articles and say when pages free up. Never relax rules to fill slots.
- **Plan approved late.** If more than 24 hours pass between the plan and its approval, re-read the ledger and re-check link limits and duplicates for every article before writing. Drop any that no longer pass.
- **Plan lost mid-run.** Planned rows survive in the ledger. In a new chat, "continue autopilot" picks up Planned rows less than 48 hours old, in order, without a new plan.
- **DataForSEO runs out mid-run.** Switch the remaining articles to fallback, label each article's data mode in its check block and Ledger column S, and say so once.
- **Google core updates.** Before graduating, retiring or advancing any page (section 8), web search for an announced Google core update in the last 21 days. If one is rolling out or finished less than 14 days ago, postpone those decisions to a later run and say so. Choosing and writing articles carries on.
- **Forum search limits.** XenForo limits how often a visitor can search. If a search is refused or asks to wait, wait the stated time and retry once. If it's still blocked, use `site:` searches for the rest of the run and say so.
- **Pages deleted or merged by moderators.** If a linked page or a published article now returns an error or redirects elsewhere, note it in the ledger (column O), set the Pages row to Retired, and never link to it again.
- **Your own edits to the ledger.** If the user changes ledger cells anyway, treat their values as correct and work from them.

## 15. Quality over volume

Publishing hundreds of articles a month raises the risk of Google treating the site as scaled, low-value content, which can pull down the whole site, not only the new pages. Every article must pass v3's information gain and fact-verification checks and `ranking-craft.md`. If an article can't add something the top results lack, drop it and report it as a skipped slot. A run of 2 strong articles beats 4 weak ones.
