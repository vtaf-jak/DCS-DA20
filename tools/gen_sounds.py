"""
Synthesizes the DA20-C1 cockpit sound set (seamless loops) and writes DCS sound definitions.

  Sounds/Effects/Aircrafts/DA20-C1/<name>.ogg
  Sounds/sdef/Aircrafts/DA20-C1/<name>.sdef

The engine itself comes from recordings (tools/gen_engine_sounds.py). All noise is filtered circularly, so loops are
seamless.
"""
import os
import sys
import subprocess
import numpy as np

SR = 44100
_BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.join(_BASE, "DA20-C1", "Sounds") if os.path.isdir(os.path.join(_BASE, "DA20-C1")) else os.path.join(_BASE, "mod", "DA20-C1", "Sounds")
OUT_FX = os.path.join(ROOT, "Effects", "Aircrafts", "DA20-C1")
OUT_SDEF = os.path.join(ROOT, "sdef", "Aircrafts", "DA20-C1")
TMP = "/tmp/da20_snd"
rng = np.random.default_rng(20)


def circ_filter(x, lo=None, hi=None, tilt=0.0):
    """band-limit x circularly (seamless loop); tilt = dB/octave slope above 100 Hz"""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo:
        g *= 1 / np.sqrt(1 + (lo / np.maximum(f, 1e-3)) ** 4)
    if hi:
        g *= 1 / np.sqrt(1 + (f / hi) ** 4)
    if tilt:
        g *= (np.maximum(f, 100) / 100) ** (tilt / 6.02)
    return np.fft.irfft(X * g, len(x))


def noise(n, lo=None, hi=None, tilt=0.0):
    return circ_filter(rng.standard_normal(n), lo, hi, tilt)


def norm(x, peak=0.9):
    return x * (peak / (np.max(np.abs(x)) + 1e-12))


def pulse_train(n, times, shape):
    """place 'shape' at each time (seconds) circularly"""
    out = np.zeros(n)
    L = len(shape)
    for t in times:
        i = int(round(t * SR)) % n
        end = i + L
        if end <= n:
            out[i:end] += shape
        else:
            k = n - i
            out[i:] += shape[:k]
            out[:end - n] += shape[k:]
    return out


def resonator(x, freq, q):
    """2-pole resonator applied circularly via FFT"""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    w = f / freq
    h = 1.0 / np.sqrt((1 - w ** 2) ** 2 + (w / q) ** 2)
    return np.fft.irfft(X * h, len(x))


def engine(rpm, cycles, roughness, bright):
    cyc = 120.0 / rpm                      # one 4-stroke cycle = 2 revolutions
    dur = cyc * cycles
    n = int(round(dur * SR))
    t = np.arange(n) / SR
    # exhaust pulse: sharp attack, ~12 ms decay, filtered noise + low thump
    L = int(0.035 * SR)
    tt = np.arange(L) / SR
    out = np.zeros(n)
    gains = [1.0, 0.93, 1.06, 0.97]
    offs = [0.0, 0.004, -0.003, 0.002]
    for c in range(4):
        times = []
        for k in range(cycles):
            jitter = rng.normal(0, roughness * 0.002)
            times.append(k * cyc + c * cyc / 4 + offs[c] * cyc + jitter)
        env = np.exp(-tt / 0.010) * (1 - np.exp(-tt / 0.0006))
        burst = (rng.standard_normal(L) * 0.6 + np.sin(2 * np.pi * 95 * tt)) * env * gains[c]
        out += pulse_train(n, times, burst)
    # exhaust stack / cowl resonances
    ex = 0.6 * resonator(out, 180, 3.0) + 0.35 * resonator(out, 420, 4.0) + bright * resonator(out, 1100, 5.0) + 0.2 * out
    # crankshaft / firing harmonics (tonal backbone)
    f1 = rpm / 60.0
    tone = sum(a * np.sin(2 * np.pi * h * f1 * t + p) for h, a, p in
               [(1, 0.10, 0.3), (2, 0.55, 0.0), (4, 0.30, 1.1), (6, 0.16, 2.0), (8, 0.09, 0.7), (0.5, 0.06, 0.4)])
    # propeller blade-pass (2 blades) with 'thwup' modulation
    bp = 2 * f1
    prop = 0.35 * np.sin(2 * np.pi * bp * t) + 0.15 * np.sin(2 * np.pi * 2 * bp * t + 0.5)
    prop *= (0.7 + 0.3 * np.sin(2 * np.pi * f1 * t))
    mech = noise(n, 1500, 6000) * 0.05 * (0.6 + 0.4 * np.sin(2 * np.pi * 2 * f1 * t) ** 2)   # valvetrain tick
    y = norm(ex) * 0.75 + norm(tone) * 0.45 + norm(prop) * 0.35 + mech
    y = circ_filter(y, 18, 9000)
    return norm(y, 0.85)


