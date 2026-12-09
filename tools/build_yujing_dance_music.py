"""Render the six original dance phrases. Requires NumPy and ffmpeg/libvorbis."""
from pathlib import Path
import subprocess

import numpy as np

RATE = 44100
TAU = 2 * np.pi
DEST = Path(__file__).resolve().parents[1] / 'assets/audio/music'
# Each note is (onset in beats, scale degree, length). The pentatonic degree
# runs across octaves so a raised phrase can answer the lower opening.
SCORES = [
    ('jade_sleeves', 16.8, 24, 62, 'flute',
     [(0,0,2),(2,1,.7),(3,2,1),(4,4,2.5),(7,3,1.5),(9,2,.8),(10,3,.7),(11,5,1.5),(13,6,.8),(14,4,1),(15,3,.7),(16,4,2),(18.5,2,1.5),(20.5,1,1),(22,0,1.7)]),
    ('jade_waist_drum', 11.6, 24, 57, 'drum', []),
    ('jade_pipa', 16.4, 24, 60, 'lute',
     [(0,0,.7),(.75,2,.6),(1.5,3,.4),(2,4,1.7),(4,6,.5),(4.5,5,.5),(5,4,.5),(5.5,2,1.2),(7,1,.7),(8,3,2.4),(10.5,4,.4),(11,6,.8),(12,5,1.5),(14,7,2),(16,6,.6),(16.75,4,.6),(17.5,3,.5),(18,2,1),(19.5,5,1),(21,3,.65),(22,2,.5),(22.5,1,.4),(23,0,.9)]),
    ('jade_yangge', 10.4, 16, 62, 'reed',
     [(0,2,.38),(.5,3,.38),(1,4,.42),(1.5,6,.85),(2.5,5,.36),(3,4,.8),(4,3,.38),(4.5,4,.38),(5,3,.38),(5.5,2,.8),(6.5,1,.38),(7,0,.77),(8,4,.4),(8.5,5,.4),(9,6,.35),(9.5,7,.8),(10.5,6,.4),(11,5,.8),(12,3,.42),(12.5,4,.4),(13,6,.8),(14,4,.65),(15,2,.8)]),
    ('jade_parasol', 16., 24, 62, 'silk',
     [(0,0,.5),(.75,1,.35),(1.25,2,.6),(2.25,4,1.4),(4,3,1.),(5.4,1,.45),(6,0,.55),(7,-1,.5),(8,0,.36),(8.5,2,.35),(9,4,.35),(9.5,5,.35),(10,6,.35),(10.5,7,.6),(11.5,5,.55),(12.5,3,1.),(14,1,.6),(15,2,.35),(15.5,4,.35),(16,6,.35),(16.5,7,.35),(17,8,.35),(17.5,6,.35),(18,5,.7),(19.2,4,.8),(20.3,2,.45),(21,1,.9),(22.5,0,1.3)]),
    ('jade_lion', 12., 24, 53, 'lion', []),
]


