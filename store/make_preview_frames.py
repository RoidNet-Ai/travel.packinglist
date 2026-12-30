#!/usr/bin/env python3
"""Compose the store frames from device captures.

This is the tool the 2026-12-17 preview frames were made with: teal field, amber
pill label, two-line headline over a phone-framed app screen. It was not in the
repo when those frames were posted, so the Arabic set could not be regenerated
and the English set could not be finished. It is in the repo now, and the
measurements below are read off the Arabic frames that shipped, so a rerun puts
both languages on the same geometry:

    design canvas 1080x1920
    pill label   top 70, height 91, radius 45, amber #F5B92C, text #0B2B31
    headline     ink top 235 (line 1) and 369 (line 2), white then amber
    subtitle     ink top 497
    phone body   x 134..946 from y 584, radius 63, #0B2B31, screen inset 16px

Play takes 1080x1920. Apple takes 1320x2868 and 1179x2556, so every coordinate
is written in the design canvas and multiplied by S = min(w/1080, h/1920):
nothing is stretched and nothing is letterboxed. A taller canvas simply shows
more of the app screen under the phone's bottom edge, which is why the phone
bleeds off the canvas.

The device captures come from tool/emulator_shots.sh (the Screenshots (device)
workflow), so every screen in a frame is the running app, never a widget render.
The phone's own status bar and navigation bar are dropped: they are the
emulator's, not the app's.

    python3 store/make_preview_frames.py --lang en --shots build/emulator-shots
    python3 store/make_preview_frames.py --lang ar --shots build/emulator-shots --size apple-1320
"""
import argparse
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

DESIGN_W, DESIGN_H = 1080, 1920
W, H = DESIGN_W, DESIGN_H
S = 1.0

SIZES = {
    "play": (1080, 1920),
    "apple-1320": (1320, 2868),
    "apple-1179": (1179, 2556),
}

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
SUB = (234, 246, 252)

TYPE = {
    "en": {"head": 96, "pill": 46, "sub": 45},
    "ar": {"head": 106, "pill": 48, "sub": 42},
}

# Ink geometry in design units.
PILL_TOP, PILL_H, PILL_R, PILL_PAD = 70, 91, 45, 36
LINE1_TOP, LINE2_TOP, SUB_TOP = 235, 369, 497
INK_LEFT, INK_RIGHT = 92, 983
MAX_INK = INK_RIGHT - INK_LEFT + 1

COPY = {
    "en": [
        ("Trip card", "Your whole trip", "on one card", "Dates, bags and packing progress."),
        ("One bag each", "A separate bag", "for every traveller", "Each person packs their own."),
        ("Day bag", "The day bag", "in one place", "What you need by day, ready before you leave."),
        ("Return list", "Don't forget anything", "on the way back", "A return list of its own, separate from the bag."),
        ("Share the list", "Share the list", "with your travel mates", "One edit shows up for everyone."),
        ("Add anything", "Add your own", "in two taps", "Any item, any bag, any traveller."),
        ("Find it fast", "Find any item", "in seconds", "One search across every bag."),
        ("Edit destination", "Change the destination", "in seconds", "The new name shows on the trip card."),
        ("All your trips", "Every trip", "in one place", "Each trip keeps its own bags and ticks."),
        ("Next-trip notes", "Never pack the same", "thing twice", "What you missed last trip waits in the next list."),
    ],
    "ar": [
        ("سجّل ما فاتك", "سجّل ما فاتك", "للرحلة المقبلة", "الغرض المنسي يظهر في القائمة المقبلة"),
        ("عدّل الوجهة", "غيّر الوجهة", "في ثوان", "الاسم الجديد يظهر في بطاقة الرحلة"),
        ("شارك القائمة", "شارك القائمة", "مع رفاق السفر", "تعديل واحد يظهر عند الجميع"),
        ("قائمة العودة", "لا تنسَ شيئًا", "في العودة", "قائمة رجوع مستقلة عن الحقيبة"),
        ("حقيبة اليوم", "حقيبة اليوم", "في مكان واحد", "ما تحتاجه نهارًا، جاهز قبل الخروج"),
        ("قائمة الحقيبة", "كل غرض", "في مكانه", "قائمة واحدة لكل ما تحتاجه في السفر"),
        ("كل مسافر", "قائمة باسمه", "وحده", "كل واحد يجزّم اللي يخصه"),
        ("كل رحلاتك", "رحلاتك كلها", "في مكان", "كل رحلة تحفظ حقائبها وعلاماتها"),
        ("الإعدادات", "اضبط التطبيق", "مرة واحدة", "الخط والصوت واللغة كما تحب"),
        ("بطاقة الرحلة", "رحلتك كلها", "في بطاقة", "التواريخ والحقائب ونسبة التجهيز"),
    ],
}