def prop_wind():
    n = SR * 4
    t = np.arange(n) / SR
    w = noise(n, 60, 2500, tilt=-3.0)
    gust = 1 + 0.15 * np.sin(2 * np.pi * 0.5 * t) + 0.08 * np.sin(2 * np.pi * 1.25 * t + 1)
    hiss = noise(n, 1500, 7000) * 0.25
    return norm(w * gust + hiss, 0.8)


def starter():
    n = SR * 2
    t = np.arange(n) / SR
    crank_rpm = 180.0
    comp = 2 * crank_rpm / 60.0                              # 6 compression strokes per second
    am = 0.55 + 0.45 * np.abs(np.sin(np.pi * comp * t)) ** 0.6
    whine = sum(a * np.sin(2 * np.pi * f * t) for f, a in [(380, 0.5), (760, 0.25), (1140, 0.12), (95, 0.3)])
    whine_fm = np.sin(2 * np.pi * 380 * t + 6 * np.sin(2 * np.pi * comp * t))
    gear = noise(n, 800, 4000) * 0.25
    thump = np.sin(2 * np.pi * 45 * t) * np.maximum(0, np.sin(2 * np.pi * comp * t)) ** 6
    y = (whine * 0.6 + whine_fm * 0.3 + gear) * am + thump * 0.8
    return norm(circ_filter(y, 30, 8000), 0.8)


def stall_horn():
    n = SR
    t = np.arange(n) / SR
    f0 = 760.0
    saw = sum(np.sin(2 * np.pi * k * f0 * t) / k for k in range(1, 9))
    y = resonator(saw, 2300, 4) * 0.4 + saw * 0.6
    y *= 1 + 0.05 * np.sin(2 * np.pi * 9 * t)
    return norm(circ_filter(y, 200, 9000), 0.8)


def motor(f0, n_s=1.0, grind=0.2):
    n = int(SR * n_s)
    t = np.arange(n) / SR
    y = sum(a * np.sin(2 * np.pi * h * f0 * t + h) for h, a in [(1, 0.6), (2, 0.35), (3, 0.2), (5, 0.1), (8, 0.05)])
    y += noise(n, 500, 5000) * grind
    y *= 1 + 0.1 * np.sin(2 * np.pi * (f0 / 25) * t)
    return norm(circ_filter(y, 60, 9000), 0.75)


def fuel_pump():
    n = SR
    t = np.arange(n) / SR
    tick = pulse_train(n, np.arange(0, 1, 1 / 24.0), np.exp(-np.arange(int(0.006 * SR)) / (0.0012 * SR)) *
                       rng.standard_normal(int(0.006 * SR)))
    hum = 0.3 * np.sin(2 * np.pi * 120 * t) + 0.15 * np.sin(2 * np.pi * 240 * t)
    y = resonator(tick, 1800, 3) * 0.5 + hum + noise(n, 300, 3000) * 0.08
    return norm(circ_filter(y, 60, 8000), 0.7)


def avionics_fan():
    n = SR * 2
    t = np.arange(n) / SR
    y = noise(n, 400, 5000, tilt=-2) + 0.25 * np.sin(2 * np.pi * 210 * t) + 0.1 * np.sin(2 * np.pi * 420 * t)
    return norm(y, 0.6)


def gyro():
    n = SR * 2
    t = np.arange(n) / SR
    y = 0.6 * np.sin(2 * np.pi * 2400 * t) + 0.2 * np.sin(2 * np.pi * 4800 * t) + noise(n, 1500, 6000) * 0.15
    y *= 1 + 0.08 * np.sin(2 * np.pi * 3 * t)
    return norm(y, 0.5)


