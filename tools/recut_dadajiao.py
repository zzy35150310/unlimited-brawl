#!/usr/bin/env python3
# 大狗叫重抠：绿幕删除 + 黑边侵蚀（暗色边缘像素清除）
from PIL import Image
import numpy as np
from collections import deque
import json

BASE = "/Users/zzy/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files/wxid_1jx6nsb9hxgs22_c782/temp/RWTemp/2026-10/8800e338930f5e0f6ca6f376781bf8b8/"
SRC_BARK = BASE + "bd341fb28b95db90d986757b5d29aec0.jpg"   # 咆哮
SRC_CALM = BASE + "ccc4fb1dfe9f5f4aefa218bba9891401.jpg"   # 闭嘴
OUT = "/Users/zzy/Documents/trae_projects/1/unlimited-brawl/assets/fighters/dadajiao"

def green_rect(arr):
    r = arr[:, :, 0].astype(int); g = arr[:, :, 1].astype(int); b = arr[:, :, 2].astype(int)
    m = (g > 100) & (g > r + 40) & (g > b + 40)
    rows = np.where(m.mean(axis=1) > 0.3)[0]
    cols = np.where(m.mean(axis=0) > 0.3)[0]
    return int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1

def cut(arr):
    r = arr[:, :, 0].astype(int); g = arr[:, :, 1].astype(int); b = arr[:, :, 2].astype(int)
    hard = (g > 100) & (g > r + 40) & (g > b + 40)
    soft = (g > 80) & (g > r + 25) & (g > b + 25) & ~hard
    a = np.full(arr.shape[:2], 255, np.uint8)
    a[hard] = 0
    a[soft] = 200
    out = arr[:, :, :3].copy()
    avg = ((r + b) // 2).astype(np.uint8)
    si = np.where(soft)
    out[si] = np.stack([avg[si]] * 3, axis=-1)
    return np.dstack([out, a])

def largest(rgba):
    h, w = rgba.shape[:2]
    mask = rgba[:, :, 3] > 0
    seen = np.zeros((h, w), bool)
    best, bn = None, 0
    for sy in range(h):
        for sx in range(w):
            if mask[sy, sx] and not seen[sy, sx]:
                qq = deque([(sy, sx)]); seen[sy, sx] = True; pts = []
                while qq:
                    y, x = qq.popleft(); pts.append((y, x))
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            ny, nx = y + dy, x + dx
                            if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                                seen[ny, nx] = True; qq.append((ny, nx))
                if len(pts) > bn:
                    bn = len(pts); best = pts
    keep = np.zeros((h, w), np.uint8)
    for y, x in best:
        keep[y, x] = rgba[y, x, 3]
    return keep

def defringe_dark(rgba, iters=2, lum_max=85):
    """黑边清除：靠近透明区的暗色像素删除，边缘过渡软化"""
    lum = rgba[:, :, :3].mean(axis=2)
    alpha = rgba[:, :, 3].copy()
    for _ in range(iters):
        op = alpha > 0
        tr = ~op
        # 与透明区相邻的不透明像素
        near = np.zeros_like(op)
        near[1:, :] |= tr[:-1, :]; near[:-1, :] |= tr[1:, :]
        near[:, 1:] |= tr[:, :-1]; near[:, :-1] |= tr[:, 1:]
        kill = near & op & (lum < lum_max)
        alpha[kill] = 0
    # 边缘 1px 软化：剩余与透明相邻的像素 alpha 降半
    op = alpha > 0
    tr = ~op
    near = np.zeros_like(op)
    near[1:, :] |= tr[:-1, :]; near[:-1, :] |= tr[1:, :]
    near[:, 1:] |= tr[:, :-1]; near[:, :-1] |= tr[:, 1:]
    edge = near & op
    alpha[edge] = (alpha[edge] * 0.55).astype(np.uint8)
    rgba[:, :, 3] = alpha
    return rgba

def extract(src):
    img = Image.open(src).convert("RGB")
    arr = np.array(img)
    l, t, r, b = green_rect(arr)
    rgba = cut(arr[t:b, l:r])
    alpha = largest(rgba)
    rgba[:, :, 3] = alpha
    rgba = defringe_dark(rgba)
    ys, xs = np.where(rgba[:, :, 3] > 0)
    return Image.fromarray(rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1], "RGBA")

bark = extract(SRC_BARK)
calm = extract(SRC_CALM)
print("bark:", bark.size, "calm:", calm.size)

FRAME = 200
def to_frame(im):
    sc = 190.0 / im.height
    fw = max(1, int(im.width * sc))
    norm = im.resize((fw, 190), Image.LANCZOS)
    f = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
    f.paste(norm, ((FRAME - fw) // 2, FRAME - 190), norm)
    return f

f1 = to_frame(bark)
f2 = to_frame(calm)
rows = ["idle", "run", "jump", "fall", "attack_light", "attack_heavy", "hurt", "block", "ko"]
sheet = Image.new("RGBA", (FRAME * 2, FRAME * 9), (0, 0, 0, 0))
for i, name in enumerate(rows):
    sheet.paste(f1, (0, i * FRAME), f1)
    sheet.paste(f2, (FRAME, i * FRAME), f2)
sheet.save(OUT + "/sheet.png")
meta = {"frame_w": FRAME, "frame_h": FRAME, "anims": {}}
for i, name in enumerate(rows):
    meta["anims"][name] = {"row": i, "frames": 2, "fps": 6, "loop": True, "faces_left": False}
with open(OUT + "/sheet.json", "w") as fp:
    json.dump(meta, fp)
print("done")
