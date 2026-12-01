#!/usr/bin/env python3
"""Mechanical rule checker for v3 articles (pillar mode and autopilot).

Checks only what can be counted. Judgement calls (accuracy, information gain,
voice quality beyond banned patterns) stay with the writer.

Usage:
  python3 check_article.py ARTICLE.md --mode pillar --pillar-url URL
  python3 check_article.py ARTICLE.md --mode autopilot --forum-root {FORUM_ROOT}

ARTICLE.md must hold part 1 only (the article, from the H1 to its last sentence).
Exit code 0 = no FAIL, 1 = at least one FAIL, 2 = usage error.
Standard library only.
"""
import argparse
import json
import re
import sys

BANNED_WORDS = [
    "delve", "tapestry", "landscape", "realm", "journey", "robust", "seamless",
    "leverage", "unlock", "unleash", "elevate", "empower", "game-changer",
    "game changer", "crucial", "pivotal", "vital", "paramount", "myriad",
    "plethora", "testament", "boasts", "moreover", "furthermore", "additionally",
    "ultimately", "overall",
]
BANNED_PHRASES = [
    "in today's", "in today\u2019s", "when it comes to", "it's worth noting",
    "it\u2019s worth noting", "it's important to note", "it\u2019s important to note",
    "at the end of the day", "the bottom line", "the truth is", "here's the thing",
    "here\u2019s the thing", "here's why", "here\u2019s why", "let's dive in",
    "let\u2019s dive in", "let's break it down", "let\u2019s break it down",
    "the good news is", "in conclusion",
]
BANNED_REGEX = [
    (r"\bwhether you(?:'|\u2019)re\b.{1,60}\bor\b", "\"whether you're X or Y\""),
    (r"\bnavigat(?:e|es|ing)\s+(?:the|this|these|your|a|an)\s+(?!road|street|city|site|menu|page|app)", "figurative \"navigate\""),
]
CITATION_FRAMING = [
    "research shows", "a study found", "studies show", "according to",
    "researchers at", "a recent study", "experts say", "many homeowners find",
]
BRIDGES = [
    "this highlights", "this is where", "this gives readers", "this underscores",
    "this shows why", "this means that",
]
REDDIT_COSPLAY = [r"\btl;?dr\b", r"\bedit:", r"\bOP\b", r"\bIMO\b", r"\bIMHO\b", r"\bupvote"]
CONTRAST_PATTERNS = [
    (r"\bit(?:'|\u2019)s not\b[^.]{1,60}\bit(?:'|\u2019)s\b", "\"It's not X, it's Y\""),
    (r"\bnot just\b[^.]{1,60}\bbut\b", "\"not just X, but Y\""),
    (r"\bnot only\b[^.]{1,60}\bbut\b", "\"not only X, but Y\""),
]
HEDGES = [
    r"\bmay potentially\b", r"\bcould potentially\b", r"\bmight potentially\b",
    r"\bcan often help to\b", r"\bmay help to\b", r"\bcan potentially\b",
]
GENERIC_ANCHORS = ["click here", "this guide", "read more", "this article", "here", "this post", "learn more"]
DOC_FRAMING = re.compile(r"\b(explains|covers|breaks down|walks through|outlines|details)\b", re.I)
EMOJI = re.compile("[\U0001F300-\U0001FAFF\u2600-\u27BF]")

LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")
BOLD_LINK_RE = re.compile(r"\*\*\[([^\]]+)\]\(([^)\s]+)\)\*\*")
BOLD_RE = re.compile(r"\*\*(.+?)\*\*")
URL_RE = re.compile(r"https?://\S+")


def words(text):
    return re.findall(r"[A-Za-z0-9\u00C0-\u024F]+(?:['\u2019\-][A-Za-z0-9]+)*", text)


def strip_md(text):
    text = BOLD_LINK_RE.sub(lambda m: m.group(1), text)
    text = LINK_RE.sub(lambda m: m.group(1), text)
    text = text.replace("**", "").replace("*", "")
    return text


def split_sentences(text):
    text = strip_md(text)
    text = re.sub(r"\b(e\.g|i\.e|etc|vs|Mr|Mrs|Dr|St|No|approx|U\.S|U\.K)\.", lambda m: m.group(0).replace(".", "\u2024"), text)
    text = re.sub(r"(\d)\.(\d)", "\\1\u2024\\2", text)
    parts = re.split(r"(?<=[.!?])[\"\u201d')\]]*\s+(?=[A-Z0-9\"\u201c(])", text.strip())
    return [p.strip() for p in parts if p.strip()]


