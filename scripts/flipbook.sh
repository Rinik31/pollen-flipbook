#!/usr/bin/env bash
# pollen-flipbook — turn one Pollinations image into a looping hand-made animation.
#
# The trick: ask an image model for a sprite sheet (a grid of frames in one
# picture). All frames then share the same character, palette and camera,
# because they were drawn in a single pass. Slice the grid, loop it, done.
#
# Usage:
#   ./flipbook.sh --prompt "a small orange cat jumping over a puddle" --out ./cat
#   ./flipbook.sh --prompt "a seed growing into a flower" --frames 12 --cols 4 \
#                 --rows 3 --fps 10 --audio "a soft chime" --out ./flower
#
# Requires: curl, jq, ffmpeg. POLLINATIONS_API_KEY in the environment or in
# ~/.kimi-code/secrets/ключи-провайдеров/pollinations.txt.
set -euo pipefail

API="https://gen.pollinations.ai"
KEY="${POLLINATIONS_API_KEY:-}"
if [[ -z "$KEY" ]]; then
  KEYFILE="${HOME}/.kimi-code/secrets/ключи-провайдеров/pollinations.txt"
  [[ -f "$KEYFILE" ]] && KEY="$(tr -d '[:space:]' < "$KEYFILE")"
fi
[[ -n "$KEY" ]] || { echo "error: no API key (POLLINATIONS_API_KEY or $KEYFILE)" >&2; exit 1; }

prompt=""
out=""
frames=8
cols=4
fps=12
seed=""
model="flux"
width=1024
sheet_height=512
audio_text=""
voice="alloy"
audio_model="openai/tts-1"
sort="none"
rows_override=""
style="flat 2D cartoon, thick clean outlines, plain white background, the subject is the same size and centred in every cell, no background props"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prompt) prompt="$2"; shift 2 ;;
    --out) out="$2"; shift 2 ;;
    --frames) frames="$2"; shift 2 ;;
    --cols) cols="$2"; shift 2 ;;
    --fps) fps="$2"; shift 2 ;;
    --seed) seed="$2"; shift 2 ;;
    --model) model="$2"; shift 2 ;;
    --style) style="$2"; shift 2 ;;
    --audio) audio_text="$2"; shift 2 ;;
    --voice) voice="$2"; shift 2 ;;
    --width) width="$2"; shift 2 ;;
    --sort) sort="$2"; shift 2 ;;
    --rows) rows_override="$2"; shift 2 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "error: unknown option $1" >&2; exit 2 ;;
  esac
done

[[ -n "$prompt" ]] || { echo "error: --prompt is required" >&2; exit 1; }
[[ -n "$out" ]] || { echo "error: --out is required" >&2; exit 1; }
(( frames > 0 && cols > 0 )) || { echo "error: frames and cols must be positive" >&2; exit 1; }
rows=$(( (frames + cols - 1) / cols ))
[[ -n "$rows_override" ]] && rows="$rows_override"

command -v ffmpeg >/dev/null || { echo "error: ffmpeg not found" >&2; exit 1; }
command -v jq >/dev/null || { echo "error: jq not found" >&2; exit 1; }

mkdir -p "$out/frames"

# One seed for the whole picture: the grid is drawn as a single image, so the
# character cannot drift between cells.
[[ -n "$seed" ]] || seed=$(( RANDOM % 100000 ))

sheet_prompt="sprite sheet, ${frames} animation frames arranged in a ${cols} by ${rows} grid, equal cells, each cell shows the next moment of the same action, consistent character and camera, ${prompt}, ${style}"
encoded="$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1]))' "$sheet_prompt")"

height=$(( width * rows / cols ))

echo "generating sprite sheet (${cols}x${rows}, seed ${seed}) ..."
curl -sS --fail-with-body \
  -H "Authorization: Bearer ${KEY}" \
  -o "$out/sheet.jpg" \
  "${API}/image/${encoded}?width=${width}&height=${height}&seed=${seed}&model=${model}&nologo=true&private=true"
[[ -s "$out/sheet.jpg" ]] || { echo "error: empty sprite sheet" >&2; exit 1; }

read -r sw sh < <(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$out/sheet.jpg" | tr ',' ' ')
# Frames are cut on the gutters the model actually left, not on the requested
# grid: ask for 4x3 and you may get 6x3.
if python3 -c "import PIL" 2>/dev/null; then
  script_dir="$(cd "$(dirname "$0")" && pwd)"
  python3 "$script_dir/slice_sheet.py" "$out/sheet.jpg" "$out/frames" --cols "$cols" --rows "$rows" --sort "$sort"
  i=$(find "$out/frames" -name 'f*.png' | wc -l | tr -d ' ')
else
  echo "warning: Pillow missing (pip install pillow), using an even grid" >&2
  cw=$(( sw / cols ))
  ch=$(( sh / rows ))
  i=0
  for (( r=0; r<rows; r++ )); do
    for (( c=0; c<cols; c++ )); do
      (( i < frames )) || break
      printf -v n "%02d" "$i"
      ffmpeg -v error -y -i "$out/sheet.jpg" -vf "crop=${cw}:${ch}:$(( c * cw )):$(( r * ch ))" "$out/frames/f${n}.png"
      i=$(( i + 1 ))
    done
  done
fi
echo "sliced ${i} frames"

# A loop that reads backwards is a cheap way to make the motion breathe
# instead of snapping back to the first pose.
if [[ "${PALINDROME:-1}" == "1" ]]; then
  last=$(( i - 2 ))
  for (( k=last; k>=1; k-- )); do
    printf -v n "%02d" "$k"
    printf -v m "%02d" "$(( i ))"
    cp "$out/frames/f${n}.png" "$out/frames/f${m}.png"
    i=$(( i + 1 ))
  done
  echo "added ping-pong tail, ${i} frames total"
fi

mkdir -p "$out/build"
ffmpeg -v error -y -framerate "$fps" -i "$out/frames/f%02d.png" -vf "scale=iw:ih:flags=neighbor,split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=bayer:bayer_scale=3" "$out/animation.gif"
ffmpeg -v error -y -framerate "$fps" -i "$out/frames/f%02d.png" -c:v libx264 -pix_fmt yuv420p -crf 18 -movflags +faststart "$out/build/silent.mp4"

if [[ -n "$audio_text" ]]; then
  echo "generating sound ..."
  jq -n --arg m "$audio_model" --arg v "$voice" --arg t "$audio_text" \
    '{model:$m, voice:$v, input:$t, response_format:"mp3"}' \
    | curl -sS --fail-with-body -H "Authorization: Bearer ${KEY}" -H "Content-Type: application/json" \
        --data-binary @- -o "$out/sound.mp3" "${API}/v1/audio/speech"
  dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out/build/silent.mp4")
  fade_start=$(awk -v d="$dur" 'BEGIN { printf "%.3f", (d - 0.4 > 0) ? d - 0.4 : 0 }')
  ffmpeg -v error -y -stream_loop -1 -i "$out/sound.mp3" -i "$out/build/silent.mp4" \
    -filter_complex "[0:a]atrim=0:${dur},afade=t=out:st=${fade_start}:d=0.4[a]" \
    -map "[a]" -map 1:v -c:v copy -c:a aac -b:a 128k -t "$dur" "$out/animation.mp4"
else
  mv "$out/build/silent.mp4" "$out/animation.mp4"
fi

rm -rf "$out/build"
echo
echo "done:"
echo "  sheet      $out/sheet.jpg"
echo "  frames     $out/frames/"
echo "  animation  $out/animation.gif"
echo "  animation  $out/animation.mp4"
