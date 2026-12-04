"""Generate opaque 1024x1024 RGB AppIcon.png for MinhThanhTone iOS."""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

SIZE = 1024
OUT_PATH = (
    Path(__file__).resolve().parent.parent
    / "MinhThanhTone"
    / "Assets.xcassets"
    / "AppIcon.appiconset"
    / "AppIcon.png"
)


def lerp(a: int, b: int, t: float) -> int:
    return int(round(a + (b - a) * t))


def load_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
    ]
    for c in candidates:
        p = Path(c)
        if p.is_file():
            return ImageFont.truetype(str(p), size)
    return ImageFont.load_default()


def main() -> None:
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    img = Image.new("RGB", (SIZE, SIZE))
    px = img.load()

    # Smooth diagonal dark-navy to deep-violet studio gradient (no alpha!)
    c_top = (14, 18, 38)
    c_mid = (28, 22, 62)
    c_bot = (12, 34, 58)
    for y in range(SIZE):
        ty = y / (SIZE - 1)
        for x in range(SIZE):
            tx = x / (SIZE - 1)
            t = 0.65 * ty + 0.35 * tx
            if t < 0.5:
                k = t * 2.0
                r = lerp(c_top[0], c_mid[0], k)
                g = lerp(c_top[1], c_mid[1], k)
                b = lerp(c_top[2], c_mid[2], k)
            else:
                k = (t - 0.5) * 2.0
                r = lerp(c_mid[0], c_bot[0], k)
                g = lerp(c_mid[1], c_bot[1], k)
                b = lerp(c_mid[2], c_bot[2], k)
            px[x, y] = (r, g, b)

    draw = ImageDraw.Draw(img)

    # Outer subtle glow rings
    cx, cy = SIZE // 2, 430
    draw.ellipse((cx - 320, cy - 320, cx + 320, cy + 320), outline=(45, 70, 120), width=6)
    draw.ellipse((cx - 265, cy - 265, cx + 265, cy + 265), outline=(245, 158, 11), width=10)

    # Equalizer / golden soundwaves around center
    gold = (245, 158, 11)
    cyan = (34, 211, 238)
    bar_heights = [90, 165, 240, 145, 290, 340, 290, 145, 240, 165, 90]
    bar_w = 24
    gap = 18
    total_w = len(bar_heights) * bar_w + (len(bar_heights) - 1) * gap
    start_x = cx - total_w // 2
    for idx, h in enumerate(bar_heights):
        bx = start_x + idx * (bar_w + gap)
        by0 = cy - h // 2
        by1 = cy + h // 2
        color = cyan if idx in (1, 3, 7, 9) else gold
        draw.rounded_rectangle((bx, by0, bx + bar_w, by1), radius=12, fill=color)

    # Stylized studio tuning fork / pitch arrow accents at top corners
    font_badge = load_font(96, bold=True)
    font_sub = load_font(52, bold=True)

    # Bottom pill badge: "MT TONE"
    pill_box = (172, 740, 852, 910)
    draw.rounded_rectangle(pill_box, radius=48, fill=(22, 30, 56), outline=gold, width=8)

    text = "MT TONE"
    tb = draw.textbbox((0, 0), text, font=font_badge)
    tw, th = tb[2] - tb[0], tb[3] - tb[1]
    tx = (SIZE - tw) // 2 - tb[0]
    ty = 740 + (170 - th) // 2 - tb[1]
    draw.text((tx, ty), text, font=font_badge, fill=(255, 244, 214))

    # Top pitch indicators "-12  0  +12"
    top_text = "-12  •  0  •  +12"
    sb = draw.textbbox((0, 0), top_text, font=font_sub)
    sw = sb[2] - sb[0]
    draw.text(((SIZE - sw) // 2 - sb[0], 68), top_text, font=font_sub, fill=cyan)

    img.save(OUT_PATH, format="PNG")
    print(f"Generated {OUT_PATH} ({img.size}, mode={img.mode})")


if __name__ == "__main__":
    main()
