---
name: seo-cluster
description: This skill should be used when the user wants to plan or write SEO articles for their site. It covers pillar-mode topical clusters (a pillar URL is given, "go", "next", a named node, a cluster handover, a clean publish-ready copy) and autopilot daily runs that pick topics from Search Console ("autopilot", "daily run", "continue autopilot", "use fallback", "fallback mode"), with or without DataForSEO credit.
---

# SEO cluster writer

The skill has two modes. Both follow the v3 prompt in `references/v3-prompt.md`: read it in full before anything else in a session, and follow it exactly unless the files below say otherwise. Both also follow `references/info-gain.md` (the information gain audit, which is how v3 section 4.3 is carried out), `references/natural-keywords.md` and `references/ranking-craft.md` for every article.

- **Pillar mode:** the user gives a pillar URL. Sections 1–5 below.
- **Autopilot:** the user says "autopilot", "daily run", "continue autopilot", "use fallback" or "fallback mode", or asks Claude to choose what to write. Read `references/autopilot.md` and follow it. It needs no pillar URL, so skip sections 1–2 below. It uses DataForSEO when it has credit and Search Console alone when it doesn't.

## 1. Collect inputs (pillar mode)

Gather the section 1 inputs of the v3 prompt from the user's message or the conversation:

- PILLAR_URL (required). If missing, ask for it and stop. (If the user wants Claude to choose instead, switch to autopilot.)
- EXISTING_ARTICLE_URLS (required: a list, or "none"). If missing, ask for it together with PILLAR_URL in one message.
- SITE_DOMAIN, LOCALE, DFS_LOCATION_CODE, DFS_LANGUAGE_CODE. Use the v3 defaults (derived domain, US English, 2840, en) unless the user gives others. When the user names another country, use the matching DataForSEO location and locale, and state it in the plan.

Echo the final input block back at the top of the cluster plan so the user can check it.

## 2. Check the connection before planning (pillar mode)

1. Confirm DataForSEO tools are available (from the user's DataForSEO custom connector, whatever its name). If none are, stop and say so. Tell the user to add `https://mcp.dataforseo.com/mcp` as a custom connector, sign in when asked, and turn it on for this chat. Mention that autopilot can run on Search Console alone.
2. Make one cheap live DataForSEO call (for example keyword_overview on the pillar's head term, with the input location and language). If it errors, returns an authentication failure, or returns no data, stop and report the exact error. Never fall back to estimated figures.
3. Confirm web fetch works by fetching PILLAR_URL. If it fails, stop per v3 section 1.

If DataForSEO or web fetch fails later in the session, stop there and say which one failed (v3 section 0). If DataForSEO fails for credit, balance or quota, also offer autopilot fallback, as `references/autopilot.md` section 1 describes. Run it only when the user asks.

## 3. Run the v3 workflow (pillar mode)

- First response: the cluster plan only, per v3 section 3. Wait for approval.
- Accept approval or edits ("drop node 4", "swap node 2 for X"). Apply edits, restate the final approved node list in one short table, and wait for "next".
- "next" or a named node: exactly one article, with the four delivery parts of v3 section 8. Run the information gain audit (`info-gain.md`) before writing, and report it in the check block's `Information gain` line in that file's format. Add the publishing notes from `ranking-craft.md` section 9 under the keyword table, and `Natural keywords: PASS` and `Ranking craft: PASS` to the check block.

## 4. Handover for long clusters (pillar mode)

When the user asks for a handover, or after the fourth article of a cluster with more than four nodes, offer a block to paste into a new chat:

```
CLUSTER HANDOVER
Inputs: <the full input block>
Approved plan: <node number, working title, primary keyword, intent, status written/unwritten>
Latest STATE: <the most recent STATE line, verbatim>
```

When a chat starts with a CLUSTER HANDOVER block, treat its plan as approved and its STATE line as the anchor, research-link and gain-angle history. Run the step 2 check, then continue with the next unwritten node when the user says "next".

Autopilot needs no handover: its ledger carries everything between chats.

## 5. Rule checker (both modes, every article)

`scripts/check_article.py` (in this skill's base directory) counts the v3 rules that can be measured: structure, word count, paragraph and sentence lengths, intro paragraphs, H1 length, heading case and form, opening sentence length, links and anchors, bold count, bare URLs, em dashes, spaced dashes and colons, ending, banned words and patterns, sentences starting with "That", rhetorical questions, first person, parentheticals, citation framing, rhythm and reading level.

Before delivering an article:

1. Write part 1 (the article only, from the H1 to its last sentence) to a file in the working directory, for example `article-<n>.md`.
2. Run it:
   - pillar mode: `python3 <skill dir>/scripts/check_article.py article-<n>.md --mode pillar --pillar-url <PILLAR_URL>`
   - autopilot: `python3 <skill dir>/scripts/check_article.py article-<n>.md --mode autopilot --forum-root {FORUM_ROOT}`
3. Fix every FAIL in the article, save, and run again. Repeat until there are 0 FAILs. Never deliver an article with a FAIL, except item 9 when the research link is SKIPPED per v3 4.5 (say so in the check block).
4. Read each WARN (rhythm, reading level) and fix it unless there's a good reason not to. State the reason in the check block if one is left.
5. Use the script's figures in the check block: `Word count: N (script)` and a line `Rule checker: 0 FAIL, <n> WARN (script)`. The check block's PASS lines for spec items 1–5 and 8–13 must match the script's final run.

The script checks form, not substance. It can't judge accuracy, information gain, keyword placement or whether the voice reads human, so those checks still need full attention.

If code execution isn't available in the session, carry out the same checks by hand and write `Rule checker: not run (no code execution), checked manually`.

## 6. Clean copy for publishing (both modes)

When the user asks for a clean, final or publish-ready copy of an article, return only part 1 (the article), with the STATE footer, check block and keyword summary removed. Change nothing else in the article.
