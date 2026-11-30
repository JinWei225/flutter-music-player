#!/usr/bin/env python3
"""Generate the app icon set.

The mark is Mewsic's cat-head "m" (MewsicMark in lib/ui/widgets/sleeve_widgets.dart),
drawn from the exact same 32-unit geometry in Mewsic's orange (#FF8A5B) on a
dark Sleeve surface (#1A1920) so the launcher icon and the in-app logo stay
identical.
"""
import io
import math
import os
import shutil
import struct
import sys

from PIL import Image, ImageDraw, ImageFont

# Sleeve dark palette: Mewsic's orange mark on a dark rounded tile centered on
# SleeveColors.dark.surface (#1A1920).
MARK_COLOR = (255, 138, 91, 255)  # #FF8A5B (SleeveColors.dark.mew)
BG_TOP = (32, 30, 40)             # #201E28
BG_BOTTOM = (20, 19, 25)          # #141319
SIZES = [16, 24, 32, 48, 64, 128, 256, 512]
WINDOWS_SIZES = [16, 24, 32, 48, 64, 128, 256]

# Exact geometry from _MarkPainter in lib/ui/widgets/sleeve_widgets.dart,
# defined on a 32x32 grid.
MARK_GRID = 32.0
MARK_STROKE = 3.0
MARK_POINTS = [
    (5.0, 27.0),
    (5.0, 9.0),
    (10.0, 4.0),
    (14.0, 10.0),
    (18.0, 10.0),
    (22.0, 4.0),
    (27.0, 9.0),
    (27.0, 27.0),
]
MARK_EYES = [(12.0, 17.0), (20.0, 17.0)]
MARK_EYE_RADIUS = 1.8
# Visual vertical center of the stroke bounding box is (2.5 + 28.5) / 2 = 15.5,
# half a unit above 16.0. Shifting down by +0.5 centers the mark optically.
MARK_Y_SHIFT = 0.5

FONT_RELATIVE = "bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf"


def find_font():
    """Locate the MaterialIcons font inside the Flutter SDK.

    Only needed for --album-placeholder. The SDK lands somewhere different
    depending on how it was installed -- Homebrew, a git clone, the Google
    installer -- so follow `flutter` on PATH instead of trusting one machine's
    layout. MEWSIC_MATERIAL_FONT overrides.
    """
    override = os.environ.get("MEWSIC_MATERIAL_FONT")
    if override:
        return override

    flutter = shutil.which("flutter")
    if flutter:
        root = os.path.dirname(os.path.dirname(os.path.realpath(flutter)))
        candidate = os.path.join(root, FONT_RELATIVE)
        if os.path.exists(candidate):
            return candidate

    return os.path.expanduser(f"~/dev/flutter/{FONT_RELATIVE}")


def rounded_mask(size, radius):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius, fill=255)
    return mask


def gradient(size):
    """Subtle vertical dark gradient, drawn at full size then masked."""
    # Each row is painted straight onto the full-size image. Stretching a
    # 1-pixel-wide column with resize() crashes Pillow 12.1.1.
    img = Image.new("RGB", (size, size))
    draw = ImageDraw.Draw(img)
    for y in range(size):
        t = y / max(size - 1, 1)
        color = tuple(
            round(BG_TOP[i] + (BG_BOTTOM[i] - BG_TOP[i]) * t) for i in range(3)
        )
        draw.line([(0, y), (size - 1, y)], fill=color)
    return img


def draw_capsule(draw, p0, p1, radius, fill):
    """Draw one rounded-cap stroke segment between p0 and p1."""
    x0, y0 = p0
    x1, y1 = p1
    dx = x1 - x0
    dy = y1 - y0
    length = math.hypot(dx, dy)
    if length > 0:
        nx = -dy / length * radius
        ny = dx / length * radius
        draw.polygon(
            [
                (x0 + nx, y0 + ny),
                (x1 + nx, y1 + ny),
                (x1 - nx, y1 - ny),
                (x0 - nx, y0 - ny),
            ],
            fill=fill,
        )


