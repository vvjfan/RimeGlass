#!/usr/bin/env python3
"""Deterministically generates the RimeGlass macOS AppIcon Asset Catalog."""

from __future__ import annotations

import json
import math
from pathlib import Path
from typing import Iterable

from PIL import Image, ImageChops, ImageDraw, ImageFilter

REPO_ROOT = Path(__file__).resolve().parent.parent
ASSETS_DIR = REPO_ROOT / "Resources" / "Assets.xcassets"
ICONSET_DIR = ASSETS_DIR / "AppIcon.appiconset"

ICON_SLOTS = [
    ("16x16", "1x", 16, "icon_16x16.png"),
    ("16x16", "2x", 32, "icon_16x16@2x.png"),
    ("32x32", "1x", 32, "icon_32x32.png"),
    ("32x32", "2x", 64, "icon_32x32@2x.png"),
    ("128x128", "1x", 128, "icon_128x128.png"),
    ("128x128", "2x", 256, "icon_128x128@2x.png"),
    ("256x256", "1x", 256, "icon_256x256.png"),
    ("256x256", "2x", 512, "icon_256x256@2x.png"),
    ("512x512", "1x", 512, "icon_512x512.png"),
    ("512x512", "2x", 1024, "icon_512x512@2x.png"),
]


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * max(0.0, min(1.0, t))


def make_squircle_mask(size: int, inset: int, radius: int) -> Image.Image:
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle(
        [inset, inset, size - 1 - inset, size - 1 - inset],
        radius=radius,
        fill=255,
    )
    return mask


def render_radial_glow(
    size: int,
    center: tuple[float, float],
    radius: float,
    color: tuple[int, int, int],
    max_alpha: int,
) -> Image.Image:
    cx, cy = center
    # Render at 1/4 scale then upscale smoothly for crisp deterministic performance
    low = size // 4
    lcx, lcy = cx / 4.0, cy / 4.0
    lrad = radius / 4.0
    glow = Image.new("RGBA", (low, low), (color[0], color[1], color[2], 0))
    px = glow.load()
    for y in range(low):
        dy = y - lcy
        for x in range(low):
            dx = x - lcx
            dist = math.hypot(dx, dy) / lrad
            if dist < 1.0:
                falloff = (1.0 - dist) ** 2.2
                a = int(round(max_alpha * falloff))
                px[x, y] = (color[0], color[1], color[2], a)
    return glow.resize((size, size), Image.Resampling.BICUBIC)


def render_background_plate(size: int) -> Image.Image:
    low = size // 4
    plate = Image.new("RGBA", (low, low))
    px = plate.load()
    for y in range(low):
        ty = y / max(1, low - 1)
        for x in range(low):
            tx = x / max(1, low - 1)
            diag = 0.55 * tx + 0.45 * ty
            r = int(round(lerp(14, 34, diag)))
            g = int(round(lerp(28, 72, diag)))
            b = int(round(lerp(66, 138, diag)))
            px[x, y] = (r, g, b, 255)
    base = plate.resize((size, size), Image.Resampling.BICUBIC)

    # Atmospheric oceanic/aurora refraction blooms behind the glass prism
    bloom_cyan = render_radial_glow(size, (size * 0.28, size * 0.24), size * 0.58, (88, 206, 255), 145)
    bloom_indigo = render_radial_glow(size, (size * 0.78, size * 0.76), size * 0.62, (120, 118, 255), 135)
    bloom_teal = render_radial_glow(size, (size * 0.66, size * 0.28), size * 0.46, (94, 240, 214), 92)

    base = Image.alpha_composite(base, bloom_cyan)
    base = Image.alpha_composite(base, bloom_indigo)
    base = Image.alpha_composite(base, bloom_teal)
    return base


def draw_prism_diamond(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    fill: tuple[int, int, int, int],
) -> None:
    points = [
        (cx, cy - ry),
        (cx + rx, cy),
        (cx, cy + ry),
        (cx - rx, cy),
    ]
    draw.polygon(points, fill=fill)


