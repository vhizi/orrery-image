# The Deep space boot score: Orrery's start-up sound, as separate cues a small player times to what's on screen.
#
#   python3 bootscore.py      (numpy, scipy, ffmpeg with libvorbis; uses sounds.py's helpers)
#
# Writes kde/sounds/orrery-deep-space/ (cues as .oga, plus cues.json saying when each plays) and
# preview/sounds/deep-space-*.oga, two full start-ups (nothing new; a friend online and a price drop).
# Original, in the spirit of a space-film score: a deep pad swell, dry woody clock ticks, glass notes for the nine areas
# in a large, slightly dulled room, and an open pad chord leaning hopeful as the map opens. (First version was organ; too organ-y.)
import json, os, shutil
import numpy as np
from sounds import SR, t_, lp, hp, bp, reverb, write_oga, rng

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(BASE, 'kde', 'sounds', 'orrery-deep-space')
PREV = os.path.join(BASE, 'preview', 'sounds')

# The nine areas' notes: C major pentatonic across two octaves, as on the canvas's playable boot board
NOTE = {'now': 261.63, 'library': 293.66, 'store': 329.63, 'systems': 392.0, 'assistant': 440.0,
        'history': 523.25, 'captures': 587.33, 'comms': 659.25, 'media': 783.99}
CLOCKWISE = ['library', 'store', 'systems', 'assistant', 'history', 'captures', 'comms', 'media']  # from top centre

def pad(f, d, vol=1.0, attack=1.0, release=2.0, bright=1800):
    """A soft analogue-style pad: detuned saw-like voices, gently filtered, with a slow shimmer. Not an organ."""
    t = t_(d + release)
    x = np.zeros_like(t)
    for det in (-0.004, -0.0015, 0.0, 0.0015, 0.004):
        ph = rng.uniform(0, 6.28)
        for k in range(1, 14):
            if f * k > bright * 2.5:
                break
            x += np.sin(2 * np.pi * f * k * (1 + det) * t + ph * k) / (k ** 1.3)
    x /= 6
    x *= 0.85 + 0.15 * np.sin(2 * np.pi * 0.23 * t + rng.uniform(0, 6.28))
    e = np.ones_like(t)
    na = int(attack * SR); e[:na] = np.sin(np.linspace(0, np.pi / 2, na)) ** 2
    nd = int(d * SR)
    if len(t) > nd:
        e[nd:] *= np.exp(-np.linspace(0, 5, len(t) - nd))
    return lp(x, bright) * e * vol

def glass(f, vol=1.0, ring=2.5):
    """A struck glass or celesta-like tone: a soft mallet, slightly inharmonic overtones that fade first."""
    t = t_(ring)
    x = np.zeros_like(t)
    for ratio, amp, decay in ((1, 1.0, 1.6), (2.0, 0.35, 2.6), (3.0, 0.12, 4.0), (4.07, 0.08, 6.0), (5.4, 0.04, 9.0)):
        x += amp * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t * decay * (1.6 / ring))
    a = int(0.006 * SR); x[:a] *= np.linspace(0, 1, a)
    return lp(x, 6000) * vol

def tick(vol=1.0):
    """A dry woody clock tick."""
    t = t_(0.12)
    knock = np.sin(2 * np.pi * 1850 * t) * np.exp(-t * 90) + 0.5 * np.sin(2 * np.pi * 3100 * t) * np.exp(-t * 140)
    click = bp(rng.standard_normal(len(t)), 2000, 6000) * np.exp(-t * 300) * 0.4
    return (knock + click) * vol

def stereo(x, pan=0.5):
    return np.array([x * np.cos(pan * np.pi / 2), x * np.sin(pan * np.pi / 2)])

def place(dst, src, at):
    s = int(at * SR)
    n = min(dst.shape[1] - s, src.shape[1])
    if n > 0:
        dst[:, s:s + n] += src[:, :n]