def draw_cat_mark(layer, box_scale, color):
    """Draw the cat-head mark centered on `layer` (RGBA)."""
    s = layer.width
    unit = (s * box_scale) / MARK_GRID
    ox = (s - MARK_GRID * unit) / 2.0
    oy = (s - MARK_GRID * unit) / 2.0 + MARK_Y_SHIFT * unit

    def pt(x, y):
        return (ox + x * unit, oy + y * unit)

    draw = ImageDraw.Draw(layer)
    pts = [pt(x, y) for x, y in MARK_POINTS]
    r = (MARK_STROKE * unit) / 2.0

    # Segments + circles at every vertex give exact round caps and round joins.
    for a, b in zip(pts, pts[1:]):
        draw_capsule(draw, a, b, r, color)
    for x, y in pts:
        draw.ellipse([x - r, y - r, x + r, y + r], fill=color)

    eye_r = MARK_EYE_RADIUS * unit
    for ex, ey in MARK_EYES:
        cx, cy = pt(ex, ey)
        draw.ellipse([cx - eye_r, cy - eye_r, cx + eye_r, cy + eye_r], fill=color)


def render_tile(size):
    """Render the launcher icon at `size` x `size` as an RGBA Image."""
    # Supersample so the rounded corners and cat-head curves stay clean.
    scale = 4 if size <= 128 else 2
    s = size * scale

    base = gradient(s).convert("RGBA")
    base.putalpha(rounded_mask(s, int(s * 0.22)))

    # 0.74 of the tile puts the 25x26 cat head at ~60% of the icon tile.
    layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw_cat_mark(layer, 0.74, MARK_COLOR)

    base.alpha_composite(layer)
    return base.resize((size, size), Image.LANCZOS)


def make(size, out_dir):
    icon = render_tile(size)
    path = os.path.join(out_dir, f"{size}.png")
    icon.save(path)
    return path


# Android launcher icon densities: legacy mipmaps, adaptive-icon foregrounds
# (108dp canvas, safe zone is the inner 66dp), and status-bar notifications.
ANDROID_LAUNCHER = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}
ANDROID_ADAPTIVE = {
    "mipmap-mdpi": 108,
    "mipmap-hdpi": 162,
    "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324,
    "mipmap-xxxhdpi": 432,
}
ANDROID_NOTIFICATION = {
    "drawable-mdpi": 24,
    "drawable-hdpi": 36,
    "drawable-xhdpi": 48,
    "drawable-xxhdpi": 72,
    "drawable-xxxhdpi": 96,
}

ANDROID_BG_HEX = "#1A1920"

ANDROID_ADAPTIVE_XML = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
"""

ANDROID_BG_XML = f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{ANDROID_BG_HEX}</color>
</resources>
"""


def make_adaptive_layer(size, path, color):
    """Draw the cat-head mark centered inside Android's 66/108dp safe zone."""
    scale = 2 if size >= 216 else 4
    s = size * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    # 0.50 of the 108dp canvas puts the 25x26 mark at ~44dp, filling the 66dp
    # safe circle cleanly without clipping under circle/squircle masks.
    draw_cat_mark(img, 0.50, color)
    img.resize((size, size), Image.LANCZOS).save(path)
    return path


def make_notification(size, path):
    """A white cat-head silhouette on transparency.

    Android tints the status-bar icon itself and only reads the alpha channel,
    so anything but a white silhouette shows up as a grey blob.
    """
    scale = 4
    s = size * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw_cat_mark(img, 0.96, (255, 255, 255, 255))
    img.resize((size, size), Image.LANCZOS).save(path)
    return path


def write_android(res_dir):
    for folder, size in ANDROID_LAUNCHER.items():
        d = os.path.join(res_dir, folder)
        os.makedirs(d, exist_ok=True)
        make(size, d)
        os.replace(os.path.join(d, f"{size}.png"), os.path.join(d, "ic_launcher.png"))
        print("wrote", os.path.join(d, "ic_launcher.png"))

    for folder, size in ANDROID_ADAPTIVE.items():
        d = os.path.join(res_dir, folder)
        os.makedirs(d, exist_ok=True)
        print("wrote", make_adaptive_layer(
            size, os.path.join(d, "ic_launcher_foreground.png"), MARK_COLOR
        ))
        print("wrote", make_adaptive_layer(
            size, os.path.join(d, "ic_launcher_monochrome.png"), (255, 255, 255, 255)
        ))

    anydpi = os.path.join(res_dir, "mipmap-anydpi-v26")
    os.makedirs(anydpi, exist_ok=True)
    adaptive_xml_path = os.path.join(anydpi, "ic_launcher.xml")
    with open(adaptive_xml_path, "w", encoding="utf-8") as f:
        f.write(ANDROID_ADAPTIVE_XML)
    print("wrote", adaptive_xml_path)

    values = os.path.join(res_dir, "values")
    os.makedirs(values, exist_ok=True)
    bg_xml_path = os.path.join(values, "ic_launcher_background.xml")
    with open(bg_xml_path, "w", encoding="utf-8") as f:
        f.write(ANDROID_BG_XML)
    print("wrote", bg_xml_path)

    for folder, size in ANDROID_NOTIFICATION.items():
        d = os.path.join(res_dir, folder)
        os.makedirs(d, exist_ok=True)
        print("wrote", make_notification(size, os.path.join(d, "ic_notification.png")))


