---
name: transcript-forge
description: Turn a tutorial video into a verified, tiered skill without watching it. Pulls the caption track (never the whole video), extracts the steps and the reasoning behind them, marks every claim with where it came from, turns unrecoverable "click here" moments into timestamped pins back to the source (and can look at a few frames of those moments, then delete them), fact-checks bold claims (the Venom Check), and writes two separate documents, a precise skill card for the AI and a beginner-friendly lesson for the human. Also handles short-form clips (TikTok, Instagram Reels): TikTok's own auto-captions first, local speech-to-text when there are none. Use when given a YouTube, TikTok, Reel or tutorial link to learn from, when asked to build a skill from a video, when digesting saved videos into usable knowledge, or when asked "what does this video teach".
license: MIT
---

# 🔨 transcript-forge

**Read the words, not the pixels. Mark where every claim came from. Never guess what you can cite.**

> **Why this is a skill and not a standing rule.** Standing instructions hold things that are always true. This is a procedure with steps and an ending: it runs when a link arrives and stops when a card is saved. Rules cost something every turn; procedures load on demand.

---

## What this replaces

A video tutorial holds two things a person wants: **the procedure** (what to do) and **the judgment** (why). Screen-recording approaches sample frames sparsely, so a twenty-step walkthrough loses most of its steps.

The caption track has no frame limit. A three-minute video is about 450 spoken words: the same three minutes in a much denser channel, and it arrives as text.

**What captions can't do:** they can't see the screen. When the narrator says *"click here"*, the word `here` can never be recovered from the text. That gap isn't patched by guessing. It's patched by **pinning** (§5), and, when a pin is load-bearing, by **looking** at it (§5b): a few seconds of video, a few frames, then the video is deleted.

---

## 0 · Requirements

