#!/usr/bin/env python3
"""Generate the meu-console shortcut artwork (reproducible).

Concept A: a light gamepad on a rounded dark tile, in the meu-console visual
language (dark #0b0f14, rounded corners, light text, cool accent). Writes:

  meu-console-icon.png    256x256  (shortcut / tray icon)
  meu-console-cover.png   600x900  (Steam vertical grid capsule / "capa")

Requires Pillow. Run: python3 generate.py
"""
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
SS = 4  # supersample for smooth edges

BG = (11, 15, 20)       # #0b0f14
BG2 = (17, 24, 33)      # #111821
LIGHT = (234, 240, 246)  # #eaf0f6
MUTED = (154, 167, 180)  # #9aa7b4
ACCENT = (74, 168, 255)  # #4aa8ff
ACCENT2 = (93, 224, 255)  # #5de0ff

FONT_CANDIDATES = [
    "/usr/share/fonts/open-sans/OpenSans-Bold.ttf",
    "/usr/share/fonts/open-sans/OpenSans-ExtraBold.ttf",
    "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans-Bold.ttf",
]


def font(size):
    for f in FONT_CANDIDATES:
        if os.path.isfile(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def _vgrad(w, h):
    img = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(int(BG[i] + (BG2[i] - BG[i]) * t) for i in range(3)))
    return img


def emblem(px):
    """Rounded dark tile with accent glow and the light gamepad; px x px RGBA."""
    s = px * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    mask = Image.new("L", (s, s), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, s - 1, s - 1], radius=int(s * 0.20), fill=255)
    img.paste(_vgrad(s, s), (0, 0), mask)
    glow = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([s * 0.15, -s * 0.1, s * 0.85, s * 0.5], fill=ACCENT + (70,))
    glow = glow.filter(ImageFilter.GaussianBlur(s // 10))
    glow_masked = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    glow_masked.paste(glow, (0, 0), mask)
    img.alpha_composite(glow_masked)

    d = ImageDraw.Draw(img)
    cx, cy = s / 2, s / 2 + s * 0.02
    rg, gx = s * 0.165, s * 0.205
    for sx in (-1, 1):  # grips
        d.ellipse([cx + sx * gx - rg, cy - rg, cx + sx * gx + rg, cy + rg], fill=LIGHT)
    d.rounded_rectangle([cx - s * 0.28, cy - s * 0.175, cx + s * 0.28, cy + s * 0.1],
                        radius=s * 0.1, fill=LIGHT)
    d.ellipse([cx - s * 0.2, cy - s * 0.235, cx + s * 0.2, cy - s * 0.02], fill=LIGHT)
    # D-pad (dark plus)
    px_, py_ = cx - s * 0.165, cy - s * 0.01
    arm, thick = s * 0.062, s * 0.042
    d.rounded_rectangle([px_ - arm, py_ - thick / 2, px_ + arm, py_ + thick / 2], radius=thick * 0.3, fill=BG)
    d.rounded_rectangle([px_ - thick / 2, py_ - arm, px_ + thick / 2, py_ + arm], radius=thick * 0.3, fill=BG)
    # face buttons (accent diamond)
    bx, by, br, off = cx + s * 0.165, cy - s * 0.01, s * 0.03, s * 0.058
    for (ox, oy), col in zip([(0, -off), (-off, 0), (off, 0), (0, off)],
                             [ACCENT2, ACCENT, ACCENT, ACCENT2]):
        d.ellipse([bx + ox - br, by + oy - br, bx + ox + br, by + oy + br], fill=col)
    return img.resize((px, px), Image.LANCZOS)


def make_icon():
    emblem(256).save(os.path.join(HERE, "meu-console-icon.png"))


def make_cover():
    w, h = 600, 900
    img = _vgrad(w, h).convert("RGBA")
    haze = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(haze).ellipse([w * 0.1, -h * 0.18, w * 0.9, h * 0.28], fill=ACCENT + (60,))
    img.alpha_composite(haze.filter(ImageFilter.GaussianBlur(70)))
    img.alpha_composite(emblem(300), ((w - 300) // 2, 205))
    d = ImageDraw.Draw(img)
    word = "meu-console"
    fw = font(74)
    bb = d.textbbox((0, 0), word, font=fw)
    d.text(((w - (bb[2] - bb[0])) / 2 - bb[0], 600), word, font=fw, fill=LIGHT)
    d.rounded_rectangle([(w - 150) / 2, 702, (w + 150) / 2, 708], radius=3, fill=ACCENT)
    sub = "GAMES  \u2022  EMULADORES  \u2022  STREAMING"
    fs = font(29)
    bb = d.textbbox((0, 0), sub, font=fs)
    d.text(((w - (bb[2] - bb[0])) / 2 - bb[0], 740), sub, font=fs, fill=MUTED)
    img.convert("RGB").save(os.path.join(HERE, "meu-console-cover.png"))


if __name__ == "__main__":
    make_icon()
    make_cover()
    print("wrote meu-console-icon.png and meu-console-cover.png")