def syllables(word):
    w = word.lower()
    w = re.sub(r"[^a-z]", "", w)
    if not w:
        return 0
    if len(w) <= 3:
        return 1
    w = re.sub(r"(?:es|ed|e)$", "", w)
    groups = re.findall(r"[aeiouy]+", w)
    return max(1, len(groups))


def fk_grade(sentences):
    ws = [w for s in sentences for w in words(s)]
    if not ws or not sentences:
        return 0.0
    syl = sum(syllables(w) for w in ws)
    return 0.39 * (len(ws) / len(sentences)) + 11.8 * (syl / len(ws)) - 15.59


def is_sentence_case(heading):
    toks = heading.split()
    if not toks:
        return True
    if toks[0][:1].isalpha() and not toks[0][0].isupper():
        return False
    caps = [t for t in toks[1:] if t[:1].isupper() and not t.isupper() and t.lower() not in ("i",)]
    # More than half the later words capitalised looks like Title Case.
    return len(caps) <= max(1, (len(toks) - 1) // 2)


def norm_url(u):
    return u.split("#")[0].split("?")[0].rstrip("/")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("article")
    ap.add_argument("--mode", choices=["pillar", "autopilot"], required=True)
    ap.add_argument("--pillar-url")
    ap.add_argument("--forum-root", default="{FORUM_ROOT}")
    ap.add_argument("--json", action="store_true", help="print JSON instead of text")
    a = ap.parse_args()
    if a.mode == "pillar" and not a.pillar_url:
        print("--pillar-url is required in pillar mode", file=sys.stderr)
        return 2

    raw = open(a.article, encoding="utf-8").read().strip("\n")
    lines = raw.split("\n")
    results = []  # (item, status, detail)

    def add(item, ok, detail="", warn=False):
        results.append((item, "PASS" if ok else ("WARN" if warn else "FAIL"), detail))

    # ---------- blocks ----------
    blocks, cur = [], []
    for ln in lines:
        if ln.strip() == "":
            if cur:
                blocks.append("\n".join(cur)); cur = []
        else:
            cur.append(ln)
    if cur:
        blocks.append("\n".join(cur))

    h1 = [b for b in blocks if re.match(r"^# (?!#)", b)]
    h2 = [b for b in blocks if re.match(r"^## (?!#)", b)]
    h3 = [b for b in blocks if re.match(r"^#{3,} ", b)]
    paras = [b for b in blocks if not b.startswith("#")]

    # 1. Structure
    bad = []
    if len(h1) != 1: bad.append(f"{len(h1)} H1s")
    if not (2 <= len(h2) <= 3): bad.append(f"{len(h2)} H2s")
    if h3: bad.append(f"{len(h3)} H3+ headings")
    for p in paras:
        for ln in p.split("\n"):
            s = ln.lstrip()
            if re.match(r"^([-*+]|\d+[.)])\s", s): bad.append("list item: " + s[:40]); break
            if s.startswith(">"): bad.append("blockquote"); break
            if s.startswith("|"): bad.append("table"); break
    if re.search(r"\bfaq\b|frequently asked", raw, re.I): bad.append("FAQ")
    if blocks and not blocks[0].startswith("# "): bad.append("text before the H1")
    add("1 Structure", not bad, "; ".join(bad))

    # 2. Length (H1 through end)
    body_text = strip_md("\n".join(blocks))
    body_text = re.sub(r"^#+\s*", "", body_text, flags=re.M)
    wc = len(words(body_text))
    add("2 Length 740-850", 740 <= wc <= 850, f"{wc} words")

    # 3. Paragraphs
    lens = [len(split_sentences(p)) for p in paras]
    long_p = [i + 1 for i, n in enumerate(lens) if n > 4]
    first_h2 = next((i for i, b in enumerate(blocks) if b.startswith("## ")), len(blocks))
    intro_paras = [b for b in blocks[:first_h2] if not b.startswith("#")]
    mostly = sum(1 for n in lens if 2 <= n <= 3) >= 0.6 * max(1, len(lens))
    det = f"sentences per paragraph {lens}; intro paragraphs {len(intro_paras)}"
    ok3 = not long_p and 2 <= len(intro_paras) <= 3 and mostly
    add("3 Paragraphs", ok3, det + (f"; over 4 sentences: paragraphs {long_p}" if long_p else ""))

    # 4. Headings
    bad = []
    if h1:
        t = h1[0][2:].strip()
        if len(t) > 60: bad.append(f"H1 is {len(t)} chars")
    for hd in h1 + h2:
        t = re.sub(r"^#+\s*", "", hd).strip()
        if t.endswith("?"): bad.append(f"question heading: {t[:40]}")
        if not is_sentence_case(t): bad.append(f"not sentence case: {t[:40]}")
        if ":" in t: bad.append(f"colon in heading: {t[:40]}")
    add("4 Headings", not bad, "; ".join(bad))

    # 5. Opening sentence
    if paras:
        first = split_sentences(paras[0])[0] if split_sentences(paras[0]) else ""
        n = len(words(first))
        add("5 Opening sentence 15-30 words", 15 <= n <= 30, f"{n} words: {first[:80]}")
    else:
        add("5 Opening sentence 15-30 words", False, "no paragraph")

    # 8/9/11 Links
    all_links = LINK_RE.findall(raw)
    bold_links = BOLD_LINK_RE.findall(raw)
    root = norm_url(a.forum_root)
    internal, external = [], []
    for anchor, url in all_links:
        u = norm_url(url)
        if a.mode == "pillar":
            (internal if u == norm_url(a.pillar_url) else external).append((anchor, url))
        else:
            (internal if u.startswith(root) else external).append((anchor, url))

    def anchor_problems(anchor):
        p = []
        if len(words(anchor)) < 3: p.append(f"anchor under 3 words: \"{anchor}\"")
        if anchor.lower().strip() in GENERIC_ANCHORS: p.append(f"generic anchor: \"{anchor}\"")
        return p

    bad = []
    if a.mode == "pillar":
        if len(internal) != 1: bad.append(f"{len(internal)} links to the pillar (need 1)")
    else:
        if not (1 <= len(internal) <= 2): bad.append(f"{len(internal)} internal links (need 1-2)")
        site_links = [u for _, u in external if "{SITE_DOMAIN}" in u]
        if site_links: bad.append("{SITE_DOMAIN} link outside FORUM_ROOT: " + ", ".join(site_links))
    for anc, _ in internal:
        bad += anchor_problems(anc)
    unbold = [u for _, u in all_links if (_, u) not in bold_links]
    if unbold: bad.append("link not bold: " + ", ".join(unbold))
    anchors = [x.lower() for x, _ in internal]
    if len(set(anchors)) != len(anchors): bad.append("repeated anchor")
    for anc, url in internal:
        # sentence that holds the link must not frame the page as a document
        for s in raw.split("\n"):
            if url in s and DOC_FRAMING.search(strip_md(s)):
                bad.append(f"document framing near link: \"{anc}\""); break
    add("8 Internal link(s)", not bad, "; ".join(bad))

    bad = []
    if len(external) != 1:
        bad.append(f"{len(external)} external links (need 1, or 0 if item 9 is SKIPPED)")
    for anc, _ in external:
        bad += anchor_problems(anc)
    low = raw.lower()
    for ph in CITATION_FRAMING:
        if ph in low: bad.append(f"citation framing: \"{ph}\"")
    if re.search(r"\b(19|20)\d\d study\b", low): bad.append("study year framing")
    add("9 Research link", not bad, "; ".join(bad), warn=(len(external) == 0 and len(bad) == 1))

    # 10 Bold
    bolds = BOLD_RE.findall(raw)
    need = 3 if a.mode == "pillar" else len(all_links) + 1
    add("10 Bold count", len(bolds) == need, f"{len(bolds)} bold phrases, need {need}")

    # 11 No other URLs / citations
    bare = [u for u in URL_RE.findall(LINK_RE.sub("", raw))]
    bad = []
    if bare: bad.append("bare URLs: " + ", ".join(bare[:3]))
    if re.search(r"\[\^?\d+\]|^sources?:|^references?:", raw, re.I | re.M): bad.append("footnote or source list")
    add("11 No other links or citations", not bad, "; ".join(bad))

    # 12 Punctuation
    no_urls = LINK_RE.sub(lambda m: m.group(1), raw)
    no_urls = URL_RE.sub("", no_urls)
    bad = []
    if "\u2014" in no_urls: bad.append(f"{no_urls.count(chr(0x2014))} em dashes")
    dash_as_em = re.findall(r"\S[ \t][-\u2013][ \t]\S", no_urls)
    if dash_as_em: bad.append(f"{len(dash_as_em)} spaced dashes used as em dashes")
    colons = [m.start() for m in re.finditer(r":", no_urls)]
    colons = [c for c in colons if not re.match(r"\d", no_urls[c + 1:c + 2] or "x")]  # allow 2:30
    if colons: bad.append(f"{len(colons)} colons")
    add("12 Punctuation", not bad, "; ".join(bad))

    # 13 Ending
    last = paras[-1] if paras else ""
    bad = []
    if re.search(r"\b(in short|to sum up|in summary|to wrap up|the takeaway|key takeaway|so if you|start today|get started|give it a try)\b", last, re.I):
        bad.append("summary or call to action in final paragraph")
    add("13 Ending", not bad, "; ".join(bad))

    # ---------- voice ----------
    sents = [s for p in paras for s in split_sentences(p)]
    bad = []
    for w in BANNED_WORDS:
        n = len(re.findall(r"\b" + re.escape(w) + r"\b", low))
        if n: bad.append(f"\"{w}\" x{n}")
    for ph in BANNED_PHRASES:
        if ph in low: bad.append(f"\"{ph}\"")
    for rx, label in BANNED_REGEX:
        if re.search(rx, low): bad.append(label)
    for rx, label in CONTRAST_PATTERNS:
        if re.search(rx, low): bad.append(label)
    for rx in HEDGES:
        if re.search(rx, low): bad.append("stacked hedge: " + rx.strip("\\b"))
    for ph in BRIDGES:
        if ph in low: bad.append(f"bridge sentence: \"{ph}\"")
    for rx in REDDIT_COSPLAY:
        if re.search(rx, raw, re.I if "OP" not in rx and "IMO" not in rx else 0): bad.append("Reddit cosplay: " + rx)
    if EMOJI.search(raw): bad.append("emoji")
    that_starts = [s[:40] for s in sents if re.match(r"^That\b", s)]
    if that_starts: bad.append(f"{len(that_starts)} sentences start with \"That\"")
    questions = [s[:40] for s in sents if s.rstrip("\"\u201d").endswith("?")]
    if questions: bad.append(f"{len(questions)} rhetorical questions")
    for w in ("honestly", "kind of"):
        n = len(re.findall(r"\b" + w + r"\b", low))
        if n > 1: bad.append(f"\"{w}\" x{n} (max 1)")
    first_person = len(re.findall(r"\bI(?:'d|\u2019d|'m|\u2019m|'ve|\u2019ve)?\b", strip_md(" ".join(paras))))
    if first_person > 2: bad.append(f"first person x{first_person} (max 2)")
    parens = len(re.findall(r"\([^)]*[a-zA-Z][^)]*\)", LINK_RE.sub("", " ".join(paras))))
    if parens > 3: bad.append(f"{parens} parenthetical asides (max 3)")
    if re.search(r"\b(seo|keyword|search intent|pillar page|topic cluster)\b", low):
        bad.append("mentions SEO, keywords, clusters or search intent")
    add("Voice: banned words and patterns", not bad, "; ".join(bad))

    # Rhythm
    slen = [len(words(s)) for s in sents]
    runs = [i for i in range(len(slen) - 2) if max(slen[i:i + 3]) - min(slen[i:i + 3]) <= 2]
    over = [n for n in slen if n > 30]
    one_liners = sum(1 for p in paras if len(split_sentences(p)) == 1)
    det = f"sentence lengths {min(slen) if slen else 0}-{max(slen) if slen else 0} words"
    bad = []
    if runs: bad.append(f"{len(runs)} runs of 3 sentences within 2 words of each other (first at sentence {runs[0] + 1})")
    if over: bad.append(f"{len(over)} sentences over 30 words")
    if paras and one_liners > max(3, len(paras) // 3): bad.append(f"{one_liners} one-sentence paragraphs")
    add("Voice: rhythm", not bad, det + ("; " + "; ".join(bad) if bad else ""), warn=bool(bad) and not over)

    # Reading level
    g = fk_grade(sents)
    contractions = len(re.findall(r"\b\w+(?:'|\u2019)(?:t|s|re|ve|ll|d|m)\b", " ".join(paras)))
    det = f"grade {g:.1f} (target 8-10), contractions {contractions}"
    add("Voice: reading level", 7.0 <= g <= 11.0 and contractions >= 3, det, warn=True)

    # ---------- output ----------
    fails = [r for r in results if r[1] == "FAIL"]
    if a.json:
        print(json.dumps({"fails": len(fails), "results": [
            {"item": i, "status": s, "detail": d} for i, s, d in results]}, indent=2))
    else:
        for i, s, d in results:
            print(f"{s:4}  {i}" + (f"  ({d})" if d else ""))
        print(f"\n{len(fails)} FAIL, {sum(1 for r in results if r[1] == 'WARN')} WARN")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
