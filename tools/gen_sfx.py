#!/usr/bin/env python3
"""ISO-8d: regenerate the shot sound effects (audio/sfx/*.wav) from tools/sfx_params.json.

A small, original sfxr-style synth (square / saw / sine / noise oscillator, ADSR envelope with
punch, frequency slide, vibrato, low/high-pass, phaser, arpeggio, 8x oversampling), written for
this project from the public description of the sfxr parameter set. Every sound is a pure
function of its parameters (the noise buffer comes from random.Random(seed)), so the .wav files
are byte-identical on every run:

    python3 tools/gen_sfx.py            # rewrite audio/sfx/*.wav
    python3 tools/gen_sfx.py --check    # exit 1 if a committed .wav differs from the params

Output: mono, 16-bit, 44100 Hz. Sounds are short (< 0.5 s) and are written at a modest level;
the game plays them a further ~12 dB down.
"""
import json
import math
import random
import struct
import sys
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PARAMS = ROOT / "tools" / "sfx_params.json"
OUT = ROOT / "audio" / "sfx"
RATE = 44100
OVERSAMPLE = 8
SQUARE, SAW, SINE, NOISE = 0, 1, 2, 3

DEFAULTS = {
    "wave": 0, "base_freq": 0.3, "freq_limit": 0.0, "freq_ramp": 0.0, "freq_dramp": 0.0,
    "duty": 0.0, "duty_ramp": 0.0, "vib_strength": 0.0, "vib_speed": 0.0,
    "env_attack": 0.0, "env_sustain": 0.3, "env_decay": 0.4, "env_punch": 0.0,
    "lpf_freq": 1.0, "lpf_ramp": 0.0, "lpf_resonance": 0.0,
    "hpf_freq": 0.0, "hpf_ramp": 0.0, "pha_offset": 0.0, "pha_ramp": 0.0,
    "repeat_speed": 0.0, "arp_speed": 0.0, "arp_mod": 0.0, "volume": 0.5, "peak": 0.7,
}