def room(y, mix=0.5):
    return reverb(y, 4.5, mix, 3000)

def finish(y, peak_db=-3.0, fade=0.6):
    a = np.abs(y).max()
    if a > 0:
        y = y * (10 ** (peak_db / 20) / a)
    n = int(fade * SR)
    y[:, -n:] *= np.linspace(1, 0, n)
    return y

def cue_swell():
    """Audio comes up: a deep pad swelling under the mark with a sub underneath, like a ship's systems waking."""
    y = np.zeros((2, int(9 * SR)))
    t = t_(6.5)
    sub = np.sin(2 * np.pi * 32.7 * t) * np.sin(np.linspace(0, np.pi, len(t))) ** 1.5 * 0.5
    place(y, stereo(sub, 0.5), 0)
    place(y, stereo(pad(65.41, 5.0, 0.8, attack=3.0, release=2.5, bright=500), 0.4), 0)
    place(y, stereo(pad(98.0, 4.2, 0.45, attack=3.0, release=2.5, bright=700), 0.6), 0.8)
    return finish(room(y, 0.45), -6)

def cue_tick():
    return finish(room(stereo(tick(), 0.5), 0.12), -10, 0.05)

def cue_orbit():
    """Planets start orbiting: a rising run of glass notes."""
    y = np.zeros((2, int(5 * SR)))
    for i, semi in enumerate((0, 7, 12, 16, 19)):
        place(y, stereo(glass(523.25 * 2 ** (semi / 12), 0.5, 2.5), 0.25 + 0.12 * i), i * 0.14)
    return finish(room(y, 0.55), -9)

def cue_waiting(seconds=32.0):
    """"Boot the Ninefold" waiting: slow pad chords that breathe with the mark, seamless when repeated."""
    n = int(seconds * SR)
    t = np.arange(n) / SR
    y = np.zeros((2, n))
    chords = [(65.41, 196.0, 329.63), (73.42, 220.0, 293.66), (65.41, 196.0, 392.0), (55.0, 164.81, 329.63)]
    seg = seconds / len(chords)
    for i, ch in enumerate(chords):
        for j, f in enumerate(ch):
            x = pad(f, seg + 1.5, 0.35 if j else 0.5, attack=2.5, release=2.0, bright=900 + 300 * j)
            place(y, stereo(x, 0.35 + 0.15 * j), i * seg - 0.75 if i else 0)
        place(y, stereo(glass(ch[2] * 2, 0.12, 4.0), 0.7), i * seg + seg * 0.5)  # a faint distant bell each chord
    y *= 0.85 + 0.15 * np.sin(2 * np.pi * t / 4.0)
    y = room(y, 0.6)[:, :n + int(4.5 * SR)]
    tail = y[:, n:]
    y = y[:, :n]
    y[:, :tail.shape[1]] += tail
    return y * (10 ** (-12 / 20) / np.abs(y).max())

def cue_flash():
    """The flash of all nine: a bright glass chord over a quick pad bloom."""
    y = np.zeros((2, int(4 * SR)))
    for j, f in enumerate((261.63, 392.0, 523.25, 783.99, 1174.66)):
        place(y, stereo(glass(f, 0.5, 3.0), 0.2 + 0.15 * j), 0)
    place(y, stereo(pad(130.81, 0.4, 0.4, attack=0.05, release=2.0, bright=2500), 0.5), 0)
    return finish(room(y, 0.5), -4)

def cue_area(name, full):
    """One area's tone: a glass note, fuller and longer when something is waiting there."""
    f = NOTE[name]
    x = glass(f, 1.0 if full else 0.45, 2.4 if full else 1.4)
    if full:
        o = glass(f * 2, 0.3, 1.8)
        x[:len(o)] += o
    return finish(room(stereo(x, 0.35 + 0.3 * (list(NOTE).index(name) / 8)), 0.5), -5 if full else -13, 0.2)

