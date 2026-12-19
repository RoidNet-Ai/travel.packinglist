#!/usr/bin/env python3
"""Extra designed store frames (07-10) and iPad sets, composed from the
app's own designed screenshots and icon. Deterministic, offline."""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEAL = (7, 88, 100)
CREAM = (234, 246, 252)
ORANGE = (245, 146, 44)

CARDS = {
    "en": [
        ("3 ready templates", "City, beach and winter — no account"),
        ("Unlock one more", "Watch an ad, or go Plus for all eight"),
        ("Works offline", "Your lists stay on your device"),
        ("English and Arabic", "Full right-to-left Arabic lists"),
    ],
    "ar": [
        ("٣ قوالب جاهزة", "مدينة وشاطئ وشتاء — بلا حساب"),
        ("افتح قالبًا إضافيًا", "شاهد إعلانًا أو اشترك في بلس للثمانية"),
        ("يعمل بلا إنترنت", "قوائمك تبقى على جهازك"),
        ("العربية والإنجليزية", "قوائم عربية كاملة من اليمين لليسار"),
    ],
}


def font(size, bold=True):
    name = "Almarai-Bold.ttf" if bold else "Almarai-Regular.ttf"
    return ImageFont.truetype(os.path.join(ROOT, "assets/fonts", name), size)


def card(w, h, title, sub, shot_path, icon_path):
    img = Image.new("RGB", (w, h), TEAL)
    d = ImageDraw.Draw(img)
    d.ellipse([-w * 0.35, h * 0.62, w * 0.75, h * 1.25], fill=(10, 110, 124))
    icon = Image.open(icon_path).convert("RGB").resize((w // 4, w // 4))
    img.paste(icon, ((w - w // 4) // 2, int(h * 0.06)))
    tf = font(int(w * 0.085))
    sf = font(int(w * 0.045), bold=False)
    for text, f, y, fill in [
        (title, tf, int(h * 0.30), (255, 255, 255)),
        (sub, sf, int(h * 0.30) + int(w * 0.13), CREAM),
    ]:
        bbox = d.textbbox((0, 0), text, font=f)
        d.text(((w - (bbox[2] - bbox[0])) / 2, y), text, font=f, fill=fill,
               direction="rtl" if any("\u0600" <= c <= "\u06ff" for c in text) else "ltr")
    shot = Image.open(shot_path).convert("RGB")
    sw = int(w * 0.72)
    shot = shot.resize((sw, int(shot.height * sw / shot.width)))
    crop_h = h - int(h * 0.44)
    shot = shot.crop((0, 0, sw, min(shot.height, crop_h)))
    img.paste(shot, ((w - sw) // 2, int(h * 0.44)))
    d.rounded_rectangle(
        [(w - sw) // 2, int(h * 0.44), (w + sw) // 2, int(h * 0.44) + shot.height],
        radius=28, outline=ORANGE, width=max(4, w // 180),
    )
    return img


def main():
    icon = os.path.join(ROOT, "store/branding/icon-1024.png")
    for lang, locale, play_locale in [("en", "en-US", "en-US"), ("ar", "ar-SA", "ar")]:
        apple_dir = os.path.join(ROOT, "fastlane/screenshots", locale, "designed")
        play_dir = os.path.join(
            ROOT, "fastlane/metadata/android", play_locale,
            "images/phoneScreenshots/designed")
        ipad_dir = os.path.join(ROOT, "fastlane/screenshots", locale, "ipad13")
        os.makedirs(ipad_dir, exist_ok=True)
        for i, (title, sub) in enumerate(CARDS[lang], start=7):
            shot = os.path.join(apple_dir, f"{(i - 7) % 6 + 1:02d}.png")
            card(1320, 2868, title, sub, shot, icon).save(
                os.path.join(apple_dir, f"{i:02d}.png"))
            if i <= 8:
                card(1080, 1920, title, sub, shot, icon).save(
                    os.path.join(play_dir, f"{i:02d}.png"))
            print("card", locale, i)
        for i in range(1, 11):
            src = Image.open(os.path.join(apple_dir, f"{i:02d}.png")).convert("RGB")
            canvas = Image.new("RGB", (2064, 2752), TEAL)
            scaled = src.resize((1266, 2752))
            canvas.paste(scaled, ((2064 - 1266) // 2, 0))
            canvas.save(os.path.join(ipad_dir, f"{i:02d}.png"))
        print("ipad", locale, 10)


if __name__ == "__main__":
    main()