def render_glass_glyph_layer(size: int) -> Image.Image:
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    # Drop shadow beneath the suspended Liquid Glass capsule
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    s_draw = ImageDraw.Draw(shadow)
    s_draw.rounded_rectangle(
        [int(size * 0.19), int(size * 0.22), int(size * 0.81), int(size * 0.84)],
        radius=int(size * 0.19),
        fill=(6, 14, 38, 128),
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(radius=size * 0.038))
    layer = Image.alpha_composite(layer, shadow)

    # Frosted inner prism panel (simulated Liquid Glass capsule)
    capsule_mask = Image.new("L", (size, size), 0)
    cm_draw = ImageDraw.Draw(capsule_mask)
    box = [int(size * 0.19), int(size * 0.19), int(size * 0.81), int(size * 0.81)]
    cap_radius = int(size * 0.185)
    cm_draw.rounded_rectangle(box, radius=cap_radius, fill=255)

    glass_fill = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    gf_low = Image.new("RGBA", (size // 4, size // 4))
    gf_px = gf_low.load()
    low = size // 4
    for y in range(low):
        ty = y / max(1, low - 1)
        for x in range(low):
            tx = x / max(1, low - 1)
            # Top-left bright specular wash tapering toward translucent sapphire bottom-right
            t = 0.65 * ty + 0.35 * tx
            r = int(round(lerp(245, 138, t)))
            g = int(round(lerp(252, 204, t)))
            b = int(round(lerp(255, 255, t)))
            a = int(round(lerp(132, 54, t)))
            gf_px[x, y] = (r, g, b, a)
    glass_fill = gf_low.resize((size, size), Image.Resampling.BICUBIC)
    glass_fill.putalpha(ImageChops.multiply(glass_fill.getchannel("A"), capsule_mask))
    layer = Image.alpha_composite(layer, glass_fill)

    # Specular top rim & crisp glass edge stroke
    edge = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    e_draw = ImageDraw.Draw(edge)
    e_draw.rounded_rectangle(box, radius=cap_radius, outline=(255, 255, 255, 172), width=max(2, int(size * 0.011)))

    inner_box = [box[0] + int(size * 0.014), box[1] + int(size * 0.014), box[2] - int(size * 0.014), box[3] - int(size * 0.014)]
    e_draw.rounded_rectangle(inner_box, radius=max(8, cap_radius - int(size * 0.014)), outline=(170, 232, 255, 76), width=max(1, int(size * 0.005)))
    layer = Image.alpha_composite(layer, edge)

    # Stylized "中 / 韵" geometric glass emblem:
    # Vertical brushed-pearl axis + faceted outer prism frame + luminous core facet
    emblem_shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    es_draw = ImageDraw.Draw(emblem_shadow)
    cx = size * 0.50
    cy = size * 0.51

    # Central horizontal glass bar ("中" crossbar / balanced stroke)
    bar_box = [int(cx - size * 0.19), int(cy - size * 0.115), int(cx + size * 0.19), int(cy + size * 0.095)]
    es_draw.rounded_rectangle(bar_box, radius=int(size * 0.055), fill=(8, 22, 58, 90))
    # Central vertical spine
    spine_box = [int(cx - size * 0.042), int(cy - size * 0.215), int(cx + size * 0.042), int(cy + size * 0.215)]
    es_draw.rounded_rectangle(spine_box, radius=int(size * 0.042), fill=(8, 22, 58, 95))
    emblem_shadow = emblem_shadow.filter(ImageFilter.GaussianBlur(radius=size * 0.018))
    layer = Image.alpha_composite(layer, emblem_shadow)

    emblem = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    em_draw = ImageDraw.Draw(emblem)

    # Outer translucent white-pearl frame representing the Chinese glyph "中" (Rime character motif)
    outer_box = [int(cx - size * 0.195), int(cy - size * 0.118), int(cx + size * 0.195), int(cy + size * 0.092)]
    em_draw.rounded_rectangle(
        outer_box,
        radius=int(size * 0.056),
        fill=(255, 255, 255, 58),
        outline=(255, 255, 255, 238),
        width=max(4, int(size * 0.036)),
    )

    # Vertical luminous axis
    v_box = [int(cx - size * 0.038), int(cy - size * 0.215), int(cx + size * 0.038), int(cy + size * 0.215)]
    em_draw.rounded_rectangle(v_box, radius=int(size * 0.038), fill=(255, 255, 255, 246))

    # Subtle refracted prism facet highlight at top-left corner of capsule
    prism = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    p_draw = ImageDraw.Draw(prism)
    draw_prism_diamond(p_draw, size * 0.31, size * 0.31, size * 0.095, size * 0.065, (255, 255, 255, 64))
    prism = prism.filter(ImageFilter.GaussianBlur(radius=size * 0.02))
    prism.putalpha(ImageChops.multiply(prism.getchannel("A"), capsule_mask))
    layer = Image.alpha_composite(layer, prism)

    layer = Image.alpha_composite(layer, emblem)
    return layer


def generate_master_icon(size: int = 1024) -> Image.Image:
    inset = int(round(size * 0.088))
    radius = int(round(size * 0.195))
    plate_mask = make_squircle_mask(size, inset=inset, radius=radius)

    # Soft outer drop shadow under the macOS rounded-rect tile
    outer_shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    os_draw = ImageDraw.Draw(outer_shadow)
    os_draw.rounded_rectangle(
        [inset, inset + int(size * 0.018), size - 1 - inset, size - 1 - inset + int(size * 0.018)],
        radius=radius,
        fill=(2, 8, 24, 105),
    )
    outer_shadow = outer_shadow.filter(ImageFilter.GaussianBlur(radius=size * 0.024))

    plate = render_background_plate(size)
    glass = render_glass_glyph_layer(size)
    combined = Image.alpha_composite(plate, glass)

    # Crisp glass rim around the outer icon tile
    rim = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    r_draw = ImageDraw.Draw(rim)
    r_draw.rounded_rectangle(
        [inset + 1, inset + 1, size - 2 - inset, size - 2 - inset],
        radius=max(4, radius - 1),
        outline=(255, 255, 255, 118),
        width=max(2, int(size * 0.008)),
    )
    combined = Image.alpha_composite(combined, rim)
    combined.putalpha(plate_mask)

    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas = Image.alpha_composite(canvas, outer_shadow)
    canvas = Image.alpha_composite(canvas, combined)
    return canvas


def write_asset_catalog(master: Image.Image) -> Iterable[Path]:
    ICONSET_DIR.mkdir(parents=True, exist_ok=True)

    root_contents = {"info": {"author": "xcode", "version": 1}}
    root_json = ASSETS_DIR / "Contents.json"
    root_json.write_text(json.dumps(root_contents, indent=2) + "\n", encoding="utf-8")

    images_meta = []
    written = [root_json]

    for size_label, scale_label, px_size, filename in ICON_SLOTS:
        target_path = ICONSET_DIR / filename
        if px_size == master.width:
            resized = master
        else:
            resized = master.resize((px_size, px_size), Image.Resampling.LANCZOS)
        resized.save(target_path, format="PNG", optimize=True)
        written.append(target_path)
        images_meta.append(
            {
                "filename": filename,
                "idiom": "mac",
                "scale": scale_label,
                "size": size_label,
            }
        )

    iconset_contents = {
        "images": images_meta,
        "info": {"author": "xcode", "version": 1},
    }
    iconset_json = ICONSET_DIR / "Contents.json"
    iconset_json.write_text(json.dumps(iconset_contents, indent=2) + "\n", encoding="utf-8")
    written.append(iconset_json)
    return written


def main() -> None:
    master = generate_master_icon(1024)
    written = list(write_asset_catalog(master))
    print(f"Generated macOS AppIcon Asset Catalog ({len(written)} files) at {ASSETS_DIR}")


if __name__ == "__main__":
    main()
