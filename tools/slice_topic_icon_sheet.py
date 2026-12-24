#!/usr/bin/env python3
"""Slice a generated topic icon sheet into tintable transparent PNGs.

The sheet must hold one black-on-white icon per grid cell, in the same order
as the subject's topics in assets/data/topics_and_subtopics.json, reading
left-to-right, top-to-bottom. Trailing cells may be blank.

Usage:
    python3 tools/slice_topic_icon_sheet.py SHEET.jpg "Modern History" 5 3

Writes assets/images/topics/<subject_slug>/<topic_slug>.png (256x256, pure
black with anti-aliased alpha) and prints the Dart map entries to paste into
lib/core/constants/topic_icon_assets.dart.
"""

import json
import os
import re
import sys

from PIL import Image

CATALOG = "assets/data/topics_and_subtopics.json"
OUT_ROOT = "assets/images/topics"
SIZE = 256
INNER = 216
WHITE_CUTOFF = 235
BLACK_CUTOFF = 40


def slugify(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")


def to_alpha(cell: Image.Image) -> Image.Image:
    span = WHITE_CUTOFF - BLACK_CUTOFF

    def level(v: int) -> int:
        if v >= WHITE_CUTOFF:
            return 0
        if v <= BLACK_CUTOFF:
            return 255
        return round((WHITE_CUTOFF - v) * 255 / span)

    return cell.point(level)


def main() -> None:
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    sheet_path, subject, cols, rows = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])

    with open(CATALOG) as f:
        topics = list(json.load(f)[subject].keys())
    if len(topics) > cols * rows:
        sys.exit(f"{subject} has {len(topics)} topics but the grid only has {cols * rows} cells")

    sheet = Image.open(sheet_path).convert("L")
    width, height = sheet.size
    cell_w, cell_h = width / cols, height / rows

    subject_slug = slugify(subject)
    out_dir = os.path.join(OUT_ROOT, subject_slug)
    os.makedirs(out_dir, exist_ok=True)

    dart_entries = []
    for idx, topic in enumerate(topics):
        r, c = divmod(idx, cols)
        box = (
            round(c * cell_w),
            round(r * cell_h),
            round((c + 1) * cell_w),
            round((r + 1) * cell_h),
        )
        alpha = to_alpha(sheet.crop(box))
        bbox = alpha.point(lambda a: 255 if a > 20 else 0).getbbox()
        if bbox is None:
            sys.exit(f"Cell {idx + 1} ({topic}) is empty")
        icon = alpha.crop(bbox)

        bw, bh = icon.size
        scale = INNER / max(bw, bh)
        nw, nh = max(1, round(bw * scale)), max(1, round(bh * scale))
        icon = icon.resize((nw, nh), Image.Resampling.LANCZOS)

        mask = Image.new("L", (SIZE, SIZE), 0)
        mask.paste(icon, ((SIZE - nw) // 2, (SIZE - nh) // 2))
        out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
        out.putalpha(mask)

        topic_slug = slugify(topic)
        out_path = os.path.join(out_dir, f"{topic_slug}.png")
        out.save(out_path, "PNG", optimize=True)
        print(f"{idx + 1:2d}. {out_path}  bbox={bw}x{bh}  ({os.path.getsize(out_path) / 1024:.1f} KB)")
        dart_entries.append(f"    '{topic}': '$_dir/{topic_slug}.png',")

    print(f"\n    // {subject} ({len(topics)})  [replace $_dir with the {subject_slug} dir constant]")
    print("\n".join(dart_entries))


if __name__ == "__main__":
    main()
