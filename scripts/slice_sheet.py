#!/usr/bin/env python3
"""Slice a Pollinations sprite sheet into animation frames.

Image models do not always respect the requested grid: ask for 4x3 and you may
get 6x3. So we do not trust the arithmetic. We find the empty gutters between
drawings, cut on those, and keep the cells in reading order. If no gutters are
found, we fall back to an even grid.

Every frame is written at the same size, content centred without scaling, so
ffmpeg gets a clean sequence and the motion keeps its travel.

Usage:
    python3 slice_sheet.py sheet.jpg out_dir [--cols 4 --rows 3] [--pad 12]

Prints the number of frames written and the grid it detected.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from PIL import Image

WHITE = 238          # a pixel this bright counts as background
EMPTY_RATIO = 0.995  # a line this empty is a gutter


def empty_lines(boxes: list[bool], min_run: int = 3) -> list[tuple[int, int]]:
    """Collapse the boolean "this line is empty" list into runs of gutters."""
    runs: list[tuple[int, int]] = []
    start = None
    for i, is_empty in enumerate(boxes):
        if is_empty and start is None:
            start = i
        elif not is_empty and start is not None:
            if i - start >= min_run:
                runs.append((start, i))
            start = None
    if start is not None and len(boxes) - start >= min_run:
        runs.append((start, len(boxes)))
    return runs


def content_spans(gray, width: int, height: int) -> tuple[list, list]:
    """Return (columns, rows) spans that actually contain drawing."""
    pixels = gray.load()

    col_ink = [0] * width
    row_ink = [0] * height
    for y in range(height):
        for x in range(width):
            if pixels[x, y] < WHITE:
                col_ink[x] += 1
                row_ink[y] += 1

    cols = [ink / height < (1 - EMPTY_RATIO) for ink in col_ink]
    rows = [ink / width < (1 - EMPTY_RATIO) for ink in row_ink]
    return cols, rows


def spans_from_empty(empties: list[bool], total: int) -> list[tuple[int, int]]:
    """Turn empty-line runs back into spans of content between them."""
    gutters = empty_lines(empties)
    spans: list[tuple[int, int]] = []
    cursor = 0
    for start, end in gutters:
        if start - cursor >= 8:
            spans.append((cursor, start))
        cursor = end
    if total - cursor >= 8:
        spans.append((cursor, total))
    return spans


def merge_thin_spans(spans: list[tuple[int, int]]) -> list[tuple[int, int]]:
    """Glue detached bits (a shadow oval, a puddle) back to their drawing.

    Such bits form a span far thinner than the drawings beside them, and sit
    much closer to their own subject than to anything else. A real grid row
    is never that thin, so thin spans merge with their nearest neighbour.
    """
    spans = list(spans)
    while len(spans) > 1:
        tallest = max(end - start for start, end in spans)
        thin = next((i for i, (s, e) in enumerate(spans) if e - s < 0.3 * tallest), None)
        if thin is None:
            break
        gaps_prev = spans[thin][0] - spans[thin - 1][1] if thin > 0 else None
        gaps_next = spans[thin + 1][0] - spans[thin][1] if thin + 1 < len(spans) else None
        if gaps_next is None or (gaps_prev is not None and gaps_prev <= gaps_next):
            spans[thin - 1] = (spans[thin - 1][0], spans[thin][1])
            del spans[thin]
        else:
            spans[thin + 1] = (spans[thin][0], spans[thin + 1][1])
            del spans[thin]
    return spans


def even_spans(total: int, count: int) -> list[tuple[int, int]]:
    step = total / count
    return [(round(i * step), round((i + 1) * step)) for i in range(count)]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("sheet")
    ap.add_argument("out_dir")
    ap.add_argument("--cols", type=int, default=4)
    ap.add_argument("--rows", type=int, default=2)
    ap.add_argument("--pad", type=int, default=10, help="breathing room around each cell")
    ap.add_argument("--sort", default="none",
                    choices=["none", "area", "area-desc"],
                    help="area = smallest drawing first (growth, assembly), "
                         "area-desc = largest first (decay, collapse)")
    args = ap.parse_args()

    src = Image.open(args.sheet).convert("RGB")
    width, height = src.size
    gray = src.convert("L")

    cols_ink, rows_ink = content_spans(gray, width, height)
    xs = merge_thin_spans(spans_from_empty(cols_ink, width))
    ys = merge_thin_spans(spans_from_empty(rows_ink, height))

    if len(xs) < 2 or len(ys) < 2:
        xs = even_spans(width, args.cols)
        ys = even_spans(height, args.rows)
        detected = f"fallback {args.cols}x{args.rows}"
    else:
        detected = f"detected {len(xs)}x{len(ys)}"

    cells = []
    for y0, y1 in ys:
        for x0, x1 in xs:
            cell = src.crop((x0, y0, x1, y1))
            bbox = cell.convert("L").point(lambda v: 255 if v < WHITE else 0).getbbox()
            if bbox is None:            # empty cell, the model left a gap
                continue
            cells.append(cell.crop(bbox))

    if not cells:
        print("error: no drawings found on the sheet", file=sys.stderr)
        return 1

    # A sheet reads in any order the model felt like. For growth or decay the
    # amount of ink is a good stand-in for the moment in time.
    def ink(cell: Image.Image) -> int:
        mask = cell.convert("L").point(lambda v: 255 if v < WHITE else 0)
        return mask.histogram()[255]

    if args.sort != "none":
        cells.sort(key=ink, reverse=args.sort == "area-desc")

    # Same canvas for every frame: biggest drawing decides, the rest is centred.
    # Even, because yuv420p (the usual MP4 pixel format) refuses odd sizes.
    side = max(max(c.width, c.height) for c in cells) + args.pad * 2
    side += side % 2
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("f*.png"):
        old.unlink()

    for i, cell in enumerate(cells):
        canvas = Image.new("RGB", (side, side), (255, 255, 255))
        canvas.paste(cell, ((side - cell.width) // 2, (side - cell.height) // 2))
        canvas.save(out / f"f{i:02d}.png")

    print(f"{detected}, {len(cells)} frames at {side}x{side}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
