#!/usr/bin/env python3
"""Compose the Play phone screenshots (1080x1920) from the app's own renders.

The captures come from test/store_frames_test.dart (STORE_FRAMES=1, FRAME_LANG).
Play accepts a screenshot whose longer side is at most twice the shorter, and the
raw capture is 1170x2532 (2.16:1), so each frame is scaled to the full height of a
16:9 canvas and set on the app's own surface colour rather than stretched.
"""
import argparse
import glob
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FRAMES = os.path.join(ROOT, "store", "frames")
PLAY_LOCALE = {"en": "en-US", "ar": "ar"}
OUT = "fastlane/metadata/android/{locale}/images/phoneScreenshots"
SURFACE = {"en": (247, 251, 251), "ar": (247, 251, 251)}

W, H = 1080, 1920

ap = argparse.ArgumentParser()
ap.add_argument("--force", action="store_true",
                help="delete shipping files this run would not write")
args = ap.parse_args()

for lang, locale in PLAY_LOCALE.items():
    src_dir = os.path.join(FRAMES, lang)
    files = sorted(glob.glob(os.path.join(src_dir, "*.png")))
    if not files:
        raise SystemExit(f"no frames in {src_dir}; run the capture test first")
    dst_dir = os.path.join(ROOT, OUT.format(locale=locale))
    os.makedirs(dst_dir, exist_ok=True)

    # This script used to empty the destination folder before writing. On 25
    # December that would have deleted four frames that ship and replaced them
    # with two different ones from the two captures in store/frames - and nothing
    # about running it looked dangerous. So: name what this run would write, and
    # refuse if the folder holds anything else. --force is the only way past it.
    planned = {f"{i:02d}-{os.path.splitext(os.path.basename(path))[0]}.png"
               for i, path in enumerate(files, start=1)}
    existing = {os.path.basename(p) for p in glob.glob(os.path.join(dst_dir, "*.png"))}
    extra = sorted(existing - planned)
    if extra and not args.force:
        raise SystemExit(
            "refusing to run: %s holds %d file(s) this run would not write, and this "
            "script deletes before it writes:\n  %s\nRe-run with --force if deleting "
            "them is what you mean." % (os.path.relpath(dst_dir, ROOT), len(extra),
                                        "\n  ".join(extra)))
    for old in glob.glob(os.path.join(dst_dir, "*.png")):
        os.remove(old)
    for i, path in enumerate(files, start=1):
        shot = Image.open(path).convert("RGB")
        scale = H / shot.height
        shot = shot.resize((int(shot.width * scale), H), Image.LANCZOS)
        canvas = Image.new("RGB", (W, H), SURFACE[lang])
        canvas.paste(shot, ((W - shot.width) // 2, 0))
        name = f"{i:02d}-{os.path.splitext(os.path.basename(path))[0]}.png"
        canvas.save(os.path.join(dst_dir, name), "PNG")
        print("wrote", os.path.join(dst_dir, name), canvas.size)