def render(name, seconds, beats, tonic, voice, notes):
    audio = np.zeros(round(seconds * RATE))
    beat = seconds / beats
    rng = np.random.default_rng(83)

    def put(start, samples):
        at = round(start * RATE)
        if at >= len(audio):
            return
        length = min(len(samples), len(audio) - at)
        audio[at:at + length] += samples[:length]

    def note(start, degree, length, kind, volume):
        scale = [0, 2, 4, 7, 9]
        midi = tonic + 12 * (degree // 5) + scale[degree % 5]
        f = 440 * 2 ** ((midi - 69) / 12)
        t = np.arange(max(2, round(length * beat * RATE))) / RATE
        p = TAU * f * t
        if kind in ('lute', 'silk', 'bass'):
            decay = {'lute': 4.7, 'silk': 3.7, 'bass': 3.1}[kind]
            signal = sum(np.sin(p * h + .13 * h) * np.exp(-decay * t * (1 + .31 * h)) / h
                         for h in range(1, 9)) * np.minimum(1, t * 380)
        else:
            envelope = np.minimum(1, t / .065) * (1 - .15 * t / t[-1])
            phase = p + .12 * np.sin(TAU * 5.8 * t) * np.minimum(1, t * 3)
            overtone = {'flute': .14, 'gourd': .33, 'reed': .46}[kind]
            signal = envelope * (np.sin(phase) + overtone * np.sin(2 * phase) +
                                 overtone * .49 * np.sin(3 * phase))
        signal *= np.minimum(1, (t[-1] - t) / .035) * volume
        put(start * beat, signal)
        put(start * beat + .108, signal * .13)

    def percussion(b, kind, level):
        t = np.arange(round(.37 * RATE)) / RATE
        n = rng.normal(0, 1, len(t))
        if kind == 'wood':
            wave = np.sin(TAU * 830 * t) + .55 * np.sin(TAU * 1240 * t)
            wave *= np.exp(-t * 55)
        elif kind == 'metal':
            wave = sum(np.sin(TAU * f * t) for f in (632, 913, 1275, 1842)) * np.exp(-t * 10) * .35
        else:
            f = 112 if kind == 'skin' else 81
            wave = np.sin(TAU * (f * t + 1.12 * (1 - np.exp(-28 * t)))) * np.exp(-t * 12)
            wave += n * (.25 * np.exp(-t * 80) + .045 * np.exp(-t * 18))
        put(b * beat, level * wave * np.minimum(1, t * 1100))

    for b, degree, length in notes:
        note(b, degree, length, voice, .35)
        if voice == 'lute' and length >= 1.5:
            for onset in np.arange(b + .22, b + length - .15, .22):
                note(onset, degree, .45, voice, .18)
    if voice == 'lion':
        # Sparse wake-up call, two rising rolls into leaps, a bite and three cymbal answers.
        for b in [0,1,2.4,3.2,4.1,5.5,6.4,7,8.3,9.1,10.5,12,13,14.2,15.4,17.1,18.4,19.2,20.2,21.1,22.7]:
            percussion(b, 'low', .95)
        for b in [1.75,2.1,4.6,5.1,6.7,7.3,7.65,7.85,8.05,8.2,12.6,13.25,13.5,13.75,14,14.15,16.7,17.7,18.1,19.7,20.7,21.6,22,22.35,23.5]:
            percussion(b, 'skin', .55)
        for b in [2.4,7,9.1,10.5,15.4,17.1,19.2,20.2,21.1,22.7]:
            percussion(b, 'metal', .59)
    elif voice == 'drum':
        # Same contact score as yujing_score.gd, including the unison last blow.
        left = [1,3,4.5,6,7.5,9,10.5,13,14,16,17,18.5,19.5,20.5,21.5,23]
        right = [.5,2,4,5.5,7,8,10,12.75,13.5,15.75,16.5,18,19,20,21,21.75,23]
        for b in left: percussion(b, 'low', .82 if b % 2 else .68)
        for b in right: percussion(b, 'skin', .70 if b % 2 else .84)
        for b in [0,4,8,13,16,22,23]: percussion(b, 'metal', .18)
    else:
        for i, b in enumerate(range(0, beats, 2)):
            note(b, [-5,-7,-6,-8][i % 4], 1.7, 'bass', .25)
            if voice in ('reed','silk'):
                percussion(b + .5, 'wood', .20)
                percussion(b + 1.5, 'wood', .13)
            elif voice == 'gourd':
                percussion(b + .75, 'low', .17)
            else:
                note(b + 1, [-1,-3,-2,-3][i % 4], .85, 'silk', .17)
    audio[-1024:] *= np.linspace(1, 0, 1024)
    pcm = np.int16(audio * (27700 / max(abs(audio))))
    subprocess.run(['ffmpeg','-loglevel','error','-y','-f','s16le','-ar',str(RATE),
                    '-ac','1','-i','pipe:0','-c:a','libvorbis','-q:a','4',
                    str(DEST / (name + '.ogg'))], input=pcm.tobytes(), check=True)


if __name__ == '__main__':
    for score in SCORES:
        render(*score)