# The sizes macOS asks for in AppIcon.appiconset/Contents.json. 16 through 512
# each appear twice, once at 1x and once as the 2x of the size below it, so one
# file per pixel dimension covers every entry.
MACOS_SIZES = [16, 32, 64, 128, 256, 512, 1024]


def write_macos(iconset_dir):
    """Fill in AppIcon.appiconset, replacing Flutter's stock logo."""
    for size in MACOS_SIZES:
        make(size, iconset_dir)
        os.replace(
            os.path.join(iconset_dir, f"{size}.png"),
            os.path.join(iconset_dir, f"app_icon_{size}.png"),
        )
        print("wrote", os.path.join(iconset_dir, f"app_icon_{size}.png"))


def write_windows(ico_path):
    """Write a multi-size PNG-encoded .ico file for Windows."""
    pngs = []
    for size in WINDOWS_SIZES:
        buf = io.BytesIO()
        render_tile(size).save(buf, format="PNG")
        pngs.append((size, buf.getvalue()))

    os.makedirs(os.path.dirname(ico_path) or ".", exist_ok=True)
    with open(ico_path, "wb") as f:
        f.write(struct.pack("<HHH", 0, 1, len(pngs)))
        offset = 6 + 16 * len(pngs)
        for size, data in pngs:
            dim = 0 if size >= 256 else size
            f.write(struct.pack("<BBBBHHII", dim, dim, 0, 0, 1, 32, len(data), offset))
            offset += len(data)
        for _, data in pngs:
            f.write(data)
    print(f"wrote {ico_path} ({len(pngs)} sizes)")


def write_single(path, size=512):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    render_tile(size).save(path)
    print("wrote", path)


NOTE_GLYPH = 0xF8ED  # Icons.music_note_rounded


def make_album_placeholder(path, size=512):
    """The stand-in cover shown when a track has no embedded artwork.

    Deliberately unlike the app icon: the notification already shows that as
    its small status icon, and two copies of the same mark read as a bug. This
    matches the neutral tile the app itself draws for a coverless album.
    """
    font_path = find_font()
    if not os.path.exists(font_path):
        sys.exit(f"MaterialIcons font not found at {font_path}")

    scale = 2
    s = size * scale
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, s - 1, s - 1], int(s * 0.06), fill=(34, 31, 41, 255))

    font = ImageFont.truetype(font_path, int(s * 0.42))
    d.text((s / 2, s / 2), chr(NOTE_GLYPH), font=font,
           fill=(156, 151, 168, 255), anchor="mm")

    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)
    return path


def main():
    if len(sys.argv) > 2 and sys.argv[1] == "--android":
        write_android(sys.argv[2])
        return

    if len(sys.argv) > 2 and sys.argv[1] == "--macos":
        write_macos(sys.argv[2])
        return

    if len(sys.argv) > 2 and sys.argv[1] == "--windows":
        write_windows(sys.argv[2])
        return

    if len(sys.argv) > 2 and sys.argv[1] == "--raycast":
        write_single(sys.argv[2], size=512)
        return

    if len(sys.argv) > 2 and sys.argv[1] == "--album-placeholder":
        print("wrote", make_album_placeholder(sys.argv[2]))
        return

    out_dir = sys.argv[1] if len(sys.argv) > 1 else "icons"
    os.makedirs(out_dir, exist_ok=True)
    for size in SIZES:
        print("wrote", make(size, out_dir))


if __name__ == "__main__":
    main()