def ground_roll():
    n = SR * 3
    y = noise(n, 20, 220, tilt=-2)
    bumps = pulse_train(n, rng.uniform(0, 3, 14), np.hanning(int(0.06 * SR)) * 1.5)
    y = y * (1 + 0.5 * circ_filter(bumps, None, 30)) + resonator(bumps, 60, 2) * 0.3
    y += noise(n, 400, 2500) * 0.1                       # tyre / gear rattle
    return norm(y, 0.8)


def click():
    L = int(0.05 * SR)
    t = np.arange(L) / SR
    a = rng.standard_normal(L) * np.exp(-t / 0.0015)
    b = np.zeros(L); i = int(0.008 * SR)
    b[i:] = rng.standard_normal(L - i) * np.exp(-(t[i:] - t[i]) / 0.002) * 0.6
    y = circ_filter(a + b, 400, 9000)
    y = y + 0.4 * resonator(a + b, 3200, 8)
    out = np.concatenate([np.zeros(64), norm(y, 0.8), np.zeros(256)])
    return out


def rain():
    """rain on the acrylic canopy: a soft hiss of many small drops and single louder taps with the dull ring of the thin shell"""
    r = np.random.default_rng(77)
    n = SR * 9
    taps = np.zeros(n)
    for count, lo, hi, dur in ((5200, 0.05, 0.22, 0.0006), (900, 0.2, 0.6, 0.0011), (130, 0.6, 1.0, 0.0018)):
        k = int(6 * dur * SR)
        env = np.exp(-np.arange(k) / (dur * SR))
        for at, a in zip(r.integers(0, n, count), r.uniform(lo, hi, count)):
            idx = (at + np.arange(k)) % n
            taps[idx] += a * env * r.standard_normal(k)
    y = circ_filter(taps, 500, 7500) + 0.55 * resonator(taps, 1150, 5) + 0.35 * resonator(taps, 2100, 6) + 0.25 * resonator(taps, 420, 3)
    hiss = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * np.exp(-((np.fft.rfftfreq(n, 1 / SR) - 3800) / 3000) ** 2), n)
    y = y / np.std(y) + 0.40 * hiss / np.std(hiss)
    return norm(np.tanh(y / (3.2 * np.std(y))), 0.85)


def _ring(n, parts, r=None):
    """struck body: decaying partials (Hz, seconds to 1/e, level)"""
    t = np.arange(n) / SR
    r = r or np.random.default_rng(5)
    return sum(a * np.sin(2 * np.pi * f * t + r.uniform(0, 6.28)) * np.exp(-t / d) for f, d, a in parts)


def _burst(n, dur, lo, hi, r):
    x = np.fft.irfft(np.fft.rfft(r.standard_normal(n)) * (lambda f: 1 / np.sqrt(1 + (lo / np.maximum(f, 1)) ** 4) / np.sqrt(1 + (f / hi) ** 4))(np.fft.rfftfreq(n, 1 / SR)), n)
    return x / np.std(x) * np.exp(-np.arange(n) / (dur * SR))


def brake_squeal():
    """disc brakes of a light aircraft at taxi speed: two close high tones that waver, with a dry rubbing under them (loop)"""
    r = np.random.default_rng(32)
    n = SR * 4; t = np.arange(n) / SR
    y = np.zeros(n)
    for f0, a in ((2310.0, 1.0), (2335.0, 0.7), (4640.0, 0.22), (3120.0, 0.18)):
        f0 = round(f0 * 4) / 4
        wob = 0.010 * np.sin(2 * np.pi * 0.75 * t + f0) + 0.004 * np.sin(2 * np.pi * 2.25 * t)
        y += a * np.sin(2 * np.pi * f0 * t + f0 * wob * 0.6) * (0.62 + 0.38 * np.sin(2 * np.pi * 1.25 * t + a * 3))
    am = circ_filter(r.standard_normal(n), None, 9); am = np.clip(0.75 + 0.5 * am / np.std(am), 0.05, 1.6)
    rub = circ_filter(r.standard_normal(n), 350, 2600)
    return norm(0.8 * y * am + 0.9 * rub / np.std(rub) * 0.45, 0.8)


