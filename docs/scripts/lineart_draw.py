"""Line art that draws itself, stroke by stroke (开屏动画, 11-28).

Every line pixel gets an arrival time = when its connected stroke starts (strokes start top-down, like a pen working
from the hair ornament downwards) + geodesic distance along the line from that stroke's top point. Many pens draw at
once; each pen tip is a white-hot glowing point. After the drawing completes, the whole line art brightens to
white-gold and blooms into a flash, which the film then cuts through to the coloured frame.

usage: python3 lineart_draw.py <lineart.jpg> <out_dir> [--draw 2.2] [--flash 0.6] [--fps 30] [--size 1920x1080]
writes out_dir/f0001.png …  (draw phase, then brighten/bloom phase)
"""
import argparse
import os
from collections import deque

import numpy as np
from PIL import Image
from scipy import ndimage

ap = argparse.ArgumentParser()
ap.add_argument('line')
ap.add_argument('out')
ap.add_argument('--draw', type=float, default=2.2)
ap.add_argument('--flash', type=float, default=0.6)
ap.add_argument('--fps', type=int, default=30)
ap.add_argument('--size', default='1920x1080')
ap.add_argument('--thr', type=float, default=0.16, help='luminance threshold for a line pixel')
ap.add_argument('--tint', default='1.0,0.86,0.58', help='line colour r,g,b 0-1 (gold = Claude; silver-lavender = GPT; cyan-violet = Gemini)')
ap.add_argument('--flashtint', default='1.0,0.85,0.6', help='colour the lines glow towards in the flash')
a = ap.parse_args()
W, H = map(int, a.size.split('x'))
os.makedirs(a.out, exist_ok=True)

src = Image.open(a.line).convert('RGB').resize((W, H), Image.LANCZOS)
S = np.asarray(src).astype(np.float32) / 255
lum = S.max(2)

# ---- arrival-time map at half resolution
h2, w2 = H // 2, W // 2
lum2 = np.asarray(Image.fromarray((lum * 255).astype(np.uint8)).resize((w2, h2), Image.BILINEAR)).astype(np.float32) / 255
# thin lines only: local contrast (white top-hat) instead of a plain threshold, so dim fills don't count as lines
th = ndimage.white_tophat(lum2, size=7)
mask = (th > a.thr * 0.5) & (lum2 > a.thr)
lab, n = ndimage.label(mask, structure=np.ones((3, 3)))
sizes = ndimage.sum(mask, lab, range(1, n + 1))
rng = np.random.default_rng(7)
# pens: big tangled components (hair) get many pens; each starts at a random point, start step staggered
STEPS = 260  # pixel steps of growth over the whole drawing
seed_step = np.full((h2, w2), np.iinfo(np.int32).max, np.int32)
for c in range(1, n + 1):
    if sizes[c - 1] < 6:
        continue
    ys, xs = np.nonzero(lab == c)
    kseeds = max(1, int(sizes[c - 1] / 260))
    for k in rng.choice(len(ys), size=min(kseeds, len(ys)), replace=False):
        st = int(((ys[k] / h2) * 0.3 + rng.random() * 0.5) * STEPS)
        seed_step[ys[k], xs[k]] = min(seed_step[ys[k], xs[k]], st)
# vectorised multi-source growth along the lines: each step every pen advances one pixel (8-connected)
T = np.full((h2, w2), np.inf, np.float32)
active = np.zeros((h2, w2), bool)
st8 = np.ones((3, 3), bool)
k = 0
while True:
    active |= (seed_step <= k) & mask
    grown = ndimage.binary_dilation(active, structure=st8) & mask
    new = grown & ~np.isfinite(T)
    T[new] = k
    active = grown
    k += 1
    if k > STEPS and not new.any():
        break
    if k > STEPS * 6:
        break
fin = np.isfinite(T)
# normalise so the whole drawing completes in [0, 1]
# equalise: order-preserving remap so the amount of line revealed grows evenly over the whole drawing time
v = T[fin]
order = np.argsort(np.argsort(v, kind='stable'), kind='stable').astype(np.float32)
T[fin] = order / max(1, len(v) - 1)
# fill thin anti-aliased fringes: nearest line pixel's time
idx = ndimage.distance_transform_edt(~fin, return_distances=False, return_indices=True)
Tn = T[idx[0], idx[1]]
Tfull = np.asarray(Image.fromarray(Tn).resize((W, H), Image.NEAREST))
near = ndimage.distance_transform_edt(~fin) <= 2
near = np.asarray(Image.fromarray(near.astype(np.uint8) * 255).resize((W, H), Image.NEAREST)) > 0
Tfull = np.where(near, Tfull, np.inf)

# gold lines like a lit engraving: warm white core, keep a little of the source hue
gold = np.array([float(x) for x in a.tint.split(',')], np.float32)
line_col = (S * 0.35 + lum[..., None] * gold * 0.95)
bg = np.zeros_like(S)
bg[:] = np.array([6, 5, 5], np.float32) / 255


def blur(x, s):
    return ndimage.gaussian_filter(x, sigma=(s, s, 0) if x.ndim == 3 else s)


def save(img, i):
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(f'{a.out}/f{i:04d}.png')


nd = round(a.draw * a.fps)
nf = round(a.flash * a.fps)
i = 0
for k in range(nd):
    p = (k + 1) / nd * 1.04
    vis = (Tfull <= p).astype(np.float32)
    head = np.exp(-np.clip(p - Tfull, 0, None) / 0.01) * vis
    vis_soft = ndimage.gaussian_filter(vis, 0.6)
    img = bg + line_col * vis_soft[..., None] * 1.15
    hot = ndimage.gaussian_filter(head * (Tfull <= p), 1.6)[..., None] * np.array([1.0, 0.95, 0.85]) * 1.5
    glow = blur(line_col * vis[..., None], 9) * 0.55
    img = img + hot + glow
    i += 1
    save(img, i)
for k in range(nf):
    u = (k + 1) / nf
    e = u * u
    gold = line_col * (1 + 1.6 * e) + np.array([float(x) for x in a.flashtint.split(',')]) * (lum[..., None] > a.thr) * 0.9 * e
    img = bg + gold + blur(gold, 10 + 30 * e) * (0.6 + 2.4 * e)
    img = img + e ** 3 * 1.2  # white-out at the very end
    i += 1
    save(img, i)
print('frames', i)
