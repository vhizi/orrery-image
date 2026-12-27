"""Is this cursor drawn with its click point exactly where the pointer is?
Usage: cursor-check.py without.png with.png cursor-file size x y   -> prints the frame seen and how far off it is; exit 1 if off"""
import struct, sys
import numpy as np
from PIL import Image

without, with_, path, size, x, y = sys.argv[1:7]
size, x, y = int(size), int(x), int(y)
data = open(path, "rb").read()
frames = []
for i in range(struct.unpack("<I", data[12:16])[0]):
    kind, nominal, at = struct.unpack("<III", data[16 + 12 * i:28 + 12 * i])
    if kind == 0xFFFD0002 and nominal == size:
        w, h, hx, hy, _ = struct.unpack("<5I", data[at + 16:at + 36])
        frames.append((hx, hy, np.frombuffer(data[at + 36:at + 36 + 4 * w * h], np.uint8).reshape(h, w, 4).astype(float)))
a, b = (np.asarray(Image.open(p).convert("RGB")).astype(float) for p in (without, with_))
r = 110
box = (slice(max(0, y - r), y + r), slice(max(0, x - r), x + r))
oy, ox = box[0].start, box[1].start
seen, bare = b[box], a[box]
nothing = np.abs(seen - bare).mean()
best = None
for n, (hx, hy, img) in enumerate(frames):  # stored as premultiplied blue, green, red, alpha
    rgb, alpha = img[..., 2::-1], img[..., 3:] / 255
    for dy in range(-5, 6):
        for dx in range(-5, 6):
            top, left = y - hy + dy - oy, x - hx + dx - ox
            t, l = max(0, -top), max(0, -left)
            part = (slice(top + t, min(top + img.shape[0], seen.shape[0])), slice(left + l, min(left + img.shape[1], seen.shape[1])))
            ph, pw = part[0].stop - part[0].start, part[1].stop - part[1].start
            want = bare.copy()
            want[part] = bare[part] * (1 - alpha[t:t + ph, l:l + pw]) + rgb[t:t + ph, l:l + pw]
            wrong = np.abs(seen - want).mean()
            if best is None or wrong < best[0]:
                best = (wrong, dx, dy, n)
wrong, dx, dy, n = best
fine = nothing > 0 and wrong < nothing * 0.25 and abs(dx) <= 1 and abs(dy) <= 1
print(f"frame {n} off by {dx},{dy}; {100 * (1 - wrong / nothing) if nothing else 0:.0f}% of it explained")
sys.exit(not fine)
