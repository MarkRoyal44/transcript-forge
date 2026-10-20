# 🎙️ creator-speak — the tutorial-speak compiler

**What this is:** a lexicon for parsing how YouTube creators *talk*, so a transcript written for a person watching a screen can be compiled into words an AI can act on. Think of it as a compiler from human tutorial-speak into AI words. Every entry was seen in a real forge, not invented.

**Why it exists:** a tutorial is made for a viewer who can see the screen. Speech carries only half the lesson. The other half rides on *"this"*, *"like so"* and *"see the difference?"*, and in text those words point at nothing. Each pattern below names **what got lost**, and the **one move** that gets it back.

---

## The table: pattern → what's missing → the move

| # | Class | Sounds like | What's missing | The move |
|---|---|---|---|---|
| 1 | **Pointer** | *this, that, here, there, over here, right here, up here, this guy, this one, this button, this little icon* | **the thing's name** | 👁️ frame at t → write the real name (panel, button, layer, menu path) |
| 2 | **Value gesture** | *like this, like so, about this much, a little bit, a bit more, something like that, until it looks good, play with it* | **the number** | 👁️ frame of the open dialog → read the value. No dialog on screen → 🟡 "to taste" + 🔗 pin |
| 3 | **Comparison** | *see the difference, see how this is different from that, notice how, compare, before and after, now look* | **two states** | 👁️ **pair**: a frame before the change and one after → describe the difference in words |
| 4 | **Result** | *and there you go, boom, voilà, and that's it, there we have it, looks like that* | **the finished state** | 👁️ one frame → it becomes the step's **Done-when picture**, written in words |
| 5 | **Skipped step** | *I already went ahead and, off camera, I'll speed this up, same as before, as I showed last time, you know how to do this*, `[Music]` gaps, time-lapses | **the steps themselves** | frames at the gap's start and end → list what changed; still unknown → 🔴 named, never smoothed |
| 6 | **Minimizer** | *just, simply, real quick, obviously, easy, don't worry about this* | **a precondition** the creator stopped noticing | no frame. Ask "what has to be true for this to be 'just'?" and write the precondition into the card |
| 7 | **Self-correction** | *oops, wait, actually, let me undo that, Ctrl Z, scratch that* | **which version is right** | keep the corrected step only; log the wrong one as a trap ("easy to do X by mistake") |
| 8 | **Unnamed key** | *hit this, press that, use the shortcut* | **the key** | 👁️ frame (many creators show a key overlay); otherwise the menu path in the frame |
| 9 | **Hedge** | *I think, I'm not sure what this does, I usually, personally I like* | nothing lost: it's **signal** | keep it as 🟡; never upgrade to 🟢 (§6: preserve creator uncertainty) |
| 10 | **Inherited context** | *in my last video, part 2, if you followed along, the file from before* | **another source** | find and link that video, or flag the dependency in 🚩 |
| 11 | **Caption garble** | proper nouns mangled ("earbum", "Photo P", "wafer.OBJ") | **the true spelling** | 👁️ frame where the word appears on screen (font menus, file names, titles) → fix it in the garble table |

**Classes 1–4, 8 and 11 are fixed by eyes.** Classes 5–7, 9 and 10 are fixed by thinking. Don't spend a frame on a thinking problem.

---

## Budget: when to look

- **Look only at load-bearing moments** (same rule as §5 pins): the step can't be done, or the doctrine can't be trusted, without the screen.
- **Default cap: ~6 frames read per video.** `forge-see.sh` saves 4 frames per pin; *read* only the 1–2 that answer the question. ≈1,400 tokens per frame read.
- **Concept and talk videos** (triage §4: low UI nouns, high why/1k) almost never need eyes. Skip.
- A **comparison** costs 2 frames, a **pointer** usually 1.

## The scanner (run after §3 cleaning)

```python
import re
CREATOR_SPEAK = {
  'pointer':    r"\b(right here|over here|up here|down here|this (one|guy|thing|button|icon|panel|option|layer)|click (this|here|that))\b",
  'value':      r"\b(like (this|so)|about this much|a (little )?bit (more|less)|something like that|until it looks (good|right)|play (around )?with it)\b",
  'comparison': r"\b(see the difference|(see|notice) how|different from|before and after|compared? (to|with)|now look)\b",
  'result':     r"\b(there you go|boom|voila|and that'?s it|there we (go|have it))\b",
  'skipped':    r"\b(already went ahead|off ?camera|speed (this|it) up|same as (before|last time)|i showed (you )?(before|earlier|last))\b|\[music\]",
  'correction': r"\b(oops|scratch that|let me undo|ctrl ?z|actually,? (no|wait))\b",
  'inherited':  r"\b(last video|previous video|part (one|two|1|2)|if you followed along)\b",
}
def scan(words, stamps):
    """words, stamps from clean_vtt(). Returns [(seconds, class, snippet)]."""
    text = ' '.join(words).lower(); hits = []
    starts = [0]; [starts.append(starts[-1] + len(w) + 1) for w in words]
    for cls, pat in CREATOR_SPEAK.items():
        for m in re.finditer(pat, text):
            wi = max(i for i, c in enumerate(starts) if c <= m.start())
            sec = max((s for s, idx in stamps if idx <= wi), default=0)
            hits.append((sec, cls, text[max(0, m.start()-60):m.end()+40]))
    return sorted(hits)
```

The scan lists **candidates**. Read them in context, keep the load-bearing ones, and send those timestamps to `forge-see.sh`.

## Writing it back

A pin that was looked at changes tier: `🔗 PIN` → **`👁️ SEEN`**, with the timestamp kept:
```
👁️ SEEN 7:02: frame group style = Bevel & Emboss + Gradient Overlay
   (narrator: "this is the frame, I'll give it a bevel like this"; the gradient is never said)
```
👁️ SEEN has the same authority as 🟢 STATED (it's the creator's own screen), **not** ✅ VERIFIED (that needs an independent source or the live software).

## Log

| Date | Video | Class | Said | Seen |
|---|---|---|---|---|
| 2026-10-20 | `5Mxk9VXo3Ts` 4:43–7:04 | value + skipped | "give it a bevel like this" | style stack also has a **Gradient Overlay**; frame = 2 rectangle copies; button 392×93 px |