def cue_unfold():
    """The unfold: a soft whoosh into a warm, open pad chord leaning hopeful, with a few glass notes on top."""
    y = np.zeros((2, int(7 * SR)))
    n = int(1.2 * SR)
    w = bp(rng.standard_normal(n), 250, 1800) * np.sin(np.linspace(0, np.pi, n)) ** 2 * 0.1
    place(y, np.array([w, w[::-1]]), 0)
    for j, f in enumerate((65.41, 130.81, 196.0, 293.66, 392.0)):
        place(y, stereo(pad(f, 2.6, 0.45, attack=0.7, release=3.0, bright=1400 + 300 * j), 0.25 + 0.12 * j), 0.6)
    for i, f in enumerate((587.33, 783.99, 1174.66)):
        place(y, stereo(glass(f, 0.25, 3.0), 0.3 + 0.2 * i), 0.9 + i * 0.22)
    return finish(room(y, 0.55), -5, 1.2)

def sequence(waiting, checks=6):
    """A whole start-up as the player would time it: swell, ticks, orbit chime, a short wait, the press, unfold."""
    cues = {}
    y = np.zeros((2, int(30 * SR)))
    place(y, cue_swell(), 0)
    for i in range(checks):
        place(y, cue_tick(), 1.2 + i * 0.45)
    place(y, cue_orbit(), 4.2)
    w = cue_waiting()
    place(y, w[:, :int(5 * SR)] * np.linspace(0, 1, int(5 * SR)) ** 0.5, 5.5)
    press = 11.0
    place(y, cue_flash(), press + 0.35)
    order = ['now'] + waiting + [a for a in CLOCKWISE if a not in waiting]
    at = press + 0.9
    for a in order:
        full = a in waiting or a == 'now'
        place(y, cue_area(a, full), at)
        at += 0.28 if full else 0.16
    place(y, cue_unfold(), at + 0.1)
    return finish(y[:, :int((at + 7) * SR)], -2, 1.5)

def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(OUT); os.makedirs(PREV, exist_ok=True)
    files = {'swell': cue_swell(), 'tick': cue_tick(), 'orbit': cue_orbit(), 'waiting-loop': cue_waiting(),
             'flash': cue_flash(), 'unfold': cue_unfold()}
    for a in NOTE:
        files[f'area-{a}-waiting'] = cue_area(a, True)
        files[f'area-{a}-quiet'] = cue_area(a, False)
    for k, y in files.items():
        write_oga(os.path.join(OUT, f'{k}.oga'), y)
    json.dump({
        'about': 'Deep space boot score. The player starts it when the audio system is up and times each cue to the screen.',
        'cues': [
            {'cue': 'swell.oga', 'when': 'audio comes up, under the mark'},
            {'cue': 'tick.oga', 'when': 'each system check as it passes'},
            {'cue': 'orbit.oga', 'when': 'the planets start orbiting'},
            {'cue': 'waiting-loop.oga', 'when': 'while "Boot the Ninefold" waits (first run only); loops seamlessly; fade in 2 s, out 0.3 s'},
            {'cue': 'flash.oga', 'when': 'the flash of all nine, after one silent beat on the black'},
            {'cue': 'area-<id>-waiting.oga / area-<id>-quiet.oga', 'when': 'each area as it lights, in the light-up order; waiting = something new there'},
            {'cue': 'unfold.oga', 'when': 'the grid opens into the map'},
        ],
        'areas': NOTE,
        'later': 'Each area keeps its note: gliding into an area plays its quiet tone very softly. Juno\'s own motif comes at naming.',
    }, open(os.path.join(OUT, 'cues.json'), 'w'), indent=2)
    write_oga(os.path.join(PREV, 'deep-space-quiet.oga'), sequence([]))
    write_oga(os.path.join(PREV, 'deep-space-friend-and-deal.oga'), sequence(['comms', 'store']))
    print('wrote', len(files), 'cues and two previews')

if __name__ == '__main__':
    main()
