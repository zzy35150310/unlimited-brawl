#!/usr/bin/env python3
# 臭企鹅抠图（灰底三视图→取正视图）+ 程序化石头投射物 + sheet 重建
from PIL import Image, ImageDraw
import numpy as np
from collections import deque
import os, json

SRC = "/Users/zzy/Library/Containers/com.tencent.xinWeChat/Data/Documents/xwechat_files/wxid_1jx6nsb9hxgs22_c782/temp/RWTemp/2026-10/8800e338930f5e0f6ca6f376781bf8b8/a5b1a867b25a243857773d263b689fa9.jpg"
OUT = "/Users/zzy/Documents/trae_projects/1/unlimited-brawl/assets/fighters/chouqie"
os.makedirs(OUT, exist_ok=True)

img = Image.open(SRC).convert("RGB")
arr = np.array(img)
H, W = arr.shape[:2]

# 1) 找灰色面板（低饱和 + 亮度中等）
r = arr[:, :, 0].astype(int); g = arr[:, :, 1].astype(int); b = arr[:, :, 2].astype(int)
mx = np.maximum(np.maximum(r, g), b); mn = np.minimum(np.minimum(r, g), b)
lum = (r + g + b) // 3
panel = ((mx - mn) < 25) & (lum > 170) & (lum < 245)
rows = np.where(panel.mean(axis=1) > 0.4)[0]
cols = np.where(panel.mean(axis=0) > 0.4)[0]
t, bo, l, rt = int(rows[0]), int(rows[-1]) + 1, int(cols[0]), int(cols[-1]) + 1
panel_arr = arr[t:bo, l:rt]
ph, pw = panel_arr.shape[:2]
print("panel:", panel_arr.shape)

# 2) 面板内 bg-like：低饱和且偏亮；从边缘洪泛=真背景
pr = panel_arr[:, :, 0].astype(int); pg = panel_arr[:, :, 1].astype(int); pb = panel_arr[:, :, 2].astype(int)
pmx = np.maximum(np.maximum(pr, pg), pb); pmn = np.minimum(np.minimum(pr, pg), pb)
plum = (pr + pg + pb) // 3
bglike = ((pmx - pmn) < 20) & (plum > 185)
bgm = np.zeros((ph, pw), dtype=bool)
q = deque()
for x in range(pw):
    for y in (0, ph - 1):
        if bglike[y, x] and not bgm[y, x]:
            bgm[y, x] = True; q.append((y, x))
for y in range(ph):
    for x in (0, pw - 1):
        if bglike[y, x] and not bgm[y, x]:
            bgm[y, x] = True; q.append((y, x))
while q:
    y, x = q.popleft()
    for dy, dx in ((1,0),(-1,0),(0,1),(0,-1)):
        ny, nx = y + dy, x + dx
        if 0 <= ny < ph and 0 <= nx < pw and bglike[ny, nx] and not bgm[ny, nx]:
            bgm[ny, nx] = True; q.append((ny, nx))

# 3) 前景连通域 → 取第2个（按 x 排序：特写/正/侧/后）
fg = ~bgm
seen = np.zeros((ph, pw), dtype=bool)
comps = []
for sy in range(ph):
    for sx in range(pw):
        if fg[sy, sx] and not seen[sy, sx]:
            qq = deque([(sy, sx)]); seen[sy, sx] = True
            pts = []
            while qq:
                y, x = qq.popleft(); pts.append((y, x))
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        ny, nx = y + dy, x + dx
                        if 0 <= ny < ph and 0 <= nx < pw and fg[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True; qq.append((ny, nx))
            if len(pts) > 2000:
                comps.append(pts)
comps.sort(key=lambda pts: sum(p[1] for p in pts) / len(pts))
print("连通域数:", len(comps), "尺寸:", [len(c) for c in comps])
pts = comps[1]  # 正视图
ys = [p[0] for p in pts]; xs = [p[1] for p in pts]
y0, y1, x0, x1 = min(ys), max(ys) + 1, min(xs), max(xs) + 1

# 4) 抠图输出（bgm→透明，内部 bg-like 保留防肚皮破洞）
sub = panel_arr[y0:y1, x0:x1].copy()
sub_bg = bgm[y0:y1, x0:x1]
alpha = np.full(sub.shape[:2], 255, dtype=np.uint8)
alpha[sub_bg] = 0
rgba = np.dstack([sub, alpha])
im = Image.fromarray(rgba, "RGBA")
# 裁到内容 bbox
ys2, xs2 = np.where(alpha > 0)
im = im.crop((int(xs2.min()), int(ys2.min()), int(xs2.max()) + 1, int(ys2.max()) + 1))
im.save(OUT + "/penguin_full.png")
print("penguin:", im.size)

# 5) sheet：9行×2帧 200x200 高190
FRAME = 200
sc = 190.0 / im.height
fw = max(1, int(im.width * sc))
norm = im.resize((fw, 190), Image.LANCZOS)
f1 = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
f1.paste(norm, ((FRAME - fw) // 2, FRAME - 190), norm)
f2 = f1.transpose(Image.FLIP_LEFT_RIGHT)
rows_n = ["idle", "run", "jump", "fall", "attack_light", "attack_heavy", "hurt", "block", "ko"]
sheet = Image.new("RGBA", (FRAME * 2, FRAME * 9), (0, 0, 0, 0))
for i, name in enumerate(rows_n):
    sheet.paste(f1, (0, i * FRAME), f1)
    sheet.paste(f2, (FRAME, i * FRAME), f2)
sheet.save(OUT + "/sheet.png")
meta = {"frame_w": FRAME, "frame_h": FRAME, "anims": {}}
for i, name in enumerate(rows_n):
    meta["anims"][name] = {"row": i, "frames": 2, "fps": 6, "loop": True, "faces_left": False}
with open(OUT + "/sheet.json", "w") as fp:
    json.dump(meta, fp)

# 6) 程序化石头投射物 96x96
S = 96
stone = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(stone)
import math, random
random.seed(7)
cx, cy, R = S // 2, S // 2, 38
pts_s = []
for i in range(9):
    ang = i * math.tau / 9
    rr = R * (0.82 + random.random() * 0.25)
    pts_s.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
d.polygon(pts_s, fill=(128, 124, 118, 255), outline=(70, 66, 62, 255))
# 高光/阴影
d.polygon([(x - 4, y - 6) for x, y in pts_s[:5]], fill=(160, 156, 150, 255))
d.ellipse((cx - 20, cy - 22, cx + 2, cy - 4), fill=(172, 168, 160, 255))
d.ellipse((cx - 6, cy + 8, cx + 26, cy + 30), fill=(100, 96, 90, 255))
stone.save(OUT + "/stone.png")
print("done")
