"""Locking goes from the desktop, through black, to the lock screen. Is there any other picture on the way?
First a photo of the desktop, then the finished lock screen, then every photo in between."""
import sys
import numpy as np
from PIL import Image

def shape(path):  # the part right of the clock, without brightness or contrast, so a half-faded picture still counts
    a = np.asarray(Image.open(path).convert("L").resize((480, 270)), float)[60:190, 300:420]
    a = a - a.mean()
    size = np.sqrt((a * a).sum())
    return a / size if size > 200 else None  # None: flat, so there's no picture

known = [shape(p) for p in sys.argv[1:3]]
if any(k is None for k in known): sys.exit("   the desktop or the lock screen is blank, so this can't tell")
strange = []
for p in sys.argv[3:]:
    s = shape(p)
    if s is not None and max(float((s * k).sum()) for k in known) < 0.6: strange.append(p.rsplit("/", 1)[-1])
if strange: print("   another picture shows in", ", ".join(strange))
sys.exit(bool(strange))
