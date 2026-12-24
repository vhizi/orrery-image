"""Which sound was that? Usage: sound-check.py recording.wav seconds-from seconds-to sounds-folder expected-set expected-sound
Compares that part of the recording with every sound in every set, and exits 1 if the best match isn't the expected one."""
import glob, os, subprocess, sys
import numpy as np

RATE = 11025


def load(path, *extra):
    raw = subprocess.run(["ffmpeg", "-v", "error", *extra, "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True).stdout
    return np.frombuffer(raw, np.float32).astype(float)


wav, start, end, folder, want_set, want = sys.argv[1:7]
raw = np.memmap(wav, np.int16, "r", offset=44)  # read directly: the header has no length until the machine stops
stereo = raw[: len(raw) // 2 * 2].reshape(-1, 2).mean(axis=1) / 32768
part = stereo[int(float(start) * 44100):int(float(end) * 44100)]
heard = np.interp(np.arange(0, len(part), 44100 / RATE), np.arange(len(part)), np.convolve(part, np.ones(4) / 4, "same")) if len(part) else part
if not len(heard) or np.abs(heard).max() < 1e-4:
    sys.exit(f"nothing was heard ({len(heard) / RATE:.1f} s recorded)")
scores = []
for f in glob.glob(folder + "/orrery-*/stereo/*.oga"):
    s = load(f)[: RATE * 3]
    n = 1 << (len(heard) + len(s)).bit_length()
    match = np.fft.irfft(np.fft.rfft(heard, n) * np.conj(np.fft.rfft(s, n)), n)
    energy = np.cumsum(np.concatenate([[0], heard ** 2]))
    last = max(1, len(heard) - len(s) // 2)
    lag = np.arange(last)
    here = energy[np.minimum(lag + len(s), len(heard))] - energy[lag]
    scores.append(((match[:last] / np.sqrt((here + here.max() * 0.01) * (s ** 2).sum())).max(), f.split("/")[-3], os.path.basename(f)[:-4]))
scores.sort(reverse=True)
best = scores[0]
print(f"heard {best[1]} / {best[2]} ({best[0]:.2f}); next {scores[1][1]} / {scores[1][2]} ({scores[1][0]:.2f})")
sys.exit(not (best[0] > 0.5 and best[1] == want_set and best[2] == want))
