# Natural keywords (pillar mode and autopilot)

Keyword strings from DataForSEO and Search Console are search queries, not sentences. People type them in fragments, with missing words, wrong grammar, typos, odd word order and stray tokens. This file turns them into language a person would write. It adds to v3 section 5. Where they differ, v3 wins.

## 1. Clean the raw string first

Before a keyword goes anywhere near the article, read it and fix what a searcher broke:

| Raw query (as returned) | Problem | As written |
|---|---|---|
| how to cooking for seniors | broken grammar | how older beginners can learn cooking |
| iphone 17 pro max dimension | singular, no article | the iPhone 17 Pro Max's dimensions |
| sony wh-ch520 vs wh-ch530 | shorthand comparison | the WH-CH520 and the newer WH-CH530 |
| what is millisecond | missing article | what a millisecond is |
| heat pump | bare noun | the heat pump |
| "ltd." | quotes, punctuation | the "Ltd" at the end of a company name |
| difference between standing order and direct debit | fine, but long | the difference between a standing order and a direct debit |
| heat pump cost per month us | location token | what a heat pump costs per month in the US |
| air fryer ninja recipes | brand spacing | recipes for a Ninja air fryer |

Rules:
- Restore articles, prepositions, possessives and plurals.
- Correct capitalization of brands and products (iPhone, MagSafe, DataForSEO).
- Drop location and year tokens unless the sentence is actually about that place or year.
- Never copy a typo, even to "match" the search. Google understands the corrected form.
- Never use a query that is an id, a domain name or junk.

## 2. Ways to fit a keyword into a sentence

All allowed, and mix them across an article:
- **Inflect** it (cost → costs, build → building).
- **Reorder** it (heat pump sizing chart → sizing chart for a heat pump).
- **Split** it across a clause ("the unit short-cycles because of one oversized coil").
- **Swap one modifier** for a natural synonym (cheap → low-cost) when the head noun stays.
- **Answer it instead of naming it** (query "why is gta 6 30 fps" → "Rockstar capped the frame rate at 30 so that…").

Never:
- put a raw query in quotation marks to "use" it,
- add a filler sentence just to hold a keyword,
- stack two target keywords in one sentence or in neighbouring sentences,
- use the same phrasing of a keyword twice.

## 3. Where keywords go

Per v3 section 5, plus:
- **H1:** a natural variant of the primary keyword, ideally in its first half. It's also the forum thread title, so it must read as a clear statement a forum member would click.
- **First 100 words:** the primary keyword once, as part of the direct answer.
- **H2s:** at most one H2 holds a keyword, and only when it reads naturally. The others carry the argument.
- **Secondaries:** each once, at most twice, in different sections.
- **Close variants and synonyms:** use them freely for flow. They aren't counted as placements.

## 4. Read-aloud test (every placement)

Read the sentence aloud. If it sounds like a search box, rewrite it. If the keyword can be removed and the sentence improves, remove it. Fewer, better placements always beat more.

## 5. Report it

In the keyword table's "As written in the article" column, quote the phrasing actually used, so the user can see each raw string and its natural form side by side.