PLAN = {
    # Ten distinct screens the device walk reaches and confirms. Play takes the
    # first eight, Apple all ten. No screen is used twice: the ticked variants
    # of the suitcase and day-bag lists are the same screen with one checkbox
    # changed, so they are not separate frames.
    #
    # The trip pass appears once. A second capture of it at a different packing
    # percentage is the same screen, so the search screen takes that place.
    #
    # The tenth is the next-trip notes dialog, a screen of its own rather than a
    # second state of one already in the set. The trips list stays out because
    # it is empty under its one trip, and the settings list stays out because it
    # carries the upgrade row, which is offer wording a store image may not
    # show.
    "en": ["01-trip", "02-suitcase", "04-daybag", "07-return", "06-shared",
           "15-add-item", "14-search", "10-dialog-typed", "12-templates",
           "16-notes"],
    # The add-item sheet never opens in the Arabic walk: the button reads
    # «أضف غرضًا» and neither the label match nor the mirrored tap opens it, so
    # the Arabic set is the seven screens that do photograph clean.
    "ar": ["16-notes", "10-dialog-typed", "06-shared", "07-return", "04-daybag", "02-suitcase", "08-traveller", "17-trips", "13-settings", "01-trip"],
}


def s(v):
    return int(round(v * S))


def set_size(name):
    global W, H, S
    W, H = SIZES[name]
    S = min(W / DESIGN_W, H / DESIGN_H)


def field():
    """The teal field: a flat base with the low glow the shipped frames carry."""
    img = Image.new("RGB", (W, H), TEAL)
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for cx, cy, rad, col in ((180, 2050, 1500, TEAL_LOW), (1150, 1950, 950, TEAL_LOW_R)):
        for i in range(s(rad), 0, -max(1, s(14))):
            t = 1.0 - i / s(rad)
            a = int(255 * (t ** 2.2))
            gd.ellipse([s(cx) - i, s(cy) - i, s(cx) + i, s(cy) + i],
                       fill=tuple(int(c * a / 255) for c in col))
    glow = glow.filter(ImageFilter.GaussianBlur(s(90)))
    px, gx = img.load(), glow.load()
    for y in range(H):
        for x in range(W):
            g = gx[x, y]
            k = min(1.0, (g[0] + g[1] + g[2]) / 255.0)
            p = px[x, y]
            px[x, y] = tuple(int(p[i] + (g[i] - p[i]) * k) for i in range(3))
    return img.convert("RGBA")


def ink_bbox(text, font, lang, rtl=False):
    tmp = Image.new("L", (2600, 500), 0)
    d = ImageDraw.Draw(tmp)
    d.text((50, 100), text, font=font, fill=255,
           direction="rtl" if rtl else None, language="ar" if rtl else None)
    b = tmp.getbbox()
    return None if b is None else tmp.crop(b)


def place(img, glyphs, top, lang):
    x = s(INK_LEFT) if lang == "en" else s(INK_RIGHT) - glyphs.width
    img.paste(glyphs, (x, s(top)), glyphs)


def fit_head(lang, lines, rtl):
    size = TYPE[lang]["head"]
    while size > 60:
        widths = [ink_bbox(l, ImageFont.truetype(FONTS[lang]["head"], s(size)), lang, rtl).width
                  for l in lines]
        if max(widths) <= s(MAX_INK):
            return size
        size -= 2
    return size


def fit_sub(lang, text, rtl):
    size = TYPE[lang]["sub"]
    while size > 24:
        if ink_bbox(text, ImageFont.truetype(FONTS[lang]["sub"], s(size)), lang, rtl).width <= s(MAX_INK):
            return size
        size -= 1
    return size


