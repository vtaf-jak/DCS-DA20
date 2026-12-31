#!/usr/bin/env python3
"""Engine sounds of the DA20-C1 from real recordings (tools/engine_rec, CC0): a light single with a direct-drive engine and a
two-blade fixed-pitch propeller, like the DA20-C1's IO-240-B.

The recordings: full power with the blade-pass tone at 81.0 Hz = 2430 rpm, idle with 29.9 Hz = 897 rpm (two blade passes, and
for a four-cylinder engine two firings, per revolution). The mod plays them at rpm / 2430 and rpm / 897, so the tones are where
the DA20's are at every rpm.

inside    engine_idle, engine_power (full throttle), engine_soft (same rpm, throttle closed), engine_fire (first firings)
outside   da20_ext_idle, da20_ext_power for Sounds/Sounders/Aircraft/Planes/DA20-C1.lua
"""
import os, subprocess, sys
import numpy as np
import soundfile as sf
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REC = os.path.join(ROOT, "tools", "engine_rec")
FX = os.path.join(ROOT, "mod", "DA20-C1", "Sounds", "Effects", "Aircrafts", "DA20-C1")
SD = os.path.join(ROOT, "mod", "DA20-C1", "Sounds", "sdef", "Aircrafts", "DA20-C1")
SR = 44100
IDLE_RPM, POWER_RPM = 897.0, 2430.0


def load(n):
    x, sr = sf.read(os.path.join(REC, n))
    assert sr == SR
    return x - x.mean()


def loop(x, seconds, fade=0.35):
    """seamless loop: the end is cross-faded into the beginning, at the length where both fit best"""
    X = int(fade * SR)
    L0 = int(seconds * SR)
    span = int(0.09 * SR)
    a = x[:X]
    best, L = -9, L0
    for k in range(L0 - span, min(L0 + span, len(x) - X), 3):
        b = x[k:k + X]
        c = float(np.dot(a, b) / np.sqrt(np.dot(a, a) * np.dot(b, b)))
        if c > best:
            best, L = c, k
    t = np.linspace(0, 1, X)
    out = x[:L].copy()
    p = max(0.0, min(1.0, best))                  # the more alike the two ends are, the more linear the cross-fade
    fi, fo = p * t + (1 - p) * np.sin(t * np.pi / 2), p * (1 - t) + (1 - p) * np.cos(t * np.pi / 2)
    out[:X] = x[:X] * fi + x[L:L + X] * fo
    return out


def tile(x, n):
    """loop x until n samples are filled (n becomes a whole number of loops by a tiny change of speed)"""
    k = max(1, int(round(n / len(x))))
    m = n // k
    y = signal.resample(x, m) if abs(m / len(x) - 1) < 0.02 else None
    if y is None:
        y = np.tile(x, k + 1)[:m]
    y = np.tile(y, k)
    return np.concatenate([y, y[:n - len(y)]])


def eq(x, pts):
    """circular equaliser: pts = [(Hz, dB)]"""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.interp(np.log10(np.maximum(f, 5)), [np.log10(p[0]) for p in pts], [p[1] for p in pts])
    return np.fft.irfft(X * 10 ** (g / 20), len(x))


def rms(x, r):
    return x * r / np.sqrt(np.mean(x ** 2))


def limit(x, top=0.93):
    k = 0.7 * top
    a = np.abs(x)
    y = np.where(a > k, np.sign(x) * (k + (top - k) * np.tanh((a - k) / (top - k))), x)
    return y


# what the cabin and a headset let through, against the outside recording: the low drone stays, the rasp goes
CABIN = [(20, -4), (40, 0), (80, 1), (160, 2), (300, 0), (600, -2), (1000, -3), (2000, -4), (4000, -6), (8000, -12), (16000, -30)]


def main():
    power, idle, start = load("engine.wav"), load("engine-idle.wav"), load("engine-start.wav")
    pw = loop(power, 10.0)
    idl = loop(idle, 12.4)
    n = len(pw)
    # near the engine the firing is heard next to the propeller drone: the idle recording, which is mostly firing, at the power rpm
    fast = signal.resample(idl, int(round(len(idl) * IDLE_RPM / POWER_RPM)))
    fire = tile(fast, n)
    out = {}
    inside = rms(pw, 1.0) + 0.55 * rms(eq(fire, [(20, -20), (70, -8), (95, 0), (3000, 0), (8000, -6), (16000, -20)]), 1.0)
    out["engine_power"] = (limit(rms(eq(inside, CABIN), 0.33)), True)
    # (hardly any propeller drone here: it would beat with, or cancel, the same tone in the power layer while both are mixed)
    soft = 0.10 * rms(pw, 1.0) + 0.50 * rms(np.roll(fire, int(2.3 * SR)), 1.0)
    out["engine_soft"] = (limit(rms(eq(eq(soft, CABIN), [(20, 0), (200, 0), (500, -4), (1500, -10), (6000, -16)]), 0.24)), True)
    out["engine_idle"] = (limit(rms(eq(idl, CABIN), 0.24)), True)
    s = np.concatenate([np.zeros(200), start, np.zeros(2000)])
    s[-6000:] *= np.linspace(1, 0, 6000)
    out["engine_fire"] = (limit(rms(eq(s, CABIN), 0.22)), False)
    # outside: the recordings as they are, only levelled
    out["da20_ext_idle"] = (limit(rms(eq(idl, [(15, -20), (28, 0), (16000, 0)]), 0.24)), True)
    out["da20_ext_power"] = (limit(rms(pw + 0.25 * rms(fire, 1.0) * np.sqrt(np.mean(pw ** 2)), 0.33)), True)
    os.makedirs("/tmp/da20_eng", exist_ok=True)
    for name, (y, is_loop) in out.items():
        w = "/tmp/da20_eng/%s.wav" % name
        sf.write(w, y, SR, subtype="PCM_16")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", w, "-c:a", "libvorbis", "-q:a", "6", os.path.join(FX, name + ".ogg")], check=True)
        ext = name.startswith("da20_ext")
        with open(os.path.join(SD, name + ".sdef"), "w") as f:
            f.write('-- DA20-C1 %s sound: %s (tools/gen_engine_sounds.py)\nwave = "Effects/Aircrafts/DA20-C1/%s"   -- relative to the Sounds folder\n'
                    % ("outside" if ext else "cockpit", name, name))
            if ext:
                f.write("gain = 1.00\nposition = {1.6, 0.0, 0.0}         -- metres from the aircraft's origin: forward, up, right\ninner_radius = 25\nouter_radius = 3000\n")
            else:
                f.write("gain = 1.00\ninner_radius = 2\nouter_radius = 30\nattack = %.3f\nrelease = %.3f\n" % ((0.05, 0.25) if is_loop else (0, 0)))
        j = abs(y[0] - y[-1]) if is_loop else 0
        print("%-15s %6.2f s  rms %.2f peak %.2f  seam %.3f (typical step %.3f)  %d bytes" % (name, len(y) / SR, np.sqrt(np.mean(y ** 2)), np.abs(y).max(), j,
              np.percentile(np.abs(np.diff(y)), 95), os.path.getsize(os.path.join(FX, name + ".ogg"))))


if __name__ == "__main__":
    main()
