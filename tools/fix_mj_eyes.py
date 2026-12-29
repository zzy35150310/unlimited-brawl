#!/usr/bin/env python3
# 修复 Mj 眼睛透明洞：封闭透明区（非背景连通）填白色，再重建战斗 sheet
from PIL import Image
import numpy as np
from collections import deque
import json

SRC = "/Users/zzy/Documents/trae_projects/1/unlimited-brawl/assets/ui/mj_guide.png"
OUT = "/Users/zzy/Documents/trae_projects/1/unlimited-brawl/assets/fighters/mj/sheet.png"
META = "/Users/zzy/Documents/trae_projects/1/unlimited-brawl/assets/fighters/mj/sheet.json"

img = Image.open(SRC).convert("RGBA")
arr = np.array(img)
h, w = arr.shape[:2]
alpha = arr[:, :, 3]
trans = alpha < 40

# 从边缘洪泛标记背景透明区
bg = np.zeros((h, w), dtype=bool)
q = deque()
for x in range(w):
    for y in (0, h - 1):
        if trans[y, x] and not bg[y, x]:
            bg[y, x] = True; q.append((y, x))
for y in range(h):
    for x in (0, w - 1):
        if trans[y, x] and not bg[y, x]:
            bg[y, x] = True; q.append((y, x))
while q:
    y, x = q.popleft()
    for dy, dx in ((1,0),(-1,0),(0,1),(0,-1)):
        ny, nx = y + dy, x + dx
        if 0 <= ny < h and 0 <= nx < w and trans[ny, nx] and not bg[ny, nx]:
            bg[ny, nx] = True; q.append((ny, nx))

holes = trans & ~bg
print("洞像素数:", int(holes.sum()))
# 填白
arr[holes] = (255, 255, 255, 255)
fixed = Image.fromarray(arr, "RGBA")
fixed.save(SRC)  # 原地修复立绘

# 重建 sheet：h=190 → 200x200 9行×2帧（第二帧镜像）
FRAME = 200
bbox = fixed.getbbox()
cut = fixed.crop(bbox)
sc = 190.0 / cut.height
fw = max(1, int(cut.width * sc))
norm = cut.resize((fw, 190), Image.LANCZOS)
f1 = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
f1.paste(norm, ((FRAME - fw) // 2, FRAME - 190), norm)
f2 = f1.transpose(Image.FLIP_LEFT_RIGHT)
rows = ["idle", "run", "jump", "fall", "attack_light", "attack_heavy", "hurt", "block", "ko"]
sheet = Image.new("RGBA", (FRAME * 2, FRAME * 9), (0, 0, 0, 0))
for i, name in enumerate(rows):
    sheet.paste(f1, (0, i * FRAME), f1)
    sheet.paste(f2, (FRAME, i * FRAME), f2)
sheet.save(OUT)
meta = {"frame_w": FRAME, "frame_h": FRAME, "anims": {}}
for i, name in enumerate(rows):
    meta["anims"][name] = {"row": i, "frames": 2, "fps": 6, "loop": True, "faces_left": False}
with open(META, "w") as fp:
    json.dump(meta, fp)
print("sheet 重建完成")