def pill(img, text, lang):
    f = ImageFont.truetype(FONTS[lang]["pill"], s(TYPE[lang]["pill"]))
    rtl = lang == "ar"
    g = ink_bbox(text, f, lang, rtl)
    pad = s(PILL_PAD)
    w = g.width + pad * 2
    x0 = s(90) if lang == "en" else s(990) - w
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x0, s(PILL_TOP), x0 + w, s(PILL_TOP + PILL_H)], s(PILL_R), fill=AMBER)
    ink = Image.new("RGBA", g.size, INK)
    alpha = g.point(lambda v: 255 if v else 0)
    img.paste(ink, (x0 + pad, s(PILL_TOP) + (s(PILL_H) - g.height) // 2), alpha)


def phone(img, shot_path, crop_top, crop_bottom):
    shot = Image.open(shot_path).convert("RGB")
    shot = shot.crop((0, crop_top, shot.width, shot.height - crop_bottom))
    pw = s(780)
    shot = shot.resize((pw, int(shot.height * pw / shot.width)), Image.LANCZOS)

    halo = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(halo).rounded_rectangle(
        [s(124), s(574), s(956), H + s(40)], s(70), fill=(0, 24, 34, 120))
    img.alpha_composite(halo.filter(ImageFilter.GaussianBlur(s(26))))

    d = ImageDraw.Draw(img)
    d.rounded_rectangle([s(134), s(584), s(946), H + s(40)], s(63), fill=INK)
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, shot.width, shot.height + s(60)], s(47), fill=255)
    img.paste(shot, (s(150), s(600)), mask)


def frame(lang, spec, shot_path, crop_top, crop_bottom):
    badge, l1, l2, sub = spec
    img = field()
    rtl = lang == "ar"
    head = fit_head(lang, (l1, l2), rtl)
    f_head = ImageFont.truetype(FONTS[lang]["head"], s(head))
    place(img, ink_bbox(l1, f_head, lang, rtl), LINE1_TOP, lang)
    g2 = ink_bbox(l2, f_head, lang, rtl)
    tinted = Image.new("RGBA", g2.size, AMBER)
    alpha = g2.point(lambda v: 255 if v else 0)
    x2 = s(INK_LEFT) if lang == "en" else s(INK_RIGHT) - g2.width
    img.paste(tinted, (x2, s(LINE2_TOP)), alpha)
    f_sub = ImageFont.truetype(FONTS[lang]["sub"], s(fit_sub(lang, sub, rtl)))
    place(img, ink_bbox(sub, f_sub, lang, rtl), SUB_TOP, lang)
    pill(img, badge, lang)
    phone(img, shot_path, crop_top, crop_bottom)
    return img.convert("RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lang", required=True, choices=["en", "ar"])
    ap.add_argument("--shots", required=True, help="directory of device captures")
    ap.add_argument("--out", default=os.path.join(ROOT, "docs", "preview"))
    ap.add_argument("--size", default="play", choices=sorted(SIZES))
    ap.add_argument("--count", type=int, default=0, help="frames to write (0 = the whole plan)")
    ap.add_argument("--crop-top", type=int, default=96, help="status bar pixels to drop")
    # The bottom crop takes the system gesture bar and nothing else: the app's
    # own navigation labels sit just above it, and a crop that reached them
    # sliced every label on every frame that shows the bar.
    ap.add_argument("--crop-bottom", type=int, default=48, help="system navigation pixels to drop")
    ap.add_argument("--only", type=int, nargs="*", help="frame numbers to render")
    args = ap.parse_args()

    set_size(args.size)
    out = args.out if args.size == "play" else os.path.join(args.out, args.size)
    os.makedirs(out, exist_ok=True)

    plan = list(zip(COPY[args.lang], PLAN[args.lang]))
    if args.count:
        plan = plan[:args.count]
    used = {}
    for i, (spec, shot) in enumerate(plan, start=1):
        if args.only and i not in args.only:
            continue
        path = os.path.join(args.shots, shot + ".png")
        if not os.path.exists(path):
            sys.exit(f"frame {i:02d}: no capture {path}")
        if shot in used:
            sys.exit(f"frame {i:02d} reuses {shot} from frame {used[shot]:02d}")
        used[shot] = i
        img = frame(args.lang, spec, path, args.crop_top, args.crop_bottom)
        name = os.path.join(out, f"{args.lang}-{i:02d}.png")
        img.save(name, "PNG")
        print("wrote", name, img.size, "<-", shot)


if __name__ == "__main__":
    main()
