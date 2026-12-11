#!/usr/bin/env python3
# Copyright 2026, Ian Dumych, idumych@gmail.com.
# SPDX-License-Identifier: MIT
"""make-banner.py CONFIG.json OUT.png -- a README banner: a title on the left,
real screenshots fanned out on the right, each with a caption tab.

Config keys (all optional except name and cards):
  name      repo name, shown on a tab above the title
  title     [line1, line2]; line2 is drawn in the accent colour
  subtitle  [line, ...] (keep to two short lines)
  chips     [[label, detail], ...], e.g. ["Haiku", ".hpkg"]
  footer    one short line in monospace at the bottom left
  style     "beos" (yellow BeOS-style tabs, default) or "clean" (pills)
  accent    "#ffcb00"; bg ["#0e1222", "#1e2242"] (top, bottom gradient)
  size      [1280, 640] (GitHub's social-preview size)
  arrows    [{"from": [x, y], "to": [x, y], "label": "...", "bend": 40,
              "label_pos": "above" | "below"}]:
            curved accent arrows drawn over the cards (1280x640 coords),
            e.g. from a "before" card to an "after" card; bend > 0 bows up
  cards     [{"path": "...", "caption": "...", "crop": [l, t, r, b],
              "x": .., "y": .., "width": .., "angle": ..}, ...]
            back to front. Without x/y/width/angle, a layout for 1-5 cards
            is used. Paths are relative to the config file.
"""
import json, os, subprocess, sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

cfg_path, out = sys.argv[1], sys.argv[2]
cfg = json.load(open(cfg_path))
base = os.path.dirname(os.path.abspath(cfg_path))
S = 2                                            # draw at 2x, downsample
BW, BH = cfg.get('size', [1280, 640])
W, H = BW * S, BH * S
sx, sy = BW / 1280, BH / 640                     # layouts are made for 1280x640

def hexc(h, a=None):
    h = h.lstrip('#'); c = tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
    return c + (a,) if a is not None else c

def fontfile(pattern):
    try:
        return subprocess.run(['fc-match', '-f', '%{file}', pattern],
            capture_output=True, text=True, check=True).stdout
    except Exception:
        return None
FONTS = {k: fontfile(p) for k, p in {
    'black': 'Noto Sans:black', 'bold': 'Noto Sans:bold',
    'medium': 'Noto Sans:medium', 'regular': 'Noto Sans',
    'mono': 'Noto Sans Mono', 'monomedium': 'Noto Sans Mono:medium'}.items()}
def font(kind, px):
    try: return ImageFont.truetype(FONTS[kind], int(px * S))
    except Exception: return ImageFont.load_default(int(px * S))

ACC = hexc(cfg.get('accent', '#ffcb00'))
INK = (20, 20, 20)
style = cfg.get('style', 'beos')

# background: vertical gradient and a faint grid
top, bot = (hexc(c) for c in cfg.get('bg', ['#0e1222', '#1e2242']))
img = Image.new('RGB', (W, H)); d = ImageDraw.Draw(img)
for y in range(H):
    t = y / H
    d.line([(0, y), (W, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bot)))
img = img.convert('RGBA')
grid = Image.new('RGBA', (W, H), (0, 0, 0, 0)); g = ImageDraw.Draw(grid)
for x in range(0, W, 32 * S): g.line([(x, 0), (x, H)], fill=(255, 255, 255, 9), width=S)
for y in range(0, H, 32 * S): g.line([(0, y), (W, y)], fill=(255, 255, 255, 9), width=S)
img = Image.alpha_composite(img, grid)

