"""Cut game horns from two CC0 field recordings: python3 tools/build_horns.py genel.wav krissyeliot.wav

The button must answer at once, so each file starts at the attack; a loop inside the held note lets
the horn sound for as long as the button is down. Copy the printed
loop points into scripts/vehicle_audio.gd."""
import subprocess, sys
import numpy as np
RATE = 32000
def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).copy()
def cut(path, begin, end, first, last, name):
    note = load(path)[int(begin*RATE):int(end*RATE)]
    level = np.sqrt(np.convolve(note**2, np.ones(160)/160, "same"))
    note = note[int(np.argmax(level > level.max()*0.2)):]
    a = int(first*RATE)
    a += int(np.argmax((note[a:a+400] <= 0) & (note[a+1:a+401] > 0)))
    width = 1200
    template = note[a-width:a+width]
    best, b = -1.0, 0
    for at in range(int((last-0.25)*RATE), int(last*RATE)):
        part = note[at-width:at+width]
        score = float(np.dot(part, template)/np.sqrt(np.dot(part, part)*np.dot(template, template)))
        if score > best:
            best, b = score, at
    # A short crossfade before the loop end hides what little differs.
    fade = np.linspace(0, 1, 640)
    note[b-640:b] = note[b-640:b]*np.cos(fade*np.pi/2)**2+note[a-640:a]*np.sin(fade*np.pi/2)**2
    note = note[:b+64]
    note[:24] *= np.linspace(0, 1, 24)
    note *= 0.8/np.abs(note).max()
    pcm = (note*32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(RATE), "-ac", "1", "-i", "-", f"assets/audio/{name}.wav"], input=pcm, check=True)
    print(name, "loop", a, b, "match", round(best, 3), "seconds", round(len(note)/RATE, 2))
    return [a, b]
loops = {"horn_small": cut(sys.argv[1], .82, 1.7, .22, .80, "horn_small"), "horn_large": cut(sys.argv[2], 1.08, 3.05, .3, 1.7, "horn_large")}
print(loops)
