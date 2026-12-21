#!/usr/bin/env python3
"""Compose the Play preview frames (1080x1920) from device captures.

This is the tool the 2026-12-17 preview frames were made with: teal field, amber
pill label, two-line headline over a phone-framed app screen. It was not in the
repo when those frames were posted, so the Arabic set could not be regenerated
and the English set could not be finished. It is in the repo now, and the
measurements below are read off the Arabic frames that shipped, so a rerun puts
both languages on the same geometry:

    canvas 1080x1920
    pill label   top 70, height 91, radius 45, amber #F5B92C, text #0B2B31
    headline     ink top 235 (line 1) and 369 (line 2), white then amber
    subtitle     ink top 497
    phone body   x 134..946 from y 584, radius 63, #0B2B31, screen inset 16px

The device captures come from tool/emulator_shots.sh (the Screenshots (device)
workflow), so every screen in a frame is the running app, never a widget render.
The status bar and the navigation bar are cropped before the screen goes into
the body: they are the emulator's, not the app's.

    python3 store/make_preview_frames.py --lang en --shots build/emulator-shots
    python3 store/make_preview_frames.py --lang ar --shots build/emulator-shots

Every frame names the shot it must find. A missing shot is an error, not a blank
frame, and the same file is never used twice.
"""
import argparse
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1080, 1920

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = {
    "en": {
        "head": "/usr/share/fonts/truetype/noto/NotoSans-ExtraBold.ttf",
        "pill": "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf",
        "sub": "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
    },
    "ar": {
        "head": os.path.join(ROOT, "assets", "fonts", "Almarai-Bold.ttf"),
        "pill": os.path.join(ROOT, "assets", "fonts", "Almarai-Bold.ttf"),
        "sub": os.path.join(ROOT, "assets", "fonts", "Almarai-Regular.ttf"),
    },
}

TEAL = (7, 88, 100)
TEAL_LOW = (10, 110, 124)
TEAL_LOW_R = (11, 96, 110)
AMBER = (245, 185, 44)
INK = (11, 43, 49)
WHITE = (255, 255, 255)
SUB = (234, 246, 252)

# Type sizes are per language: the Arabic face needs 106px to reach the ink
# height the Latin face reaches at 96px, and the pill labels differ too. Both
# land on the same ink tops, so the two sets read as one design.
TYPE = {
    "en": {"head": 96, "pill": 46, "sub": 45, "line_gap": 134},
    "ar": {"head": 106, "pill": 48, "sub": 42, "line_gap": 133},
}

# The copy. Arabic is the shipped set, kept here so the tool reproduces it.
# English mirrors it frame for frame, in the words the 2026-12-17 English
# preview frames already used where those existed.
COPY = {
    "en": [
        ("Trip card", "Your whole trip", "on one card", "Dates, bags and packing progress."),
        ("One bag each", "A separate bag", "for every traveller", "Each person packs their own."),
        ("Day bag", "The day bag", "in one place", "What you need by day, ready before you leave."),
        ("Share the list", "Share the list", "with your travel mates", "One edit shows up for everyone."),
        ("Mark what you packed", "Tick what you packed", "one item at a time", "The progress bar follows."),
        ("Day bag count", "Every bag", "keeps its own count", "The day bag here, the suitcase on its own list."),
        ("Edit destination", "Change the destination", "in seconds", "The new name shows on the trip card."),
    ],
    "ar": [
        ("بطاقة الرحلة", "رحلتك كلها", "في بطاقة", "التواريخ والحقائب ونسبة التجهيز"),
        ("حقيبة لكل مسافر", "حقيبة منفصلة", "لكل مسافر", "كل واحد يجزّم ما يخصه وحده"),
        ("حقيبة اليوم", "حقيبة اليوم", "في مكان واحد", "ما تحتاجه نهارًا، جاهز قبل الخروج"),
        ("شارك القائمة", "شارك القائمة", "مع رفاق السفر", "تعديل واحد يظهر عند الجميع"),
        ("علّم ما حزمته", "علّم ما حزمته", "واحدة واحدة", "النسبة تتحدث مع كل علامة"),
        ("حقيبة اليوم", "لكل حقيبة", "عدّها", "حقيبة اليوم هنا، وحقيبة السفر في قائمتها"),
        ("عدّل الوجهة", "غيّر الوجهة", "في ثوان", "الاسم الجديد يظهر في بطاقة الرحلة"),
    ],
}