def airframe_crack():
    """glass fibre and carbon tearing: a hard crack, splinters, and the blow through the cabin"""
    r = np.random.default_rng(36); n = int(1.5 * SR)
    y = 1.6 * _burst(n, 0.012, 300, 9000, r) + 1.2 * _ring(n, [(46, 0.22, 1.0), (83, 0.14, 0.7), (150, 0.08, 0.5)], r) + 0.7 * _burst(n, 0.11, 150, 3500, r)
    for at in np.sort(r.uniform(0.02, 0.9, 38)):
        i = int(at * SR); y[i:] += r.uniform(0.2, 1.0) * np.exp(-at / 0.35) * _burst(n - i, r.uniform(0.002, 0.009), r.uniform(700, 2500), 9000, r)
    return norm(np.tanh(1.2 * y), 0.98)


def flutter():
    """the airframe shaking beyond its limit speed (loop)"""
    r = np.random.default_rng(37); n = SR * 3; t = np.arange(n) / SR
    beat = np.clip(np.sin(2 * np.pi * 11 * t) + 0.25 * np.sin(2 * np.pi * 7 * t), 0, None) ** 1.5
    rat = circ_filter(r.standard_normal(n), 180, 2400); low = circ_filter(r.standard_normal(n), 25, 110)
    return norm(np.tanh(1.1 * beat * rat / np.std(rat) * 0.7 + 0.9 * low / np.std(low) * 0.8 + 0.6 * np.sin(2 * np.pi * 44 * t) * beat), 0.9)


def com_noise():
    """a COM receiver with its squelch open: hiss as wide as the voice channel, with slow swells"""
    n = SR * 4
    y = noise(n, 350, 3000, tilt=-3)
    y = y * (1 + 0.10 * circ_filter(rng.standard_normal(n), 0.4, 3) / 0.02 * 0.02)
    return norm(y, 0.45)


SOUNDS = {
    "com_noise": (com_noise, True, 1.0),
    "brake_squeal": (brake_squeal, True, 1.0),
    "airframe_crack": (airframe_crack, False, 1.0),
    "flutter": (flutter, True, 1.0),
    "rain": (rain, True, 1.0),
    # name: (generator, loop, gain, inner, outer)
    # engine_idle / engine_power / engine_soft / engine_fire: recordings, see tools/gen_engine_sounds.py
    "prop_wind": (prop_wind, True, 1.0),
    "starter": (starter, True, 1.0),
    "stall_horn": (stall_horn, True, 0.9),
    "flap_motor": (lambda: motor(310, 1.0, 0.25), True, 0.8),
    "trim_motor": (lambda: motor(640, 1.0, 0.15), True, 0.7),
    "fuel_pump": (fuel_pump, True, 0.8),
    "avionics_fan": (avionics_fan, True, 0.7),
    "gyro": (gyro, True, 0.6),
    "ground_roll": (ground_roll, True, 1.0),
    "click": (click, False, 1.0),
}

SDEF = """-- DA20-C1 cockpit sound: {name}
wave = "Effects/Aircrafts/DA20-C1/{name}"   -- relative to the Sounds folder
gain = {gain:.2f}
inner_radius = 2
outer_radius = 30
attack = {attack:.3f}
release = {release:.3f}
"""


def main():
    os.makedirs(OUT_FX, exist_ok=True)
    os.makedirs(OUT_SDEF, exist_ok=True)
    os.makedirs(TMP, exist_ok=True)
    import wave
    for name, (gen, is_loop, gain) in SOUNDS.items():
        if len(sys.argv) > 1 and name not in sys.argv[1:]:
            continue
        y = gen()
        pcm = (np.clip(y, -1, 1) * 32767).astype(np.int16)
        wav = os.path.join(TMP, name + ".wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())
        ogg = os.path.join(OUT_FX, name + ".ogg")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", ogg], check=True)
        with open(os.path.join(OUT_SDEF, name + ".sdef"), "w") as f:
            f.write(SDEF.format(name=name, gain=gain, attack=0.05 if is_loop else 0.0, release=0.25 if is_loop else 0.0))
        print("%-13s %5.2f s  %6d bytes" % (name, len(y) / SR, os.path.getsize(ogg)))


if __name__ == "__main__":
    main()
