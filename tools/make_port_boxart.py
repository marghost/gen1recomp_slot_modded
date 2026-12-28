# SPDX-License-Identifier: GPL-3.0-or-later
# gen1recomp_slot_modded: the box art of the gen1recomp cart on slot's Ports
# shelf. Pixel art on a 132x68 grid, scaled 4x to 528x272 (slot's port label
# size). Everything is drawn here, no outside art and no logo of anyone else's:
# the title is "GEN1RECOMP" in this script's own block letters, the banner
# "SLOT_MODDED", so the pictures are GPL-3.0-or-later like the rest of the pack.
#   python3 tools/make_port_boxart.py ports/rg35xxsp-slot/gen1recomp/cover.png
# --splash draws the same scene for the 640x480 loading screen (160x120 x4):
# title and banner centred, and the loading spinner under them.
#   python3 tools/make_port_boxart.py --splash out.png [--no-spinner]
# The spinner's dots and colours are the ones src/shelf/BootSplash.lua animates.
import sys
from PIL import Image

SPLASH = '--splash' in sys.argv
SPINNER = SPLASH and '--no-spinner' not in sys.argv
OUT = [a for a in sys.argv[1:] if not a.startswith('--')][0]
W, H, S = (160, 120, 4) if SPLASH else (132, 68, 4)
DY = H - 68   # the ground sits on the bottom edge either way
C = {
 'sky0': (44, 28, 92), 'sky1': (74, 44, 140), 'sky2': (108, 64, 176), 'sky3': (64, 150, 190), 'sky4': (98, 196, 206),
 'star': (255, 240, 170), 'cloud': (236, 232, 255), 'cloud2': (184, 170, 230),
 'gr0': (24, 92, 64), 'gr1': (52, 140, 70), 'gr2': (112, 196, 72), 'gr3': (176, 230, 96),
 'ink': (24, 20, 56), 'yel': (255, 214, 64), 'yel2': (255, 246, 160), 'yel3': (232, 150, 32),
 'ber': (226, 52, 104), 'ber2': (160, 24, 72), 'ber3': (255, 120, 150), 'wht': (255, 255, 255),
 'grape': (112, 72, 176), 'grape2': (78, 46, 136), 'grape3': (150, 112, 214),
 'bez': (52, 48, 64), 'lcd0': (16, 56, 40), 'teal': (40, 180, 170),
}
img = Image.new('RGB', (W, H))
px = img.load()
def put(x, y, c):
    if 0 <= x < W and 0 <= y < H: px[x, y] = C[c] if isinstance(c, str) else c
def rect(x, y, w, h, c):
    for j in range(y, y + h):
        for i in range(x, x + w): put(i, j, c)

# --- sky: banded gradient with ordered dither between bands
bands = ['sky0', 'sky1', 'sky2', 'sky3', 'sky4']
B4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
for y in range(H):
    t = y / (52 + DY) * (len(bands) - 1)
    i = min(int(t), len(bands) - 2); f = t - i
    for x in range(W):
        put(x, y, bands[i + 1] if f * 16 > B4[y % 4][x % 4] else bands[i])
# stars in the upper sky
STARS = [(6, 3), (19, 9), (33, 2), (51, 6), (64, 2), (80, 8), (90, 3), (127, 5), (118, 12), (44, 12)]
if SPLASH:
    STARS += [(140, 4), (152, 10), (147, 22), (11, 24), (3, 40), (154, 38), (30, 18), (128, 26), (100, 14), (70, 12)]
for x, y in STARS:
    put(x, y, 'star')
for x, y in ([(70, 5), (25, 5)] if not SPLASH else [(20, 12), (140, 16), (112, 6)]):  # sparkles
    put(x, y, 'star'); put(x-1, y, 'cloud2'); put(x+1, y, 'cloud2'); put(x, y-1, 'cloud2'); put(x, y+1, 'cloud2')
# clouds
def cloud(x, y, w):
    rect(x + 2, y, w - 4, 1, 'cloud'); rect(x, y + 1, w, 2, 'cloud'); rect(x + 1, y + 3, w - 2, 1, 'cloud2')
if SPLASH:
    cloud(6, 41 + DY, 14); cloud(60, 43 + DY, 12); cloud(8, 62, 10)
else:
    cloud(4, 41, 14); cloud(58, 41, 12)

# --- distant hills
import math
for x in range(W):
    top = int(44 + DY + 4 * math.sin(x / 11.0) + 2 * math.sin(x / 4.3))
    for y in range(top, 56 + DY): put(x, y, (54, 92, 150) if y > top else (90, 130, 186))
    top2 = int(49 + DY + 3 * math.sin(x / 7.0 + 2) + 1.5 * math.sin(x / 3.1))
    for y in range(top2, 56 + DY): put(x, y, (40, 120, 120) if y > top2 else (70, 160, 150))
