# pollen-flipbook

[![Made with pollinations.ai](https://raw.githubusercontent.com/pollinations/pollinations/main/packages/ui/src/brand/badge-made-with.svg)](https://pollinations.ai/?ref=badge)

**Motion for the price of a thumbnail.** One image call, one sprite sheet, a
looping animation with sound — no video model, no GPU, no card.

![cat](examples/cat-leap/animation.gif)

An agent skill in the [Agent Skills](https://docs.claude.com/en/docs/agents-and-tools/agent-skills/overview)
format: drop the folder into a skills directory and the agent knows how to make
flipbooks with Pollinations.

## Why a sprite sheet

Image models are unreliable at drawing eight separate pictures of the same
character. Ask for a sheet and the whole cast is drawn in a single pass, so the
character, line weight and palette cannot drift between frames.

```
prompt  ->  one 1024x512 grid  ->  cut on the gutters  ->  loop  ->  gif + mp4
```

Two details make it hold up:

- **cut on the gutters the model actually left**, not on the requested grid —
  ask for 4x3 and you may get 6x3, and the slicer follows the drawing;
- **order by ink** when the scene grows or assembles (`--sort area`), because
  sheets come back in any order the model felt like.

## Install

```bash
git clone https://github.com/Rinik31/pollen-flipbook
cp -r pollen-flipbook ~/.claude/skills/     # or wherever your agent reads skills
export POLLINATIONS_API_KEY=sk_...
```

Needs `curl`, `jq`, `ffmpeg`, `python3` with Pillow.

## Use

```bash
./scripts/flipbook.sh --prompt "a small orange cat leaping over a puddle" --out cat
```

```
generating sprite sheet (4x2, seed 4242) ...
detected 4x3, 12 frames at 190x190
sliced 12 frames
added ping-pong tail, 22 frames total

done:
  sheet      cat/sheet.jpg
  frames     cat/frames/
  animation  cat/animation.gif
  animation  cat/animation.mp4
```

With narration:

```bash
./scripts/flipbook.sh \
  --prompt "a seed sprouting into a tall sunflower" \
  --frames 12 --cols 4 --rows 3 --fps 10 --sort area \
  --audio "Every tall thing was once a small thing." \
  --out sunflower
```

## Examples

| | |
|---|---|
| ![cat](examples/cat-leap/animation.gif) | ![sunflower](examples/sunflower/animation.gif) |
| `cat-leap` — 8 poses, ping-pong loop, voice | `sunflower` — 18 poses, `--sort area`, silent |

Both sheets live next to their results (`examples/*/sheet.jpg`) — the raw grid
is the honest part: it shows exactly what one generation gave, and what the
slicer had to deal with.

## Flags

| flag | meaning |
|---|---|
| `--prompt` | what happens, no grid words — those are added for you |
| `--frames`, `--cols`, `--rows` | what to ask for; the slicer survives a no |
| `--fps` | playback speed, 10–14 reads as hand-made |
| `--seed` | reroll a bad sheet |
| `--sort area` / `area-desc` | order frames by ink: growth / decay |
| `--audio`, `--voice` | narration mixed into the MP4 only |
| `--model` | any Pollinations image model |
| `--style` | replace the default cartoon look |
| `PALINDROME=0` | play once and snap back instead of breathing |

## Cost

About **$0.0007** per sheet on `flux`, **$0.001** for a narrated loop. Hundreds
of animation drafts for a dollar — that is the whole idea.

## License

MIT. Pollinations models and terms apply to whatever you generate.
