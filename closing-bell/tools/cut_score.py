"""Print the two adaptive parts against the game's 96 BPM acoustic recording.

Usage: cut_score.py FOLEY_DIR [--masters DIR]
The optional Sound session includes title.wav and night.wav. Without it, keep
both mastered performances and sample the title directly from its game asset.
"""
import argparse
from pathlib import Path
import subprocess

import numpy as np

OUT = Path(__file__).resolve().parents[1] / 'game/audio'
SR = 48000
BEAT = SR * 60 // 96
N = BEAT * 4 * 64


def read(path, filters='anull', channels=1):
    data = subprocess.check_output(['ffmpeg', '-nostdin', '-v', 'error', '-i', str(path),
                                    '-af', filters, '-ar', str(SR), '-ac', str(channels), '-f', 'f32le', '-'])
    return np.frombuffer(data, '<f4').reshape(-1, channels).squeeze()


def write(name, samples):
    print(name, len(samples) / SR, 's, peak', round(float(np.max(abs(samples))), 3))
    subprocess.run(['ffmpeg', '-nostdin', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(SR),
                    '-ac', '2', '-i', '-', '-map_metadata', '-1', '-c:a', 'vorbis', '-strict', '-2',
                    '-b:a', '160k', str(OUT / (name + '.ogg'))], input=samples.astype('<f4').tobytes(), check=True)


def master(path, seconds, filters, automation):
    # Ride the takes by phrase so the bass clarinet doesn't jump out and
    # the break at bar 33 still breathes. Trim just before the next downbeat.
    n = seconds * SR
    take = read(path, filters, 2)
    if len(take) < n:
        raise ValueError(f'{path} is shorter than {seconds}s')
    times, db = zip(*automation)
    gain = np.interp(np.arange(n) / SR, times, db)
    x = take[:n] * (10 ** (gain / 20)).astype('f4')[:, None]
    x[:384] *= np.linspace(0, 1, 384)[:, None]
    x[-1920:] *= np.linspace(1, 0, 1920)[:, None]
    return .92 * np.tanh(x / .92)


def performances(folder):
    title = master(folder / 'title.wav', 48,
                   'highpass=f=34,equalizer=f=1430:t=q:w=0.8:g=-2.7',
                   [(0, 2.7), (8, 2), (14, 2), (16, 3.5), (30, 3.5), (32, 1.4), (46, 2.7)])
    desk = master(folder / 'night.wav', 160,
                  'highpass=f=34,equalizer=f=74:t=q:w=0.85:g=-1.8,treble=f=2300:g=1.8',
                  [(0, 8.6), (18, 8.6), (20, 2.4), (39, 2.4), (40.6, 10.5), (58, 10.5),
                   (60, 7.5), (79, 7.5), (81, 10.8), (98, 10.8), (100, 9), (111, 9),
                   (120, 12.2), (139, 12.2), (140, 10), (152, 12), (158, 12), (160, 8.6)])
    write('opening-bell', title)
    write('ticker-room', desk)


def sample(x, start, seconds, low, high):
    clip = x[round(start * SR):round((start + seconds) * SR)]
    freq = np.fft.rfftfreq(len(clip), 1 / SR)
    band = 1 / (1 + (low / (freq + 1))**12) / (1 + (freq / high)**12)
    clip = np.fft.irfft(np.fft.rfft(clip) * band, n=len(clip))
    return clip / np.max(np.abs(clip))


def hit(track, source, beat, gain, shift=0., pan=0., span=2., attack=.004, release=.044):
    speed = 2**(shift / 12)
    n = min(round(span * SR), int((len(source) - 1) / speed))
    t = np.arange(n)
    signal = np.interp(t * speed, np.arange(len(source)), source)
    envelope = np.minimum(1, np.minimum(t / (SR * attack), (n - t) / (SR * release)))
    at = (round(beat * BEAT) + t) % N
    track[at] += (signal * envelope * gain)[:, None] * np.sqrt([[1-pan, 1+pan]])


def room(dry, delays):
    # Print the room into the loop, including returns across the first beat.
    wet = dry.copy()
    for seconds, level in delays:
        wet += np.roll(dry[:, ::-1], round(SR * seconds), axis=0) * level
    return wet


