# Ranking craft (pillar mode and autopilot)

Techniques that help an article rank and read well, all within v3's rules. Where anything here conflicts with v3 (format, length, voice, accuracy), v3 wins. Apply them while writing, then tick the checklist at the end.

## 1. Match the SERP before writing

From the top 5–8 results reviewed in v3 4.3, note:
- **Format Google rewards** for this search (a definition, a comparison, a how-to, a list of options, a troubleshooting answer). Write that kind of answer, in v3's paragraph-only form.
- **Depth:** how much the top results cover. Cover the same ground faster, then go past it with the information gain points.
- **Freshness:** if the top results are recent or mention versions, years or prices, use current, verified figures and say what they apply to.

## 2. Breadth: cover the topic's entities

List the entities (people, products, concepts, units, organizations, standards) that most top results mention. The article names and explains each one that matters to the question, in context, in one pass. This makes the article feel complete to readers and to Google without padding.

Also answer two or three closely related questions from People Also Ask inside the body, as statements in paragraphs (v3 bans question headings and FAQ blocks). Each answer is one to three sentences, placed where it fits the argument.

## 3. Win the snippet

- The opening sentence (v3 spec item 5) states the core fact. The first paragraph gives the full direct answer in about 40–60 words. That paragraph is what Google is most likely to lift as a featured snippet and what forum previews show.
- For a definition, the answer reads "X is …" within the first two sentences.
- For a comparison, the first paragraph names the deciding difference and who should pick which.
- For a how-to, the first paragraph says the outcome and the one step people get wrong.

## 4. Information gain is the ranking edge

v3 4.3 already requires two to four verified points the top results lack. The strongest kinds, in order:
1. A precise figure or spec from a primary source that the top results round off or skip.
2. The failure mode, trade-off or common mistake nobody mentions.
3. A concrete worked scenario where the top results stay abstract (with real, verified numbers, never invented experience).
4. A neglected People Also Ask question answered properly.

## 5. Title (H1) that earns the click

- 60 characters or fewer (v3), the main phrase early, one concrete promise or edge ("…and the one note that makes it sad").
- Distinct from the linked page's title, so Google and readers can tell the two apart.
- No clickbait, no question form (v3).

## 6. Structure for readers who skim

- Each H2 is a declarative claim that could stand alone as a takeaway (v3 spec item 4).
- Put the most useful H2 first. Background goes last (v3 spec items 6–7).
- Vary paragraph length (v3 section 7). Specific numbers and names in every section.

## 7. Trust signals without inventing anything

- State where a figure comes from in plain words when it matters ("Apple's spec sheet lists…"), without links beyond v3's one research link.
- Date-sensitive facts carry their date or version ("as of the 2026 firmware").
- No invented experience, testing, quotes or customers (v3 rule 1).

## 8. Internal linking for the forum

- The one linked-page link sits in the body where the reader would naturally want more, never in the first or last sentence.
- Anchor style rotates (autopilot section 11). In pillar mode, follow v3 spec item 8.

## 9. Publishing notes (part 4, for the user)

Give, below the keyword table:
- the forum section (node) whose topic best matches, so related threads cluster together,
- 3–5 thread tags drawn from the article's entities,
- the thread title (the H1, unchanged).

## 10. Variety: no template footprint

Hundreds of articles cut from one mould leave a pattern readers and search engines notice. Within v3's limits, vary each article from the recent ones (autopilot: the last 30 days of the ledger in the same topic group; pillar mode: earlier articles in the cluster):
- **Length:** use the whole 740–850 word range, not the same number every time.
- **Sections:** 2 or 3 H2s, alternating across articles.
- **Opening style:** rotate between a hard fact, a precise figure, a contrast, the common mistake, and a direct verdict (all still v3 spec item 5: a concrete, verified fact in 15–30 words).
- **Title pattern:** don't reuse a title shape used in the last 30 days (for example "X vs Y: …", "Why X …", "The one …"). Check the ledger's titles (column I).
- **Paragraph rhythm and ending:** vary where the strongest point sits and how the last section closes (v3 spec item 13 still applies: no summary).

## 11. Content safeguards

- **Copyrighted text.** Never quote poems or passages from books or articles. A topic that can't be answered without quoting copyrighted text (for example what a particular line of a poem means) is skipped. Describing a work's theme or structure is fine.
- **Low-resource languages (the audience's regional languages and others).** Claude's command of these languages is limited. Write a translation, meaning or grammar point only when a dictionary or published source fetched this session confirms it, and give the confirmed meaning only. If the core meaning can't be confirmed, skip the topic.
- **Short-lived topics.** Product generations, rumours, prices, events and "this year's" lists date quickly. Prefer the evergreen angle (how a spec affects use rather than the leak itself). When the topic is time-bound, date every time-sensitive fact (section 7), and in autopilot note "short-lived" in the ledger (column O) so it isn't chosen as an Expansion linked page later.
- **Money, health, law and safety.** Primary or official sources only, every figure verified, nothing framed as personal advice. If that isn't possible, skip.

## Checklist (check block: `Ranking craft: PASS`)

- [ ] Format matches what the SERP rewards
- [ ] Key entities from the top results covered
- [ ] Two or three related questions answered in the body
- [ ] First paragraph is a complete 40–60 word answer
- [ ] At least two verified information-gain points
- [ ] H1 under 60 characters, distinct from the linked page's title
- [ ] Time-sensitive facts dated or versioned
- [ ] Publishing notes given
- [ ] Varied from recent articles: length, H2 count, opening style, title pattern
- [ ] Content safeguards respected (no copyrighted passages, confirmed meanings only, dated short-lived facts)
