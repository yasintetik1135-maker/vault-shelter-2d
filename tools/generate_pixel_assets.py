#!/usr/bin/env python3
"""Deterministic dark atmospheric pixel-art PNG generator for Vault Shelter 2D.

Pure Python (zlib + struct) — zero external dependencies.
v0.2.1-layout-polish:
- Separate standalone sun sprite (no repeating sun in tiled sky)
- Wider varied wasteland sky (640x160)
- Fallout Shelter style surface road + integrated cliff/concrete vault portal
- 4 upper rock + 4 deep rock tile variations to eliminate grid repetition
- Seamless room edges for unified 2x/3x merged chambers
"""

from pathlib import Path
import math
import struct
import zlib

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "sprites"

# Strict dark atmospheric palette (RGBA)
C_TRANS = (0, 0, 0, 0)
C_OUTLINE = (12, 14, 18, 255)
C_VOID = (14, 11, 11, 255)

# Dark slate grays
C_SLATE_0 = (18, 22, 29, 255)   # #12161d
C_SLATE_1 = (24, 28, 36, 255)   # #181c24
C_SLATE_2 = (38, 45, 56, 255)   # #262d38
C_SLATE_3 = (56, 65, 78, 255)   # #38414e
C_SLATE_4 = (82, 93, 108, 255)  # #525d6c
C_SLATE_5 = (118, 130, 145, 255)

# Rusted metal
C_RUST_0 = (54, 28, 22, 255)
C_RUST_1 = (110, 59, 46, 255)   # #6e3b2e
C_RUST_2 = (158, 85, 56, 255)   # #9e5538
C_RUST_3 = (184, 114, 76, 255)

# Subterranean soil & rock strata
C_ROCK_0 = (20, 16, 16, 255)    # #141010
C_ROCK_1 = (33, 27, 25, 255)    # #211b19
C_ROCK_2 = (47, 38, 34, 255)    # #2f2622
C_ROCK_3 = (64, 52, 46, 255)
C_ROCK_4 = (82, 68, 59, 255)

# Muted olive & foliage
C_OLIVE_0 = (38, 49, 35, 255)
C_OLIVE_1 = (74, 93, 67, 255)   # #4a5d43
C_OLIVE_2 = (102, 126, 91, 255)
C_OLIVE_3 = (132, 156, 116, 255)

# Warm tungsten & muted terminal accents
C_TUNG_0 = (122, 82, 40, 255)
C_TUNG_1 = (204, 142, 74, 255)
C_TUNG_2 = (242, 182, 109, 255)  # #f2b66d
C_TUNG_3 = (252, 224, 174, 255)

C_TERM_G = (94, 163, 104, 255)
C_TERM_G2 = (140, 206, 144, 255)
C_TERM_A = (196, 139, 59, 255)
C_WARN_R = (156, 58, 50, 255)

# Muted water & hydroponic grow lamp tones
C_WATER_0 = (32, 58, 70, 255)
C_WATER_1 = (54, 98, 114, 255)
C_WATER_2 = (94, 148, 164, 255)
C_WATER_3 = (156, 202, 212, 255)

C_GROW_0 = (78, 46, 82, 255)
C_GROW_1 = (134, 78, 136, 255)
C_GROW_2 = (194, 132, 186, 255)

# Ash wasteland sky
C_SKY_0 = (26, 28, 30, 255)
C_SKY_1 = (44, 46, 44, 255)
C_SKY_2 = (72, 71, 61, 255)
C_SKY_3 = (106, 98, 78, 255)
C_SKY_4 = (138, 122, 92, 255)

# Skin tones for dwellers
C_SKIN_0 = (156, 114, 88, 255)
C_SKIN_1 = (196, 152, 122, 255)

BAYER_4 = (
    (0, 8, 2, 10),
    (12, 4, 14, 6),
    (3, 11, 1, 9),
    (15, 7, 13, 5),
)


def hash2d(x: int, y: int, seed: int = 0) -> float:
    n = (x * 374761393 + y * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFFFF) / 16777216.0


class Canvas:
    def __init__(self, w: int, h: int, fill: tuple[int, int, int, int] = C_TRANS) -> None:
        self.w = w
        self.h = h
        self.buf = bytearray(w * h * 4)
        if fill != C_TRANS:
            self.rect(0, 0, w, h, fill)

    def set_px(self, x: int, y: int, col: tuple[int, int, int, int]) -> None:
        if x < 0 or y < 0 or x >= self.w or y >= self.h:
            return
        idx = (y * self.w + x) * 4
        a = col[3]
        if a == 255:
            self.buf[idx] = col[0]
            self.buf[idx + 1] = col[1]
            self.buf[idx + 2] = col[2]
            self.buf[idx + 3] = 255
        elif a > 0:
            da = self.buf[idx + 3]
            if da == 0:
                self.buf[idx] = col[0]
                self.buf[idx + 1] = col[1]
                self.buf[idx + 2] = col[2]
                self.buf[idx + 3] = a
            else:
                fa = a / 255.0
                inv = 1.0 - fa
                self.buf[idx] = int(col[0] * fa + self.buf[idx] * inv)
                self.buf[idx + 1] = int(col[1] * fa + self.buf[idx + 1] * inv)
                self.buf[idx + 2] = int(col[2] * fa + self.buf[idx + 2] * inv)
                self.buf[idx + 3] = min(255, int(a + da * inv))

    def rect(self, x: int, y: int, w: int, h: int, col: tuple[int, int, int, int]) -> None:
        x0 = max(0, x)
        y0 = max(0, y)
        x1 = min(self.w, x + w)
        y1 = min(self.h, y + h)
        for py in range(y0, y1):
            for px in range(x0, x1):
                self.set_px(px, py, col)

    def rect_dither(self, x: int, y: int, w: int, h: int, col_a: tuple[int, int, int, int], col_b: tuple[int, int, int, int], vertical: bool = True) -> None:
        for dy in range(h):
            for dx in range(w):
                t = (dy / max(1, h - 1)) if vertical else (dx / max(1, w - 1))
                thresh = (BAYER_4[(y + dy) & 3][(x + dx) & 3] + 0.5) / 16.0
                self.set_px(x + dx, y + dy, col_b if t > thresh else col_a)

    def border(self, x: int, y: int, w: int, h: int, col: tuple[int, int, int, int]) -> None:
        self.rect(x, y, w, 1, col)
        self.rect(x, y + h - 1, w, 1, col)
        self.rect(x, y, 1, h, col)
        self.rect(x + w - 1, y, 1, h, col)

    def hline(self, x: int, y: int, length: int, col: tuple[int, int, int, int]) -> None:
        self.rect(x, y, length, 1, col)

    def vline(self, x: int, y: int, length: int, col: tuple[int, int, int, int]) -> None:
        self.rect(x, y, 1, length, col)

    def circle(self, cx: int, cy: int, r: int, col: tuple[int, int, int, int], outline: tuple[int, int, int, int] | None = None) -> None:
        for py in range(cy - r - 1, cy + r + 2):
            for px in range(cx - r - 1, cx + r + 2):
                d2 = (px - cx) * (px - cx) + (py - cy) * (py - cy)
                if d2 <= r * r:
                    self.set_px(px, py, col)
                elif outline is not None and d2 <= (r + 1) * (r + 1):
                    self.set_px(px, py, outline)

    def save_png(self, path: Path) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        raw = bytearray()
        stride = self.w * 4
        for y in range(self.h):
            raw.append(0)
            start = y * stride
            raw.extend(self.buf[start : start + stride])
        comp = zlib.compress(bytes(raw), 9)

        def chunk(tag: bytes, data: bytes) -> bytes:
            return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

        ihdr = struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0)
        png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", comp) + chunk(b"IEND", b"")
        path.write_bytes(png)