def tape(foley, theme):
    rng = np.random.default_rng(391)
    paper = sample(read(foley / 'paper.wav'), 0, .18, 1100, 4600)
    brush = sample(read(foley / 'wing.wav'), 0, .37, 570, 8100)
    wood = sample(read(foley / 'stamp.wav'), .019, .109, 80, 1700)
    tooth = sample(read(foley / 'ticker.wav'), .005, .061, 410, 2900)
    part = np.zeros((N, 2), 'f4')
    # Each eight-bar passage leaves different holes for the live brushes.
    beats = [(1, 3), (1.5, 3), (0, 2.55, 3.5), (1.5,), (), (1, 2.5), (0, 1.5, 3), (2.5,)]
    for bar in range(64):
        b, section = 4 * bar, bar // 8
        for k in beats[section]:
            if bar % 4 == 3 and k >= 2: continue
            t = b + k + rng.uniform(-.022, .015)
            hit(part, wood, t, rng.uniform(.042, .085), -8, -.08)
            hit(part, paper, t+.025, .029, rng.uniform(-5, 2), .22)
        if bar % 4 == 2 or (section in (0, 2, 6) and bar % 2 == 1):
            hit(part, brush, b+2.6, .033, -4, -.37, attack=.064, release=.21)
        if bar % 8 in (3, 7):
            for i, k in enumerate([2.54, 3, 3.53]):
                hit(part, tooth, b+k, .054-.009*i, -8+3*i, .24)
    # The vibraphone from the title answers gaps in the piano part. Let the
    # clarinet and guitar take entire choruses without another lead on top.
    vibes = sample(theme, 18.02, 1.05, 530, 4300)
    for bar, notes in [
        (1, [(1.5, 69), (2, 65)]), (3, [(.5, 67), (1.5, 62), (3, 63)]),
        (5, [(1, 66), (2.5, 61)]), (7, [(0, 64), (1.5, 61), (3, 57)]),
        (11, [(2.5, 62), (3, 65)]), (15, [(1, 57), (2, 62)]),
        (18, [(2, 70), (3.5, 65)]), (21, [(1.5, 61), (2, 65), (3, 63)]),
        (23, [(.5, 58), (1.5, 61)]), (29, [(2, 64), (2.5, 60)]),
        (37, [(1, 63)]), (43, [(2.5, 69), (3, 65)]), (47, [(1, 65), (2, 60)]),
        (55, [(2, 64), (3.5, 61)]), (57, [(0, 69), (1.5, 64), (3, 62)]),
        (61, [(.5, 65), (2, 64)]), (63, [(1.5, 57), (3, 61)])]:
        for k, key in notes:
            hit(part, vibes, bar*4+k, .086, key-74.1, -.24, 1.25, .019, .6)
    return room(part, [(.065, .11), (.112, .07), (.469, .13), (.9375, .065)])


def margin(foley, theme):
    # A darker register of the same muted horn, swelling into the gaps.
    horn = sample(theme, 36.34, 1.38, 182, 940)
    pulse = sample(read(foley / 'loss.wav'), 0, .39, 45, 130)
    swell = sample(read(foley / 'wing.wav'), .016, .39, 280, 3800)[::-1]
    part = np.zeros((N, 2), 'f4')
    # Two bars per pitch. The line moves against the bass on the recording.
    line = [45, 43, 42, 40, 45, 43, 42, 38, 46, 49, 48, 46, 50, 43, 45, 40,
            45, 41, 44, 42, 45, 48, 46, 41, 47, 45, 44, 40, 45, 41, 40, 37]
    for i, key in enumerate(line):
        b = i * 8
        hit(part, horn, b+.55, .129, key-56, .14, 2.55, .68, .83)
        hit(part, horn, b+4, .108, key-55.94, -.34, 2.4, .87, 1.)
        # Repeat the octave in uneven groups, then leave one phrase open.
        groups = [(1.5, 3, 5.5), (1, 3.5, 5, 5.5, 7), (0, 1.5, 3.5, 4.5, 6), (2,)]
        for k in groups[i % 4]:
            hit(part, horn, b+k, .061, key-44, -.26, .37, .046, .26)
        if i % 4 in (1, 3):
            hit(part, swell, b+6.54, .046, -13, .21, attack=.34, release=.21)
        for k in [(0, .59, 4, 6.5), (0, 2.5, 4, 4.56), (0, 3.5, 4), (0, .55, 2.5, 4, 6)][i%4]:
            hit(part, pulse, b+k, .211 if k in (0, 4) else .136, -8, span=.33, release=.2)
    return room(part, [(.073, .18), (.138, .11), (.3125, .08), (.9375, .10)])


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('foley', type=Path)
    parser.add_argument('--masters', type=Path)
    args = parser.parse_args()
    if args.masters:
        performances(args.masters)
    title = read(OUT / 'opening-bell.ogg')
    write('fast-tape', tape(args.foley, title))
    write('margin-call', margin(args.foley, title))
