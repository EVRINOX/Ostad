#!/usr/bin/env python3
"""Street calls ("এই অটো!", "এই রিকশা!") from the Mimic 3 Bengali multi-speaker voice.

Voice: MycroftAI/mimic3-voices bn/multi_low (CC BY-SA 4.0), trained on OpenSLR 37 and CMU Indic recordings.
Usage: python3 tools/build_calls.py VOICE_DIR   (bn-multi_low.onnx + tokens.txt; needs onnxruntime, scipy, soundfile)
Synthetic speech, not recordings of people on the street. Replace any clip in assets/audio/calls with a
real recording of the same name whenever one is available.
"""
import sys
from pathlib import Path
import numpy as np
import onnxruntime
import soundfile
from scipy.signal import butter, sosfilt, resample_poly

SR = 22050
OUT = Path(__file__).resolve().parent.parent / 'assets/audio/calls'
SAY = {'auto': 'ˌei ˈɔʈo', 'auto_twice': 'ˈɔʈo, ˌei ˈɔʈo', 'cng': 'ˌei ʃˈiendʒi', 'rickshaw': 'ˈeːi ɾˈikʃaː', 'going': 'ˈeːi mˈama, dʒˈabeːn'}
# clip: phrase, speaker, seed, quickening. Takes were picked by feeding them back to a speech recogniser.
CLIPS = {'auto_m1': ('auto', 6, 2, 1.08), 'auto_m3': ('auto', 10, 2, 1.18),
         'auto_m4': ('auto_twice', 1, 2, 1.14), 'auto_m5': ('auto_twice', 4, 1, 1.16), 'auto_m6': ('auto_twice', 8, 2, 1.14), 'auto_m7': ('auto_twice', 6, 2, 1.06),
         'cng_m1': ('cng', 6, 1, 1.08), 'cng_m2': ('cng', 10, 1, 1.16), 'going_m1': ('going', 1, 0, 1.12), 'going_m2': ('going', 10, 0, 1.2),
         'rickshaw_m1': ('rickshaw', 6, 0, 1.08), 'rickshaw_m2': ('rickshaw', 8, 0, 1.18), 'rickshaw_m3': ('rickshaw', 3, 0, 1.18), 'rickshaw_m4': ('rickshaw', 12, 0, 1.3),
         'auto_f1': ('auto_twice', 13, 0, 1.06), 'auto_f2': ('auto_twice', 0, 0, 1.03), 'rickshaw_f1': ('rickshaw', 13, 0, 1.06), 'rickshaw_f2': ('rickshaw', 0, 0, 1.03)}


def speak(session, table, phonemes, speaker, seed):
    long = 'ː' in phonemes
    ids = [1, 0]
    for i, word in enumerate(phonemes.split(' ')):
        ids += [6, 0] if i else []
        for symbol in word:
            ids += [table[symbol], 0]
    ids += [5, 0, 2]
    onnxruntime.set_seed(seed)
    wave = session.run(None, {'input': np.array([ids], np.int64), 'input_lengths': np.array([len(ids)], np.int64),
                              'scales': np.array([.55, 1.0 if long else .92, .6], np.float32), 'sid': np.array([speaker], np.int64)})[0].squeeze()
    return wave / abs(wave).max()


def street(wave, quick):
    level = np.sqrt(np.convolve(wave ** 2, np.ones(400) / 400, 'same'))
    loud = np.flatnonzero(level > .025)
    wave = wave[max(0, loud[0] - 500):loud[-1] + 1500]
    # A raised voice: a little higher and faster, pressed, with the chest and hiss taken off.
    wave = resample_poly(wave, 100, int(round(100 * quick)))
    wave = sosfilt(butter(2, [230, 6200], 'band', fs=SR, output='sos'), wave)
    wave += .8 * sosfilt(butter(1, [1100, 3400], 'band', fs=SR, output='sos'), wave)
    wave = np.tanh(wave / abs(wave).max() * 2.2)
    # First reflections from the house fronts across the road.
    wave = np.concatenate([wave, np.zeros(int(.35 * SR))])
    wet = wave.copy()
    r = np.random.default_rng(4)
    for delay, gain in ((.021, .16), (.034, .13), (.052, .10), (.079, .07), (.118, .045), (.171, .028)):
        d = int((delay + r.uniform(-.002, .002)) * SR)
        wet[d:] += gain * wave[:-d]
    fade = int(.05 * SR)
    wet[-fade:] *= np.linspace(1, 0, fade)
    return wet / abs(wet).max() * .82


if __name__ == '__main__':
    voice = Path(sys.argv[1])
    table = {}
    for line in (voice / 'tokens.txt').read_text(encoding='utf8').splitlines():
        symbol, number = line.rsplit(' ', 1)
        table[symbol] = int(number)
    session = onnxruntime.InferenceSession(str(voice / 'bn-multi_low.onnx'))
    OUT.mkdir(parents=True, exist_ok=True)
    for name, (phrase, speaker, seed, quick) in CLIPS.items():
        clip = street(speak(session, table, SAY[phrase], speaker, seed), quick)
        soundfile.write(OUT / f'{name}.ogg', clip, SR, format='OGG', subtype='VORBIS')
        print(name, round(len(clip) / SR, 2), 's')