def draw_room_shell(c: Canvas, ox: int = 0, w: int = 80, h: int = 56, lamp_col: tuple[int, int, int, int] = C_TUNG_2, has_left_wall: bool = True, has_right_wall: bool = True) -> None:
    """Draws consistent 2.5D cutaway room interior shell with seamless horizontal edges for 2x/3x merging."""
    # Recessed back wall with subtle vertical dithering (continuous across ox..ox+w)
    c.rect(ox, 0, w, h, C_SLATE_1)
    c.rect_dither(ox, 7, w, 14, C_SLATE_0, C_SLATE_1, vertical=True)
    c.rect_dither(ox, 21, w, 25, C_SLATE_1, C_SLATE_2, vertical=True)

    # Soft interior wall panel ribs (no harsh divider at x=0 or x=w-1)
    for sx in range(ox + 20, ox + w - 10, 26):
        c.vline(sx, 8, h - 18, (22, 26, 33, 255))
        c.vline(sx + 1, 8, h - 18, (42, 49, 60, 255))
    c.hline(ox, 28, w, (21, 25, 32, 255))

    # Continuous background horizontal utility conduit pipes (connect seamlessly across merged rooms!)
    c.hline(ox, 11, w, C_RUST_0)
    c.hline(ox, 12, w, C_RUST_1)
    c.hline(ox, 13, w, C_OUTLINE)
    c.hline(ox, 16, w, C_SLATE_0)
    c.hline(ox, 17, w, C_SLATE_3)
    for cx in range(ox + 14, ox + w - 8, 28):
        c.rect(cx, 10, 2, 9, C_SLATE_2)
        c.set_px(cx, 11, C_SLATE_4)

    # Optional outer side-wall depth shadows (only for non-merged rooms like vault_entrance)
    if has_left_wall:
        c.rect(ox, 0, 4, h, C_SLATE_2)
        c.vline(ox, 0, h, C_OUTLINE)
        c.vline(ox + 3, 0, h, C_OUTLINE)
        c.rect(ox + 4, 7, 3, h - 16, (10, 12, 16, 120))
    if has_right_wall:
        c.rect(ox + w - 4, 0, 4, h, C_SLATE_2)
        c.vline(ox + w - 4, 0, h, C_OUTLINE)
        c.vline(ox + w - 1, 0, h, C_OUTLINE)
        c.rect(ox + w - 7, 7, 3, h - 16, (10, 12, 16, 120))

    # Ceiling dark steel I-beam girder
    c.rect(ox, 0, w, 7, C_SLATE_1)
    c.hline(ox, 0, w, C_OUTLINE)
    c.hline(ox, 1, w, C_SLATE_3)
    c.hline(ox, 2, w, C_SLATE_2)
    c.hline(ox, 5, w, C_SLATE_2)
    c.hline(ox, 6, w, C_OUTLINE)
    for rx in range(ox + 6, ox + w - 4, 12):
        c.set_px(rx, 3, C_SLATE_4)

    # Ceiling lamp fixture + subtle downward light cone
    lx = ox + w // 2
    c.rect(lx - 7, 6, 14, 2, C_OUTLINE)
    c.rect(lx - 6, 7, 12, 2, C_SLATE_3)
    c.rect(lx - 4, 9, 8, 2, lamp_col)
    for dy in range(1, 22):
        spread = 4 + dy
        alpha = max(0, int(34 * (1.0 - dy / 22.0)))
        if alpha > 0:
            c.hline(lx - spread, 10 + dy, spread * 2, (lamp_col[0], lamp_col[1], lamp_col[2], alpha))

    # Metal grating walkway floor (continuous across merged rooms)
    c.rect(ox, h - 10, w, 10, C_SLATE_1)
    c.hline(ox, h - 10, w, C_OUTLINE)
    c.hline(ox, h - 9, w, C_SLATE_4)
    c.hline(ox, h - 8, w, C_SLATE_2)
    for gx in range(ox + 2, ox + w - 2, 4):
        c.set_px(gx, h - 7, C_SLATE_0)
        c.set_px(gx + 1, h - 7, C_SLATE_3)
    c.rect(ox, h - 5, w, 2, C_RUST_0)
    for hx in range(ox + 2, ox + w - 2, 8):
        c.rect(hx, h - 5, 4, 2, C_RUST_1)
    c.hline(ox, h - 2, w, C_SLATE_0)
    c.hline(ox, h - 1, w, C_OUTLINE)


def gen_sky_wasteland() -> None:
    """Wide 640x180 foggy ashy wasteland sky WITHOUT any sun baked in (sun is a single standalone sprite)."""
    w, h = 640, 180
    c = Canvas(w, h)
    stops = [C_SKY_0, C_SKY_1, C_SKY_2, C_SKY_3, C_SKY_4]
    for y in range(h):
        pos = (y / (h - 1)) * (len(stops) - 1)
        idx = min(len(stops) - 2, int(pos))
        frac = pos - idx
        for x in range(w):
            thresh = (BAYER_4[y & 3][x & 3] + 0.5) / 16.0
            col = stops[idx + 1] if frac > thresh else stops[idx]
            c.set_px(x, y, col)

    # Drifting ash cloud bands (tileable horizontally)
    for band_y, thick, amp in ((30, 8, 3), (62, 6, 4), (96, 7, 3)):
        for x in range(w):
            wave = int(math.sin(x * 2 * math.pi / w * 3 + band_y) * amp)
            for dy in range(thick):
                if (x + dy) % 2 == 0:
                    c.set_px(x, band_y + wave + dy, (56, 54, 46, 65))

    # Distant varied wasteland mesas & ridges (tileable at x=0 and x=640)
    for x in range(w):
        ang = x * 2 * math.pi / w
        ridge_far = 128 + int(math.sin(ang * 2) * 8 + math.cos(ang * 5 + 0.7) * 5 + math.sin(ang * 11) * 2)
        c.vline(x, ridge_far, h - ridge_far, (48, 44, 38, 255))

    # Varied sparse distant ruins across 640px width (never repetitive)
    ruins = [
        (54, 110, 9), (66, 118, 6),
        (198, 104, 5), (206, 114, 11),
        (372, 108, 8), (383, 116, 7),
        (526, 102, 6), (535, 115, 10), (548, 120, 5),
    ]
    for rx, ry, rw in ruins:
        c.rect(rx, ry, rw, h - ry, (38, 35, 31, 255))
        if rw >= 7:
            c.rect(rx + 2, ry + 4, 2, 2, C_SKY_3)
            c.rect(rx + rw - 4, ry + 9, 2, 2, C_SKY_3)

    # Near jagged dark wasteland ridge
    for x in range(w):
        ang = x * 2 * math.pi / w
        ridge_near = 148 + int(math.sin(ang * 3 + 1.4) * 6 + math.cos(ang * 7) * 3)
        c.vline(x, ridge_near, h - ridge_near, (28, 24, 21, 255))
        c.set_px(x, ridge_near, C_OUTLINE)

    c.save_png(OUT_DIR / "sky_wasteland.png")


def gen_sun_wasteland() -> None:
    """Single standalone occluded radioactive sun sprite (64x64) so only ONE sun ever exists."""
    s = 64
    c = Canvas(s, s)
    cx, cy = 32, 32
    for y in range(s):
        for x in range(s):
            d = math.hypot(x - cx + 0.5, y - cy + 0.5)
            if d < 10.5:
                c.set_px(x, y, (214, 186, 134, 255))
            elif d < 14.0:
                c.set_px(x, y, (186, 156, 106, 220))
            elif d < 30.0:
                t = 1.0 - (d - 14.0) / 16.0
                if t > (BAYER_4[y & 3][x & 3] + 0.5) / 16.0:
                    alpha = int(125 * t)
                    c.set_px(x, y, (164, 136, 92, alpha))
    c.save_png(OUT_DIR / "sun_wasteland.png")