# --- ground: rolling hill and tall grass
for x in range(W):
    top = 54 + DY + (1 if (x // 9) % 2 else 0)
    for y in range(top, H): put(x, y, 'gr1')
    put(x, top, 'gr2')
import random
random.seed(7)
for x in range(0, W, 3):  # grass tufts
    h = 3 + random.randint(0, 3); base = H - 1
    for k in range(h): put(x, base - k - 6, 'gr2' if k < h - 1 else 'gr3')
    put(x + 1, base - 6 - h // 2, 'gr2')
for x in range(0, W):
    for y in range(60 + DY, H):
        if (x + y) % 5 == 0: put(x, y, 'gr0')
        elif (x * 3 + y) % 7 == 0: put(x, y, 'gr2')

# --- fonts
BIG = {  # 7 wide x 10 tall, 2 px stems
 'G': [".#####.", "##...##", "##.....", "##.....", "##..###", "##...##", "##...##", "##...##", "##...##", ".######"],
 'E': ["#######", "#######", "##.....", "##.....", "######.", "######.", "##.....", "##.....", "#######", "#######"],
 'N': ["##...##", "###..##", "###..##", "####.##", "##.####", "##..###", "##..###", "##...##", "##...##", "##...##"],
 '1': ["...##..", "..###..", ".####..", "...##..", "...##..", "...##..", "...##..", "...##..", ".######", ".######"],
 'R': ["######.", "##...##", "##...##", "##...##", "######.", "####...", "##.##..", "##..##.", "##...##", "##...##"],
 'C': [".#####.", "##...##", "##.....", "##.....", "##.....", "##.....", "##.....", "##.....", "##...##", ".#####."],
 'O': [".#####.", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##", "##...##", ".#####."],
 'M': ["##...##", "###.###", "#######", "##.#.##", "##.#.##", "##...##", "##...##", "##...##", "##...##", "##...##"],
 'P': ["######.", "##...##", "##...##", "##...##", "######.", "##.....", "##.....", "##.....", "##.....", "##....."],
}
SMALL = {  # 5 x 7
 'G': [".####", "#....", "#....", "#..##", "#...#", "#...#", ".####"],
 'E': ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
 'N': ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
 '1': ["..#..", ".##..", "#.#..", "..#..", "..#..", "..#..", "#####"],
 'R': ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
 'C': [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
 'O': [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
 'M': ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
 'P': ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
 'S': [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
 'L': ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
 'T': ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
 'D': ["####.", "#...#", "#...#", "#...#", "#...#", "#...#", "####."],
 ' ': ["...", "...", "...", "...", "...", "...", "..."],
 '_': ["....", "....", "....", "....", "....", "....", "####"],
}
def bold(font):
    # thicken every stroke one pixel to the right: 5x7 -> 6x7
    out = {}
    for ch, rows in font.items():
        out[ch] = ["".join('#' if (r[i] == '#' if i < len(r) else False) or (i > 0 and r[i - 1] == '#') else '.'
                           for i in range(len(r) + 1)) for r in rows]
    return out

def glyph_cells(font, text, gap):
    cells, x = [], 0
    for ch in text:
        g = font[ch]
        for j, row in enumerate(g):
            for i, v in enumerate(row):
                if v == '#': cells.append((x + i, j))
        x += len(g[0]) + gap
    return cells, x - gap

def draw_title(ox, oy, text="GEN1RECOMP"):
    cells, w = glyph_cells(BIG, text, 1)
    pts = set((ox + x, oy + y) for x, y in cells)
    # shadow (down-right), dark outline, then a white-to-lavender fill
    for x, y in pts:
        for dx, dy in [(1, 2), (2, 2), (2, 1), (1, 3), (2, 3)]: put(x + dx, y + dy, 'ink')
    for x, y in pts:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1): put(x + dx, y + dy, 'ink')
    for x, y in pts:
        r = y - oy
        put(x, y, 'wht' if r <= 3 else ('cloud' if r <= 6 else 'cloud2'))
    return w

def draw_banner(ox, oy, text):
    cells, w = glyph_cells(bold(SMALL), text, 1)
    bw, bh = w + 6, 11
    rect(ox + 1, oy + 1, bw, bh, 'ink')  # shadow
    rect(ox, oy, bw, bh, 'ber')
    rect(ox, oy, bw, 1, 'ber3'); rect(ox, oy + bh - 1, bw, 1, 'ber2')
    for x, y in [(ox, oy), (ox + bw - 1, oy), (ox, oy + bh - 1), (ox + bw - 1, oy + bh - 1)]: put(x, y, 'ink')
    for x, y in cells:
        put(ox + 3 + x + 1, oy + 2 + y + 1, 'ber2')
    for x, y in cells:
        put(ox + 3 + x, oy + 2 + y, 'wht')
    return bw

# --- the handheld (GBC-like, grape shell, rounded bottom-right corner)
def handheld(ox, oy):
    w, h, R = 32, 48, 8
    def inside(i, j):
        if not (0 <= i < w and 0 <= j < h): return False
        if (i, j) in [(0, 0), (w - 1, 0), (0, h - 1)]: return False
        if i >= w - R and j >= h - R:
            cx, cy = w - R - 0.5, h - R - 0.5
            return (i - cx) ** 2 + (j - cy) ** 2 <= (R - 0.2) ** 2
        return True
    for j in range(h):           # shadow
        for i in range(w):
            if inside(i, j): put(ox + i + 2, oy + j + 2, 'ink')
    for j in range(h):
        for i in range(w):
            if not inside(i, j): continue
            c = 'grape'
            if not inside(i, j - 1) or not inside(i - 1, j): c = 'grape3'
            if not inside(i, j + 1) or not inside(i + 1, j): c = 'grape2'
            put(ox + i, oy + j, c)
    # screen surround and LCD
    rect(ox + 3, oy + 3, w - 6, 24, 'bez')
    put(ox + 4, oy + 1, 'grape2'); rect(ox + 5, oy + 1, 6, 1, 'grape2')   # top groove
    put(ox + 5, oy + 9, 'ber'); put(ox + 5, oy + 10, 'ber3')              # power led
    lx, ly, lw, lh = ox + 7, oy + 5, w - 12, 18
    for j in range(lh):
        for i in range(lw):
            put(lx + i, ly + j, 'sky4' if j < 6 else ('sky3' if j < 11 else 'gr2'))
    for i in range(0, lw, 2): put(lx + i, ly + 11, 'gr3')
    for i in range(1, lw, 3): put(lx + i, ly + 10, 'gr2')
    rect(lx + lw - 6, ly + 2, 3, 3, 'yel'); put(lx + lw - 5, ly + 1, 'yel2')
    put(lx + 3, ly + 3, 'cloud'); put(lx + 4, ly + 3, 'cloud'); put(lx + 5, ly + 3, 'cloud'); put(lx + 4, ly + 2, 'cloud')
    trainer = ["..rr..", ".rrrrr", "..ss..", ".bbbb.", ".bbbb.", "..k.k."]
    pal = {'r': 'ber', 's': (250, 200, 160), 'b': (50, 90, 200), 'k': 'ink'}
    for j, row in enumerate(trainer):
        for i, v in enumerate(row):
            if v in pal: put(lx + 4 + i, ly + 8 + j, pal[v])
    for i in range(0, lw, 2): put(lx + i, ly + lh - 2, 'gr1')
    # five colour dots under the screen
    for k, c in enumerate([(230, 60, 60), (150, 80, 210), (60, 170, 80), (60, 110, 220), (240, 200, 50)]):
        put(ox + 11 + k * 2, oy + 25, c)
    # d-pad
    dx, dy = ox + 4, oy + 31
    rect(dx + 3, dy, 3, 9, 'ink'); rect(dx, dy + 3, 9, 3, 'ink'); put(dx + 4, dy + 4, 'bez')
    put(dx + 4, dy + 1, 'bez'); put(dx + 1, dy + 4, 'bez')
    # B / A, diagonal like the real thing
    for bx, by in [(ox + 17, oy + 34), (ox + 23, oy + 30)]:
        rect(bx + 1, by, 3, 5, 'ber'); rect(bx, by + 1, 5, 3, 'ber')
        rect(bx + 1, by, 3, 1, 'ber3'); put(bx, by + 1, 'ber3')
        rect(bx + 1, by + 4, 3, 1, 'ber2'); put(bx + 4, by + 3, 'ber2')
    # start / select
    rect(ox + 10, oy + 42, 4, 1, 'grape2'); rect(ox + 16, oy + 42, 4, 1, 'grape2')
    # speaker slots
    for k in range(3):
        for d in range(3): put(ox + 22 + k * 2 + d, oy + 44 - d, 'grape2')

# --- loading spinner: eight 3x3 dots round a centre, a bright head and a
# fading tail (frame 0 here; BootSplash.lua turns it)
SPIN_CENTER = (80, 72)
SPIN_DOTS = [(0, -9), (6, -6), (9, 0), (6, 6), (0, 9), (-6, 6), (-9, 0), (-6, -6)]
SPIN_TAIL = ['yel2', 'yel', 'yel3', (236, 120, 110), (214, 120, 190)]
SPIN_DIM = (196, 184, 240)
def spinner(frame):
    cx, cy = SPIN_CENTER
    for k, (dx, dy) in enumerate(SPIN_DOTS):
        age = (frame - k) % 8
        c = SPIN_TAIL[age] if age < len(SPIN_TAIL) else SPIN_DIM
        x, y = cx + dx - 1, cy + dy - 1
        rect(x + 1, y + 1, 3, 3, 'ink')
        rect(x, y, 3, 3, c)

TITLE_W = glyph_cells(BIG, "GEN1RECOMP", 1)[1]
BANNER = "SLOT_MODDED"
BANNER_W = glyph_cells(bold(SMALL), BANNER, 1)[1] + 6
if SPLASH:
    handheld(122, 58 + 0)
    draw_title((W - TITLE_W) // 2, 24)
    draw_banner((W - BANNER_W) // 2, 40, BANNER)
    if SPINNER: spinner(0)
else:
    handheld(94, 6)
    draw_title(7, 11)
    draw_banner(5, 27, BANNER)

out = img.resize((W * S, H * S), Image.NEAREST)
out.save(OUT)
