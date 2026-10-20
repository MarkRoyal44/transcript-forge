#!/usr/bin/env bash
# forge-see.sh: look at the screen at a pin, then throw the video away.
#
#   forge-see.sh <video_id> <t> [t ...]     t = seconds, m:ss or h:mm:ss
#   forge-see.sh --clean <video_id>          delete every frame for that video
#
# For each t: downloads a ~9 s video-only slice (1080p max) starting 1 s before t,
# pulls 4 frames (t, t+2, t+4, t+6), DELETES THE SLICE, prints the frame paths.
# No full video is ever downloaded and no clip outlives this script.
# Frames stay in $FORGE_FRAMES/<id>/ until --clean (run it once the card is saved).
#
# Needs: yt-dlp and ffmpeg. Set FFMPEG_DIR if ffmpeg isn't on your PATH.
# Set FORGE_FRAMES to choose where frames go (default: <temp>/forge-frames).
#
# Hard-won notes:
#  - Use yt-dlp's DEFAULT client here. android_vr (the caption client in §2) only
#    offers 360p, and its direct URLs return 403 to ffmpeg.
#  - --download-sections needs ffmpeg; without it the slice download fails.

set -u
ROOT="${FORGE_FRAMES:-${TMPDIR:-${TEMP:-/tmp}}/forge-frames}"

if [ "${1:-}" = "--clean" ]; then
  rm -rf "$ROOT/${2:?video id}" && echo "cleaned $ROOT/$2"; exit 0
fi

if [ -n "${FFMPEG_DIR:-}" ]; then FFD="$FFMPEG_DIR"
else FFD="$(dirname "$(command -v ffmpeg 2>/dev/null || echo /missing/ffmpeg)")"; fi
[ -e "$FFD/ffmpeg" ] || [ -e "$FFD/ffmpeg.exe" ] || { echo "ffmpeg not found: install it or set FFMPEG_DIR"; exit 1; }

ID="${1:?usage: forge-see.sh <video_id> <t> [t ...]}"; shift
OUT="$ROOT/$ID"; mkdir -p "$OUT"

secs() { local IFS=:; local p=($1) s=0; for x in "${p[@]}"; do s=$((s*60 + 10#$x)); done; echo $s; }

for T in "$@"; do
  S=$(secs "$T"); A=$((S>0 ? S-1 : 0)); B=$((S+8))
  CLIP="$OUT/clip_$S.mp4"
  yt-dlp "https://youtu.be/$ID" --ffmpeg-location "$FFD" \
    -f "bv*[height<=1080][ext=mp4]/bv*[height<=1080]/b" \
    --download-sections "*$A-$B" --no-playlist --no-warnings --quiet -o "$CLIP" \
    || { echo "FAIL $T (slice download)"; continue; }
  for o in 1 3 5 7; do
    "$FFD/ffmpeg" -loglevel error -y -ss $o -i "$CLIP" -frames:v 1 -vf "scale=1280:-2" \
      "$OUT/f_${S}_+$((o-1)).jpg"
  done
  rm -f "$CLIP"
  ls "$OUT"/f_${S}_*.jpg 2>/dev/null
  sleep 3
done
