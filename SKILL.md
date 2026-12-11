---
name: pollen-flipbook
description: Turn one idea into a looping hand-drawn flipbook animation (GIF + MP4, with optional voice) using Pollinations image and audio models. Draws a whole sprite sheet in a single image call so every frame shares the same character and palette, slices it on the gutters the model actually left, orders the frames, and assembles a seamless loop with ffmpeg. Use when someone asks for an animation, flipbook, looping cartoon, animated sticker, sprite loop, or a tiny motion clip and no video model is available or affordable.
---

# pollen-flipbook

A flipbook is the oldest animation trick there is: draw the same thing a few
dozen times, change it slightly each time, flip fast. Image models are bad at
video and good at pointing — so this skill draws the whole grid of poses in
**one** image, then flips it.

Because every pose comes from a single generation, the character, line weight,
palette and camera stay identical across frames. Ask a model for eight separate
pictures and you get eight cousins; ask for a sprite sheet and you get one
character blinking.

## When to use it

- someone wants a looping animation, sticker, GIF, flipbook, "cartoon loop"
- a scene needs a small moving thing (a plant growing, a cat landing, a logo
  assembling) and the video models are paid or unavailable
- you need a cheap proof-of-motion before spending on a real video model

Not for: realistic footage, lip-sync, long narrative scenes, anything needing
camera moves over a real world.

## How it works

1. **One prompt, one sheet.** The prompt is wrapped with grid instructions:
   `N frames arranged in a C by R grid, each cell shows the next moment of the
   same action, consistent character and camera`. One image call, one seed.
2. **Cut on the real gutters.** Models do not obey the requested grid — ask for
   4x3 and you may get 6x3. `slice_sheet.py` finds the empty rows and columns
   between drawings and cuts on those, so a disobedient sheet still yields clean
   frames.
3. **Order the frames.** Sheets come back in whatever order the model felt like.
   For growth, assembly or decay, `--sort area` orders frames by the amount of
   ink, which usually reconstructs the intended progression.
4. **Loop, don't snap.** By default the sequence plays forward then backward,
   so the motion breathes instead of jumping from the last pose back to the
   first. `PALINDROME=0` disables it.
5. **Sound is optional.** One paragraph of narration or an exclamation is spoken
   with a Pollinations audio model and mixed into the MP4; the GIF stays silent.

## Run it

```bash
./scripts/flipbook.sh \
  --prompt "a small orange cat leaping over a puddle" \
  --frames 8 --cols 4 --fps 12 \
  --out ./cat
```

Growth with narration:

```bash
./scripts/flipbook.sh \
  --prompt "a seed sprouting into a tall sunflower" \
  --frames 12 --cols 4 --rows 3 --fps 10 --sort area \
  --audio "Every tall thing was once a small thing." --voice alloy \
  --out ./sunflower
```

What lands in `./sunflower`:

```
sheet.jpg          the raw grid, keep it — it is the proof of one generation
frames/            f00.png ... f17.png, same canvas, same scale
animation.gif      the loop
animation.mp4      the loop with sound
```

Useful flags: `--model` (any Pollinations image model), `--seed` (reroll a
sheet), `--style` (replace the default `flat 2D cartoon, thick clean outlines`),
`--width`, `--voice`, `--audio`.

## The part that needs your eyes

Read `sheet.jpg` before you ship it. Three things go wrong:

- **the grid is uneven** — handled, the slicer cuts on gutters;
- **a cell is empty or duplicated** — the slicer skips empty cells, reroll the
  seed if two poses are identical;
- **the character changes costume mid-sheet** — reroll; a different seed fixes
  it more often than a longer prompt.

If the subject drifts in scale between cells, add to `--style`:
`the subject is the same size and centred in every cell`.

## Cost

A sheet of 8–18 poses is one image call: roughly **$0.0007** on `flux`, a
fraction of a cent. A narrated 20-frame loop costs about **$0.001** all in.
That is the point of the trick — motion for the price of a thumbnail.

## Requirements

`curl`, `jq`, `ffmpeg`, `python3` with Pillow. Key from `POLLINATIONS_API_KEY`
or the standard Pollinations key file. No video model, no GPU, no card.