def synth(p: dict, seed: int) -> list:
    q = dict(DEFAULTS)
    q.update(p)
    rng = random.Random(seed)
    noise_buf = [rng.random() * 2.0 - 1.0 for _ in range(32)]
    phase = 0
    fperiod = 100.0 / (q["base_freq"] ** 2 + 0.001)
    period = int(fperiod)
    fmaxperiod = 100.0 / (q["freq_limit"] ** 2 + 0.001)
    fslide = 1.0 - q["freq_ramp"] ** 3 * 0.01
    fdslide = -(q["freq_dramp"] ** 3) * 0.000001
    square_duty = 0.5 - q["duty"] * 0.5
    square_slide = -q["duty_ramp"] * 0.00005
    arp_mod = 1.0 - q["arp_mod"] ** 2 * 0.9 if q["arp_mod"] >= 0 else 1.0 + q["arp_mod"] ** 2 * 10.0
    arp_time = 0
    arp_limit = int((1.0 - q["arp_speed"]) ** 2 * 20000 + 32)
    if q["arp_speed"] == 1.0:
        arp_limit = 0
    fltp = 0.0
    fltdp = 0.0
    fltw = q["lpf_freq"] ** 3 * 0.1
    fltw_d = 1.0 + q["lpf_ramp"] * 0.0001
    fltdmp = min(5.0 / (1.0 + q["lpf_resonance"] ** 2 * 20.0) * (0.01 + fltw), 0.8)
    lpf_on = q["lpf_freq"] != 1.0
    fltphp = 0.0
    flthp = q["hpf_freq"] ** 2 * 0.1
    flthp_d = 1.0 + q["hpf_ramp"] * 0.0003
    vib_phase = 0.0
    vib_speed = q["vib_speed"] ** 2 * 0.01
    vib_amp = q["vib_strength"] * 0.5
    env_len = [int(q["env_attack"] ** 2 * 100000), int(q["env_sustain"] ** 2 * 100000), int(q["env_decay"] ** 2 * 100000)]
    env_stage = 0
    env_time = 0
    phaser_buf = [0.0] * 1024
    fphase = q["pha_offset"] ** 2 * 1020.0 * (1 if q["pha_offset"] >= 0 else -1)
    iphase = min(1023, abs(int(fphase)))
    phaser_d = q["pha_ramp"] ** 2 * (1 if q["pha_ramp"] >= 0 else -1)
    ipp = 0
    rep_time = 0
    rep_limit = int((1.0 - q["repeat_speed"]) ** 2 * 20000 + 32) if q["repeat_speed"] else 0
    master = 1.0
    out = []
    playing = True
    while playing:
        rep_time += 1
        if rep_limit and rep_time >= rep_limit:
            rep_time = 0
            fperiod = 100.0 / (q["base_freq"] ** 2 + 0.001)
            fslide = 1.0 - q["freq_ramp"] ** 3 * 0.01
            fdslide = -(q["freq_dramp"] ** 3) * 0.000001
        arp_time += 1
        if arp_limit and arp_time >= arp_limit:
            arp_limit = 0
            fperiod *= arp_mod
        fslide += fdslide
        fperiod *= fslide
        if fperiod > fmaxperiod:
            fperiod = fmaxperiod
            if q["freq_limit"] > 0.0:
                playing = False
        rfperiod = fperiod
        if vib_amp > 0.0:
            vib_phase += vib_speed
            rfperiod = fperiod * (1.0 + math.sin(vib_phase) * vib_amp)
        period = max(8, int(rfperiod))
        square_duty = min(0.5, max(0.0, square_duty + square_slide))
        env_time += 1
        if env_stage < 3 and env_time > env_len[env_stage]:
            env_time = 0
            env_stage += 1
            if env_stage == 3:
                playing = False
        if env_stage == 0:
            env_vol = env_time / max(1, env_len[0])
        elif env_stage == 1:
            env_vol = 1.0 + (1.0 - env_time / max(1, env_len[1])) * 2.0 * q["env_punch"]
        else:
            env_vol = 1.0 - env_time / max(1, env_len[2])
        fphase += phaser_d
        iphase = min(1023, abs(int(fphase)))
        flthp = min(0.1, max(0.00001, flthp * flthp_d))
        fltw = min(0.1, max(0.0, fltw * fltw_d))
        sample = 0.0
        for _ in range(OVERSAMPLE):
            phase += 1
            if phase >= period:
                phase %= period
                if q["wave"] == NOISE:
                    noise_buf = [rng.random() * 2.0 - 1.0 for _ in range(32)]
            fp = phase / period
            if q["wave"] == SQUARE:
                s = 0.5 if fp < square_duty else -0.5
            elif q["wave"] == SAW:
                s = 1.0 - fp * 2.0
            elif q["wave"] == SINE:
                s = math.sin(fp * 2.0 * math.pi)
            else:
                s = noise_buf[int(phase * 32 / period) % 32]
            pp = fltp
            if lpf_on:
                fltdp += (s - fltp) * fltw
                fltdp -= fltdp * fltdmp
            else:
                fltp = s
                fltdp = 0.0
            fltp += fltdp
            fltphp += fltp - pp
            fltphp -= fltphp * flthp
            s = fltphp
            phaser_buf[ipp & 1023] = s
            s += phaser_buf[(ipp - iphase + 1024) & 1023]
            ipp = (ipp + 1) & 1023
            sample += s
        sample = sample / OVERSAMPLE * master * env_vol
        out.append(sample)
        if len(out) > RATE * 2:
            break
    # Normalise to a fixed peak so every sound starts at the same level (the game sets its own
    # volume per sound), then clip-proof.
    peak = max((abs(v) for v in out), default=0.0)
    if peak > 0.0:
        out = [v / peak * q.get("peak", 0.7) for v in out]
    return out


def burst(samples: list, count: int, gap_ms: float, falloff: float) -> list:
    """Repeat a sound `count` times `gap_ms` apart, each copy `falloff` times quieter."""
    gap = int(RATE * gap_ms / 1000.0)
    out = [0.0] * (len(samples) + gap * (count - 1))
    for c in range(count):
        for i, v in enumerate(samples):
            out[c * gap + i] += v * (falloff ** c)
    peak = max(abs(v) for v in out)
    return [v / peak * 0.7 for v in out]


def to_pcm(samples: list) -> bytes:
    # Short fade at the very end so a clipped tail never clicks.
    n = len(samples)
    tail = min(64, n)
    pcm = bytearray()
    for i, v in enumerate(samples):
        if i >= n - tail:
            v *= (n - i) / tail
        pcm += struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32000))
    return bytes(pcm)


def write_wav(path: Path, pcm: bytes) -> None:
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm)


def main() -> int:
    check = "--check" in sys.argv
    sounds = json.loads(PARAMS.read_text())["sounds"]
    OUT.mkdir(parents=True, exist_ok=True)
    bad = 0
    for name, spec in sounds.items():
        smp = synth(spec["params"], int(spec.get("seed", 1)))
        if "burst" in spec:
            b = spec["burst"]
            smp = burst(smp, int(b["count"]), float(b["gap_ms"]), float(b.get("falloff", 1.0)))
        pcm = to_pcm(smp)
        path = OUT / (name + ".wav")
        if check:
            tmp = OUT / (name + ".check.wav")
            write_wav(tmp, pcm)
            same = path.exists() and tmp.read_bytes() == path.read_bytes()
            tmp.unlink()
            if not same:
                print("DIFFERS:", path)
                bad += 1
        else:
            write_wav(path, pcm)
            print("%s.wav  %.2fs" % (name, len(pcm) / 2 / RATE))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
