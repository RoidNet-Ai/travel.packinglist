#!/usr/bin/env python3
"""Compose the Arabic iPad store frames from the device captures.

Same method as the phone frames in make_preview_frames.py, for a canvas that
renderer does not cover: the ten approved ar-SA iPad frames are the templates,
and only the screen inside each card is replaced.

    card      x 107..1826, top y 1120, radius 65, bleeding off the canvas bottom
    pill      top 133, height 185, right edge 1892, amber #FFC83C
    headline  ink top 441 and 703, right edge 1878
    subtitle  ink top 940, right edge 1884

Six frames keep their own headline. Four had no honest partner among the
captures, so their copy block is repainted from a fitted surface and redrawn in
Almarai at the measured sizes, with the wording taken from the approved phone
set so both sets say the same thing.

    python3 store/make_ipad_frames.py --templates <dir with 01..10.png> \
        --shots captures-ar --out out/ipad
"""
import argparse
import os

from PIL import Image, ImageDraw, ImageFont, ImageFilter
import numpy as np

TPL = {}
CAP = {1:'01-trip.png', 2:'02-suitcase.png', 3:'08-traveller.png',
       4:'04-daybag.png', 5:'10-dialog-typed.png', 6:'07-return.png',
       7:'17-trips.png', 8:'16-notes.png', 9:'06-shared.png',
       10:'13-settings.png'}
NEW = {4:("حقيبة اليوم", "حقيبة اليوم", "في مكان واحد", "ما تحتاجه نهارًا، جاهز قبل الخروج."),
       5:("عدّل الوجهة", "غيّر الوجهة", "في ثوان", "الاسم الجديد يظهر في بطاقة الرحلة."),
       9:("شارك القائمة", "شارك القائمة", "مع رفاق السفر", "تعديل واحد يظهر عند الجميع."),
       10:("الإعدادات", "اضبط التطبيق", "مرة واحدة", "الخط والصوت واللغة كما تحب."),
       8:("سجّل ما فاتك", "سجّل ما فاتك", "للرحلة المقبلة", "الغرض المنسي يظهر في القائمة المقبلة.")}

CARD_X0, CARD_Y0, CARD_X1 = 107, 1120, 1826
CARD_W = CARD_X1 - CARD_X0 + 1
RAD = 65
GOLD = (255, 200, 60)
PILL_INK = (16, 33, 33)
WHITE = (255, 255, 255)
FONT_DIR = None
BOLD = None
REG = None
HEAD, PILL, SUB = 228, 88, 94
R_HEAD, R_SUB, R_PILL = 1878, 1884, 1892
T1, T2, TS, TP = 441, 703, 940, 193
PILL_TOP, PILL_H, PILL_PAD = 133, 185, 88

def ink_layer(text, font, colour):
    tmp = Image.new("RGBA", (3400, 800), (0, 0, 0, 0))
    d = ImageDraw.Draw(tmp)
    d.text((60, 200), text, font=font, fill=colour + (255,))
    bb = tmp.getbbox()
    return tmp.crop(bb) if bb else None

def put(base, text, fontpath, size, colour, right_x, ink_top):
    f = ImageFont.truetype(fontpath, size)
    g = ink_layer(text, f, colour)
    if g is None: return 0
    base.paste(g, (right_x - g.width, ink_top), g)
    return g.width