# Which capture each frame shows. The device walk names its shots, so a frame
# that points at a screen the walk did not reach fails here instead of shipping
# a frame with the wrong picture in it.
PLAN = {
    # The screens the device walk reaches and confirms in both locales. The
    # return list and the traveller list are not here: the card's "Open return
    # list" opens nothing the walk can confirm, and the traveller chip opens a
    # filter rather than a list. The two frames that used to claim those topics
    # showed a date picker and the trip card itself, under headlines about a
    # return list and about travellers, so they are gone rather than repeated.
    "en": ["01-trip", "02-suitcase", "04-daybag", "06-shared",
           "03-suitcase-ticked", "05-daybag-ticked", "10-dialog-typed"],
    "ar": ["01-trip", "02-suitcase", "04-daybag", "06-shared",
           "03-suitcase-ticked", "05-daybag-ticked", "10-dialog-typed"],
}


def field():
    """The teal field: a flat base with the low glow the shipped frames carry."""
    img = Image.new("RGB", (W, H), TEAL)
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for cx, cy, rad, col in ((180, 2050, 1500, TEAL_LOW), (1150, 1950, 950, TEAL_LOW_R)):
        for i in range(rad, 0, -14):
            t = 1.0 - i / rad
            a = int(255 * (t ** 2.2))
            gd.ellipse([cx - i, cy - i, cx + i, cy + i], fill=tuple(int(c * a / 255) for c in col))
    glow = glow.filter(ImageFilter.GaussianBlur(90))
    px, gx = img.load(), glow.load()
    for y in range(H):
        for x in range(0, W, 1):
            g = gx[x, y]
            s = (g[0] + g[1] + g[2]) / 255.0
            s = min(1.0, s)
            px[x, y] = tuple(int(px[x, y][i] + (g[i] - px[x, y][i]) * s) for i in range(3))
    return img.convert("RGBA")


def ink_bbox(text, font, lang, rtl=False):
    tmp = Image.new("L", (2400, 400), 0)
    d = ImageDraw.Draw(tmp)
    d.text((40, 80), text, font=font, fill=255,
           direction="rtl" if rtl else None, language="ar" if rtl else None)
    b = tmp.getbbox()
    if b is None:
        return None
    return tmp.crop(b)


def place(img, glyphs, top, lang, ink_left=92, ink_right=983):
    """Paste a glyph image on the ink geometry the shipped frames use."""
    if lang == "en":
        x = ink_left
    else:
        x = ink_right - glyphs.width
    img.paste(glyphs, (x, top), glyphs)


def pill(img, text, lang, font_path, size):
    f = ImageFont.truetype(font_path, size)
    rtl = lang == "ar"
    g = ink_bbox(text, f, lang, rtl)
    pad = 36
    w = g.width + pad * 2
    x0 = 90 if lang == "en" else 990 - w
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x0, 70, x0 + w, 70 + 91], 45, fill=AMBER)
    # The label sits on the pill's optical centre, not on its box centre.
    ink = Image.new("RGBA", g.size, INK)
    alpha = g.point(lambda v: 255 if v else 0)
    img.paste(ink, (x0 + pad, 70 + (91 - g.height) // 2), alpha)


def phone(img, shot_path, crop_top, crop_bottom):
    shot = Image.open(shot_path).convert("RGB")
    shot = shot.crop((0, crop_top, shot.width, shot.height - crop_bottom))
    pw = 780
    shot = shot.resize((pw, int(shot.height * pw / shot.width)), Image.LANCZOS)

    # The body sits in a soft dark halo; the shipped frames carry it and it is
    # what separates the phone from the field.
    halo = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(halo).rounded_rectangle([124, 574, 956, H + 40], 70, fill=(0, 24, 34, 120))
    img.alpha_composite(halo.filter(ImageFilter.GaussianBlur(26)))

    d = ImageDraw.Draw(img)
    d.rounded_rectangle([134, 584, 946, H + 40], 63, fill=INK)
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, shot.width, shot.height + 60], 47, fill=255)
    img.paste(shot, (150, 600), mask)