def card(c):
    sh = Image.open(os.path.join(base, c['path'])).convert('RGB')
    if c.get('crop'): sh = sh.crop(tuple(c['crop']))
    w = int(c['width'] * sx * S); h = int(sh.height * w / sh.width)
    sh = sh.resize((w, h), Image.LANCZOS)
    f = font('bold', 13); cap = c.get('caption', '')
    th = 24 * S if cap else 0
    b = 3 * S if style == 'beos' else S
    edge = ACC if style == 'beos' else (255, 255, 255, 90)
    cv = Image.new('RGBA', (w + 2 * b, h + th + b), (0, 0, 0, 0))
    cd = ImageDraw.Draw(cv)
    cd.rectangle([0, th, w + 2 * b - 1, th + h + b - 1], fill=edge)
    if cap:
        tw = min(int(f.getlength(cap)) + 22 * S, w + 2 * b)
        if style == 'beos':
            cd.rectangle([0, 0, tw - 1, th + 2], fill=ACC)
            cd.text((11 * S, th // 2 + S), cap, font=f, fill=INK, anchor='lm')
        else:
            cd.rounded_rectangle([0, 0, tw - 1, th - 4 * S], radius=10 * S, fill=ACC)
            cd.text((11 * S, (th - 4 * S) // 2), cap, font=f, fill=INK, anchor='lm')
    cv.paste(sh, (b, th))
    return cv

def place(cv, x, y, angle):
    cv = cv.rotate(angle, resample=Image.BICUBIC, expand=True)
    pad = 40 * S
    shadow = Image.new('RGBA', (cv.width + 2 * pad, cv.height + 2 * pad), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 255), (pad, pad + 6 * S), cv.split()[3].point(lambda v: 150 if v else 0))
    shadow = shadow.filter(ImageFilter.GaussianBlur(14 * S))
    X, Y = int(x * sx * S), int(y * sy * S)
    global img
    layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))   # off-edge parts are clipped
    layer.paste(shadow, (X - pad, Y - pad))
    img = Image.alpha_composite(img, layer)
    layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    layer.paste(cv, (X, Y))
    img = Image.alpha_composite(img, layer)

# layouts for 1280x640, back to front: (x, y, width, angle)
LAYOUTS = {
    1: [(640, 80, 560, 2)],
    2: [(600, 60, 380, 3), (850, 270, 390, -3)],
    3: [(590, 50, 320, 3), (915, 30, 330, -4), (800, 330, 320, -2)],
    4: [(585, 46, 300, 3), (915, 24, 330, -4), (600, 318, 270, -3), (870, 300, 330, 3)],
    5: [(585, 46, 300, 3), (915, 24, 330, -4), (600, 318, 255, -3), (860, 292, 300, 3), (1010, 452, 240, -3)],
}
cards = cfg['cards']
auto = LAYOUTS.get(len(cards))
for i, c in enumerate(cards):
    if not all(k in c for k in ('x', 'y', 'width')):
        if not auto: sys.exit('make-banner: give x, y, width for more than 5 cards')
        x, y, w, a = auto[i]
        c = {'x': x, 'y': y, 'width': w, 'angle': a, **c}
    place(card(c), c['x'], c['y'], c.get('angle', 0))

# arrows over the cards: a quadratic curve with an arrowhead and a label pill
for ar in cfg.get('arrows', []):
    (x1, y1), (x2, y2) = ar['from'], ar['to']
    x1, y1, x2, y2 = x1 * sx * S, y1 * sy * S, x2 * sx * S, y2 * sy * S
    bend = ar.get('bend', 40) * S
    mx, my = (x1 + x2) / 2, (y1 + y2) / 2
    dx, dy = x2 - x1, y2 - y1
    ln = max((dx * dx + dy * dy) ** 0.5, 1)
    cx, cy = mx + dy / ln * bend * -1, my - dx / ln * bend * -1   # control point
    pts = []
    for i in range(41):
        t = i / 40
        pts.append(((1 - t) ** 2 * x1 + 2 * (1 - t) * t * cx + t * t * x2,
                    (1 - t) ** 2 * y1 + 2 * (1 - t) * t * cy + t * t * y2))
    layer = Image.new('RGBA', (W, H), (0, 0, 0, 0)); ld = ImageDraw.Draw(layer)
    for col, wdt in (((0, 0, 0, 120), 11 * S), (ACC + (255,), 6 * S)):
        ld.line(pts, fill=col, width=wdt, joint='curve')
        ex, ey = pts[-1]; px, py = pts[-4]
        ux, uy = ex - px, ey - py; ul = max((ux * ux + uy * uy) ** 0.5, 1)
        ux, uy = ux / ul, uy / ul
        hl, hw = 22 * S, 14 * S
        head = [(ex + ux * 6 * S, ey + uy * 6 * S),
                (ex - ux * hl - uy * hw, ey - uy * hl + ux * hw),
                (ex - ux * hl + uy * hw, ey - uy * hl - ux * hw)]
        ld.polygon(head, fill=col)
    if ar.get('label'):
        f = font('bold', 15); lab = ar['label']
        tw = int(f.getlength(lab)) + 26 * S
        below = ar.get('label_pos', 'above') == 'below'
        lx = pts[20][0] - tw / 2
        ly = pts[20][1] + (16 * S if below else -48 * S)
        ld.rounded_rectangle([lx, ly, lx + tw, ly + 30 * S], radius=15 * S, fill=ACC)
        ld.text((lx + tw / 2, ly + 15 * S), lab, font=f, fill=INK, anchor='mm')
    img = Image.alpha_composite(img, layer)

d = ImageDraw.Draw(img)
x0 = 64 * S
name = cfg['name']
f = font('monomedium', 18)
tw = int(f.getlength(name)) + 28 * S
if style == 'beos':
    d.rectangle([x0, 92 * S, x0 + tw, 126 * S], fill=ACC)
    d.text((x0 + 14 * S, 109 * S), name, font=f, fill=INK, anchor='lm')
    d.line([(x0, 126 * S), (x0 + 470 * S, 126 * S)], fill=ACC, width=3 * S)
else:
    d.rounded_rectangle([x0, 92 * S, x0 + tw, 126 * S], radius=17 * S, fill=ACC)
    d.text((x0 + 14 * S, 109 * S), name, font=f, fill=INK, anchor='lm')

title = cfg.get('title', [name, ''])
ft = font('black', 46)
for size in (46, 42, 38, 34, 30):                # shrink until the title fits
    ft = font('black', size)
    if max(ft.getlength(t) for t in title) <= 480 * S: break
d.text((x0, 150 * S), title[0], font=ft, fill=(255, 255, 255))
if len(title) > 1: d.text((x0, 150 * S + int(ft.size * 1.22)), title[1], font=ft, fill=ACC)
fs = font('regular', 19)
for i, line in enumerate(cfg.get('subtitle', [])):
    d.text((x0, 284 * S + i * 28 * S), line, font=fs, fill=(200, 206, 228))

fc, fr = font('medium', 14), font('regular', 13)
ov = Image.new('RGBA', (W, H), (0, 0, 0, 0)); od = ImageDraw.Draw(ov)
cx, cy = x0, 372 * S; items = []
for chip in cfg.get('chips', []):
    label, sub = (chip + [''])[:2] if isinstance(chip, list) else (chip, '')
    sub = '  ' + sub if sub else ''
    w = int(fc.getlength(label) + fr.getlength(sub)) + 26 * S
    if cx + w > x0 + 470 * S: cx, cy = x0, cy + 40 * S
    od.rounded_rectangle([cx, cy, cx + w, cy + 30 * S], radius=15 * S,
        fill=(255, 255, 255, 22), outline=(255, 255, 255, 70), width=S)
    items.append((cx, cy, label, sub)); cx += w + 10 * S
img = Image.alpha_composite(img, ov); d = ImageDraw.Draw(img)
for cx, cy, label, sub in items:
    d.text((cx + 13 * S, cy + 15 * S), label, font=fc, fill=(255, 255, 255), anchor='lm')
    d.text((cx + 13 * S + int(fc.getlength(label)), cy + 15 * S), sub, font=fr, fill=(170, 178, 210), anchor='lm')
if cfg.get('footer'):
    d.text((x0, 560 * S), cfg['footer'], font=font('mono', 13), fill=(130, 138, 170))

img.convert('RGB').resize((BW, BH), Image.LANCZOS).save(out, optimize=True)
print(out, BW, 'x', BH)
