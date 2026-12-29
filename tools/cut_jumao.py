#!/usr/bin/env python3
# 橘猫角色 + 猫头子弹 抠图管线 v2：自动检测绿幕区 + 最大连通域，避免黑边/白条/状态栏
from PIL import Image
import numpy as np
import os, json
from collections import deque

SRC1 = "/Users/zzy/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files/wxid_1jx6nsb9hxgs22_c782/temp/RWTemp/2026-10/8800e338930f5e0f6ca6f376781bf8b8/27ca4f46bec20fc5fd83567895e4bedf.jpg"
SRC2 = "/Users/zzy/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files/wxid_1jx6nsb9hxgs22_c782/temp/RWTemp/2026-10/8800e338930f5e0f6ca6f376781bf8b8/fc9ef69e3a099c38929b9e4eb0349f26.jpg"
OUT = "/Users/zzy/Documents/trae_projects/1/unlimited-brawl/assets/fighters/jumao"
os.makedirs(OUT, exist_ok=True)

def green_mask(arr):
    r = arr[:, :, 0].astype(int); g = arr[:, :, 1].astype(int); b = arr[:, :, 2].astype(int)
    return (g > 100) & (g > r + 40) & (g > b + 40)

def green_rect(arr):
    """绿幕主矩形：行列中绿像素占比>30% 的范围"""
    m = green_mask(arr)
    rows = np.where(m.mean(axis=1) > 0.3)[0]
    cols = np.where(m.mean(axis=0) > 0.3)[0]
    return int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1

def cut_green_arr(arr):
    r = arr[:, :, 0].astype(int); g = arr[:, :, 1].astype(int); b = arr[:, :, 2].astype(int)
    hard = (g > 100) & (g > r + 40) & (g > b + 40)
    soft = (g > 80) & (g > r + 25) & (g > b + 25) & ~hard
    a = np.full(arr.shape[:2], 255, dtype=np.uint8)
    a[hard] = 0
    a[soft] = 200
    out = arr[:, :, :3].copy()
    # 绿边去饱和
    avg = ((r + b) // 2).astype(np.uint8)
    soft_idx = np.where(soft)
    out[soft_idx] = np.stack([avg[soft_idx]] * 3, axis=-1)
    return np.dstack([out, a])

def largest_component(alpha):
    """最大连通域（8邻接），返回只保留它的 alpha"""
    h, w = alpha.shape
    mask = alpha > 0
    seen = np.zeros((h, w), dtype=bool)
    best = None; best_n = 0
    for sy in range(h):
        for sx in range(w):
            if mask[sy, sx] and not seen[sy, sx]:
                q = deque([(sy, sx)]); seen[sy, sx] = True
                pts = []
                while q:
                    y, x = q.popleft(); pts.append((y, x))
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            ny, nx = y + dy, x + dx
                            if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                                seen[ny, nx] = True; q.append((ny, nx))
                if len(pts) > best_n:
                    best_n = len(pts); best = pts
    keep = np.zeros((h, w), dtype=np.uint8)
    for y, x in best:
        keep[y, x] = alpha[y, x]
    return keep

def extract(src):
    img = Image.open(src).convert("RGB")
    arr = np.array(img)
    l, t, r, b = green_rect(arr)
    arr = arr[t:b, l:r]
    rgba = cut_green_arr(arr)
    alpha = largest_component(rgba[:, :, 3])
    rgba[:, :, 3] = alpha
    ys, xs = np.where(alpha > 0)
    rgba = rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    return Image.fromarray(rgba, "RGBA")

# ---- 1. 角色：橘猫（连白色纸筒一起保留）----
cat = extract(SRC1)
print("cat:", cat.size)
cat.save(OUT + "/cat_full.png")

# ---- 2. 子弹：猫头 ----
head = extract(SRC2)
print("head:", head.size)
scale = 110.0 / head.width
head_small = head.resize((110, max(1, int(head.height * scale))), Image.LANCZOS)
S = 128
canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
canvas.paste(head_small, ((S - head_small.width) // 2, (S - head_small.height) // 2), head_small)
canvas.save(OUT + "/cathead.png")

# ---- 3. sheet：9行×2帧 200x200，高190，第二帧镜像 ----
FRAME = 200
sc = 190.0 / cat.height
fw = max(1, int(cat.width * sc))
norm = cat.resize((fw, 190), Image.LANCZOS)
f1 = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
f1.paste(norm, ((FRAME - fw) // 2, FRAME - 190), norm)
f2 = f1.transpose(Image.FLIP_LEFT_RIGHT)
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
print("sheet done")