- [`yt-dlp`](https://github.com/yt-dlp/yt-dlp) on the PATH (captions only; no video is downloaded)
- Python 3 (for the cleaning and triage snippets below)
- Optional: web search or fetch, for the Venom Check (§7b)
- Optional: [`ffmpeg`](https://ffmpeg.org), to look at pins (§5b). Without it, pins stay pins
- Optional, for short-form clips with no captions (§2b): `curl`, `ffmpeg` and any **local** Whisper speech-to-text (openai-whisper, faster-whisper, or a transformers pipeline)

---

## 1 · Route first: is this even forgeable?

Run this before anything else. It costs one request.

```bash
yt-dlp "<URL>" --skip-download --no-warnings --no-playlist \
  --print "TITLE: %(title)s" --print "CHANNEL: %(channel)s" \
  --print "DURATION: %(duration_string)s" --print "UPLOADED: %(upload_date)s" \
  --print "CATEGORIES: %(categories)s" --print "TAGS: %(tags).200s" \
  --print "CHAPTERS: %(chapters)#.300s"
```

**Abort conditions:**

| Signal | Meaning | Action |
|---|---|---|
| No caption track at all (YouTube) | nothing to read | abort, tell the user, and offer to work from a transcript they paste in |
| TikTok / Instagram Reel / other short-form link | different front door | skip to **§2b** |
| Caption file under ~2 KB | silent or music-only video | abort. A 476-byte file containing only `[Music]` is a real case |
| Under ~3 min on a UI topic | too thin to card on its own | forge it, but say so |

**Chapters are free structure.** If the creator set chapter markers, YouTube hands them over, and one chapter is usually one candidate sub-skill. Don't rebuild a segmentation that already exists.

---

## 2 · Pull the captions

```bash
yt-dlp "<URL>" --extractor-args "youtube:player_client=android_vr" --no-playlist \
  --write-auto-sub --sub-lang "en-orig" --sub-format vtt \
  --skip-download --no-warnings -o "<slug>"
```

**Hard-won notes, so you don't have to rediscover them:**

- **`android_vr` is the client that worked** at the time of writing. `web` failed with *"Requested format is not available"*, `tv` failed with *"The page needs to be reloaded"*, and the default client often got **HTTP 429 Too Many Requests** on the caption endpoint specifically. Client behaviour changes; if this one stops working, try the others.
- **429s are common.** Sleep 5–7 seconds between videos. Retrying the same client immediately doesn't help.
- **Prefer `en-orig` over `en`.** `en-orig` is the original-language auto-caption; `en` is sometimes a translation round-trip.
- The video itself is never downloaded, only the text.

---

## 2b · Short-form lane: TikTok, Instagram Reels

Short clips play by different rules. Most have no caption track yt-dlp can reach, and TikTok puts an age/login gate in front of many pages that makes yt-dlp fail with *"Unexpected response"*. Work down this ladder and stop at the first rung that returns text.

**Rung 1 · TikTok's own auto-captions (no download, no speech-to-text).** When TikTok has auto-captioned a video, the WebVTT link sits in the page's JSON:

```bash
# Short links (tiktok.com/t/...) first: follow the redirect to the full /@user/video/<id> URL
curl -sL -A "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36" \
  "<FULL_VIDEO_URL>" -o page.html
```

```python
import json, re
html = open("page.html", encoding="utf-8").read()
blob = re.search(r'<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__"[^>]*>(.*?)</script>', html, re.S).group(1)
item = json.loads(blob)["__DEFAULT_SCOPE__"]["webapp.video-detail"]["itemInfo"]["itemStruct"]
print("CAPTION:", item.get("desc"))                       # the creator's post text
caps = item["video"].get("claInfo", {}).get("captionInfos", [])
print("VTT:", caps[0]["url"] if caps else None)           # None → go to rung 2
```

Fetch the VTT with the referer set, or it gets refused: `curl -sL -e https://www.tiktok.com/ "<VTT_URL>" -o clip.vtt`. Then clean it as in §3.

- If the short link won't resolve with `curl -sIL`, `yt-dlp --print webpage_url "<SHORT_URL>"` prints the full URL before it fails on the gate. That printed URL is all you need.
- `desc` is free extra context: creators often put the key step, the tool name or the settings in the post text.

**Rung 2 · No captions: transcribe the audio locally.**

1. **Get the media.** Instagram: public Reels download with plain `yt-dlp -f ba` (private or gated Reels fail). TikTok past the gate: yt-dlp may still fail, and a third-party download API (e.g. tikwm) has worked. That sends the link to someone else's server, so say so and get the user's OK.
2. **Make 16 kHz mono audio:** `ffmpeg -i clip.mp4 -ar 16000 -ac 1 clip.wav`
3. **Run Whisper locally.** `small` is enough for clear speech. Keep it offline: the audio never leaves the machine.
4. **No-cache rule.** Media goes in a temp folder and is **deleted the moment the transcript prints.** Keep only the text.

**Rung 3 · Nothing works.** Name the exact blocker (gate, private post, no speech) and offer to work from a transcript the user pastes in. Never fill the gap with a guess about what the clip "probably" says.

**Tiering short-form text (§6):**

- **Speech-to-text is never verbatim.** It is ⚪ *stated*, but heard by a machine. **Mark names, brands and numbers `[?]`** unless the post text or the screen confirms them. Whisper has heard a character name as a common word and stayed confident about it.
- **A 30–60 s clip is usually one tip, not a tutorial.** Card it as a recipe and join it to an existing field (§11). Don't give it a skill of its own.
- **Short-form is mostly visual.** Expect a high pin rate. §5b frame grabs work once you have the media file: grab the frames *before* the no-cache delete.

**👁️ Look at it too.** Captions are only half of a short clip: creators point at the screen ("right here", "you can see", a prompt or a table on screen). Every short-form forge also looks:

1. Download the clip to a **temp folder** (TikTok: the page JSON's `video.playAddr`, fetched with the same cookie jar as the page and `-e https://www.tiktok.com/` as the referer).
2. With ffmpeg, grab a frame at every pointing moment.
3. Tile them into **2×2 sheets at 640×360** (four frames per image read keeps it cheap).
4. Write what each frame shows as 👁️ SEEN in the card.
5. **Delete the clip.** Keep only the text.

On-screen prompts, tables and result cards are often the most valuable part of a short.

---

## 3 · Clean the captions: the dedupe trap

YouTube auto-captions use a **rolling display window**: each cue repeats the tail of the one before it. A naive line-by-line dedupe leaves roughly **4× inflation**. One 26-minute video appeared to contain 17,000 words at 664 wpm, which is physically impossible for speech.

The fix is **incremental overlap removal.** For each cue, find the longest suffix of the text already emitted that matches a prefix of the new cue, and append only the remainder.

```python
import re, html

def clean_vtt(path):
    src = open(path, encoding='utf-8', errors='replace').read()
    cues = []
    for b in re.split(r'\n\n+', src):
        m = re.search(r'(\d{2}):(\d{2}):(\d{2})\.\d{3}\s+-->', b)
        if not m:
            continue
        t = '\n'.join(l for l in b.split('\n')
                      if '-->' not in l
                      and not l.startswith(('WEBVTT', 'Kind:', 'Language:', 'NOTE')))
        t = re.sub(r'<[^>]+>', '', t)
        t = html.unescape(t).replace('\n', ' ')
        t = re.sub(r'\s+', ' ', t).strip()
        if t:
            sec = int(m.group(1)) * 3600 + int(m.group(2)) * 60 + int(m.group(3))
            cues.append((sec, t))

    emitted, stamps = [], []
    for sec, text in cues:
        w = text.split()
        tail = emitted[-60:]
        best = 0
        for k in range(min(len(w), len(tail)), 0, -1):
            if tail[-k:] == w[:k]:
                best = k
                break
        new = w[best:]
        if not new:
            continue
        stamps.append((sec, len(emitted)))   # (second, word index): use for pins
        emitted.extend(new)
    return emitted, stamps
```

**Sanity-check the result.** Divide the word count by the duration in minutes. Human speech runs about 150–230 wpm (fast speakers reach ~250; narrated demos with pauses can drop to ~130). Anything well above ~250 means the dedupe failed, so don't go on with inflated text.

**Windows note:** in a POSIX shell such as Git Bash, `/tmp` and Python's idea of `/tmp` aren't the same folder. Build temp paths inside Python (e.g. with `tempfile`) rather than passing POSIX paths across.

---

## 4 · Triage: read the numbers before the words

It takes seconds and tells you what kind of source you're holding and how many pins to expect.

```python
def triage(words):
    t = ' '.join(words).lower()
    n = len(words)
    point = (len(re.findall(r'\bhere\b', t))
             + len(re.findall(r'\bover here\b', t))
             + len(re.findall(r'\bright here\b', t))
             + len(re.findall(r'\bthis (one|thing|button|icon|guy)\b', t))
             + len(re.findall(r'\blike (this|that)\b', t)))
    named = len(re.findall(r'\b(panel|properties|modifier|menu|tab|editor|outliner'
                           r'|viewport|sidebar|header|dropdown|checkbox|slider|field)\b', t))
    why = len(re.findall(r"\b(because|the reason|that's why|which is why|so that"
                         r"|the point is|in order to|this is useful|why is this"
                         r"|what this means|the idea is)\b", t))
    return dict(words=n, pointing=point, one_per=n // max(point, 1),
                ui_nouns=named, why_per_1k=round(why / n * 1000, 1))
```

Tune the `ui_nouns` list to the field (the default leans toward 3D and creative software).

### Reading the numbers

| Pattern | What it is | Consequence |
|---|---|---|
| UI nouns near zero **and** pointing near zero | **Not a tutorial.** A talking-head advice video | Don't card it as a procedure |
| UI nouns high, pointing high (1 per under ~50 words) | Hands-on walkthrough, lots of gesturing | Usable; **expect many pins** |
| UI nouns high, pointing low (1 per over ~100 words) | Hands-on and well narrated | Best case |
| UI nouns low, `why_per_1k` high (6+) | **A concept or judgment video**, not a click-through | Card it as *doctrine*, not steps |

> ### ⚠️ This metric has misled three times. Read this before trusting it.
>
> 1. **Genre confusion.** Two 7-minute talking-head videos scored "1 pointing word per 417 and per 552", apparently 10× better than a real tutorial. They weren't tutorials. Nobody points when there's no screen. One had **zero** UI nouns in 1,668 words about 3D software.
> 2. **Length mismatch.** Comparing a 26-minute walkthrough with a 7-minute pep talk measures genre, not teaching quality. **Compare only like durations and like genres.**
> 3. **Concept blindness.** A 43-minute lighting-fundamentals video scored *worst* on UI nouns (6 in 9,212 words) and was the most valuable source in the batch. It teaches judgment, not clicks. `why_per_1k` exists because of this failure.
>
> **The metric is a triage tool, not a verdict.** It tells you what kind of reading to do. It never tells you whether a source is good.

---

## 5 · Pins: the rule that replaces guessing

**The fixed rule of this skill: never invent what you can cite.**

When the narrator says *"click this button right here"* and never names it, that information isn't in the transcript and never will be. There are three bad options and one good one:

| Option | Cost | Verdict |
|---|---|---|
| Guess the control | ~0 tokens | ❌ produces a confident liar |
| Capture a screenshot of every pointer | ~1,400 tokens each, dozens per video | ❌ (look only at load-bearing pins: §5b) |
| Drop the step silently | 0 | ❌ breaks the procedure |
| **Pin it** | **~25 tokens** | ✅ |

### Pin format: always three parts

```
🔗 SEE 20:31 — the material single-user copy button
   youtu.be/<VIDEO_ID>?t=1231
   (narrator says "click this button right here"; never names it)
```

1. **Timestamp + plain-language label**, so a person knows what they're about to look at
2. **Deep link**: `?t=<seconds>` jumps straight there (use the `stamps` from §3 to find the second)
3. **What was said**, so that *when the link rots*, someone can still find the moment by searching the phrase

**Why three parts:** a bare URL dies silently when the creator re-uploads or deletes the video. A pin with a description **degrades gracefully** instead of breaking.

### What pinning changes

A 🔴 guess is a **liability**: it looks exactly like a fact and is waiting to be wrong. A 🔗 pin is a **citation**: a pointer to the ground truth with the receipt attached. Same gap, opposite object.

It also changes the skill's relationship to the creator. A skill that reproduces a creator's walkthrough **competes** with them. A skill that says *"go watch 20:31"* **sends them traffic**. The weakness becomes the attribution layer.

And it repairs itself: whoever follows the pin now knows the answer and can write it back.

**Pin only what's load-bearing.** A passing *"over here"* during an explanation doesn't need one. Pin the moments where a step can't be completed without seeing the screen.

---

## 5b · 👁️ See the pin: frames, then delete

A pin sends a *person* to the moment. If the agent can look at the moment itself, the pin can become a fact. This step needs `ffmpeg`; skip it without one.

**1 · Find the moments.** Run the scanner in [`creator-speak.md`](creator-speak.md) on the cleaned words from §3. It lists every *this / like so / see the difference / there you go / off camera* with its timestamp and class. Keep the **load-bearing** ones. Classes 5–7, 9 and 10 are thinking problems (a "just", an "oops", a hedge), so don't spend frames on them.

**2 · Look.**
```bash
bash scripts/forge-see.sh <video_id> 4:43 6:58 ...
```
For each timestamp the script downloads a **~9 s, video-only, ≤1080p slice** (about 0.6 MB), saves 4 frames (t, +2, +4, +6 s), and **deletes the slice right away**. No full video is ever downloaded. Read only the 1–2 frames that answer the question (about 1,400 tokens each; a sensible cap is ~6 per video). For a **comparison** ("see the difference"), pass two timestamps: before and after.

**3 · Write it back** as `👁️ SEEN` (§6), keeping the timestamp and what the narrator said:
```
👁️ SEEN 7:02: frame group style = Bevel & Emboss + Gradient Overlay
   (narrator: "I'll give it a bevel like this"; the gradient is never said)
```
Fix caption garbles from on-screen text while you're there (file names, menu labels, font names).

**4 · Clean.** When the card is saved: `forge-see.sh --clean <video_id>`. Nothing from the video outlives the forge.

**Setup notes:** yt-dlp's **default** client serves 1080p here; the `android_vr` client from §2 only offers 360p and its direct URLs return 403 to ffmpeg. Set `FFMPEG_DIR` if ffmpeg isn't on your PATH and `FORGE_FRAMES` to choose where frames go.

**Not for:** concept and talk videos (§4: low UI nouns, high `why_per_1k`) or "watching" a whole video. YouTube's terms discourage downloading; a few seconds per pin, for study, deleted at once, is the line this skill holds.

**First live run:** a Photoshop UI tutorial said *"give it a bevel like this."* Two frames showed what the words never did: the style stack also carried a **Gradient Overlay**, and the button was **392 × 93 px**. Both went into the card as 👁️ SEEN.

---

## 6 · Tiers: every claim carries where it came from

| Tier | Meaning |
|---|---|
| 🟢 **STATED** | The source said it outright |
| 🟡 **TASTE** | Stated, but it's the creator's judgment, not a law: values, thresholds, preferences |
| 🔵 **SUPPLIED** | Came from the user or a third party, not from the source. Unverified |
| 🔗 **PIN** | Can't be recovered from the text. Cited to a timestamp (§5) |
| 👁️ **SEEN** | A pin that was looked at (§5b): read off the creator's own screen. Same weight as 🟢, **not** independent verification |
| 🔴 **GUESS** | A gap filled by inference. **Should be rare and should feel bad** |
| ✅ **VERIFIED** | Checked against the live software or primary docs (§7). Outranks everything above |

**Why this is load-bearing and not bookkeeping:** one card with soft spots is fine. Twenty cards compiled into one "expert" document with the softness stripped out is a confident liar, and once compiled, a guess can no longer be told apart from a measurement. **The tier has to travel with the claim the whole way, or it's worthless.**

Keep the creator's uncertainty as data. When a narrator says *"I don't know what this icon does"*, that's signal. Don't smooth it into confidence.

---

## 7 · Verify before carding, where verification is cheap

The transcript gives you the *procedure*. Ground truth gives you the *truth*. They aren't the same, and the gap between them is where the value is.

**Verification sources, best first:**

1. **The live software**, if an MCP connection or CLI to it exists. This is the strongest check available, and it beats documentation.
2. **Primary docs** from the vendor.
3. **A second independent source** covering the same ground.

**Always work out the age gap:**

```
source upload date  →  version the user actually runs
```

Fast-moving software makes old tutorials fail **by omission, not by error**. In one real case, an 11-year-old fog tutorial's four clicks still worked perfectly three major versions later, but it said nothing about a render-engine constraint that didn't exist when it was made, or about five new controls added to the same node. Nothing errored. The result was just quietly worse.

> **Flag the shape of the failure, not just the age.** "The steps survived, the capability grew, and the tutorial is silent about the growth" is a different warning from "the steps are wrong."

**Verification catches your own errors too.** In one run, a correct-looking readout from a real API produced a *false finding* ("the renderer isn't installed") that only a second query corrected. Treat a single API read the same way you'd treat a single source.

---

## 7b · 🐍 The Venom Check: bold claims must hold up before they become doctrine

**Why:** people often forge videos they haven't watched themselves. A tier label (🟡 *"speaker's claim"*) records doubt; it doesn't **test** it. Unchecked, a vendor's number becomes a doctrine line, and then a decision.

**1 · Find the fangs.** Before carding, list the **bold claims**: any statistic or multiplier (*80%, 137×, +76%*) · *"research shows / studies say"* · predictions · superlatives (*"the only", "the best", "never"*) · anything about **money, health, law, security or safety** · anything that would change one of the user's decisions. **Throttle:** check the **3–5 load-bearing ones**, not every sentence.

**2 · Smell the source.** Does the speaker **sell** the thing they're praising (their own product, a sponsor, an affiliate link, a course)? Then every number they give starts at ❓. Say who profits.

**3 · Test each fang against something independent**, best first:
1. **A primary source**: the paper, the official docs, the vendor's own price page, government data.
2. **A second, unrelated expert source** saying the same thing.
3. **A second AI model**, asked cold: *"Is this claim true? Cite a primary source."* ⚠️ **Another model agreeing is a tiebreaker, not proof.** Models share training data and can repeat the same myth. It counts only when it brings a source you can open.

**4 · A verdict for each claim:**
| Mark | Means | What happens to it |
|---|---|---|
| ✅ **holds** | an independent source confirms it | may become a front-page doctrine line; cite the source |
| ⚠️ **partly true / dated** | true with a caveat, or true once | keep it, with the caveat in the same line |
| ❓ **unverified** | no independent source found | stays 🟡; **can never be load-bearing** (no front-page doctrine, no decision rests on it) |
| ❌ **venom** | contradicted by a better source | **cut from the doctrine**, and listed in the card's 🐍 Venom section with the counter-source so nobody learns it again |

**Omissions count.** If the source leaves out something that changes the outcome (a security risk, a policy ban, a cost), log it as ❌ *omission* with the source that shows it.

**5 · Report it.** The report to the user gets one line: `🐍 Venom check: n claims · ✅ a · ⚠️ b · ❓ c · ❌ d`. Every ❌ is named.

---

## 8 · Before writing the card: three passes

### 8a · Ask what it's for

**The single most valuable field is intent, and it's the one nobody collects.** Extraction is a commodity, and sequencing is known. *Why this person chose this video, now, for this purpose* is what makes the output actionable rather than merely accurate.

Intent usually arrives unprompted, in a passing clause. If it hasn't, **ask.** It changes what the collection is and when it's saturated: "we learned this software" never ends; "we can build what this project needs" does.

### 8b · Cross-reference what the user already has

Do this before carding, every time. Check whether the user's notes, docs or project files already hold a decision that contradicts, duplicates or narrows what's being learned.

In one real case, a user submitted a fog tutorial because their game needed fog. Their own design document, written the day before, had already routed that fog to a different engine. **The card was right, and the reason for making it wasn't.** Flag it, don't kill it: the same knowledge often serves a different purpose from the one requested.

### 8c · Find the home: join or start

**A new source joins what already exists before it starts anything new.** Do this once the field is known, before writing either document.

1. **Skill side.** Check the existing skills (and a skill index, if one is kept) for one that covers this field.
   - **Match:** the card becomes a recipe in that skill's `recipes/` folder, its source goes in that skill's `sources.md`, and the skill's front page gets **only the doctrine lines that are new**. A new source that adds zero lines is a saturation signal (§11). Say which skill it joined.
   - **No match:** a new skill (§10a).
2. **Lesson side.** Check the user's learning notes for a course on this topic.
   - **Match:** the lesson extends that course with a new or deeper chapter. Don't re-teach rungs the course already climbs.
   - **No match:** start the course.
3. **Corrections flow upward.** When a recipe is corrected or a source goes stale, re-check every front-page doctrine line that cites it. A doctrine line whose only source died gets downgraded or cut, not left standing.

**Why:** without this step, a new video on a known topic becomes a second skill instead of strengthening the first.

---

## 9 · The card

Write it in this order. The order isn't cosmetic.

```markdown
# CARD — <source title>

**Source:** <channel>, <title>, <duration>, uploaded <date>. <chapters?>

## WHAT YOU LEARNED
- 4–6 lines in plain words. The takeaway, not the procedure.
- Written for the human, not for the file.
- End with: **One-line keeper:** <the single sentence worth remembering>

## What this is (ELI5)
> One paragraph, no jargon. If it can't be explained to a stranger,
> it isn't a skill yet; it's still a pile of notes.

## When it should wake up
<the situations that trigger it>

## Doctrine / Steps
<the content, each line tiered>

## Tiers
`🟢 n · 🟡 n · 🔵 n · 🔴 n · 🔗 n pins`
Source age: <n> · Target version: <what the user runs>

## 🔴 What I guessed
<every gap filled by inference, listed out loud, not buried>

## 🐍 Venom check (§7b)
<each bold claim → ✅ / ⚠️ / ❓ / ❌ with the source that settled it; ❌ claims live here, not in the doctrine>

## ✂️ What I cut
<sponsor reads, self-promotion, outros, and any cut that has a
 dependency the remaining steps silently rely on>

## 🚩 Flags
<contradictions with the user's own decisions · staleness · verification gaps>
```

**Why WHAT YOU LEARNED goes first:** the card serves two audiences that were fighting over one document. The file wants tiers, pins and provenance; the person wants the idea. Learning buried under tier tables doesn't land, and nobody can meaningfully approve a card they didn't take in.

---

## 9b · Two readers, two documents, two homes

A forge run produces **two documents, written separately from the same transcript**. Neither is a translation of the other.

| | 🤖 **The card** (§9) | 🧑 **The lesson** |
|---|---|---|
| **Reader** | an AI that will use the skill | the person who wants to learn it |
| **Language** | machine-precise: exact identifiers, preconditions, tiers, pins | a plain walkthrough: analogies, each idea building on the last |
| **Starts at** | the video's level | **zero**, then climbs to the video's level |
| **Home** | the skills folder | the user's learning notes, organized by field |

**Why separate and not derived:** a person fills gaps with common sense; an AI fills gaps by guessing.
- **The lesson** can leave the obvious unsaid, lean on analogy, and skip edge cases a beginner doesn't need yet.
- **The card** has to say what a person leaves unsaid: every precondition, every exact name, every "this only works if…". **The card is often the *more* complex of the two, and that's correct.**
- A lesson derived from a card inherits the card's machine shape (tables, tiers, no story). A card simplified from a lesson inherits human assumptions. **Write each one fresh from the transcript.**

### Writing the lesson

1. **A ladder, not a dump.** Start from what a total beginner knows. Each rung adds one idea and says why it matters before showing how. The top rung is where the video starts.
2. **Define every term the first time it appears**, in one plain sentence. No exceptions for "everyone knows this."
3. **Walk, don't list.** Second person, present tense: *"Now you open… you'll notice…"* It should read like a patient teacher sitting next to you.
4. **No guesses presented as fact here either.** A 🔗 pin becomes *"▶️ watch this part: 20:31"* with the deep link. A 🔴 guess is either left out or labelled *"my best guess."*
5. **End with a check.** Two or three *"you've got it if you can…"* lines, plus the one-line keeper.
6. **Link across, don't merge.** The lesson links to its card and the card links to its lesson. They never share a file or folder.

**Many videos on one topic make one course that grows**, not one lesson per video. Each new source adds or deepens a chapter (the same saturation logic as §11). Four hours of video should become one course, not eight lessons that each re-teach the basics.

---

## 10 · Build by default, then show the guesses

**A link is the go-ahead.** An approval step before writing (draft, wait for a yes, then write) costs a turn every time and reads as asking permission for something the user already asked for.

**So save the card and the lesson to their homes (§8c) in the same turn, then report.** The inference rule still holds; it just moves from *before* the write to *the same reply*: **never save something built on inference without showing that inference right next to "saved."**

**The report, in plain words.** Say **saved**, **built** or **filed**, and give the path. Then list the 🔴 guesses and 🚩 flags, and offer what can still happen:

| | |
|---|---|
| ✏️ **change** | edit what was saved |
| ✂️ **split** | it's two things wearing one coat |
| ↩️ **undo** | remove what was saved. **A valid verdict, and it costs nothing** |
| ⏸️ **hold** | real, but not now: move it to a holding spot with a release trigger |

Keeping it needs no reply. Silence means keep.

**What still waits for a yes:**
- Edits to files the user wrote by hand, or to the agent's own core instruction files. Write the proposed text into the card and ask in one line.
- Installing software, spending money, or anything that leaves the user's machine.
- **Intent (§8a), only when the home can't be guessed.** If the intent is clear from context, build. If it's a coin flip, ask the one question. Never both ask and build.

### §10a · Automatic build: every forge ends as a skill on disk

**The loss that caused this rule:** a 2.5-hour expert course was read in full (27,073 words), the card was presented at an approval step… and it lived **only in the chat**. It survived by luck in a session log. The very first forge run never became a file at all.

**So, every forge, no exceptions:**
1. **Write the draft to disk the moment it exists**, never only in a chat reply. A chat reply isn't storage.
2. **Build the skill folder:** `SKILL.md` (front-page doctrine + a `description` that says when it wakes) · `sources.md` (lineage, pins, cuts, corrections) · `recipes/` (one per technique or procedure). A doctrine-only source still gets a skill when it has an operational use; otherwise it joins an existing skill as a source (§8c), never as a loose card.
3. **Install it where the agent loads skills from** (for Claude Code, `~/.claude/skills/<skill>/`) so it can actually wake. If the user keeps a master copy elsewhere, say which copy is which.
4. **Register it** (§10b).
5. **Write the lesson** (§9b) when the topic is one the person is learning.
6. Then report (§10): saved, paths, guesses, flags. **Using it is the user's call. Keeping it isn't optional.**

Writing a folder of markdown isn't a software install, so it doesn't need the install permission.

### §10b · Saving isn't done until it's registered

**A skill that exists on disk but not in an index doesn't exist.** When a skill is saved (or put on ⏸️ hold), keep two lists:

1. **A skill index**: one row per skill, with its stage (✅ built, or 🌱 seed on hold *with its release trigger written down*).
2. **A forge log**: every video ID and every outcome (saved, aborted, held, dropped). **Search it for the video ID before forging**, so the same video is never forged twice.

**Why this is a numbered step and not a good habit:** it was a good habit, and the habit failed. In one audit, the index listed 47 skills and the disk held more. Two verification skills had been built, used across four build passes, and never registered. Nobody forgot. **No step ever said to.**

**The cost of an unregistered skill isn't untidiness; it's a false negative.** The index is what gets checked before building, to avoid building something twice. An index with holes answers *"we don't have that"* about a skill that was built weeks ago.

This applies to every way a skill gets made, not just this one: forged, hand-written, or written by an agent mid-build. **If a `SKILL.md` was written, a row is owed in the same pass.**

---

**The corrections are the asset.** Every correction teaches something about the user's taste that no transcript contains. Card #1 will be half right. Card #20 will be mostly right, because of nineteen corrections. **Building first doesn't remove the review, it moves it.** The guesses still get shown every time, and every ✏️ change is how the output learns to sound like its owner.

---

## 11 · Compiling many cards into one expert skill

When several cards in one field build up:

**Saturation, not a quota.** The field is done when a new source produces **zero new doctrine lines**, not when you hit a count. Move on when it's measurably exhausted, never when it feels finished.

**The compiled skill is a deep module, not a pile.** Concatenating twenty cards produces a document too large ever to load. Instead:

```
<field>/
  SKILL.md        the shared doctrine: what held true across ALL sources
  recipes/        the individual cards, opened only when needed
  sources.md      every source, timestamped and credited
```

A narrow front door, a big house.

**Procedures and doctrine are different kinds of knowledge, and they age differently.** A four-click procedure dies when the interface changes. A principle like *light falls to a quarter at double the distance* doesn't care what software you're in; it transfers to a different tool entirely. **Doctrine goes on the front page; procedures go in recipes.** This also settles most "wrong tool" conflicts: the doctrine usually transfers even when the clicks don't.

**Keep the extracted procedure plus credit, never copied transcript text.** A fact about how software works belongs to nobody. Four hours of someone's spoken words belong to them. `sources.md` earns its place by making the lineage visible.

---

## 12 · Failure modes this skill has actually hit

| Failure | Symptom | Fix |
|---|---|---|
| Rolling-window dedupe | word count 3–4× too high, impossible wpm | §3 incremental overlap removal |
| 429 on captions | metadata succeeds, caption file never written | `android_vr` client, sleep 5–7 s |
| Silent video | 476-byte caption file containing `[Music]` | abort at §1 |
| Metric measures genre | a talking-head video scores "better" than a real tutorial | §4 warning box |
| Metric blind to concept videos | the best source scores worst | use `why_per_1k` |
| Single API read believed | correct-looking readout, false conclusion | §7: get a second source |
| Path mismatch | `FileNotFoundError` on a file that visibly exists | §3 Windows note |
| Cut with a dependency | a removed sponsor segment produced the thing a later step assumes exists | note it in ✂️ |
| **Selective read, then a saturation claim** | a 3-hour course read for ~40 min plus keyword hits, reported as *"basics done, adds nothing"*; a full read then added 4 more doctrine lines, including a licensing rule | **Read in full by default.** If a read is selective, say so *before* reporting, tier the unread parts 🔴, and **never claim saturation, "adds nothing" or "overlaps" about parts you didn't read** |
| **Source isn't in English** | `--sub-lang en-orig` returns **"There are no subtitles for the requested languages"** while ~100 other languages are listed | **Run `--list-subs` and find the `-orig` track**; whichever language carries `-orig` is the spoken one. Any `en` track is then a **machine translation of a machine transcription**, lossy twice over. **On a technical source this is disqualifying, not just degraded:** translation mangles exact identifiers (`BufferGeometry`, `OrbitControls`), which is exactly where the value lives. **Abort and say why** |
| **`-orig` track mislabelled, human `en` track exists** | `--list-subs` shows e.g. `cs-orig` on an English-speaking video, plus `en` under **subtitles** (not automatic captions) | a human-made `en` subtitle beats any auto track: fetch it with `--write-sub --sub-lang en`, then check the first lines really are English |
| **Frame grab gets 403 or only 360p** | `ffmpeg -i <url>` → 403 Forbidden; `-F` under `android_vr` lists only format 18 | §5b: use the **default** client plus `--download-sections`, never a raw stream URL |
| **TikTok age/login gate** | yt-dlp: *"Unexpected response"* on a public-looking TikTok | §2b rung 1 (page JSON captions), then rung 2 |
| **Short link won't parse** | `tiktok.com/t/...` page has no video JSON | resolve to the full `/@user/video/<id>` URL first (§2b) |
| **Speech-to-text mishears a name** | a character or product name comes back as an everyday word, with full confidence | mark names `[?]`; cross-check against the post text (`desc`) |

---

## 13 · When NOT to use this

- **There's no caption track and no audio route (§2b).** Abort. Don't substitute guesses for a transcript.
- **The user already knows the material.** A card is for capture, not for show.
- **A primary doc exists and is better.** Video is for *discovery*; primary sources are for *instruction*. A card's job is often to be a verified pointer, not the final artifact.
- **It's a one-off curiosity.** Forging takes real effort. A skill is for something that will be done again.

---

*Built from live runs across dozens of videos. Every warning in this file was earned by hitting the thing it warns about.*
