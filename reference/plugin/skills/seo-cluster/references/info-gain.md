# Information gain audit (pillar mode and autopilot)

**Clean-room note.** This method is an independent design. It starts only from the general, widely discussed idea that a page is more useful when it tells a reader something they haven't already read elsewhere on the same topic. It does not reproduce, follow or paraphrase any patent's claims, models, scoring formulas or wording, and it makes no claim about how any search engine ranks pages. Never describe this audit as Google's method, and never mention it in an article.

This audit replaces nothing in v3. It is how v3 section 4.3 (information gain check) and the check block's `Information gain` line are carried out in both modes. It runs for every article, with DataForSEO or without.

## 1. Build the "already seen" set

The reader of this search has probably already seen:

1. **The SERP:** the top 5–8 organic results for the article's target search (from DataForSEO's SERP call, or web search plus fetch in fallback). Skip results that are forums with no content, video-only pages or pages that won't load, and note how many were usable. Fewer than 3 usable pages: widen to the next results until there are 3, or flag the node as low-confidence.
2. **SERP features:** the People Also Ask answers and any featured snippet shown on the results page, when the data includes them.
3. **The site itself:** the linked page (autopilot) or the pillar (pillar mode), plus the site's own published articles in the same topic group from the last 90 days (autopilot ledger) or EXISTING_ARTICLE_URLS (pillar mode). The site must not repeat itself any more than it repeats others.

Read each seen page once. Work from its main content only, ignoring navigation, ads and comments.

## 2. Break the seen set into claims

From each seen page, list its **claims**: single statements of fact, advice, number, cause, comparison, step or warning, each reduced to one short plain line. Compare meanings, not wording: "a heat pump moves heat instead of making it" and "heat pumps relocate warmth rather than generate it" are the same claim.

Merge identical claims across pages and count how many seen pages contain each:

| Seen in | Label |
|---|---|
| 3 or more pages | **consensus** |
| 1–2 pages | **thin** (covered, but most readers may have missed it) |
| the site's own pages | **site-owned** (the site already says it; the article mentions it only to link, never re-explains it) |

Keep this claim map in working notes only. It never appears in the article or the user output, except the counts in the check block.

## 3. Find the gain claims

A **gain claim** is a claim the article will make that appears in none of the seen pages. Look for them, in this order of strength:

1. **A precise figure or spec from a primary source** that the seen pages round off, misstate or skip (an official spec sheet, a standards document, a regulator's page, a manufacturer's manual).
2. **A correction:** a common claim in the seen set that a primary source shows to be wrong or out of date. State the correct version plainly, without naming who got it wrong.
3. **A failure mode, trade-off or cost** the seen pages leave out.
4. **A worked scenario with real, verified numbers** where the seen pages stay abstract (never invented experience: v3 rule 1).
5. **The next question:** what a reader who has read the seen set is most likely to want to know next (from People Also Ask, related searches, or the obvious follow-up step), answered properly. This is gain because the seen set stops before it.
6. **A connection** between two facts the seen pages give separately, which changes what the reader should do.

Every gain claim must be **verified this session** against a fetched source (v3 4.4). A claim that can't be verified is dropped, not softened. A claim that is merely reworded consensus is not gain.

## 4. Thresholds (must pass before writing)

Plan the article's claims, then count them:

- **At least 2 verified gain claims**, and at least one of them from types 1–3.
- **Consensus claims under about half** of the article's substantive claims (v3 4.3). Consensus is allowed: it's the background a reader needs. It belongs in the context section (v3 spec item 7).
- **Zero site-owned claims re-explained.** Mention them in a clause and link, or leave them out.
- **Gain ratio:** (gain claims + half the thin claims) ÷ all substantive claims. Aim for 0.35 or more, and never write below 0.25.

If the node fails: in pillar mode, flag it as low-gain and propose a sharper replacement (v3 4.3). In autopilot, try the next target search for that linked page. After three failures, skip the slot (autopilot section 15).

## 5. Placement

- The strongest gain claim goes in the intro or the first H2 (v3 spec item 6), stated as a plain fact, not announced ("most guides miss…" is banned framing).
- Spread the remaining gain claims across sections, so no section is pure consensus.
- The research link (v3 4.5) should support a gain claim where possible, not a consensus one.

## 6. Avoid repeating gain across articles

- **Autopilot:** before choosing gain claims, read Ledger column Q (gain angles) for the same topic group over the last 90 days, and Ledger column P (research links). Don't reuse a gain angle or a research link within a topic group in that window.
- **Pillar mode:** the STATE footer already lists the research links and gain angles used in the cluster. Don't reuse them within the cluster.

## 7. Reporting

Check block line, in both modes:

`Information gain: PASS (seen set: <n> pages; claims: <g> gain, <t> thin, <c> consensus; ratio <0.xx>; strongest: <type>)`

Autopilot writes the gain angles (one short phrase each) to Ledger column Q and the research link to column P.
