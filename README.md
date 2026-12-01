# 🔨 transcript-forge

**Turn any YouTube tutorial, TikTok or Instagram Reel into a verified, reusable AI skill without watching it.**

An agent skill (Claude Code / Agent Skills format) that reads a video's caption track, extracts the steps and the reasoning behind them, and writes two documents: a precise **skill card** for your AI and a plain-language **lesson** for you.

Made by **[Tech-Ants LLC](https://github.com/MarkRoyal44)** 👾

---

## Why

Screen-recording tools sample a few frames and lose most of a walkthrough. Captions carry every spoken word, as text. But captions can't see the screen, so when a narrator says *"click this right here"*, the honest move is to **cite the moment, not guess it**.

transcript-forge is built around that idea:

- **📜 Read the words, not the pixels.** Captions first; the whole video is never downloaded.
- **👁️ Look only where the words point.** When a load-bearing pin says *"like this"*, the agent grabs a ~9-second slice, saves 4 frames, deletes the slice, and writes what it saw as `👁️ SEEN`. *(new in v1.1, needs ffmpeg)*
- **🎙️ creator-speak.** An 11-pattern lexicon that compiles tutorial-speak (*this, like so, see the difference, there you go, just*) into what's missing and the one move that recovers it, plus a scanner that finds them with timestamps.
- **📱 Short-form lane.** TikTok and Instagram Reels are covered too. The skill reads TikTok's own auto-captions straight from the page JSON (no download, no speech-to-text). When a clip has none, it transcribes the audio with a **local** Whisper and deletes the media as soon as the text prints. Names and numbers heard by a machine get marked `[?]`. *(new in v1.2)*
- **🏷️ Every claim carries where it came from.** Stated · taste · supplied · pinned · guessed · verified. Soft spots stay visible even after twenty cards are compiled into one skill.
- **🔗 Pins instead of guesses.** Moments that need the screen become timestamped deep links back to the creator (`youtu.be/ID?t=1231`), with the spoken phrase attached so the pin survives link rot. The skill sends the creator traffic instead of competing with them.
- **🐍 The Venom Check.** Bold claims (stats, "studies show", money, law, security) are tested against an independent source before they become doctrine. Speakers who sell what they praise start at ❓. Debunked claims are cut and logged so nobody learns them again.
- **🧑🤖 Two readers, two documents.** The AI gets exact names and preconditions; the human gets a ladder from zero. Neither is a translation of the other.
- **📚 Many videos make one skill.** New sources join an existing skill as recipes, and the field is "done" when a new video adds zero new doctrine lines.

## Install

1. Install [`yt-dlp`](https://github.com/yt-dlp/yt-dlp) and Python 3. Optional: [`ffmpeg`](https://ffmpeg.org) to let the agent look at pins, plus a local [Whisper](https://github.com/openai/whisper) for short clips that have no captions.
2. Copy this folder into your skills directory:
   ```bash
   git clone https://github.com/MarkRoyal44/transcript-forge ~/.claude/skills/transcript-forge
   ```
3. Send your agent a YouTube, TikTok or Reel link: *"forge this"*, *"build a skill from this video"* or *"what does this video teach?"*

## What a run produces

```
<field>/
  SKILL.md      shared doctrine, true across all sources
  recipes/      one card per technique, opened only when needed
  sources.md    every source, credited, with its venom check and cuts
```

…plus a separate lesson in your notes, and a one-line report:

```
🐍 Venom check: 5 claims · ✅ 3 · ⚠️ 1 · ❓ 1 · ❌ 0
```

## Hard-won details inside

- The `android_vr` yt-dlp client and 429 back-off notes for caption downloads
- The **rolling-window dedupe trap** (auto-captions inflate word counts ~4×) and the fix
- A words-per-minute sanity check that catches bad dedupes
- A triage metric for telling tutorials from talking heads from concept videos, and the three times it lied
- Why frame grabs need yt-dlp's **default** client (the caption client caps at 360p and 403s)
- TikTok's hidden caption track (`claInfo.captionInfos` in the page JSON) and the age/login-gate workarounds
- A failure-mode table, every row earned the hard way

## License

MIT © 2026 Tech-Ants LLC. Credit the creators whose videos you forge; the pins do that for you.