def plate():
    arrs = [np.array(Image.open(TPL[i]).convert('RGB').crop((0, 0, 2064, 1118)), dtype=np.float32) for i in range(1, 11)]
    med = np.median(np.stack(arrs), axis=0)
    h, w = 1118, 2064
    ys, xs = np.mgrid[0:h, 0:w]
    bright = med.mean(axis=2)
    sel = bright < 110           # the field only: text and pill are always brighter
    X = xs[sel].astype(np.float64) / w
    Y = ys[sel].astype(np.float64) / h
    A = np.stack([np.ones_like(X), X, Y, X*X, X*Y, Y*Y, X*X*X, X*X*Y, X*Y*Y, Y*Y*Y], axis=1)
    out = np.zeros((h, w, 3), dtype=np.float32)
    XX = xs.astype(np.float64) / w
    YY = ys.astype(np.float64) / h
    AA = np.stack([np.ones_like(XX), XX, YY, XX*XX, XX*YY, YY*YY, XX*XX*XX, XX*XX*YY, XX*YY*YY, YY*YY*YY], axis=-1)
    for c in range(3):
        vals = med[..., c][sel].astype(np.float64)
        coef, *_ = np.linalg.lstsq(A, vals, rcond=None)
        pred = AA @ coef
        out[..., c] = pred.astype(np.float32)
        print("channel", c, "residual p99", round(float(np.percentile(np.abs(A @ coef - vals), 99)), 2))
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def clean_gap(name, target):
    a = np.array(Image.open(name).convert('RGB').crop((0, 96, 1080, 2352)), dtype=np.float32)
    row = a[:, 60:1020, :]
    m = row.mean(axis=(1, 2)); s = row.std(axis=(1, 2))
    ok = [y for y in range(0, 1200) if m[y] > 235 and s[y] < 9]
    runs = []; st = None; p = None
    for y in ok:
        if st is None: st = y
        elif y - p > 2: runs.append((st, p)); st = y
        p = y
    if st is not None: runs.append((st, p))
    runs = [r for r in runs if r[1] - r[0] >= 25 and r[0] > 100]
    if not runs: return 0
    return min(runs, key=lambda r: abs(r[0] - target))[0]

OFFSET_TARGET = {2: 380, 3: 380, 4: 380, 6: 380, 9: 380}
FIXED_OFFSET = {5: 624, 8: 740}

def main():
    global TPL, CAP, BOLD, REG, FONT_DIR
    BOLD = os.path.join(FONT_DIR, 'Almarai-Bold.ttf')
    REG = os.path.join(FONT_DIR, 'Almarai-Regular.ttf')
    TPL = {i: os.path.join(ARGS.templates, '%02d.png' % i) for i in range(1, 11)}
    CAP = {k: os.path.join(ARGS.shots, v) for k, v in CAP.items()}
    PL = plate()
    os.makedirs(ARGS.out, exist_ok=True)
    log = []
    for i in range(1, 11):
        base = Image.open(TPL[i]).convert('RGB')
        if i in NEW:
            pill_t, l1, l2, sub = NEW[i]
            base.paste(PL, (0, 0))
            d = ImageDraw.Draw(base)
            f = ImageFont.truetype(BOLD, PILL)
            gw = ink_layer(pill_t, f, PILL_INK).width
            pw = gw + 2 * PILL_PAD
            d.rounded_rectangle([R_PILL - pw, PILL_TOP, R_PILL, PILL_TOP + PILL_H - 1], radius=PILL_H // 2, fill=GOLD)
            put(base, pill_t, BOLD, PILL, PILL_INK, R_PILL - PILL_PAD, TP)
            w1 = put(base, l1, BOLD, HEAD, WHITE, R_HEAD, T1)
            w2 = put(base, l2, BOLD, HEAD, GOLD, R_HEAD, T2)
            w3 = put(base, sub, REG, SUB, WHITE, R_SUB, TS)
            log.append((i, "redrawn", w1, w2, w3))
        cap = Image.open(CAP[i]).convert('RGB').crop((0, 96, 1080, 2400 - 48))
        off = clean_gap(CAP[i], OFFSET_TARGET[i]) if i in OFFSET_TARGET else FIXED_OFFSET.get(i, 0)
        h = round(cap.height * CARD_W / cap.width)
        sc = cap.resize((CARD_W, h), Image.LANCZOS)
        oy = round(off * CARD_W / 1080)
        card = sc.crop((0, oy, CARD_W, oy + (2752 - CARD_Y0)))
        log.append((i, "offset", off))
        mask = Image.new('L', card.size, 255)
        md = ImageDraw.Draw(mask)
        md.rectangle([0, RAD, card.width, card.height], fill=255)
        md.rounded_rectangle([0, 0, card.width - 1, 2 * RAD], radius=RAD, fill=255)
        # clear the top corners
        corner = Image.new('L', card.size, 0)
        cd = ImageDraw.Draw(corner)
        cd.rounded_rectangle([0, 0, card.width - 1, card.height + 2 * RAD], radius=RAD, fill=255)
        base.paste(card, (CARD_X0, CARD_Y0), corner)
        base.save(os.path.join(ARGS.out, '%02d.png' % i))
        if i not in NEW: log.append((i, "kept copy", CAP[i]))
    for l in log: print(l)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--templates", required=True)
    ap.add_argument("--shots", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--fonts", default=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "fonts"))
    ARGS = ap.parse_args()
    FONT_DIR = ARGS.fonts
    main()
