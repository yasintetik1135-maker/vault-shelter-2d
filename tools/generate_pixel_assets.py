#!/usr/bin/env python3
"""Deterministic dark atmospheric pixel-art PNG generator for Vault Shelter 2D.

Pure Python (zlib + struct) — zero external dependencies.
Generates crisp, shaded, Bayer-dithered pixel-art sprites and animation sheets
in a serious, low-saturation "Sheltered / This War of Mine" underground palette.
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

# Skin & fabric tones for dwellers
C_SKIN_0 = (156, 114, 88, 255)
C_SKIN_1 = (196, 152, 122, 255)
C_SKIN_2 = (218, 178, 148, 255)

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


def lerp_col(a: tuple[int, int, int, int], b: tuple[int, int, int, int], t: float) -> tuple[int, int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(a[0] + (b[0] - a[0]) * t),
        int(a[1] + (b[1] - a[1]) * t),
        int(a[2] + (b[2] - a[2]) * t),
        int(a[3] + (b[3] - a[3]) * t),
    )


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

    def get_px(self, x: int, y: int) -> tuple[int, int, int, int]:
        if x < 0 or y < 0 or x >= self.w or y >= self.h:
            return C_TRANS
        idx = (y * self.w + x) * 4
        return (self.buf[idx], self.buf[idx + 1], self.buf[idx + 2], self.buf[idx + 3])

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
    """Draws consistent 2.5D cutaway room interior shell with dark girders, recessed wall, pipes, and grated floor."""
    # Recessed back wall with subtle vertical dithering
    c.rect(ox, 0, w, h, C_SLATE_1)
    c.rect_dither(ox + 2, 7, w - 4, 14, C_SLATE_0, C_SLATE_1, vertical=True)
    c.rect_dither(ox + 2, 21, w - 4, 24, C_SLATE_1, C_SLATE_2, vertical=True)

    # Armored wall concrete/steel panel seams & subtle rivets
    for sx in range(ox + 16, ox + w - 8, 20):
        c.vline(sx, 7, h - 16, C_SLATE_0)
        c.vline(sx + 1, 7, h - 16, (44, 52, 64, 255))
        c.set_px(sx + 2, 11, C_SLATE_3)
        c.set_px(sx + 2, 40, C_SLATE_3)
    c.hline(ox + 2, 28, w - 4, C_SLATE_0)

    # Faint background horizontal utility conduit pipes
    c.hline(ox + 2, 11, w - 4, C_RUST_0)
    c.hline(ox + 2, 12, w - 4, C_RUST_1)
    c.hline(ox + 2, 13, w - 4, C_OUTLINE)
    c.hline(ox + 2, 16, w - 4, C_SLATE_0)
    c.hline(ox + 2, 17, w - 4, C_SLATE_3)
    for cx in range(ox + 10, ox + w - 6, 22):
        c.rect(cx, 10, 2, 9, C_SLATE_2)
        c.set_px(cx, 11, C_SLATE_4)

    # 2.5D side-wall depth shadows
    if has_left_wall:
        c.rect(ox, 0, 4, h, C_SLATE_2)
        c.vline(ox, 0, h, C_OUTLINE)
        c.vline(ox + 3, 0, h, C_OUTLINE)
        c.rect(ox + 4, 7, 3, h - 16, (10, 12, 16, 130))
        c.rect(ox + 7, 7, 2, h - 16, (10, 12, 16, 65))
    if has_right_wall:
        c.rect(ox + w - 4, 0, 4, h, C_SLATE_2)
        c.vline(ox + w - 4, 0, h, C_OUTLINE)
        c.vline(ox + w - 1, 0, h, C_OUTLINE)
        c.rect(ox + w - 7, 7, 3, h - 16, (10, 12, 16, 130))
        c.rect(ox + w - 9, 7, 2, h - 16, (10, 12, 16, 65))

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
        alpha = max(0, int(36 * (1.0 - dy / 22.0)))
        if alpha > 0:
            c.hline(lx - spread, 10 + dy, spread * 2, (lamp_col[0], lamp_col[1], lamp_col[2], alpha))

    # Metal grating walkway floor (2.5D perspective strip)
    c.rect(ox, h - 10, w, 10, C_SLATE_1)
    c.hline(ox, h - 10, w, C_OUTLINE)
    c.hline(ox, h - 9, w, C_SLATE_4)
    c.hline(ox, h - 8, w, C_SLATE_2)
    # Grating teeth
    for gx in range(ox + 4, ox + w - 4, 4):
        c.set_px(gx, h - 7, C_SLATE_0)
        c.set_px(gx + 1, h - 7, C_SLATE_3)
    # Subtle rusted hazard trim under walkway
    c.rect(ox + 4, h - 5, w - 8, 2, C_RUST_0)
    for hx in range(ox + 6, ox + w - 8, 8):
        c.rect(hx, h - 5, 4, 2, C_RUST_1)
    c.hline(ox, h - 2, w, C_SLATE_0)
    c.hline(ox, h - 1, w, C_OUTLINE)


def gen_sky_wasteland() -> None:
    w, h = 320, 120
    c = Canvas(w, h)
    # Foggy ashy radioactive sky gradient with Bayer dithering
    stops = [C_SKY_0, C_SKY_1, C_SKY_2, C_SKY_3, C_SKY_4]
    for y in range(h):
        pos = (y / (h - 1)) * (len(stops) - 1)
        idx = min(len(stops) - 2, int(pos))
        frac = pos - idx
        for x in range(w):
            thresh = (BAYER_4[y & 3][x & 3] + 0.5) / 16.0
            col = stops[idx + 1] if frac > thresh else stops[idx]
            c.set_px(x, y, col)

    # Dim occluded radioactive sun behind ash haze
    sx, sy = 236, 54
    for y in range(sy - 26, sy + 27):
        for x in range(sx - 26, sx + 27):
            d = math.hypot(x - sx, y - sy)
            if d < 11:
                c.set_px(x, y, (198, 174, 128, 255))
            elif d < 24:
                t = 1.0 - (d - 11) / 13.0
                if t > (BAYER_4[y & 3][x & 3] + 0.5) / 16.0:
                    c.set_px(x, y, (158, 138, 102, 110))

    # Drifting ash cloud bands
    for band_y, thick in ((26, 7), (46, 5), (68, 6)):
        for x in range(w):
            wave = int(math.sin(x * 0.04 + band_y) * 3)
            for dy in range(thick):
                if (x + dy) % 2 == 0:
                    c.set_px(x, band_y + wave + dy, (58, 56, 48, 70))

    # Distant ruined city / dead ridge silhouettes (tileable horizontally!)
    for x in range(w):
        ridge_far = 84 + int(math.sin(x * 2 * math.pi / w * 3) * 6 + math.cos(x * 2 * math.pi / w * 7) * 3)
        c.vline(x, ridge_far, h - ridge_far, (48, 44, 38, 255))
    # Broken towers & jagged ruins
    ruins = [(42, 66, 8), (52, 74, 6), (118, 62, 5), (125, 70, 9), (192, 64, 7), (268, 68, 10)]
    for rx, ry, rw in ruins:
        c.rect(rx, ry, rw, h - ry, (38, 35, 31, 255))
        c.rect(rx + 1, ry + 3, 2, 2, C_SKY_3)
        c.rect(rx + rw - 3, ry + 7, 2, 2, C_SKY_3)

    # Near jagged dark ridge
    for x in range(w):
        ridge_near = 98 + int(math.sin(x * 2 * math.pi / w * 4 + 1.2) * 5 + math.sin(x * 2 * math.pi / w * 11) * 2)
        c.vline(x, ridge_near, h - ridge_near, (28, 24, 21, 255))
        c.set_px(x, ridge_near, C_OUTLINE)

    c.save_png(OUT_DIR / "sky_wasteland.png")


def gen_surface_ground() -> None:
    w, h = 320, 48
    c = Canvas(w, h)
    # Cracked dark irradiated topsoil strip (tileable horizontally)
    for x in range(w):
        top_y = 14 + int(math.sin(x * 2 * math.pi / w * 5) * 2 + math.cos(x * 2 * math.pi / w * 13))
        for y in range(top_y, h):
            depth = (y - top_y) / max(1, h - top_y)
            n = hash2d(x // 2, y // 2, 7)
            if y == top_y:
                col = C_OUTLINE
            elif y == top_y + 1:
                col = C_ROCK_4 if n > 0.4 else C_ROCK_3
            elif depth < 0.35:
                col = C_ROCK_3 if n > 0.55 else C_ROCK_2
            elif depth < 0.72:
                col = C_ROCK_2 if n > 0.45 else C_ROCK_1
            else:
                col = C_ROCK_1 if n > 0.35 else C_ROCK_0
            c.set_px(x, y, col)

    # Dead twisted scrub & surface rocks
    for bx in (38, 134, 244, 294):
        c.rect(bx, 11, 6, 4, C_ROCK_3)
        c.border(bx, 11, 6, 4, C_OUTLINE)
    for tx in (76, 188, 272):
        c.vline(tx, 6, 9, C_OUTLINE)
        c.set_px(tx - 1, 9, C_OUTLINE)
        c.set_px(tx - 2, 8, C_OUTLINE)
        c.set_px(tx + 1, 10, C_OUTLINE)
        c.set_px(tx + 2, 9, C_OUTLINE)

    c.save_png(OUT_DIR / "surface_ground.png")


def gen_bunker_hill() -> None:
    """Weathered concrete bunker mound sitting on surface above Vault Entrance."""
    w, h = 160, 44
    c = Canvas(w, h)
    # Concrete sloped bunker cap
    for y in range(12, 42):
        inset = max(0, (32 - y) * 2) if y < 32 else 0
        c.hline(12 + inset, y, w - 24 - inset * 2, C_SLATE_2 if y < 22 else C_SLATE_1)
        c.set_px(12 + inset, y, C_OUTLINE)
        c.set_px(w - 13 - inset, y, C_OUTLINE)
    c.hline(52, 12, 56, C_OUTLINE)
    c.hline(52, 13, 56, C_SLATE_4)
    # Concrete seam lines & weathered rust streaks
    for sx in (58, 80, 102):
        c.vline(sx, 14, 26, C_SLATE_0)
        c.set_px(sx + 1, 16, C_RUST_0)
        c.set_px(sx + 1, 17, C_RUST_0)
    # Recessed blast vent & exhaust stack
    c.rect(108, 4, 10, 12, C_RUST_1)
    c.border(108, 4, 10, 12, C_OUTLINE)
    c.rect(106, 2, 14, 3, C_SLATE_3)
    c.border(106, 2, 14, 3, C_OUTLINE)
    # Dim rusted radio antenna
    c.vline(66, 2, 11, C_SLATE_4)
    c.set_px(66, 1, C_WARN_R)
    # Armored concrete lintel
    c.rect(42, 24, 76, 14, C_SLATE_0)
    c.border(42, 24, 76, 14, C_OUTLINE)
    c.hline(43, 25, 74, C_SLATE_3)
    c.save_png(OUT_DIR / "bunker_hill.png")


def gen_rock_strata(filename: str, base_dark: bool = False) -> None:
    """Seamless 128x128 layered dark pixel rock/earth tile with embedded stones and dithering."""
    w, h = 128, 128
    c = Canvas(w, h)
    pal = (
        [(14, 11, 11, 255), (20, 16, 16, 255), (29, 23, 21, 255), (39, 31, 28, 255)]
        if base_dark
        else [C_ROCK_0, C_ROCK_1, C_ROCK_2, C_ROCK_3]
    )

    for y in range(h):
        band_wave = math.sin(y * 2 * math.pi / h * 3) * 0.4 + 0.5
        for x in range(w):
            wobble = math.sin(x * 2 * math.pi / w * 2 + y * 0.08) * 0.25
            grain = hash2d(x // 2, y // 2, 19 if base_dark else 11) * 0.45
            val = max(0.0, min(0.99, band_wave * 0.55 + wobble + grain))
            idx = int(val * (len(pal) - 1))
            thresh = (BAYER_4[y & 3][x & 3] + 0.5) / 16.0
            col = pal[min(len(pal) - 1, idx + 1)] if (val * (len(pal) - 1) - idx) > thresh else pal[idx]
            c.set_px(x, y, col)

    # Embedded faceted rock chunks with subtle bevel highlights
    rocks = [(16, 18, 14, 9), (74, 24, 18, 11), (42, 62, 16, 10), (102, 76, 14, 9), (22, 102, 17, 10), (82, 106, 15, 9)]
    for rx, ry, rw, rh in rocks:
        c.rect(rx, ry, rw, rh, pal[2])
        c.hline(rx + 1, ry + 1, rw - 2, pal[3])
        c.hline(rx + 1, ry + rh - 2, rw - 2, pal[0])
        c.border(rx, ry, rw, rh, C_OUTLINE)
        # Round corners slightly
        c.set_px(rx, ry, pal[1])
        c.set_px(rx + rw - 1, ry, pal[1])
        c.set_px(rx, ry + rh - 1, pal[1])
        c.set_px(rx + rw - 1, ry + rh - 1, pal[1])

    # Subtle geological crack pixels
    for cx, cy in ((56, 36), (12, 72), (96, 44), (62, 92)):
        for step in range(9):
            c.set_px((cx + step) % w, (cy + (step // 3)) % h, C_OUTLINE)

    c.save_png(OUT_DIR / filename)


def gen_vault_entrance() -> None:
    """2-wide (160x56) dark armored Vault Entrance with circular gear blast door & security console."""
    w, h = 160, 56
    c = Canvas(w, h)
    draw_room_shell(c, 0, w, h, lamp_col=C_TUNG_2, has_left_wall=True, has_right_wall=False)

    # Left armored blast-door recess
    c.rect(8, 9, 44, 38, C_SLATE_0)
    c.border(8, 9, 44, 38, C_OUTLINE)
    # Rusted hazard corners
    c.rect(9, 10, 6, 4, C_RUST_2)
    c.rect(45, 10, 6, 4, C_RUST_2)

    # Circular heavy steel gear blast door
    cx, cy = 30, 28
    # Gear teeth
    for dx, dy in ((0, -15), (0, 15), (-15, 0), (15, 0), (-11, -11), (11, -11), (-11, 11), (11, 11)):
        c.rect(cx + dx - 3, cy + dy - 3, 6, 6, C_SLATE_3)
        c.border(cx + dx - 3, cy + dy - 3, 6, 6, C_OUTLINE)
    c.circle(cx, cy, 13, C_SLATE_3, C_OUTLINE)
    c.circle(cx, cy, 10, C_SLATE_2, C_OUTLINE)
    c.circle(cx, cy, 6, C_RUST_1, C_OUTLINE)
    c.circle(cx, cy, 3, C_SLATE_4, C_OUTLINE)
    # Highlight pixels on upper-left rim
    c.set_px(cx - 7, cy - 8, C_SLATE_5)
    c.set_px(cx - 6, cy - 9, C_SLATE_5)
    c.set_px(cx - 4, cy - 10, C_SLATE_5)

    # Blast bulkhead divider arch
    c.rect(58, 7, 5, 39, C_SLATE_2)
    c.border(58, 7, 5, 39, C_OUTLINE)
    c.vline(60, 10, 34, C_SLATE_4)

    # Security locker & rusted weapon rack
    c.rect(72, 22, 16, 24, C_OLIVE_0)
    c.border(72, 22, 16, 24, C_OUTLINE)
    c.vline(80, 23, 22, C_OUTLINE)
    c.hline(74, 26, 4, C_SLATE_4)
    c.hline(82, 26, 4, C_SLATE_4)
    c.set_px(78, 34, C_TUNG_1)
    c.set_px(82, 34, C_TUNG_1)

    # Security terminal console on right
    c.rect(118, 24, 26, 22, C_SLATE_2)
    c.border(118, 24, 26, 22, C_OUTLINE)
    c.rect(121, 27, 20, 9, C_SLATE_0)
    c.rect(122, 28, 18, 7, (32, 64, 42, 255))
    # Scanline waveform
    c.hline(123, 31, 16, C_TERM_G)
    c.set_px(129, 29, C_TERM_G2)
    c.set_px(130, 30, C_TERM_G2)
    c.set_px(134, 33, C_TERM_G2)
    # Console LEDs
    c.set_px(122, 39, C_TERM_G)
    c.set_px(126, 39, C_TERM_A)
    c.set_px(130, 39, C_WARN_R)
    c.rect(134, 38, 8, 3, C_SLATE_3)

    c.save_png(OUT_DIR / "room_vault_entrance.png")


def gen_elevator() -> None:
    """40x56 vertical elevator shaft + 32x42 animated industrial elevator car."""
    w, h = 40, 56
    c = Canvas(w, h)
    # Deep dark shaft cavity
    c.rect(0, 0, w, h, C_SLATE_0)
    c.rect_dither(6, 0, w - 12, h, C_VOID, C_SLATE_0, vertical=False)

    # Corrugated back ribs
    for ry in range(4, h, 6):
        c.hline(6, ry, w - 12, (22, 26, 34, 255))
    # Diagonal cross-bracing
    for i in range(0, 26):
        c.set_px(7 + i, 4 + i * 2, C_SLATE_1)
        c.set_px(32 - i, 4 + i * 2, C_SLATE_1)

    # Twin steel guide rails & taut cables
    c.vline(9, 0, h, C_SLATE_3)
    c.vline(10, 0, h, C_OUTLINE)
    c.vline(29, 0, h, C_SLATE_3)
    c.vline(30, 0, h, C_OUTLINE)
    for y in range(0, h, 2):
        c.set_px(19, y, C_SLATE_4)
        c.set_px(21, (y + 1) % h, C_SLATE_4)

    # Landing threshold bar
    c.rect(5, h - 10, w - 10, 5, C_SLATE_2)
    c.hline(5, h - 10, w - 10, C_OUTLINE)
    c.hline(5, h - 9, w - 10, C_RUST_2)
    c.hline(5, h - 5, w - 10, C_OUTLINE)

    # Side heavy riveted I-beam columns
    for sx in (0, w - 5):
        c.rect(sx, 0, 5, h, C_SLATE_2)
        c.vline(sx, 0, h, C_OUTLINE)
        c.vline(sx + 4, 0, h, C_OUTLINE)
        c.vline(sx + 1, 0, h, C_SLATE_3)
        for ry in range(6, h, 12):
            c.set_px(sx + 2, ry, C_SLATE_4)

    c.save_png(OUT_DIR / "room_elevator_shaft.png")

    # Elevator Car (32x42)
    cw, ch = 32, 42
    car = Canvas(cw, ch)
    # Top pulley clamp & amber beacon
    car.rect(11, 0, 10, 4, C_SLATE_3)
    car.border(11, 0, 10, 4, C_OUTLINE)
    car.rect(14, 3, 4, 3, C_TUNG_2)
    car.border(14, 3, 4, 3, C_OUTLINE)
    # Cab steel frame
    car.rect(2, 6, 28, 32, C_SLATE_2)
    car.border(2, 6, 28, 32, C_OUTLINE)
    # Cab interior with warm overhead glow
    car.rect(5, 9, 22, 26, C_SLATE_0)
    car.rect_dither(5, 9, 22, 10, (68, 54, 36, 255), C_SLATE_0, vertical=True)
    car.rect(11, 9, 10, 2, C_TUNG_2)
    # Safety cage bars
    for gx in (9, 14, 19, 24):
        car.vline(gx, 11, 24, (74, 84, 96, 150))
    car.hline(5, 22, 22, (74, 84, 96, 160))
    # Reinforced rusted bumper base
    car.rect(1, 37, 30, 5, C_RUST_1)
    car.border(1, 37, 30, 5, C_OUTLINE)
    for bx in range(4, 28, 6):
        car.rect(bx, 38, 3, 3, C_SLATE_0)
    car.save_png(OUT_DIR / "elevator_car.png")


def gen_room_power() -> None:
    """4-frame 80x56 animated sprite sheet (320x56) for Power Generator."""
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_TUNG_2, has_left_wall=False, has_right_wall=False)
        # Heavy turbine generator housing
        vib = 1 if f in (1, 3) else 0
        c.rect(ox + 12, 23 + vib, 32, 23 - vib, C_RUST_1)
        c.rect_dither(ox + 13, 24 + vib, 30, 8, C_RUST_2, C_RUST_1, vertical=True)
        c.border(ox + 12, 23 + vib, 32, 23 - vib, C_OUTLINE)
        # Cooling fins
        for fx in range(ox + 15, ox + 31, 3):
            c.vline(fx, 26 + vib, 16 - vib, C_RUST_0)
        # Spinning flywheel on right side of generator
        cx, cy = ox + 36, 35 + vib
        c.circle(cx, cy, 7, C_SLATE_2, C_OUTLINE)
        c.circle(cx, cy, 4, C_SLATE_1, C_OUTLINE)
        # Rotating spoke
        spokes = [((0, -5), (0, 5)), ((4, -4), (-4, 4)), ((5, 0), (-5, 0)), ((4, 4), (-4, -4))]
        (dx1, dy1), (dx2, dy2) = spokes[f]
        c.set_px(cx + dx1, cy + dy1, C_SLATE_5)
        c.set_px(cx + dx2, cy + dy2, C_SLATE_5)
        c.set_px(cx + dx1 // 2, cy + dy1 // 2, C_TUNG_2)
        c.set_px(cx, cy, C_TUNG_1)

        # Exhaust chimney pipe up to ceiling
        c.rect(ox + 18, 7, 6, 16 + vib, C_SLATE_2)
        c.border(ox + 18, 7, 6, 16 + vib, C_OUTLINE)
        c.vline(ox + 20, 8, 14, C_SLATE_4)

        # Control breaker cabinet with blinking amber/green LEDs
        c.rect(ox + 52, 20, 18, 26, C_SLATE_2)
        c.border(ox + 52, 20, 18, 26, C_OUTLINE)
        c.rect(ox + 55, 23, 12, 8, C_SLATE_0)
        # Animated oscilloscope power bar
        bar_h = 3 + (f % 3)
        c.rect(ox + 57, 30 - bar_h, 3, bar_h, C_TERM_A)
        c.rect(ox + 62, 28 - (f % 2), 3, 2 + (f % 2), C_TERM_G)
        # Blinking LEDs
        c.set_px(ox + 56, 35, C_TERM_G2 if f % 2 == 0 else C_OLIVE_0)
        c.set_px(ox + 60, 35, C_TUNG_2 if f in (1, 2) else C_TUNG_0)
        c.set_px(ox + 64, 35, C_WARN_R if f == 3 else C_RUST_0)
        c.rect(ox + 55, 39, 12, 4, C_SLATE_1)
    c.save_png(OUT_DIR / "room_power_sheet.png")


def gen_room_water() -> None:
    """4-frame 80x56 animated sprite sheet (320x56) for Water Treatment."""
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_WATER_3, has_left_wall=False, has_right_wall=False)
        # Twin vertical filtration tanks
        for tx in (ox + 12, ox + 36):
            c.rect(tx, 16, 18, 30, C_SLATE_2)
            c.border(tx, 16, 18, 30, C_OUTLINE)
            # Glass water window
            c.rect(tx + 3, 20, 12, 21, C_WATER_0)
            c.rect(tx + 3, 24, 12, 17, C_WATER_1)
            # Water surface ripple
            wave_y = 24 + (1 if (f + (tx % 2)) % 2 == 0 else 0)
            c.hline(tx + 3, wave_y, 12, C_WATER_2)
            c.border(tx + 3, 20, 12, 21, C_OUTLINE)
            # Rising bubbles
            b1_y = 38 - ((f * 4 + (tx % 5)) % 13)
            b2_y = 35 - (((f + 2) * 4 + (tx % 3)) % 12)
            c.set_px(tx + 6, b1_y, C_WATER_3)
            c.set_px(tx + 11, b2_y, C_WATER_3)
            c.set_px(tx + 8, max(25, b1_y - 3), C_WATER_2)
            # Top pipe feed
            c.rect(tx + 7, 7, 4, 9, C_SLATE_3)
            c.border(tx + 7, 7, 4, 9, C_OUTLINE)

        # Pump manifold & animated pressure gauge on right
        c.rect(ox + 58, 25, 13, 21, C_RUST_1)
        c.border(ox + 58, 25, 13, 21, C_OUTLINE)
        # Pressure gauge dial
        gx, gy = ox + 64, 32
        c.circle(gx, gy, 4, C_SLATE_0, C_OUTLINE)
        c.circle(gx, gy, 3, C_SLATE_5)
        needle = [(-2, -1), (0, -2), (2, -1), (1, 1)][f]
        c.set_px(gx, gy, C_OUTLINE)
        c.set_px(gx + needle[0], gy + needle[1], C_WARN_R)
        # Valve wheel
        c.rect(ox + 61, 39, 6, 4, C_WARN_R)
        c.border(ox + 61, 39, 6, 4, C_OUTLINE)
    c.save_png(OUT_DIR / "room_water_sheet.png")


def gen_room_hydroponics() -> None:
    """4-frame 80x56 animated sprite sheet (320x56) for Hydroponics / Food."""
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        lamp = C_GROW_2 if f in (0, 2) else C_GROW_1
        draw_room_shell(c, ox, fw, fh, lamp_col=lamp, has_left_wall=False, has_right_wall=False)
        # Twin hydroponic planter racks with violet-warm grow lights
        for rx in (ox + 10, ox + 44):
            # Rack frame
            c.rect(rx, 18, 26, 28, C_SLATE_1)
            c.border(rx, 18, 26, 28, C_OUTLINE)
            # Grow light bar under top hood
            c.rect(rx + 2, 19, 22, 2, lamp)
            # Soft violet tint on plants
            c.rect(rx + 2, 21, 22, 10, (lamp[0], lamp[1], lamp[2], 32))
            # Two shelf trays
            for ty in (31, 41):
                c.rect(rx + 2, ty, 22, 4, C_SLATE_3)
                c.border(rx + 2, ty, 22, 4, C_OUTLINE)
                # Plants swaying slightly
                sway = 1 if (f == 1 and ty == 31) or (f == 3 and ty == 41) else 0
                for px in range(rx + 5, rx + 21, 5):
                    c.vline(px, ty - 5, 5, C_OLIVE_1)
                    c.set_px(px - 1 + sway, ty - 5, C_OLIVE_2)
                    c.set_px(px + 1 + sway, ty - 6, C_OLIVE_3)
                    c.set_px(px + sway, ty - 7, C_OLIVE_2)
        # Nutrient drip bottle in center
        c.rect(ox + 38, 26, 4, 18, C_WATER_1)
        c.border(ox + 38, 26, 4, 18, C_OUTLINE)
        c.set_px(ox + 39, 28 + f * 3, C_TERM_G2)
    c.save_png(OUT_DIR / "room_hydroponics_sheet.png")


def gen_room_living() -> None:
    """4-frame 80x56 animated sprite sheet (320x56) for Living Quarters."""
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_TUNG_2, has_left_wall=False, has_right_wall=False)
        # Steel double bunk bed on left
        bx = ox + 10
        c.vline(bx, 18, 28, C_SLATE_3)
        c.vline(bx + 28, 18, 28, C_SLATE_3)
        c.vline(bx - 1, 18, 28, C_OUTLINE)
        c.vline(bx + 29, 18, 28, C_OUTLINE)
        # Top & bottom mattresses + muted olive blankets
        for by in (24, 38):
            c.rect(bx + 1, by, 27, 4, C_SLATE_2)
            c.rect(bx + 2, by - 2, 18, 3, C_OLIVE_1)
            c.rect(bx + 20, by - 2, 6, 3, C_SLATE_4)  # pillow
            c.border(bx + 1, by - 2, 27, 6, C_OUTLINE)
        # Ladder
        c.vline(bx + 23, 24, 21, C_RUST_1)
        c.vline(bx + 27, 24, 21, C_RUST_1)
        for ly in (28, 33, 38):
            c.hline(bx + 23, ly, 4, C_RUST_2)

        # Small metal nightstand & flickering warm desk lamp
        c.rect(ox + 46, 34, 14, 12, C_RUST_0)
        c.border(ox + 46, 34, 14, 12, C_OUTLINE)
        c.hline(ox + 48, 38, 10, C_SLATE_3)
        # Desk lamp
        c.vline(ox + 53, 28, 6, C_SLATE_4)
        c.rect(ox + 50, 26, 7, 3, C_TUNG_1)
        glow_a = 90 if f in (0, 2) else (120 if f == 1 else 70)
        c.circle(ox + 53, 29, 6, (242, 182, 109, glow_a))
        c.set_px(ox + 53, 28, C_TUNG_3)

        # Personal footlocker on right
        c.rect(ox + 63, 36, 11, 10, C_OLIVE_0)
        c.border(ox + 63, 36, 11, 10, C_OUTLINE)
        c.hline(ox + 64, 39, 9, C_OUTLINE)
        c.set_px(ox + 68, 39, C_TUNG_1)
    c.save_png(OUT_DIR / "room_living_sheet.png")


def gen_room_storage() -> None:
    """4-frame 80x56 animated sprite sheet (320x56) for Storage Room."""
    fw, fh = 80, 56
    c = Canvas(fw * 4, fh)
    for f in range(4):
        ox = f * fw
        draw_room_shell(c, ox, fw, fh, lamp_col=C_TUNG_1, has_left_wall=False, has_right_wall=False)
        # Heavy steel industrial shelf racks
        for sx in (ox + 9, ox + 43):
            c.vline(sx, 16, 30, C_SLATE_3)
            c.vline(sx + 27, 16, 30, C_SLATE_3)
            for sy in (24, 34, 44):
                c.rect(sx, sy, 28, 2, C_SLATE_4)
                c.hline(sx, sy + 2, 28, C_OUTLINE)
            # Crates & ammo boxes on shelves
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
        # Inventory status terminal beacon in center
        c.rect(ox + 38, 28, 4, 8, C_SLATE_2)
        c.border(ox + 38, 28, 4, 8, C_OUTLINE)
        c.set_px(ox + 39, 30, C_TERM_G if f % 2 == 0 else C_TERM_A)
        c.set_px(ox + 40, 33, C_TUNG_2 if f == 1 else C_SLATE_0)
    c.save_png(OUT_DIR / "room_storage_sheet.png")


def gen_upgrade_overlays() -> None:
    """Level 2 and Level 3 visual detail overlays (80x56) drawn on top of upgraded rooms."""
    # Level 2: Reinforced corner brackets, extra copper conduit & status panel
    lv2 = Canvas(80, 56)
    # Reinforced corner plates
    lv2.rect(2, 7, 6, 4, C_RUST_2)
    lv2.border(2, 7, 6, 4, C_OUTLINE)
    lv2.rect(72, 7, 6, 4, C_RUST_2)
    lv2.border(72, 7, 6, 4, C_OUTLINE)
    # Extra overhead copper cable & wall gauge
    lv2.hline(8, 9, 64, C_TUNG_1)
    lv2.rect(3, 18, 5, 8, C_SLATE_3)
    lv2.border(3, 18, 5, 8, C_OUTLINE)
    lv2.set_px(5, 20, C_TERM_G2)
    lv2.set_px(5, 23, C_TERM_A)
    lv2.save_png(OUT_DIR / "overlay_upgrade_lv2.png")

    # Level 3: Heavy steel armor trim, dual tungsten sconce lamps, hazard floor chevrons
    lv3 = Canvas(80, 56)
    lv3.rect(2, 7, 8, 5, C_TUNG_1)
    lv3.border(2, 7, 8, 5, C_OUTLINE)
    lv3.rect(70, 7, 8, 5, C_TUNG_1)
    lv3.border(70, 7, 8, 5, C_OUTLINE)
    # Side tungsten work sconces
    for sx in (5, 73):
        lv3.rect(sx, 14, 3, 5, C_SLATE_4)
        lv3.set_px(sx + 1, 16, C_TUNG_3)
    # Heavy reinforced floor edge
    for x in range(8, 72, 8):
        lv3.rect(x, 48, 4, 2, C_TUNG_1)
    lv3.save_png(OUT_DIR / "overlay_upgrade_lv3.png")


def gen_dweller_sheets() -> None:
    """3 serious pixel survivor variants (16x28 per frame, 6 frames = 96x28: 2 idle + 4 walk)."""
    variants = [
        # (filename, hair_col, suit_main, suit_dark, trim_col)
        ("dweller_sheet_0.png", (52, 38, 28, 255), C_OLIVE_1, C_OLIVE_0, C_TUNG_1),
        ("dweller_sheet_1.png", (32, 30, 34, 255), C_SLATE_3, C_SLATE_2, C_RUST_2),
        ("dweller_sheet_2.png", (98, 62, 38, 255), C_RUST_1, C_RUST_0, C_SLATE_4),
    ]
    fw, fh = 16, 28
    for fname, hair, suit, suit_d, trim in variants:
        c = Canvas(fw * 6, fh)
        for f in range(6):
            ox = f * fw
            # Frame 0-1: idle breathe; Frame 2-5: 4-frame walk cycle
            bob = 1 if f in (1, 3, 5) else 0
            # Ground shadow
            c.rect(ox + 4, 26, 8, 2, (8, 8, 10, 140))

            # Leg offsets per frame
            if f in (0, 1):
                l_leg, r_leg = (5, 20), (9, 20)
            elif f == 2:
                l_leg, r_leg = (4, 19), (10, 20)
            elif f == 3:
                l_leg, r_leg = (6, 20), (8, 19)
            elif f == 4:
                l_leg, r_leg = (10, 19), (4, 20)
            else:
                l_leg, r_leg = (8, 20), (6, 19)

            # Legs & boots
            for lx, ly in (l_leg, r_leg):
                c.rect(ox + lx, ly, 3, 4, suit_d)
                c.rect(ox + lx, ly + 4, 3, 2, C_ROCK_0)
                c.border(ox + lx - 1, ly, 4, 7, C_OUTLINE)

            # Torso (weathered survivor coat/jumpsuit)
            ty = 11 + bob
            c.rect(ox + 4, ty, 8, 9, suit)
            c.vline(ox + 4, ty, 9, suit_d)
            c.vline(ox + 11, ty, 9, suit_d)
            # Belt & trim strap
            c.hline(ox + 4, ty + 7, 8, C_ROCK_0)
            c.set_px(ox + 7, ty + 7, trim)
            c.vline(ox + 7, ty + 1, 5, trim)
            c.border(ox + 3, ty - 1, 10, 11, C_OUTLINE)

            # Swinging arms
            arm_l = -1 if f == 2 else (1 if f == 4 else 0)
            arm_r = -arm_l
            c.rect(ox + 2, ty + 1 + arm_l, 2, 6, suit_d)
            c.set_px(ox + 2, ty + 7 + arm_l, C_SKIN_0)
            c.rect(ox + 12, ty + 1 + arm_r, 2, 6, suit)
            c.set_px(ox + 13, ty + 7 + arm_r, C_SKIN_1)

            # Head (serious proportions, dark outline)
            hy = 3 + bob
            c.rect(ox + 5, hy, 6, 7, C_SKIN_1)
            c.vline(ox + 5, hy + 1, 5, C_SKIN_0)
            c.border(ox + 4, hy - 1, 8, 9, C_OUTLINE)
            # Hair cap
            c.rect(ox + 4, hy - 1, 8, 3, hair)
            c.set_px(ox + 4, hy + 2, hair)
            c.set_px(ox + 11, hy + 2, hair)
            # Eyes (facing right by default)
            c.set_px(ox + 7, hy + 3, C_OUTLINE)
            c.set_px(ox + 10, hy + 3, C_OUTLINE)

        c.save_png(OUT_DIR / fname)


def gen_light_textures() -> None:
    """Soft pixel-friendly radial & downward cone light textures for PointLight2D."""
    # Radial soft light (128x128)
    s = 128
    c = Canvas(s, s)
    half = s / 2.0
    for y in range(s):
        for x in range(s):
            d = math.hypot(x - half + 0.5, y - half + 0.5) / half
            if d < 1.0:
                val = (1.0 - d) ** 1.8
                a = int(val * 255)
                c.set_px(x, y, (255, 255, 255, a))
    c.save_png(OUT_DIR / "light_radial.png")

    # Downward ceiling lamp cone light (128x96)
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
    """Crisp 16x16 dark-metal framed pixel HUD icons + 64x64 app icon."""
    def icon_base(border_col: tuple[int, int, int, int]) -> Canvas:
        ic = Canvas(16, 16)
        ic.rect(1, 1, 14, 14, C_SLATE_1)
        ic.border(0, 0, 16, 16, C_OUTLINE)
        ic.border(1, 1, 14, 14, border_col)
        return ic

    # Energy (lightning bolt)
    ic = icon_base(C_TUNG_1)
    pts = [(9, 3), (8, 4), (7, 5), (6, 6), (5, 7), (6, 7), (7, 7), (8, 7), (9, 7), (10, 7), (8, 8), (7, 9), (6, 10), (7, 11), (6, 12)]
    for px, py in pts:
        ic.set_px(px, py, C_TUNG_2)
        ic.set_px(px + 1, py, C_TUNG_1)
    ic.save_png(OUT_DIR / "icon_energy.png")

    # Water (droplet)
    ic = icon_base(C_WATER_2)
    ic.circle(8, 9, 3, C_WATER_2, C_OUTLINE)
    ic.rect(7, 4, 2, 3, C_WATER_2)
    ic.set_px(8, 3, C_WATER_3)
    ic.set_px(7, 8, C_WATER_3)
    ic.save_png(OUT_DIR / "icon_water.png")

    # Food (sprout / ration leaf)
    ic = icon_base(C_OLIVE_2)
    ic.vline(8, 6, 7, C_OLIVE_2)
    ic.rect(4, 5, 4, 3, C_OLIVE_2)
    ic.rect(9, 4, 4, 3, C_OLIVE_3)
    ic.hline(5, 12, 6, C_RUST_1)
    ic.save_png(OUT_DIR / "icon_food.png")

    # Caps / Scrap (rusted gear/cap)
    ic = icon_base(C_TERM_A)
    ic.circle(8, 8, 4, C_RUST_2, C_OUTLINE)
    ic.circle(8, 8, 2, C_TUNG_2)
    for dx, dy in ((0, -5), (0, 5), (-5, 0), (5, 0)):
        ic.set_px(8 + dx, 8 + dy, C_TUNG_1)
    ic.save_png(OUT_DIR / "icon_caps.png")

    # Dwellers (survivor silhouette)
    ic = icon_base(C_SLATE_4)
    ic.rect(6, 3, 4, 4, C_SKIN_1)
    ic.border(5, 2, 6, 6, C_OUTLINE)
    ic.rect(4, 8, 8, 5, C_OLIVE_1)
    ic.border(3, 8, 10, 5, C_OUTLINE)
    ic.save_png(OUT_DIR / "icon_dwellers.png")

    # Storage crate icon
    ic = icon_base(C_RUST_2)
    ic.rect(3, 4, 10, 8, C_RUST_1)
    ic.border(3, 4, 10, 8, C_OUTLINE)
    ic.hline(4, 7, 8, C_TUNG_1)
    ic.vline(8, 5, 6, C_OUTLINE)
    ic.save_png(OUT_DIR / "icon_storage.png")

    # Elevator icon
    ic = icon_base(C_SLATE_4)
    ic.rect(4, 3, 8, 10, C_SLATE_2)
    ic.border(4, 3, 8, 10, C_OUTLINE)
    ic.set_px(8, 5, C_TUNG_2)
    ic.hline(7, 6, 3, C_TUNG_2)
    ic.set_px(8, 11, C_TUNG_2)
    ic.hline(7, 10, 3, C_TUNG_2)
    ic.save_png(OUT_DIR / "icon_elevator.png")

    # Build wrench / hammer icon
    ic = icon_base(C_TUNG_2)
    for i in range(8):
        ic.set_px(4 + i, 11 - i, C_SLATE_4)
        ic.set_px(5 + i, 11 - i, C_SLATE_5)
    ic.rect(9, 3, 4, 4, C_TUNG_2)
    ic.border(9, 3, 4, 4, C_OUTLINE)
    ic.save_png(OUT_DIR / "icon_build.png")

    # 64x64 Pixel App Icon (Armored Vault Gear)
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
    gen_sky_wasteland()
    gen_surface_ground()
    gen_bunker_hill()
    gen_rock_strata("rock_strata.png", base_dark=False)
    gen_rock_strata("rock_deep.png", base_dark=True)
    gen_vault_entrance()
    gen_elevator()
    gen_room_power()
    gen_room_water()
    gen_room_hydroponics()
    gen_room_living()
    gen_room_storage()
    gen_upgrade_overlays()
    gen_dweller_sheets()
    gen_light_textures()
    gen_hud_icons()

    files = sorted(OUT_DIR.glob("*.png"))
    print(f"[OK] Generated {len(files)} pixel-art PNG assets in {OUT_DIR.relative_to(ROOT)}")
    for f in files:
        print(f"  - {f.relative_to(ROOT).as_posix()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