def gen_surface_ground() -> None:
    """320x32 hilltop topsoil strip sitting directly above the underground vault roof."""
    w, h = 320, 32
    c = Canvas(w, h)
    for x in range(w):
        top_y = 10 + int(math.sin(x * 2 * math.pi / w * 5) * 2 + math.cos(x * 2 * math.pi / w * 13))
        for y in range(top_y, h):
            depth = (y - top_y) / max(1, h - top_y)
            n = hash2d(x // 2, y // 2, 7)
            if y == top_y:
                col = C_OUTLINE
            elif y == top_y + 1:
                col = C_ROCK_4 if n > 0.4 else C_ROCK_3
            elif depth < 0.45:
                col = C_ROCK_3 if n > 0.55 else C_ROCK_2
            else:
                col = C_ROCK_2 if n > 0.45 else C_ROCK_1
            c.set_px(x, y, col)

    # Small surface rocks & dead scrub
    for bx in (42, 148, 252):
        c.rect(bx, 8, 6, 4, C_ROCK_3)
        c.border(bx, 8, 6, 4, C_OUTLINE)
    for tx in (94, 210, 294):
        c.vline(tx, 3, 8, C_OUTLINE)
        c.set_px(tx - 1, 6, C_OUTLINE)
        c.set_px(tx + 1, 7, C_OUTLINE)

    c.save_png(OUT_DIR / "surface_ground.png")


def gen_wasteland_road() -> None:
    """320x36 open wasteland approach road leading directly to the Floor 0 Vault Blast Door."""
    w, h = 320, 36
    c = Canvas(w, h)
    for x in range(w):
        top_y = 12 + int(math.sin(x * 2 * math.pi / w * 4) * 1.2)
        for y in range(top_y, h):
            dy = y - top_y
            n = hash2d(x // 2, y // 2, 31)
            if dy == 0:
                col = C_OUTLINE
            elif dy <= 3:
                # Cracked dusty asphalt/packed earth road surface
                col = C_ROCK_4 if n > 0.45 else C_SLATE_3
            elif dy <= 7:
                col = C_ROCK_3 if n > 0.5 else C_ROCK_2
            elif dy <= 14:
                col = C_ROCK_2 if n > 0.45 else C_ROCK_1
            else:
                col = C_ROCK_1 if n > 0.4 else C_ROCK_0
            c.set_px(x, y, col)

    # Cracked road debris & rusted mile-post
    for rx in (36, 126, 224, 286):
        c.rect(rx, 10, 5, 3, C_ROCK_3)
        c.border(rx, 10, 5, 3, C_OUTLINE)
    # Rusted road post
    c.vline(176, 3, 10, C_RUST_1)
    c.vline(177, 3, 10, C_OUTLINE)
    c.rect(173, 2, 7, 4, C_RUST_2)
    c.border(173, 2, 7, 4, C_OUTLINE)

    c.save_png(OUT_DIR / "wasteland_road.png")


def gen_vault_portal_cliff() -> None:
    """Integrated 112x96 concrete portal overhang & rocky slope connecting the surface road to the hilltop above the Vault Door."""
    w, h = 112, 96
    c = Canvas(w, h)

    # Rocky hillside slope rising from right of the blast doorway (x=28..112, y=24..44)
    for x in range(24, w):
        t = min(1.0, (x - 24) / 38.0)
        top_y = int(42 - t * 14) + int(math.sin(x * 0.25) * 1.5)
        for y in range(top_y, 44):
            n = hash2d(x // 2, y // 2, 53)
            if y == top_y:
                col = C_OUTLINE
            elif y == top_y + 1:
                col = C_ROCK_4
            else:
                col = C_ROCK_2 if n > 0.45 else C_ROCK_1
            c.set_px(x, y, col)

    # Heavy concrete vault entrance overhang lintel directly above the doorway (y=36..48, x=18..72)
    c.rect(18, 36, 56, 12, C_SLATE_2)
    c.rect_dither(19, 37, 54, 5, C_SLATE_3, C_SLATE_2, vertical=True)
    c.border(18, 36, 56, 12, C_OUTLINE)
    c.hline(19, 37, 54, C_SLATE_4)
    # Concrete support buttress column on left edge of portal
    c.rect(20, 48, 12, 46, C_SLATE_2)
    c.border(20, 48, 12, 46, C_OUTLINE)
    c.vline(22, 49, 44, C_SLATE_3)
    c.vline(29, 49, 44, C_SLATE_0)
    # Rusted hazard stripe on lintel
    for hx in range(24, 66, 8):
        c.rect(hx, 43, 4, 3, C_RUST_2)

    # Overhead doorway exterior lamp fixture
    c.rect(12, 42, 8, 4, C_SLATE_3)
    c.border(12, 42, 8, 4, C_OUTLINE)
    c.rect(13, 46, 5, 2, C_TUNG_2)

    # Exhaust vent stack embedded into concrete roof
    c.rect(52, 22, 10, 15, C_RUST_1)
    c.border(52, 22, 10, 15, C_OUTLINE)
    c.rect(50, 20, 14, 3, C_SLATE_3)
    c.border(50, 20, 14, 3, C_OUTLINE)

    # Watch radio antenna with dim red beacon perched on the cliff
    c.vline(78, 6, 26, C_SLATE_4)
    c.hline(74, 12, 9, C_SLATE_3)
    c.hline(75, 18, 7, C_SLATE_3)
    c.set_px(78, 5, C_WARN_R)
    c.set_px(78, 6, C_WARN_R)

    # Rusted warning triangle sign standing beside the left road approach
    c.vline(8, 76, 18, C_RUST_0)
    c.vline(9, 76, 18, C_OUTLINE)
    for dy in range(7):
        span = dy
        c.hline(8 - span // 2, 70 + dy, span + 1, C_TUNG_1 if dy < 6 else C_OUTLINE)
    c.set_px(8, 73, C_OUTLINE)
    c.set_px(8, 74, C_OUTLINE)

    c.save_png(OUT_DIR / "vault_portal_cliff.png")


def gen_rock_tile_variant(filename: str, seed: int, base_dark: bool = False) -> None:
    """Seamless 128x128 layered dark pixel rock/earth tile variation with organic boulders & fractures."""
    w, h = 128, 128
    c = Canvas(w, h)
    pal = (
        [(13, 10, 10, 255), (19, 15, 15, 255), (27, 21, 19, 255), (37, 29, 26, 255)]
        if base_dark
        else [C_ROCK_0, C_ROCK_1, C_ROCK_2, C_ROCK_3]
    )

    # Keep top/bottom/left/right band phase aligned across variants so tiles join cleanly!
    for y in range(h):
        band_wave = math.sin(y * 2 * math.pi / h * 2) * 0.35 + 0.5
        for x in range(w):
            wobble = math.sin(x * 2 * math.pi / w * 2 + y * 0.06) * 0.18
            grain = hash2d(x // 2, y // 2, seed * 17 + 11) * 0.42
            val = max(0.0, min(0.99, band_wave * 0.55 + wobble + grain))
            idx = int(val * (len(pal) - 1))
            thresh = (BAYER_4[y & 3][x & 3] + 0.5) / 16.0
            col = pal[min(len(pal) - 1, idx + 1)] if (val * (len(pal) - 1) - idx) > thresh else pal[idx]
            c.set_px(x, y, col)

    # Deterministic unique boulder placements per variant (away from edges so no seams!)
    num_rocks = 5 + (seed % 3)
    for i in range(num_rocks):
        rx = 10 + int(hash2d(i, seed, 101) * 90)
        ry = 10 + int(hash2d(i, seed, 202) * 96)
        rw = 10 + int(hash2d(i, seed, 303) * 12)
        rh = 6 + int(hash2d(i, seed, 404) * 8)
        c.rect(rx, ry, rw, rh, pal[2])
        c.hline(rx + 1, ry + 1, rw - 2, pal[3])
        c.hline(rx + 1, ry + rh - 2, rw - 2, pal[0])
        c.border(rx, ry, rw, rh, C_OUTLINE)
        c.set_px(rx, ry, pal[1])
        c.set_px(rx + rw - 1, ry, pal[1])
        c.set_px(rx, ry + rh - 1, pal[1])
        c.set_px(rx + rw - 1, ry + rh - 1, pal[1])

    # Organic mineral veins & geological cracks
    for i in range(4):
        cx = 12 + int(hash2d(i, seed, 505) * 96)
        cy = 12 + int(hash2d(i, seed, 606) * 96)
        slope = 1 if (i + seed) % 2 == 0 else -1
        for step in range(10):
            px = min(w - 2, max(1, cx + step))
            py = min(h - 2, max(1, cy + slope * (step // 3)))
            c.set_px(px, py, C_OUTLINE)
            if step % 4 == 0 and not base_dark:
                c.set_px(px, max(1, py - 1), C_RUST_0)

    c.save_png(OUT_DIR / filename)


def gen_vault_entrance() -> None:
    """2-wide (160x56) dark armored Vault Entrance with open doorway recess + standalone rolling vault_door_gear.png."""
    w, h = 160, 56
    c = Canvas(w, h)
    draw_room_shell(c, 0, w, h, lamp_col=C_TUNG_2, has_left_wall=False, has_right_wall=False)

    # Open exterior blast-door tunnel recess on left edge (opens directly to wasteland road)
    c.rect(0, 7, 50, 39, (12, 15, 20, 255))
    c.rect_dither(2, 9, 46, 35, (16, 20, 26, 255), (10, 12, 16, 255), vertical=False)
    c.hline(0, 7, 50, C_OUTLINE)
    c.vline(49, 7, 39, C_OUTLINE)
    # Recessed guide track rails for rolling gear door
    c.hline(4, 12, 44, C_SLATE_2)
    c.hline(4, 42, 44, C_SLATE_2)
    # Rusted hazard frame corners
    c.rect(2, 9, 6, 4, C_RUST_2)
    c.rect(42, 9, 6, 4, C_RUST_2)

    # Blast bulkhead divider arch
    c.rect(54, 7, 5, 39, C_SLATE_2)
    c.border(54, 7, 5, 39, C_OUTLINE)
    c.vline(56, 10, 34, C_SLATE_4)

    # Security locker & rusted weapon rack
    c.rect(70, 22, 16, 24, C_OLIVE_0)
    c.border(70, 22, 16, 24, C_OUTLINE)
    c.vline(78, 23, 22, C_OUTLINE)
    c.hline(72, 26, 4, C_SLATE_4)
    c.hline(80, 26, 4, C_SLATE_4)
    c.set_px(76, 34, C_TUNG_1)
    c.set_px(80, 34, C_TUNG_1)

    # Security terminal console on right
    c.rect(118, 24, 26, 22, C_SLATE_2)
    c.border(118, 24, 26, 22, C_OUTLINE)
    c.rect(121, 27, 20, 9, C_SLATE_0)
    c.rect(122, 28, 18, 7, (32, 64, 42, 255))
    c.hline(123, 31, 16, C_TERM_G)
    c.set_px(129, 29, C_TERM_G2)
    c.set_px(130, 30, C_TERM_G2)
    c.set_px(134, 33, C_TERM_G2)
    c.set_px(122, 39, C_TERM_G)
    c.set_px(126, 39, C_TERM_A)
    c.set_px(130, 39, C_WARN_R)
    c.rect(134, 38, 8, 3, C_SLATE_3)

    c.save_png(OUT_DIR / "room_vault_entrance.png")

    # Standalone 38x38 circular steel gear blast door (rotates & rolls open!)
    ds = 38
    door = Canvas(ds, ds)
    cx, cy = 19, 19
    for dx, dy in ((0, -15), (0, 15), (-15, 0), (15, 0), (-11, -11), (11, -11), (-11, 11), (11, 11)):
        door.rect(cx + dx - 3, cy + dy - 3, 6, 6, C_SLATE_3)
        door.border(cx + dx - 3, cy + dy - 3, 6, 6, C_OUTLINE)
    door.circle(cx, cy, 13, C_SLATE_3, C_OUTLINE)
    door.circle(cx, cy, 10, C_SLATE_2, C_OUTLINE)
    # Cross locking bars so rotation is visually unmistakable
    door.hline(cx - 9, cy, 19, C_SLATE_4)
    door.vline(cx, cy - 9, 19, C_SLATE_4)
    door.circle(cx, cy, 6, C_RUST_1, C_OUTLINE)
    door.circle(cx, cy, 3, C_SLATE_4, C_OUTLINE)
    door.set_px(cx - 7, cy - 8, C_SLATE_5)
    door.set_px(cx - 6, cy - 9, C_SLATE_5)
    door.set_px(cx - 4, cy - 10, C_SLATE_5)
    door.save_png(OUT_DIR / "vault_door_gear.png")


def gen_elevator() -> None:
    """40x56 vertical elevator shaft + 32x42 animated industrial elevator car."""
    w, h = 40, 56
    c = Canvas(w, h)
    c.rect(0, 0, w, h, C_SLATE_0)
    c.rect_dither(6, 0, w - 12, h, C_VOID, C_SLATE_0, vertical=False)

    for ry in range(4, h, 6):
        c.hline(6, ry, w - 12, (22, 26, 34, 255))
    for i in range(0, 26):
        c.set_px(7 + i, 4 + i * 2, C_SLATE_1)
        c.set_px(32 - i, 4 + i * 2, C_SLATE_1)

    c.vline(9, 0, h, C_SLATE_3)
    c.vline(10, 0, h, C_OUTLINE)
    c.vline(29, 0, h, C_SLATE_3)
    c.vline(30, 0, h, C_OUTLINE)
    for y in range(0, h, 2):
        c.set_px(19, y, C_SLATE_4)
        c.set_px(21, (y + 1) % h, C_SLATE_4)

    c.rect(5, h - 10, w - 10, 5, C_SLATE_2)
    c.hline(5, h - 10, w - 10, C_OUTLINE)
    c.hline(5, h - 9, w - 10, C_RUST_2)
    c.hline(5, h - 5, w - 10, C_OUTLINE)

    for sx in (0, w - 5):
        c.rect(sx, 0, 5, h, C_SLATE_2)
        c.vline(sx, 0, h, C_OUTLINE)
        c.vline(sx + 4, 0, h, C_OUTLINE)
        c.vline(sx + 1, 0, h, C_SLATE_3)
        for ry in range(6, h, 12):
            c.set_px(sx + 2, ry, C_SLATE_4)

    c.save_png(OUT_DIR / "room_elevator_shaft.png")

    cw, ch = 32, 42
    car = Canvas(cw, ch)
    car.rect(11, 0, 10, 4, C_SLATE_3)
    car.border(11, 0, 10, 4, C_OUTLINE)
    car.rect(14, 3, 4, 3, C_TUNG_2)
    car.border(14, 3, 4, 3, C_OUTLINE)
    car.rect(2, 6, 28, 32, C_SLATE_2)
    car.border(2, 6, 28, 32, C_OUTLINE)
    car.rect(5, 9, 22, 26, C_SLATE_0)
    car.rect_dither(5, 9, 22, 10, (68, 54, 36, 255), C_SLATE_0, vertical=True)
    car.rect(11, 9, 10, 2, C_TUNG_2)
    for gx in (9, 14, 19, 24):
        car.vline(gx, 11, 24, (74, 84, 96, 150))
    car.hline(5, 22, 22, (74, 84, 96, 160))
    car.rect(1, 37, 30, 5, C_RUST_1)
    car.border(1, 37, 30, 5, C_OUTLINE)
    for bx in range(4, 28, 6):
        car.rect(bx, 38, 3, 3, C_SLATE_0)
    car.save_png(OUT_DIR / "elevator_car.png")


def gen_room_power() -> None:
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_TUNG_2, has_left_wall=False, has_right_wall=False)
        vib = 1 if f in (1, 3) else 0
        c.rect(ox + 12, 23 + vib, 32, 23 - vib, C_RUST_1)
        c.rect_dither(ox + 13, 24 + vib, 30, 8, C_RUST_2, C_RUST_1, vertical=True)
        c.border(ox + 12, 23 + vib, 32, 23 - vib, C_OUTLINE)
        for fx in range(ox + 15, ox + 31, 3):
            c.vline(fx, 26 + vib, 16 - vib, C_RUST_0)
        cx, cy = ox + 36, 35 + vib
        c.circle(cx, cy, 7, C_SLATE_2, C_OUTLINE)
        c.circle(cx, cy, 4, C_SLATE_1, C_OUTLINE)
        spokes = [((0, -5), (0, 5)), ((4, -4), (-4, 4)), ((5, 0), (-5, 0)), ((4, 4), (-4, -4))]
        (dx1, dy1), (dx2, dy2) = spokes[f]
        c.set_px(cx + dx1, cy + dy1, C_SLATE_5)
        c.set_px(cx + dx2, cy + dy2, C_SLATE_5)
        c.set_px(cx + dx1 // 2, cy + dy1 // 2, C_TUNG_2)
        c.set_px(cx, cy, C_TUNG_1)

        c.rect(ox + 18, 7, 6, 16 + vib, C_SLATE_2)
        c.border(ox + 18, 7, 6, 16 + vib, C_OUTLINE)
        c.vline(ox + 20, 8, 14, C_SLATE_4)

        c.rect(ox + 52, 20, 18, 26, C_SLATE_2)
        c.border(ox + 52, 20, 18, 26, C_OUTLINE)
        c.rect(ox + 55, 23, 12, 8, C_SLATE_0)
        bar_h = 3 + (f % 3)
        c.rect(ox + 57, 30 - bar_h, 3, bar_h, C_TERM_A)
        c.rect(ox + 62, 28 - (f % 2), 3, 2 + (f % 2), C_TERM_G)
        c.set_px(ox + 56, 35, C_TERM_G2 if f % 2 == 0 else C_OLIVE_0)
        c.set_px(ox + 60, 35, C_TUNG_2 if f in (1, 2) else C_TUNG_0)
        c.set_px(ox + 64, 35, C_WARN_R if f == 3 else C_RUST_0)
        c.rect(ox + 55, 39, 12, 4, C_SLATE_1)
    c.save_png(OUT_DIR / "room_power_sheet.png")


def gen_room_water() -> None:
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_WATER_3, has_left_wall=False, has_right_wall=False)
        for tx in (ox + 12, ox + 36):
            c.rect(tx, 16, 18, 30, C_SLATE_2)
            c.border(tx, 16, 18, 30, C_OUTLINE)
            c.rect(tx + 3, 20, 12, 21, C_WATER_0)
            c.rect(tx + 3, 24, 12, 17, C_WATER_1)
            wave_y = 24 + (1 if (f + (tx % 2)) % 2 == 0 else 0)
            c.hline(tx + 3, wave_y, 12, C_WATER_2)
            c.border(tx + 3, 20, 12, 21, C_OUTLINE)
            b1_y = 38 - ((f * 4 + (tx % 5)) % 13)
            b2_y = 35 - (((f + 2) * 4 + (tx % 3)) % 12)
            c.set_px(tx + 6, b1_y, C_WATER_3)
            c.set_px(tx + 11, b2_y, C_WATER_3)
            c.set_px(tx + 8, max(25, b1_y - 3), C_WATER_2)
            c.rect(tx + 7, 7, 4, 9, C_SLATE_3)
            c.border(tx + 7, 7, 4, 9, C_OUTLINE)

        c.rect(ox + 58, 25, 13, 21, C_RUST_1)
        c.border(ox + 58, 25, 13, 21, C_OUTLINE)
        gx, gy = ox + 64, 32
        c.circle(gx, gy, 4, C_SLATE_0, C_OUTLINE)
        c.circle(gx, gy, 3, C_SLATE_5)
        needle = [(-2, -1), (0, -2), (2, -1), (1, 1)][f]
        c.set_px(gx, gy, C_OUTLINE)
        c.set_px(gx + needle[0], gy + needle[1], C_WARN_R)
        c.rect(ox + 61, 39, 6, 4, C_WARN_R)
        c.border(ox + 61, 39, 6, 4, C_OUTLINE)
    c.save_png(OUT_DIR / "room_water_sheet.png")


def gen_room_hydroponics() -> None:
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        lamp = C_GROW_2 if f in (0, 2) else C_GROW_1
        draw_room_shell(c, ox, fw, fh, lamp_col=lamp, has_left_wall=False, has_right_wall=False)
        for rx in (ox + 10, ox + 44):
            c.rect(rx, 18, 26, 28, C_SLATE_1)
            c.border(rx, 18, 26, 28, C_OUTLINE)
            c.rect(rx + 2, 19, 22, 2, lamp)
            c.rect(rx + 2, 21, 22, 10, (lamp[0], lamp[1], lamp[2], 32))
            for ty in (31, 41):
                c.rect(rx + 2, ty, 22, 4, C_SLATE_3)
                c.border(rx + 2, ty, 22, 4, C_OUTLINE)
                sway = 1 if (f == 1 and ty == 31) or (f == 3 and ty == 41) else 0
                for px in range(rx + 5, rx + 21, 5):
                    c.vline(px, ty - 5, 5, C_OLIVE_1)
                    c.set_px(px - 1 + sway, ty - 5, C_OLIVE_2)
                    c.set_px(px + 1 + sway, ty - 6, C_OLIVE_3)
                    c.set_px(px + sway, ty - 7, C_OLIVE_2)
        c.rect(ox + 38, 26, 4, 18, C_WATER_1)
        c.border(ox + 38, 26, 4, 18, C_OUTLINE)
        c.set_px(ox + 39, 28 + f * 3, C_TERM_G2)
    c.save_png(OUT_DIR / "room_hydroponics_sheet.png")


def gen_room_living() -> None:
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_TUNG_2, has_left_wall=False, has_right_wall=False)
        bx = ox + 10
        c.vline(bx, 18, 28, C_SLATE_3)
        c.vline(bx + 28, 18, 28, C_SLATE_3)
        c.vline(bx - 1, 18, 28, C_OUTLINE)
        c.vline(bx + 29, 18, 28, C_OUTLINE)
        for by in (24, 38):
            c.rect(bx + 1, by, 27, 4, C_SLATE_2)
            c.rect(bx + 2, by - 2, 18, 3, C_OLIVE_1)
            c.rect(bx + 20, by - 2, 6, 3, C_SLATE_4)
            c.border(bx + 1, by - 2, 27, 6, C_OUTLINE)
        c.vline(bx + 23, 24, 21, C_RUST_1)
        c.vline(bx + 27, 24, 21, C_RUST_1)
        for ly in (28, 33, 38):
            c.hline(bx + 23, ly, 4, C_RUST_2)

        c.rect(ox + 46, 34, 14, 12, C_RUST_0)
        c.border(ox + 46, 34, 14, 12, C_OUTLINE)
        c.hline(ox + 48, 38, 10, C_SLATE_3)
        c.vline(ox + 53, 28, 6, C_SLATE_4)
        c.rect(ox + 50, 26, 7, 3, C_TUNG_1)
        glow_a = 90 if f in (0, 2) else (120 if f == 1 else 70)
        c.circle(ox + 53, 29, 6, (242, 182, 109, glow_a))
        c.set_px(ox + 53, 28, C_TUNG_3)

        c.rect(ox + 63, 36, 11, 10, C_OLIVE_0)
        c.border(ox + 63, 36, 11, 10, C_OUTLINE)
        c.hline(ox + 64, 39, 9, C_OUTLINE)
        c.set_px(ox + 68, 39, C_TUNG_1)
    c.save_png(OUT_DIR / "room_living_sheet.png")


def gen_room_storage() -> None:
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_TUNG_1, has_left_wall=False, has_right_wall=False)
        for sx in (ox + 9, ox + 43):
            c.vline(sx, 16, 30, C_SLATE_3)
            c.vline(sx + 27, 16, 30, C_SLATE_3)
            for sy in (24, 34, 44):
                c.rect(sx, sy, 28, 2, C_SLATE_4)
                c.hline(sx, sy + 2, 28, C_OUTLINE)
            c.rect(sx + 2, 17, 10, 7, C_RUST_1)
            c.border(sx + 2, 17, 10, 7, C_OUTLINE)
            c.rect(sx + 14, 18, 11, 6, C_OLIVE_1)
            c.border(sx + 14, 18, 11, 6, C_OUTLINE)

            c.rect(sx + 3, 27, 12, 7, C_OLIVE_0)
            c.border(sx + 3, 27, 12, 7, C_OUTLINE)
            c.hline(sx + 5, 30, 8, C_TUNG_0)
            c.rect(sx + 17, 28, 8, 6, C_SLATE_3)
            c.border(sx + 17, 28, 8, 6, C_OUTLINE)

            c.rect(sx + 2, 36, 11, 8, C_RUST_0)
            c.border(sx + 2, 36, 11, 8, C_OUTLINE)
            c.rect(sx + 15, 37, 10, 7, C_RUST_2)
            c.border(sx + 15, 37, 10, 7, C_OUTLINE)
        c.rect(ox + 38, 28, 4, 8, C_SLATE_2)
        c.border(ox + 38, 28, 4, 8, C_OUTLINE)
        c.set_px(ox + 39, 30, C_TERM_G if f % 2 == 0 else C_TERM_A)
        c.set_px(ox + 40, 33, C_TUNG_2 if f == 1 else C_SLATE_0)
    c.save_png(OUT_DIR / "room_storage_sheet.png")


def gen_upgrade_overlays() -> None:
    lv2 = Canvas(80, 56)
    lv2.rect(6, 7, 6, 4, C_RUST_2)
    lv2.border(6, 7, 6, 4, C_OUTLINE)
    lv2.rect(68, 7, 6, 4, C_RUST_2)
    lv2.border(68, 7, 6, 4, C_OUTLINE)
    lv2.hline(0, 9, 80, C_TUNG_1)
    lv2.rect(5, 18, 5, 8, C_SLATE_3)
    lv2.border(5, 18, 5, 8, C_OUTLINE)
    lv2.set_px(7, 20, C_TERM_G2)
    lv2.set_px(7, 23, C_TERM_A)
    lv2.save_png(OUT_DIR / "overlay_upgrade_lv2.png")

    lv3 = Canvas(80, 56)
    lv3.rect(6, 7, 8, 5, C_TUNG_1)
    lv3.border(6, 7, 8, 5, C_OUTLINE)
    lv3.rect(66, 7, 8, 5, C_TUNG_1)
    lv3.border(66, 7, 8, 5, C_OUTLINE)
    for sx in (7, 71):
        lv3.rect(sx, 14, 3, 5, C_SLATE_4)
        lv3.set_px(sx + 1, 16, C_TUNG_3)
    for x in range(4, 76, 8):
        lv3.rect(x, 48, 4, 2, C_TUNG_1)
    lv3.save_png(OUT_DIR / "overlay_upgrade_lv3.png")


def gen_room_medbay() -> None:
    """4-frame 80x56 animated sprite sheet (320x56) for Medbay (Revir)."""
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    c_med_g = (118, 204, 148, 255)
    c_med_w = (206, 214, 212, 255)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=c_med_g, has_left_wall=False, has_right_wall=False)
        # Steel hospital bed on left
        c.rect(ox + 10, 34, 28, 5, C_SLATE_3)
        c.rect(ox + 11, 32, 20, 3, c_med_w)
        c.rect(ox + 31, 31, 6, 4, C_SLATE_4)
        c.border(ox + 10, 32, 28, 7, C_OUTLINE)
        c.vline(ox + 12, 39, 7, C_SLATE_4)
        c.vline(ox + 35, 39, 7, C_SLATE_4)
        # IV drip stand
        c.vline(ox + 41, 20, 26, C_SLATE_4)
        c.rect(ox + 39, 21, 5, 6, C_WATER_2)
        c.border(ox + 39, 21, 5, 6, C_OUTLINE)
        c.set_px(ox + 41, 23 + (f % 3), C_TERM_G2)
        # Wall ECG vitals monitor (animated pulse)
        c.rect(ox + 16, 17, 18, 11, C_SLATE_0)
        c.border(ox + 16, 17, 18, 11, C_OUTLINE)
        c.hline(ox + 18, 22, 14, C_OLIVE_0)
        px = ox + 19 + f * 3
        c.set_px(px, 20, C_TERM_G2)
        c.set_px(px + 1, 23, C_TERM_G)
        # Stimpack medicine cabinet on right with red cross
        c.rect(ox + 50, 18, 20, 28, C_SLATE_2)
        c.border(ox + 50, 18, 20, 28, C_OUTLINE)
        c.rect(ox + 53, 21, 14, 12, c_med_w)
        c.border(ox + 53, 21, 14, 12, C_OUTLINE)
        c.rect(ox + 59, 23, 2, 8, C_WARN_R)
        c.rect(ox + 56, 26, 8, 2, C_WARN_R)
        c.rect(ox + 53, 36, 14, 7, C_SLATE_1)
        c.set_px(ox + 56, 39, C_TERM_G2 if f % 2 == 0 else C_TERM_G)
        c.set_px(ox + 62, 39, C_WARN_R if f == 2 else C_RUST_0)
    c.save_png(OUT_DIR / "room_medbay_sheet.png")


def gen_room_science() -> None:
    """4-frame 80x56 animated sprite sheet (320x56) for Science Lab (Bilim Laboratuvarı)."""
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    c_sci_l = (162, 216, 134, 255)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=c_sci_l, has_left_wall=False, has_right_wall=False)
        # Lab distillation bench on left
        c.rect(ox + 10, 32, 32, 14, C_SLATE_2)
        c.border(ox + 10, 32, 32, 14, C_OUTLINE)
        c.hline(ox + 11, 33, 30, C_SLATE_4)
        # Glowing green & amber chemical flasks with rising bubbles
        for idx, fx in enumerate((ox + 14, ox + 24, ox + 33)):
            col = C_TERM_G2 if idx != 1 else C_TUNG_2
            c.rect(fx, 24, 6, 8, C_SLATE_0)
            c.rect(fx + 1, 27, 4, 4, col)
            c.border(fx, 24, 6, 8, C_OUTLINE)
            c.rect(fx + 2, 21, 2, 3, C_SLATE_4)
            by = 29 - ((f + idx) % 3)
            c.set_px(fx + 2 + (idx % 2), by, (230, 255, 220, 255))
        # Overhead glass tube connecting flasks
        c.hline(ox + 16, 19, 20, C_WATER_2)
        c.vline(ox + 16, 19, 3, C_WATER_2)
        c.vline(ox + 35, 19, 3, C_WATER_2)
        # Radiation analyzer terminal on right
        c.rect(ox + 48, 20, 22, 26, C_SLATE_2)
        c.border(ox + 48, 20, 22, 26, C_OUTLINE)
        c.rect(ox + 51, 23, 16, 10, C_SLATE_0)
        c.rect(ox + 52, 24, 14, 8, (26, 48, 30, 255))
        # Animated rad scanner bars
        for b in range(4):
            bh = 2 + ((f + b) % 4)
            c.rect(ox + 53 + b * 3, 31 - bh, 2, bh, C_TERM_G2 if b < 3 else C_TUNG_2)
        c.set_px(ox + 53, 37, C_TERM_G2 if f % 2 == 0 else C_OLIVE_0)
        c.set_px(ox + 58, 37, C_TUNG_2 if f in (1, 2) else C_TUNG_0)
        c.set_px(ox + 63, 37, C_WATER_3 if f == 3 else C_WATER_0)
    c.save_png(OUT_DIR / "room_science_sheet.png")


def gen_raider_sheet() -> None:
    """8-frame 16x28 pixel-art Wasteland Raider (128x28): 0-1 Idle, 2-5 Walk/Charge, 6-7 Attack/Shoot."""
    fw, fh = 16, 28
    c = Canvas(fw * 8, fh)
    c_armor = (44, 34, 32, 255)
    c_armor_d = (26, 20, 20, 255)
    c_bandana = (168, 44, 38, 255)
    c_spike = (138, 144, 152, 255)
    for f in range(8):
        ox = f * fw
        is_atk = f in (6, 7)
        bob = 1 if f in (1, 3, 5, 7) else 0
        c.rect(ox + 4, 26, 8, 2, (8, 8, 10, 140))

        if f in (0, 1, 6, 7):
            l_leg, r_leg = (4, 20), (10, 20)
        elif f == 2:
            l_leg, r_leg = (4, 19), (10, 20)
        elif f == 3:
            l_leg, r_leg = (6, 20), (8, 19)
        elif f == 4:
            l_leg, r_leg = (10, 19), (4, 20)
        else:
            l_leg, r_leg = (8, 20), (6, 19)

        for lx, ly in (l_leg, r_leg):
            c.rect(ox + lx, ly, 3, 4, c_armor_d)
            c.rect(ox + lx, ly + 4, 3, 2, C_OUTLINE)
            c.border(ox + lx - 1, ly, 4, 7, C_OUTLINE)

        ty = 11 + bob
        c.rect(ox + 4, ty, 8, 9, c_armor)
        c.vline(ox + 4, ty, 9, c_armor_d)
        c.hline(ox + 4, ty + 6, 8, C_RUST_1)
        c.border(ox + 3, ty - 1, 10, 11, C_OUTLINE)
        # Shoulder spikes
        c.set_px(ox + 3, ty - 1, c_spike)
        c.set_px(ox + 12, ty - 1, c_spike)

        if is_atk:
            c.rect(ox + 2, ty + 2, 3, 4, c_armor_d)
            c.rect(ox + 10, ty + 2, 4, 3, c_armor)
            # Scrap rifle barrel aimed right
            c.hline(ox + 10, ty + 2, 6, C_SLATE_4)
            c.hline(ox + 10, ty + 3, 5, C_OUTLINE)
            if f == 7:
                c.rect(ox + 14, ty + 1, 2, 3, C_TUNG_3)
        else:
            arm_l = -1 if f == 2 else (1 if f == 4 else 0)
            c.rect(ox + 2, ty + 1 + arm_l, 2, 6, c_armor_d)
            c.rect(ox + 12, ty + 1 - arm_l, 2, 6, c_armor)
            c.hline(ox + 11, ty + 5 - arm_l, 4, C_SLATE_4)

        hy = 3 + bob
        c.rect(ox + 5, hy, 6, 7, C_SKIN_0)
        c.border(ox + 4, hy - 1, 8, 9, C_OUTLINE)
        # Mohawk / dark helmet + red raider bandana
        c.rect(ox + 6, hy - 2, 4, 3, c_bandana)
        c.rect(ox + 5, hy + 4, 6, 2, c_bandana)
        # Glowing amber goggles
        c.set_px(ox + 7, hy + 2, C_TUNG_2)
        c.set_px(ox + 10, hy + 2, C_TUNG_2)

    c.save_png(OUT_DIR / "raider_sheet.png")


def gen_dweller_sheets() -> None:
    """16-frame 16x28 sprite sheets (256x28):
    0-1: Idle breathe
    2-5: Walk cycle
    6-7: Work (holding wrench/tool)
    8-9: Dragged / Picked up (dangling kicking legs & waving arms)
    10-11: Extinguish Fire (leaning forward holding bright red fire extinguisher)
    12-13: Cheer (arms raised overhead & joyful hop)
    14-15: Combat (aiming weapon forward with muzzle flash on frame 15)
    """
    variants = [
        ("dweller_sheet_0.png", (52, 38, 28, 255), C_OLIVE_1, C_OLIVE_0, C_TUNG_1),
        ("dweller_sheet_1.png", (32, 30, 34, 255), C_SLATE_3, C_SLATE_2, C_RUST_2),
        ("dweller_sheet_2.png", (98, 62, 38, 255), C_RUST_1, C_RUST_0, C_SLATE_4),
        ("dweller_sheet_3.png", (76, 68, 62, 255), C_WATER_1, C_WATER_0, C_TUNG_2),
        ("dweller_sheet_4.png", (26, 22, 20, 255), (86, 74, 58, 255), (56, 48, 38, 255), C_OLIVE_2),
    ]
    fw, fh = 16, 28
    c_ext_red = (212, 46, 40, 255)
    c_ext_hi = (242, 108, 92, 255)
    for fname, hair, suit, suit_d, trim in variants:
        c = Canvas(fw * 16, fh)
        for f in range(16):
            ox = f * fw
            is_drag = f in (8, 9)
            is_cheer = f in (12, 13)
            is_work = f in (6, 7)
            is_fire = f in (10, 11)
            is_combat = f in (14, 15)

            hop = -2 if f == 13 else (-1 if f == 8 else 0)
            bob = (1 if f in (1, 3, 5, 7, 11, 15) else 0) + hop

            if not is_drag:
                c.rect(ox + 4, 26, 8, 2, (8, 8, 10, 140))

            if f in (0, 1, 6, 7):
                l_leg, r_leg = (5, 20), (9, 20)
            elif f == 2:
                l_leg, r_leg = (4, 19), (10, 20)
            elif f == 3:
                l_leg, r_leg = (6, 20), (8, 19)
            elif f == 4:
                l_leg, r_leg = (10, 19), (4, 20)
            elif f == 5:
                l_leg, r_leg = (8, 20), (6, 19)
            elif f == 8:
                l_leg, r_leg = (3, 18), (9, 20)
            elif f == 9:
                l_leg, r_leg = (5, 20), (11, 18)
            elif f in (10, 11, 14, 15):
                l_leg, r_leg = (4, 20), (10, 20)
            else:
                l_leg, r_leg = (5, 20 + hop), (9, 20 + hop)

            for lx, ly in (l_leg, r_leg):
                c.rect(ox + lx, ly, 3, 4, suit_d)
                c.rect(ox + lx, ly + 4, 3, 2, C_ROCK_0)
                c.border(ox + lx - 1, ly, 4, 7, C_OUTLINE)

            ty = 11 + bob
            lean_x = 1 if (is_fire or is_combat) else 0
            c.rect(ox + 4 + lean_x, ty, 8, 9, suit)
            c.vline(ox + 4 + lean_x, ty, 9, suit_d)
            c.vline(ox + 11 + lean_x, ty, 9, suit_d)
            c.hline(ox + 4 + lean_x, ty + 7, 8, C_ROCK_0)
            c.set_px(ox + 7 + lean_x, ty + 7, trim)
            c.vline(ox + 7 + lean_x, ty + 1, 5, trim)
            c.border(ox + 3 + lean_x, ty - 1, 10, 11, C_OUTLINE)

            if is_cheer:
                c.rect(ox + 2, ty - 4, 2, 7, suit_d)
                c.set_px(ox + 2, ty - 5, C_SKIN_1)
                c.rect(ox + 12, ty - 4, 2, 7, suit)
                c.set_px(ox + 13, ty - 5, C_SKIN_1)
            elif is_drag:
                flail = -1 if f == 8 else 1
                c.rect(ox + 1, ty + 1 + flail, 3, 3, suit_d)
                c.set_px(ox + 1, ty + 2 + flail, C_SKIN_1)
                c.rect(ox + 12, ty + 1 - flail, 3, 3, suit)
                c.set_px(ox + 14, ty + 2 - flail, C_SKIN_1)
            elif is_work:
                c.rect(ox + 2, ty + 1, 2, 6, suit_d)
                c.set_px(ox + 2, ty + 7, C_SKIN_0)
                wy = ty + (0 if f == 6 else 3)
                c.rect(ox + 11, wy, 3, 3, suit)
                c.set_px(ox + 13, wy + 1, C_SKIN_1)
                c.rect(ox + 13, wy - 2, 2, 5, C_SLATE_5)
                c.set_px(ox + 14, wy - 3, C_TUNG_2)
            elif is_fire:
                c.rect(ox + 2 + lean_x, ty + 2, 3, 4, suit_d)
                c.rect(ox + 10 + lean_x, ty + 2, 3, 3, suit)
                ex = ox + 9 + lean_x
                ey = ty + 1
                c.rect(ex, ey, 4, 8, c_ext_red)
                c.vline(ex + 1, ey + 1, 6, c_ext_hi)
                c.border(ex - 1, ey - 1, 6, 10, C_OUTLINE)
                c.hline(ex + 3, ey, 3, C_SLATE_5)
                c.set_px(ex + 5, ey + (0 if f == 10 else 1), C_WATER_3)
            elif is_combat:
                c.rect(ox + 2 + lean_x, ty + 2, 3, 4, suit_d)
                c.rect(ox + 10 + lean_x, ty + 2, 3, 3, suit)
                # Weapon aimed forward
                c.hline(ox + 10 + lean_x, ty + 2, 5, C_SLATE_5)
                c.hline(ox + 10 + lean_x, ty + 3, 4, C_OUTLINE)
                if f == 15:
                    c.rect(ox + 14, ty + 1, 2, 3, C_TUNG_3)
            else:
                arm_l = -1 if f == 2 else (1 if f == 4 else 0)
                arm_r = -arm_l
                c.rect(ox + 2, ty + 1 + arm_l, 2, 6, suit_d)
                c.set_px(ox + 2, ty + 7 + arm_l, C_SKIN_0)
                c.rect(ox + 12, ty + 1 + arm_r, 2, 6, suit)
                c.set_px(ox + 13, ty + 7 + arm_r, C_SKIN_1)

            hy = 3 + bob
            c.rect(ox + 5 + lean_x, hy, 6, 7, C_SKIN_1)
            c.vline(ox + 5 + lean_x, hy + 1, 5, C_SKIN_0)
            c.border(ox + 4 + lean_x, hy - 1, 8, 9, C_OUTLINE)
            c.rect(ox + 4 + lean_x, hy - 1, 8, 3, hair)
            c.set_px(ox + 4 + lean_x, hy + 2, hair)
            c.set_px(ox + 11 + lean_x, hy + 2, hair)
            c.set_px(ox + 7 + lean_x, hy + 3, C_OUTLINE)
            c.set_px(ox + 10 + lean_x, hy + 3, C_OUTLINE)

        c.save_png(OUT_DIR / fname)


def gen_phase3_item_icons() -> None:
    """16x16 dark-metal framed pixel icons for Phase 3 weapons, outfits, meds, and rooms."""
    def box(border_col: tuple[int, int, int, int]) -> Canvas:
        ic = Canvas(16, 16)
        ic.rect(1, 1, 14, 14, C_SLATE_1)
        ic.border(0, 0, 16, 16, C_OUTLINE)
        ic.border(1, 1, 14, 14, border_col)
        return ic

    # Weapons
    ic = box(C_RUST_2)  # Paslı Boru
    for i in range(8):
        ic.set_px(4 + i, 11 - i, C_RUST_2)
        ic.set_px(5 + i, 11 - i, C_RUST_1)
    ic.rect(10, 3, 3, 3, C_SLATE_4)
    ic.save_png(OUT_DIR / "item_pipe.png")

    ic = box(C_SLATE_4)  # 10mm Tabanca
    ic.rect(4, 5, 8, 3, C_SLATE_4)
    ic.hline(4, 5, 8, C_SLATE_5)
    ic.rect(5, 8, 3, 4, C_RUST_1)
    ic.save_png(OUT_DIR / "item_pistol.png")

    ic = box(C_TUNG_1)  # Pompalı Tüfek
    ic.hline(3, 6, 10, C_SLATE_5)
    ic.hline(3, 7, 9, C_SLATE_3)
    ic.rect(3, 8, 4, 3, C_RUST_2)
    ic.rect(8, 8, 3, 2, C_RUST_1)
    ic.save_png(OUT_DIR / "item_shotgun.png")

    ic = box(C_TERM_G2)  # Lazer Tüfeği
    ic.rect(3, 6, 10, 3, C_OLIVE_2)
    ic.hline(4, 7, 8, C_TERM_G2)
    ic.rect(3, 9, 3, 3, C_SLATE_3)
    ic.set_px(13, 7, C_TUNG_3)
    ic.save_png(OUT_DIR / "item_laser.png")

    # Outfits (colored torso silhouette)
    outfits = [
        ("item_suit_engineer.png", C_TUNG_1, C_RUST_1, C_TUNG_2),
        ("item_suit_scout.png", C_WATER_2, C_WATER_1, C_SLATE_5),
        ("item_suit_chef.png", C_OLIVE_2, C_OLIVE_1, (220, 224, 218, 255)),
        ("item_suit_armor.png", C_SLATE_4, C_SLATE_3, C_RUST_2),
        ("item_suit_lucky.png", C_TERM_A, (94, 68, 42, 255), C_TUNG_3),
    ]
    for fname, bcol, main_c, trim_c in outfits:
        ic = box(bcol)
        ic.rect(4, 4, 8, 8, main_c)
        ic.rect(3, 5, 2, 5, main_c)
        ic.rect(11, 5, 2, 5, main_c)
        ic.vline(8, 5, 6, trim_c)
        ic.hline(5, 9, 6, C_OUTLINE)
        ic.save_png(OUT_DIR / fname)

    # Meds: Stimpack & RadAway
    ic = box(C_WARN_R)
    ic.rect(6, 4, 4, 8, (214, 220, 218, 255))
    ic.rect(7, 6, 2, 4, C_WARN_R)
    ic.vline(8, 2, 2, C_SLATE_5)
    ic.hline(6, 12, 4, C_SLATE_4)
    ic.save_png(OUT_DIR / "item_stimpak.png")

    ic = box(C_TERM_G2)
    ic.rect(4, 4, 8, 8, C_TUNG_1)
    ic.rect(5, 5, 6, 6, C_TUNG_2)
    ic.rect(7, 6, 2, 4, C_OUTLINE)
    ic.hline(6, 3, 4, C_SLATE_4)
    ic.save_png(OUT_DIR / "item_radaway.png")

    # Room & HUD icons for Phase 3
    ic = box(C_TERM_G)  # Medbay icon
    ic.rect(7, 4, 2, 8, C_WARN_R)
    ic.rect(4, 7, 8, 2, C_WARN_R)
    ic.save_png(OUT_DIR / "icon_medbay.png")

    ic = box(C_TERM_G2)  # Science icon
    ic.rect(6, 3, 4, 3, C_SLATE_4)
    ic.rect(4, 6, 8, 6, C_TERM_G)
    ic.rect(5, 8, 6, 3, C_TERM_G2)
    ic.save_png(OUT_DIR / "icon_science.png")

    ic = box(C_TERM_G2)  # Expedition compass icon
    ic.circle(8, 8, 4, C_SLATE_2, C_TERM_G2)
    ic.set_px(8, 6, C_TUNG_2)
    ic.set_px(8, 8, C_TERM_G2)
    ic.set_px(8, 10, C_WARN_R)
    ic.save_png(OUT_DIR / "icon_expedition.png")

    ic = box(C_TUNG_2)  # Inventory pack icon
    ic.rect(4, 5, 8, 8, C_OLIVE_1)
    ic.border(4, 5, 8, 8, C_OUTLINE)
    ic.hline(5, 7, 6, C_TUNG_2)
    ic.rect(6, 3, 4, 2, C_SLATE_4)
    ic.save_png(OUT_DIR / "icon_inventory.png")


def gen_phase2_fx() -> None:
    """4-frame 24x28 pixel-art fire & smoke sprite sheet (96x28) + 24x24 collect badge frame."""
    fw, fh = 24, 28
    fire = Canvas(fw * 4, fh)
    c_smoke0 = (42, 40, 42, 165)
    c_smoke1 = (64, 60, 62, 120)
    c_flame_out = (176, 56, 36, 255)
    c_flame_mid = (224, 118, 48, 255)
    c_flame_in = (248, 198, 96, 255)
    for f in range(4):
        ox = f * fw
        # Rising dark smoke puffs
        sy = 4 - (f % 2)
        sx = 10 + (1 if f in (1, 2) else -1)
        fire.circle(ox + sx, sy + 2, 4, c_smoke1)
        fire.circle(ox + 13 - (f % 2), sy + 6, 4, c_smoke0)
        # Outer red-orange flame tongues
        h_var = (f % 2) * 2
        fire.rect(ox + 6, 15 - h_var, 12, 11 + h_var, c_flame_out)
        fire.rect(ox + 8, 11 + (f % 3), 8, 6, c_flame_out)
        fire.rect(ox + 10 + (1 if f % 2 == 0 else -1), 8 + (f % 2), 4, 4, c_flame_out)
        # Mid amber core
        fire.rect(ox + 8, 16 - (f % 2), 8, 9 + (f % 2), c_flame_mid)
        fire.rect(ox + 10, 12 + (f % 2), 4, 5, c_flame_mid)
        # Hot bright tungsten core
        fire.rect(ox + 10, 19, 4, 6, c_flame_in)
        fire.set_px(ox + 11 + (f % 2), 17, c_flame_in)
        # Ember sparks
        fire.set_px(ox + 5 + f * 4, 7 + (f % 2) * 2, c_flame_in)
        fire.set_px(ox + 18 - f * 3, 10 - (f % 2) * 2, c_flame_mid)
    fire.save_png(OUT_DIR / "fx_fire_sheet.png")

    # 24x24 glowing pixel collect badge frame
    badge = Canvas(24, 24)
    badge.rect(2, 2, 20, 20, (18, 24, 30, 235))
    badge.border(1, 1, 22, 22, C_OUTLINE)
    badge.border(2, 2, 20, 20, C_TUNG_2)
    badge.border(3, 3, 18, 18, C_TUNG_0)
    badge.save_png(OUT_DIR / "ui_collect_badge.png")


def gen_light_textures() -> None:
    s = 128
    c = Canvas(s, s)
    half = s / 2.0
    for y in range(s):
        for x in range(s):
            d = math.hypot(x - half + 0.5, y - half + 0.5) / half
            if d < 1.0:
                val = (1.0 - d) ** 1.8
                c.set_px(x, y, (255, 255, 255, int(val * 255)))
    c.save_png(OUT_DIR / "light_radial.png")

    cw, ch = 128, 96
    cone = Canvas(cw, ch)
    for y in range(ch):
        ny = y / float(ch - 1)
        half_w = 10.0 + ny * 54.0
        for x in range(cw):
            dx = abs(x - cw / 2.0)
            if dx < half_w:
                edge = 1.0 - (dx / half_w)
                falloff = (1.0 - ny * 0.85) * (edge ** 1.4)
                cone.set_px(x, y, (255, 255, 255, int(max(0.0, min(1.0, falloff)) * 255)))
    cone.save_png(OUT_DIR / "light_cone.png")


def gen_hud_icons() -> None:
    def icon_base(border_col: tuple[int, int, int, int]) -> Canvas:
        ic = Canvas(16, 16)
        ic.rect(1, 1, 14, 14, C_SLATE_1)
        ic.border(0, 0, 16, 16, C_OUTLINE)
        ic.border(1, 1, 14, 14, border_col)
        return ic

    ic = icon_base(C_TUNG_1)
    pts = [(9, 3), (8, 4), (7, 5), (6, 6), (5, 7), (6, 7), (7, 7), (8, 7), (9, 7), (10, 7), (8, 8), (7, 9), (6, 10), (7, 11), (6, 12)]
    for px, py in pts:
        ic.set_px(px, py, C_TUNG_2)
        ic.set_px(px + 1, py, C_TUNG_1)
    ic.save_png(OUT_DIR / "icon_energy.png")

    ic = icon_base(C_WATER_2)
    ic.circle(8, 9, 3, C_WATER_2, C_OUTLINE)
    ic.rect(7, 4, 2, 3, C_WATER_2)
    ic.set_px(8, 3, C_WATER_3)
    ic.set_px(7, 8, C_WATER_3)
    ic.save_png(OUT_DIR / "icon_water.png")

    ic = icon_base(C_OLIVE_2)
    ic.vline(8, 6, 7, C_OLIVE_2)
    ic.rect(4, 5, 4, 3, C_OLIVE_2)
    ic.rect(9, 4, 4, 3, C_OLIVE_3)
    ic.hline(5, 12, 6, C_RUST_1)
    ic.save_png(OUT_DIR / "icon_food.png")

    ic = icon_base(C_TERM_A)
    ic.circle(8, 8, 4, C_RUST_2, C_OUTLINE)
    ic.circle(8, 8, 2, C_TUNG_2)
    for dx, dy in ((0, -5), (0, 5), (-5, 0), (5, 0)):
        ic.set_px(8 + dx, 8 + dy, C_TUNG_1)
    ic.save_png(OUT_DIR / "icon_caps.png")

    ic = icon_base(C_SLATE_4)
    ic.rect(6, 3, 4, 4, C_SKIN_1)
    ic.border(5, 2, 6, 6, C_OUTLINE)
    ic.rect(4, 8, 8, 5, C_OLIVE_1)
    ic.border(3, 8, 10, 5, C_OUTLINE)
    ic.save_png(OUT_DIR / "icon_dwellers.png")

    ic = icon_base(C_RUST_2)
    ic.rect(3, 4, 10, 8, C_RUST_1)
    ic.border(3, 4, 10, 8, C_OUTLINE)
    ic.hline(4, 7, 8, C_TUNG_1)
    ic.vline(8, 5, 6, C_OUTLINE)
    ic.save_png(OUT_DIR / "icon_storage.png")

    ic = icon_base(C_SLATE_4)
    ic.rect(4, 3, 8, 10, C_SLATE_2)
    ic.border(4, 3, 8, 10, C_OUTLINE)
    ic.set_px(8, 5, C_TUNG_2)
    ic.hline(7, 6, 3, C_TUNG_2)
    ic.set_px(8, 11, C_TUNG_2)
    ic.hline(7, 10, 3, C_TUNG_2)
    ic.save_png(OUT_DIR / "icon_elevator.png")

    ic = icon_base(C_TUNG_2)
    for i in range(8):
        ic.set_px(4 + i, 11 - i, C_SLATE_4)
        ic.set_px(5 + i, 11 - i, C_SLATE_5)
    ic.rect(9, 3, 4, 4, C_TUNG_2)
    ic.border(9, 3, 4, 4, C_OUTLINE)
    ic.save_png(OUT_DIR / "icon_build.png")

    # Retro Green Terminal UI Icons (16x16 transparent-bg crisp phosphor green/amber/red)
    c_pg = (82, 224, 120, 255)      # phosphor green
    c_pg2 = (166, 248, 186, 255)    # bright highlight
    c_red = (232, 82, 74, 255)

    # Happiness smiley icon
    ic = Canvas(16, 16)
    ic.circle(8, 8, 6, C_SLATE_1, c_pg)
    ic.set_px(6, 6, c_pg2)
    ic.set_px(10, 6, c_pg2)
    ic.hline(6, 10, 5, c_pg2)
    ic.set_px(5, 9, c_pg)
    ic.set_px(11, 9, c_pg)
    ic.save_png(OUT_DIR / "icon_happiness.png")

    # Hammer icon (Build Menu)
    ic = Canvas(16, 16)
    for i in range(8):
        ic.set_px(3 + i, 12 - i, c_pg)
        ic.set_px(4 + i, 12 - i, c_pg2)
    ic.rect(8, 2, 6, 4, c_pg2)
    ic.border(8, 2, 6, 4, C_OUTLINE)
    ic.rect(7, 3, 2, 2, c_pg)
    ic.save_png(OUT_DIR / "icon_hammer.png")

    # Terminal / Monitor icon (Vault Menu)
    ic = Canvas(16, 16)
    ic.rect(2, 2, 12, 9, C_SLATE_1)
    ic.border(2, 2, 12, 9, c_pg)
    ic.hline(4, 5, 5, c_pg2)
    ic.hline(4, 7, 8, c_pg)
    ic.rect(6, 11, 4, 2, c_pg)
    ic.hline(4, 13, 8, c_pg2)
    ic.save_png(OUT_DIR / "icon_terminal.png")

    # Rush flame/speed icon
    ic = Canvas(16, 16)
    ic.rect(6, 8, 5, 6, C_TUNG_1)
    ic.rect(7, 5, 3, 5, C_TUNG_2)
    ic.set_px(8, 3, C_TUNG_3)
    ic.set_px(5, 10, C_WARN_R)
    ic.set_px(11, 10, C_WARN_R)
    ic.rect(7, 10, 3, 3, C_TUNG_3)
    ic.save_png(OUT_DIR / "icon_rush.png")

    # Upgrade green up-arrow icon
    ic = Canvas(16, 16)
    for row in range(6):
        ic.hline(8 - row, 3 + row, row * 2 + 1, c_pg2 if row < 3 else c_pg)
    ic.rect(6, 9, 5, 5, c_pg)
    ic.save_png(OUT_DIR / "icon_upgrade.png")

    # Trash / Demolish red icon
    ic = Canvas(16, 16)
    ic.hline(4, 4, 8, c_red)
    ic.rect(6, 2, 4, 2, c_red)
    ic.rect(4, 5, 8, 9, (68, 24, 22, 255))
    ic.border(4, 5, 8, 9, c_red)
    ic.vline(6, 7, 5, c_red)
    ic.vline(9, 7, 5, c_red)
    ic.save_png(OUT_DIR / "icon_trash.png")

    # Close X icon
    ic = Canvas(16, 16)
    for i in range(8):
        ic.set_px(4 + i, 4 + i, c_pg2)
        ic.set_px(11 - i, 4 + i, c_pg2)
    ic.save_png(OUT_DIR / "icon_close.png")

    app = Canvas(64, 64, C_SLATE_1)
    app.border(0, 0, 64, 64, C_OUTLINE)
    app.border(2, 2, 60, 60, C_RUST_2)
    app.border(4, 4, 56, 56, C_OUTLINE)
    for dx, dy in ((0, -20), (0, 20), (-20, 0), (20, 0), (-14, -14), (14, -14), (-14, 14), (14, 14)):
        app.rect(32 + dx - 4, 32 + dy - 4, 8, 8, C_SLATE_3)
        app.border(32 + dx - 4, 32 + dy - 4, 8, 8, C_OUTLINE)
    app.circle(32, 32, 18, C_SLATE_3, C_OUTLINE)
    app.circle(32, 32, 13, C_SLATE_2, C_OUTLINE)
    app.circle(32, 32, 8, C_RUST_1, C_OUTLINE)
    app.circle(32, 32, 4, C_TUNG_2, C_OUTLINE)
    app.save_png(OUT_DIR / "icon_app.png")


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    # Remove retired disconnected bunker_hill and old single rock tiles
    for obsolete in ("bunker_hill.png", "rock_strata.png", "rock_deep.png"):
        p = OUT_DIR / obsolete
        if p.exists():
            p.unlink()

    gen_sky_wasteland()
    gen_sun_wasteland()
    gen_surface_ground()
    gen_wasteland_road()
    gen_vault_portal_cliff()
    for i in range(4):
        gen_rock_tile_variant(f"rock_tile_{i}.png", seed=i + 1, base_dark=False)
        gen_rock_tile_variant(f"rock_deep_{i}.png", seed=i + 10, base_dark=True)
    gen_vault_entrance()
    gen_elevator()
    gen_room_power()
    gen_room_water()
    gen_room_hydroponics()
    gen_room_living()
    gen_room_storage()
    gen_room_medbay()
    gen_room_science()
    gen_upgrade_overlays()
    gen_raider_sheet()
    gen_dweller_sheets()
    gen_phase2_fx()
    gen_phase3_item_icons()
    gen_light_textures()
    gen_hud_icons()

    files = sorted(OUT_DIR.glob("*.png"))
    print(f"[OK] Generated {len(files)} pixel-art PNG assets in {OUT_DIR.relative_to(ROOT)}")
    for f in files:
        print(f"  - {f.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
