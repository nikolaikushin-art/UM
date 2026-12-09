"""Builds every app icon from the brand mark (web-unique-detailing-ops/public/brand/logo-dark.png).

Design: deep black with a soft graphite top and a brand-red glow rising from
the bottom edge; the UNIQUE MOTORWORKS mark centred and large. One source,
identical on iOS, Android, web and desktop.

    python3 tools/make_icons.py
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
LOGO = Image.open(ROOT / "web-unique-detailing-ops/public/brand/logo-dark.png").convert("RGBA")
RED = (241, 13, 67)


def _glow(size: int, center: tuple[float, float], radius: float, color, alpha: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    for r in range(int(radius), 0, -max(1, size // 256)):
        draw.ellipse([center[0] - r, center[1] - r, center[0] + r, center[1] + r], fill=int(alpha * (1 - r / radius) ** 2))
    layer = Image.new("RGBA", (size, size), color + (0,))
    layer.putalpha(mask)
    return layer


def background(size: int) -> Image.Image:
    top, bottom = (14, 14, 16), (0, 0, 0)
    image = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(image)
    for y in range(size):
        t = y / (size - 1)
        draw.line([(0, y), (size, y)], fill=tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(3)) + (255,))
    image.alpha_composite(_glow(size, (size * 0.5, size * 1.12), size * 0.74, RED, 150))
    return image


def mark(size: int, width_ratio: float, dy_ratio: float = -0.02) -> Image.Image:
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    width = int(size * width_ratio)
    height = int(LOGO.height * width / LOGO.width)
    logo = LOGO.resize((width, height), Image.LANCZOS)
    layer.alpha_composite(logo, ((size - width) // 2, (size - height) // 2 + int(size * dy_ratio)))
    return layer


def icon(size: int, width_ratio: float = 0.80) -> Image.Image:
    image = background(size)
    image.alpha_composite(mark(size, width_ratio))
    return image.convert("RGB")


def save(image: Image.Image, path: str) -> None:
    target = ROOT / path
    target.parent.mkdir(parents=True, exist_ok=True)
    image.save(target, optimize=True)
    print("wrote", path, image.size)


master = icon(1024)
# iOS — single 1024 universal icon, opaque, square (the system rounds it).
save(master, "ios-unique-detailing-ops/UniqueDetailingOps/Assets.xcassets/AppIcon.appiconset/icon.png")
# Desktop (Electron builder makes .icns / .ico from it).
save(master, "desktop-unique-motorworks/build/icon.png")
# Web / PWA.
save(icon(512), "web-unique-detailing-ops/public/icon-512.png")
save(icon(512), "web-unique-detailing-ops/public/icon.png")
save(icon(192), "web-unique-detailing-ops/public/icon-192.png")
save(icon(180), "web-unique-detailing-ops/public/apple-touch-icon.png")
save(icon(64, 0.86), "web-unique-detailing-ops/public/favicon.png")
save(icon(512, 0.62), "web-unique-detailing-ops/public/icon-512-maskable.png")  # inside the maskable safe zone
# Android — adaptive icon: glow background + mark in the 66 % safe zone; legacy squares for old launchers.
save(background(432).convert("RGB"), "android-unique-detailing-ops/app/src/main/res/drawable-nodpi/ic_launcher_background.png")
save(mark(432, 0.58), "android-unique-detailing-ops/app/src/main/res/drawable-xxxhdpi/ic_launcher_foreground.png")
for density, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    square = icon(px, 0.80)
    save(square, f"android-unique-detailing-ops/app/src/main/res/mipmap-{density}/ic_launcher.png")
    round_mask = Image.new("L", (px, px), 0)
    ImageDraw.Draw(round_mask).ellipse([0, 0, px - 1, px - 1], fill=255)
    round_icon = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    round_icon.paste(icon(px, 0.72), (0, 0), round_mask)
    save(round_icon, f"android-unique-detailing-ops/app/src/main/res/mipmap-{density}/ic_launcher_round.png")
# Play Store listing icon (512, no transparency).
save(icon(512), "android-unique-detailing-ops/play-store-icon-512.png")