MAX_INK = 896  # 1080 minus the 92px left ink and the 92px right margin


def head_size(lang, lines, rtl):
    """The largest size at which both lines clear the margins.

    The type scale is the shipped one until a line is wider than the frame:
    "with your travel mates" at 96px runs off the right edge, and a headline
    cut by the frame is the defect the review flagged on the Arabic search
    frame. Both lines take the same size so the pair keeps one type scale.
    """
    size = TYPE[lang]["head"]
    while size > 60:
        widths = [ink_bbox(l, ImageFont.truetype(FONTS[lang]["head"], size), lang, rtl).width
                  for l in lines]
        if max(widths) <= MAX_INK:
            return size
        size -= 2
    return size


def frame(lang, spec, shot_path, crop_top, crop_bottom):
    badge, l1, l2, sub = spec
    img = field()
    rtl = lang == "ar"
    size = head_size(lang, (l1, l2), rtl)
    f_head = ImageFont.truetype(FONTS[lang]["head"], size)
    place(img, ink_bbox(l1, f_head, lang, rtl), 235, lang)
    amber = Image.new("RGBA", (1, 1))
    g2 = ink_bbox(l2, f_head, lang, rtl)
    tinted = Image.new("RGBA", g2.size, AMBER)
    alpha = g2.point(lambda v: 255 if v else 0)
    if lang == "en":
        img.paste(tinted, (92, 369), alpha)
    else:
        img.paste(tinted, (983 - g2.width, 369), alpha)
    sub_size = TYPE[lang]["sub"]
    while sub_size > 26:
        f_try = ImageFont.truetype(FONTS[lang]["sub"], sub_size)
        if ink_bbox(sub, f_try, lang, rtl).width <= MAX_INK:
            break
        sub_size -= 1
    f_sub = ImageFont.truetype(FONTS[lang]["sub"], sub_size)
    place(img, ink_bbox(sub, f_sub, lang, rtl), 497, lang)
    pill(img, badge, lang, FONTS[lang]["pill"], TYPE[lang]["pill"])
    phone(img, shot_path, crop_top, crop_bottom)
    return img.convert("RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", required=True, choices=["en", "ar"])
    ap.add_argument("--shots", required=True, help="directory of device captures")
    ap.add_argument("--out", default=os.path.join(ROOT, "docs", "preview"))
    ap.add_argument("--crop-top", type=int, default=96, help="status bar pixels to drop")
    ap.add_argument("--crop-bottom", type=int, default=96, help="navigation bar pixels to drop")
    ap.add_argument("--only", type=int, nargs="*", help="frame numbers to render")
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    used = {}
    for i, (spec, shot) in enumerate(zip(COPY[args.lang], PLAN[args.lang]), start=1):
        if args.only and i not in args.only:
            continue
        path = os.path.join(args.shots, shot + ".png")
        if not os.path.exists(path):
            sys.exit(f"frame {i:02d}: no capture {path}")
        if shot in used:
            sys.exit(f"frame {i:02d} reuses {shot} from frame {used[shot]:02d}")
        used[shot] = i
        img = frame(args.lang, spec, path, args.crop_top, args.crop_bottom)
        out = os.path.join(args.out, f"{args.lang}-{i:02d}.png")
        img.save(out, "PNG")
        print("wrote", out, img.size, "<-", shot)


if __name__ == "__main__":
    main()
