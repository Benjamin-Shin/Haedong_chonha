#!/usr/bin/env python3
"""효과음을 수식으로 합성해 assets/sfx/<id>.ogg로 저장한다. 외부 음원을 쓰지 않는다.

  python3 tools/make_sfx.py            # 전부
  python3 tools/make_sfx.py win fork   # 고른 것만

numpy와 ffmpeg(libvorbis)가 필요하다. 난수 씨앗이 소리마다 고정되어 있어 늘 같은 소리가 나온다.
"""
import subprocess
import sys
import zlib
from pathlib import Path

import numpy as np

SR = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "sfx"
rng = np.random.default_rng(0)
SOUNDS = {}


def sound(f):
    SOUNDS[f.__name__.removeprefix("s_")] = f
    return f


# ───────────── 기본 도구 ─────────────
def T(dur):
    return np.arange(int(dur * SR)) / SR


def mix(*parts):
    """(시작 초, 소리[, 크기]) 들을 겹친다."""
    n = max(int(p[0] * SR) + len(p[1]) for p in parts)
    out = np.zeros(n)
    for p in parts:
        i = int(p[0] * SR)
        out[i:i + len(p[1])] += p[1] * (p[2] if len(p) > 2 else 1.0)
    return out


def ramp(x, a=0.001, r=0.01):
    """앞뒤를 부드럽게 해서 딱 소리를 막는다."""
    x = x.copy()
    na, nr = max(1, int(a * SR)), max(1, int(r * SR))
    x[:na] *= np.linspace(0, 1, na)
    x[-nr:] *= np.linspace(1, 0, nr)
    return x


def band(x, lo, hi, soft=0.25):
    """부드러운 대역 통과 (옥타브 단위 경사)."""
    f = np.fft.rfftfreq(len(x), 1 / SR) + 1e-3
    g = 1 / (1 + (lo / f) ** (2 / soft)) / (1 + (f / hi) ** (2 / soft)) if soft < 1 else \
        1 / (1 + (lo / f) ** 2) / (1 + (f / hi) ** 2)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def noise(dur, lo=20, hi=16000, soft=0.6):
    x = band(rng.standard_normal(int(dur * SR)), lo, hi, soft)
    return x / (np.abs(x).max() + 1e-9)


def sweep_noise(dur, center, width=0.7):
    """가운데 주파수가 center(t 0~1)를 따라 움직이는 바람 소리."""
    n = int(dur * SR)
    size, hop = 1024, 256
    x = rng.standard_normal(n + size * 2)
    out = np.zeros(n + size * 2)
    w = np.hanning(size)
    f = np.fft.rfftfreq(size, 1 / SR) + 1
    for i in range(0, n + size, hop):
        c = center(min(1.0, i / n))
        g = np.exp(-0.5 * (np.log2(f / c) / width) ** 2)
        out[i:i + size] += np.fft.irfft(np.fft.rfft(x[i:i + size] * w) * g, size) * w
    out = out[size // 2:size // 2 + n]
    return out / np.abs(out).max()


def modal(dur, modes, glide=0.0, glide_t=0.03):
    """울림체: modes = (주파수, 크기, 60dB로 잦아드는 초). glide = 처음에 음이 높은 정도."""
    t = T(dur)
    ph = t + glide * glide_t * (1 - np.exp(-t / glide_t))
    out = np.zeros(len(t))
    for f, a, d in modes:
        if f < SR * 0.45:
            out += a * np.sin(2 * np.pi * f * ph + rng.uniform(0, 0.6)) * np.exp(-6.9 * t / d)
    return ramp(out, 0.0006, min(0.05, dur / 4))


def grains(dur, count, density, lo, hi, dmin, dmax):
    """작은 알갱이 소리를 흩뿌린다. density(u)로 뽑은 시각 0~1."""
    out = np.zeros(int(dur * SR) + SR // 4)
    for _ in range(count):
        i = int(density(rng.random()) * dur * SR)
        d = rng.uniform(dmin, dmax)
        f = np.exp(rng.uniform(np.log(lo), np.log(hi)))
        t = T(d)
        g = np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-7 * t / d) * rng.uniform(0.15, 1) ** 2
        out[i:i + len(g)] += g
    return out / np.abs(out).max()


def room(x, size=0.9, wet=0.2, bright=5000, pre=0.012):
    """공간 울림을 더해 스테레오로 만든다."""
    n = int(size * SR)
    t = np.arange(n) / SR
    chans = []
    for _ in range(2):
        ir = rng.standard_normal(n) * np.exp(-6.9 * t / size)
        ir = band(ir, 150, bright, 0.8)
        ir[:int(pre * SR)] = 0
        ir /= np.sqrt((ir ** 2).sum())
        m = len(x) + n
        w = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)
        chans.append(np.pad(x, (0, n)) + wet * w)
    return np.stack(chans, 1)


def drive(x, k=1.5):
    return np.tanh(x / np.abs(x).max() * k) / np.tanh(k)


# ───────────── 악기 ─────────────
def buk(f0=78, dur=1.1, hard=0.5):
    """북: 가죽 막의 배음 + 채가 닿는 소리. 작은 스피커에서도 들리도록 중음을 남긴다."""
    ratios = [(1, 1, 1), (1.59, .65, .6), (2.14, .45, .45), (2.3, .35, .4), (2.65, .3, .32), (3.16, .22, .25), (3.6, .16, .2), (4.2, .1, .15)]
    body = modal(dur, [(f0 * r, a, dur * d) for r, a, d in ratios], glide=0.35, glide_t=0.035)
    skin = noise(0.12, 200, 1800) * np.exp(-T(0.12) / 0.018)
    stick = noise(0.03, 1500, 6000) * np.exp(-T(0.03) / 0.004)
    return drive(mix((0, body), (0, skin, 0.5 + hard * 0.6), (0, stick, hard * 0.5)), 1.6)


def rim(f=620):
    """북 테두리(각)를 치는 소리."""
    return mix((0, modal(0.16, [(f, 1, .09), (f * 1.62, .7, .07), (f * 2.7, .4, .05), (f * 4.1, .2, .03)])),
               (0, noise(0.02, 1500, 7000) * np.exp(-T(0.02) / 0.003), 0.4))


def jing(f0=118, dur=3.5, soft=0.02):
    """징: 낮고 넓게 퍼지며 살짝 흔들리는 울림."""
    t = T(dur)
    out = np.zeros(len(t))
    for r, a, d, up in [(1, 1, 1, .02), (1.503, .35, .7, .03), (2.01, .75, .85, .05), (2.63, .3, .5, .08), (3.02, .42, .6, .08), (3.97, .28, .4, .1),
                        (4.6, .2, .3, .12), (5.3, .17, .3, .12), (6.4, .13, .22, .1), (7.7, .1, .18, .1), (9.2, .06, .14, .08), (11.3, .04, .1, .08)]:
        env = np.exp(-6.9 * t / (dur * d * 1.1)) * (1 - np.exp(-t / up))
        bend = t + 0.012 * 0.25 * np.exp(-t / 0.25)
        det = rng.uniform(0.6, 1.6)
        out += a * env * (np.sin(2 * np.pi * f0 * r * bend) + 0.5 * np.sin(2 * np.pi * (f0 * r + det) * bend))
    hit = noise(0.15, 150, 1500) * np.exp(-T(0.15) / 0.03)
    return ramp(mix((0, out / np.abs(out).max()), (0, hit, 0.25)), soft / 4, 0.3)


def kkwaenggwari(dur=0.5, damp=1.0, f0=690):
    """꽹과리: 작고 높은 쇠 소리."""
    modes = [(f0 * r * rng.uniform(.998, 1.002), a, dur * d * damp) for r, a, d in
             [(1, .8, 1), (1.52, .6, .8), (2.03, 1, .9), (2.71, .7, .6), (3.4, .6, .6), (4.15, .5, .45), (5.2, .35, .4), (6.6, .25, .3), (8.1, .15, .25)]]
    return mix((0, modal(dur, modes, glide=0.02, glide_t=.05)), (0, noise(0.02, 2000, 9000) * np.exp(-T(0.02) / 0.004), 0.6))


def bell(f0=105, dur=6.5, strike=0.35):
    """범종: 가까운 두 음이 겹쳐 커졌다 작아지는 맥놀이."""
    t = T(dur)
    out = np.zeros(len(t))
    for r, a, d, beat in [(1, .9, 1.6, .38), (2.63, 1, 1.0, .7), (4.1, .4, .5, 1.1), (4.45, .3, .42, .9), (5.62, .28, .32, 1.6), (7.45, .2, .22, 2.1), (9.3, .13, .15, 2.6), (12.1, .08, .09, 3)]:
        f = f0 * r
        out += a * np.exp(-6.9 * t / (dur * d)) * (np.sin(2 * np.pi * f * t) + .75 * np.sin(2 * np.pi * (f + beat) * t))
    log = noise(0.2, 80, 900) * np.exp(-T(0.2) / 0.03)
    return ramp(mix((0, out / np.abs(out).max()), (0, log, strike)), 0.003, 1.2)


def stone(f, dur=1.6):
    """편경: 돌판의 맑은 울림."""
    return modal(dur, [(f, 1, dur), (f * 1.505, .45, dur * .7), (f * 2.02, .3, dur * .5), (f * 2.76, .28, dur * .35), (f * 3.55, .15, dur * .22), (f * 5.1, .08, dur * .1)])


def pluck(f, dur=1.6, bright=0.55, bend=0.0, vib=0.0):
    """가야금: 뜯은 줄(카플러스-스트롱) + 눌러서 떠는 농현 + 오동나무 울림통."""
    n = int(dur * 1.1 * SR)
    p = SR / f
    N = int(p)
    ex = band(rng.standard_normal(N * 4), 60, 1200 + 6500 * bright, .8)[:N]
    ex -= np.roll(ex, int(N * 0.17))  # 뜯는 자리
    out = np.zeros(n + N)
    cur = ex - ex.mean()
    loss = 10 ** (-3 * (p / SR) / (dur * 0.95))
    for i in range(0, n, N):
        out[i:i + N] = cur
        cur = loss * (0.72 * cur + 0.28 * np.roll(cur, 1))
    t = T(dur)
    f_real = SR / N
    cents = bend * np.exp(-((t - 0.32) / 0.12) ** 2) + vib * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.18) / 0.3, 0, 1) * np.exp(-t / (dur * .6))
    pos = np.cumsum((f / f_real) * 2 ** (cents / 1200))
    x = np.interp(np.minimum(pos, n - 1), np.arange(len(out)), out)
    x = x / np.abs(x).max()
    body = band(x, 180, 520, .8)
    knock = noise(0.05, 150, 700) * np.exp(-T(0.05) / 0.01)
    return ramp(mix((0, x + 0.6 * body), (0, knock, 0.15)), 0.001, 0.15)


def horn(f=196, dur=1.6, scoop=0.12):
    """나발: 한 음을 길게 부는 쇠 나팔. 크게 불수록 밝아진다."""
    t = T(dur)
    env = np.clip(t / 0.09, 0, 1) ** .7 * np.clip((dur - t) / 0.28, 0, 1) * (0.82 + 0.18 * np.clip(t / (dur * .7), 0, 1))
    fr = f * (1 - scoop * np.exp(-t / 0.05)) * (1 + 0.004 * np.sin(2 * np.pi * 5.1 * t) * np.clip(t - .4, 0, 1)) * (1 + 0.002 * np.interp(t, np.arange(0, dur + .1, .05), rng.standard_normal(len(np.arange(0, dur + .1, .05)))))
    ph = 2 * np.pi * np.cumsum(fr) / SR
    out = np.zeros(len(t))
    for k in range(1, 18):
        form = np.exp(-0.5 * (np.log2(f * k / 750) / 1.15) ** 2)
        out += form * env ** (1 + k * .22) * np.sin(k * ph + k * .7)
    return ramp(out / np.abs(out).max() + noise(dur, 500, 3000)[:len(t)] * env * 0.035, 0.004, 0.02)


# ───────────── 물건 소리 ─────────────
def sword(dur=0.9, base=1250, ring=1.0):
    modes = [(base * r * rng.uniform(.97, 1.03), rng.uniform(.4, 1) / (1 + i * .1), dur * rng.uniform(.35, 1) * ring / (1 + i * .09))
             for i, r in enumerate([1, 1.37, 1.83, 2.21, 2.78, 3.3, 3.9, 4.6, 5.4, 6.1, 7.0])]
    hit = noise(0.05, 1800, 11000) * np.exp(-T(0.05) / 0.007)
    thud = modal(0.08, [(310, 1, .05), (520, .5, .04)])
    return mix((0, modal(dur, modes) / 3), (0, hit, .9), (0, thud, .4))


def scrape(dur=0.35, a=2500, b=6500):
    t = T(dur)
    return sweep_noise(dur, lambda u: a * (b / a) ** u, .35) * np.sin(np.pi * t / dur) ** .7 * (.7 + .3 * np.sin(2 * np.pi * 85 * t))


def wood(f, dur=0.12):
    return mix((0, modal(dur, [(f, 1, dur * .8), (f * 2.43, .5, dur * .45), (f * 4.2, .25, dur * .3)])),
               (0, noise(0.015, 900, 6000) * np.exp(-T(0.015) / 0.0025), .35))


def coin(f):
    d = rng.uniform(.12, .3)
    return modal(d, [(f, 1, d), (f * 1.58, .7, d * .8), (f * 2.36, .5, d * .6), (f * 2.9, .3, d * .4)])


def paper(dur, lo=1200, hi=7000, rough=26):
    """종이: 거칠게 떨리는 바람 소리."""
    t = T(dur)
    k = np.arange(0, dur + .2, 1 / rough / 2)
    e = np.interp(t, k, rng.random(len(k)) ** 1.8 * .85 + .15)
    return noise(dur, lo, hi) * e + .5 * grains(dur, int(dur * 130), lambda u: u, 1800, 7000, .002, .008)[:len(t)] * e


def thud(f=90, dur=0.25, grit=.4):
    return mix((0, modal(dur, [(f, 1, dur), (f * 1.7, .6, dur * .6), (f * 2.9, .35, dur * .35)], glide=.5)),
               (0, noise(.1, 120, 1400) * np.exp(-T(.1) / .018), grit))


def rubble(dur, count):
    out = np.zeros(int(dur * SR) + SR // 2)
    for _ in range(count):
        i = int(rng.beta(1.4, 2.6) * dur * SR)
        f = np.exp(rng.uniform(np.log(110), np.log(1500)))
        g = modal(.14, [(f, 1, .1), (f * 1.8, .6, .06), (f * 3.1, .3, .04)]) + noise(.14, f * .8, f * 5) * np.exp(-T(.14) / .02) * .8
        out[i:i + len(g)] += g * rng.uniform(.2, 1) * min(1, (300 / f) ** .4)
    return out / np.abs(out).max()


# ───────────── 화면 ─────────────
@sound
def s_click():
    return room(wood(980, .09), .15, .12)


@sound
def s_open():
    t = T(.36)
    p = paper(.36, 900, 6000) * np.sin(np.pi * (t / .36) ** .6) ** .8
    return room(mix((0, p), (.3, wood(520, .1), .45)), .25, .15)


@sound
def s_city():
    return room(mix((0, wood(430, .2)), (0, thud(130, .2, .2), .5), (.075, wood(645, .16), .5)), .5, .22)


@sound
def s_page():
    t = T(.3)
    a = paper(.3, 1500, 8000, 34) * np.clip(t / .12, 0, 1) ** 1.5 * np.clip((.3 - t) / .1, 0, 1)
    b = noise(.09, 400, 3500) * np.exp(-T(.09) / .016)
    return room(mix((0, a), (.25, b, .55)), .22, .13)


@sound
def s_stamp():
    return room(mix((0, paper(.12, 1500, 6000), .12), (.1, thud(105, .28, .7)), (.1, wood(300, .16), .8), (.34, paper(.1, 1500, 5000), .1)), .4, .2)


@sound
def s_deny():
    return room(mix((0, wood(235, .14)), (.12, wood(196, .18))), .2, .15, 2500)


# ───────────── 내정과 인사 ─────────────
@sound
def s_farm():
    def hoe(g=1.0):
        dig = noise(.16, 250, 2600) * np.exp(-T(.16) / .03)
        dirt = grains(.3, 110, lambda u: .1 + .9 * u ** 1.6, 500, 3500, .003, .012)
        return mix((0, thud(95, .2, .5)), (0, dig, .7), (0, modal(.1, [(1900, .5, .05), (2900, .3, .04)]), .25), (.05, dirt, .42)) * g
    return room(mix((0, hoe()), (.52, hoe(.85)), (1.02, hoe(1.05))), .35, .1)


@sound
def s_market():
    parts = [(0.02 + .55 * rng.beta(1.3, 2.2), coin(np.exp(rng.uniform(np.log(2600), np.log(5200)))), rng.uniform(.3, 1)) for _ in range(17)]
    parts += [(.72, coin(3900), .5), (.8, coin(4300), .3)]
    parts.append((0, noise(.5, 500, 2500) * np.exp(-T(.5) / .12), .12))
    return room(mix(*parts), .35, .15, 8000)


@sound
def s_wall():
    def hit(g):
        chip = modal(.1, [(1750, 1, .06), (2850, .8, .05), (4500, .5, .035), (6900, .3, .02)])
        return mix((0, chip), (0, thud(170, .12, .5), .7), (.03, grains(.25, 30, lambda u: u ** 1.5, 1500, 5000, .002, .008), .22)) * g
    return room(mix((0, hit(.9)), (.3, hit(.7)), (.6, hit(1.0)), (1.02, hit(1.1))), .6, .22)


@sound
def s_relief():
    d = 1.5
    t = T(d)
    g = grains(d, 3800, lambda u: rng.beta(1.8, 1.7), 1800, 8000, .0015, .006)[:len(t)]
    bowl = band(g, 350, 900, .6)
    return room(mix((0, g), (0, bowl / np.abs(bowl).max(), .3), (0, noise(d, 2500, 7000) * np.sin(np.pi * t / d) ** 1.2, .1)), .25, .1, 7000)


@sound
def s_recruit():
    p = [(0, buk(92, .8, .6)), (.36, buk(92, .7, .5), .75), (.54, buk(92, .7, .5), .75), (.72, buk(92, 1.1, .8), 1.1)]
    p += [(.18, rim(), .4), (.9, rim(), .3)]
    return room(mix(*p), .9, .25)


@sound
def s_train():
    hits = [(0, 720, .8), (.21, 860, .7), (.55, 690, .9), (.74, 930, .75), (.93, 760, 1.0)]
    p = []
    for at, f, g in hits:
        p.append((at + .09, mix((0, wood(f, .13)), (0, wood(f * 1.31, .1), .6), (0, thud(150, .1, .4), .35)), g))
        sw = sweep_noise(.12, lambda u: 500 + 1400 * u) * np.sin(np.pi * T(.12) / .12) ** 2
        p.append((at, sw, .16))
    return room(mix(*p), .5, .2)


@sound
def s_march():
    p = []
    for k in range(6):
        for _ in range(7):
            f = noise(.09, 180, 1500) * np.exp(-T(.09) / .016)
            p.append((max(0, .05 + k * .33 + rng.normal(0, .014)), f, rng.uniform(.15, .4)))
            p.append((max(0, .05 + k * .33 + rng.normal(0, .014)), thud(rng.uniform(80, 120), .12, .3), .18))
        p.append((.09 + k * .33 + rng.normal(0, .01), grains(.12, 12, lambda u: u, 2500, 6000, .003, .02), .1))  # 갑옷 쇳소리
    p += [(.05, buk(98, .6, .4), .6), (.71, buk(98, .6, .4), .5), (1.37, buk(98, .8, .4), .6)]
    x = mix(*p)
    x[:] *= np.interp(np.arange(len(x)), [0, len(x) * .5, len(x) * .8, len(x)], [1, 1, .75, .4])
    return room(x, .7, .2)


@sound
def s_hire():
    # 평조 느낌의 다섯 음: 레 솔 라 도 레
    p = [(0, pluck(146.8, 1.8, .45), .8), (.02, pluck(220, 1.6, .5), .5), (.3, pluck(293.7, 1.4, .55), .8), (.5, pluck(392, 1.4, .6, bend=45), .85),
         (.72, pluck(440, 2.2, .6, vib=32), 1)]
    return room(mix(*p), 1.0, .22)


@sound
def s_envoy():
    return room(mix((0, stone(784, 1.7)), (.32, stone(1046.5, 1.7), .85), (.64, stone(1174.7, 2.2), .95)), 1.6, .3)


@sound
def s_birth():
    p = [(i * .13, pluck(f, 1.5, .65), .7) for i, f in enumerate([293.7, 392, 440, 523.3])]
    p.append((.56, pluck(587.3, 2.0, .65, vib=25), 1))
    for i in range(14):
        p.append((.6 + .035 * i + rng.uniform(0, .02), coin(rng.uniform(4200, 6800)), .13 * np.sin(np.pi * (i + 1) / 15)))
    return room(mix(*p), 1.2, .28)


# ───────────── 전쟁 ─────────────
@sound
def s_horn():
    a = mix((0, horn(174.6, 1.9)), (.012, horn(175.5, 1.9), .7), (.02, horn(261.6, 1.86), .35))
    return room(mix((.05, a, .55), (0, buk(70, 1.2, .7)), (.95, buk(70, .8, .5), .6), (1.2, buk(70, 1.4, .8), 1)), 1.8, .32)


@sound
def s_clash():
    p = [(0, sword(.7, 1250), 1), (.23, sword(.5, 1600), .7), (.36, sword(.5, 1050), .75), (.66, sword(.6, 1450), .9), (.6, scrape(.3), .22), (.92, sword(1.0, 1150), 1)]
    p += [(at, thud(110, .16, .6), .4) for at in (.12, .5, .9)]
    return room(mix(*p), .8, .2, 6500)


@sound
def s_arrows():
    p = []
    for i in range(9):
        at = rng.uniform(0, .5)
        d = rng.uniform(.28, .42)
        hi = rng.uniform(2200, 3600)
        w = sweep_noise(d, lambda u: hi * (1 - .55 * u), .3) * (T(d)[:int(d * SR)] / d) ** .8 * np.clip((d - T(d)) / .03, 0, 1)
        p.append((at, w, rng.uniform(.5, 1.0)))
        p.append((at + d, mix((0, wood(rng.uniform(260, 480), .12)), (0, modal(.2, [(rng.uniform(90, 140), .5, .18)]))), rng.uniform(.3, .8)))
    p.append((0, modal(.35, [(165, 1, .25), (331, .5, .2), (497, .3, .12)]), .4))  # 시위
    return room(mix(*p), .7, .2)


def _shot(g=1.0):
    """총 한 방: 짧고 센 터짐과 뒤따르는 울림"""
    d = .5
    t = T(d)
    crack = noise(d, 500, 9000) * np.exp(-t / .018)
    body = noise(d, 90, 900) * np.exp(-t / .07)
    return mix((0, crack, 1.0), (0, body, .9), (0, thud(95, .15, .5), .6)) * g


@sound
def s_musket():
    p = [(0, _shot())] + [(rng.uniform(.03, .4), _shot(rng.uniform(.45, .8))) for _ in range(6)]
    return room(drive(mix(*p), 1.3), .8, .25, 5000)


@sound
def s_cannon():
    d = 1.8
    t = T(d)
    blast = noise(d, 40, 1400) * np.exp(-t / .16)
    roll = noise(d, 30, 220) * np.interp(t, [0, .05, .5, d], [0, 1, .45, 0])
    return room(drive(mix((0, thud(46, .8, .9), 1.3), (0, blast, 1.0), (0, noise(d, 800, 6000) * np.exp(-t / .03), .5), (0, roll, .7)), 1.6), 1.3, .28, 3500)


@sound
def s_rockets():
    p = []
    for i in range(12):
        w = sweep_noise(.55, lambda u: 900 + 2600 * u, .5) * np.interp(T(.55)[:int(.55 * SR)], [0, .04, .3, .55], [0, 1, .5, 0])
        p.append((i * .055 + rng.uniform(0, .03), w, rng.uniform(.5, .9)))
        p.append((i * .055, _shot(.25)))
    return room(mix(*p), .7, .2)


@sound
def s_fire():
    d = 2.6
    t = T(d)
    env = np.interp(t, [0, .25, .7, 1.8, d], [0, 1, .75, .55, 0])
    flut = np.interp(t, np.arange(0, d + .1, .06), .65 + .35 * rng.random(len(np.arange(0, d + .1, .06))))
    roar = noise(d, 60, 420) * env * flut
    whoosh = sweep_noise(.9, lambda u: 250 + 1300 * np.sin(np.pi * u) ** 1.5, .8) * np.sin(np.pi * T(.9) / .9) ** 1.3
    crack = grains(d, 240, lambda u: .06 + .88 * u, 700, 5000, .002, .014)
    pops = mix(*[(rng.uniform(.3, 2.1), wood(rng.uniform(350, 900), .06), rng.uniform(.3, 1)) for _ in range(9)])
    return room(mix((0, roar, 1), (0, whoosh, .7), (0, crack, .65), (0, pops, .45)), .5, .12)


@sound
def s_flood():
    d = 3.0
    t = T(d)
    env = np.interp(t, [0, .7, 1.1, 1.9, d], [.03, .55, 1, .6, 0])
    main = sweep_noise(d, lambda u: 160 + 900 * np.exp(-((u - .37) / .2) ** 2), 1.2) * env
    spray = noise(d, 2000, 9000) * np.interp(t, [0, .85, 1.1, 2, d], [0, .15, 1, .35, 0])
    p = [(0, main), (0, spray, .3), (1.0, thud(58, .7, .5), .8)]
    for _ in range(38):  # 물방울이 터지는 소리: 음이 살짝 올라간다
        dd = rng.uniform(.03, .09)
        tt = T(dd)
        f = rng.uniform(280, 1100)
        p.append((rng.uniform(.5, 2.7), np.sin(2 * np.pi * (f * tt + f * 2.5 * tt ** 2)) * np.exp(-5 * tt / dd) * np.clip(tt / .003, 0, 1), rng.uniform(.05, .2)))
    return room(mix(*p), .8, .18)


@sound
def s_duel():
    p = [(0, scrape(.35, 1800, 6000), .3), (.33, sword(.5, 1500), .8), (.62, sword(.5, 1300), .85), (.8, scrape(.45, 2200, 7500), .35), (1.2, sword(2.2, 980, 1.3), 1.1), (1.2, buk(66, 1.4, .5), .7)]
    return room(mix(*p), 1.6, .28, 7000)


@sound
def s_collapse():
    d = 2.2
    t = T(d)
    rum = noise(d, 35, 240) * np.interp(t, [0, .12, .8, d], [.3, 1, .6, 0])
    dust = noise(d, 700, 4500) * np.interp(t, [0, .3, .9, d], [0, 1, .5, 0])
    return room(drive(mix((0, thud(52, .9, .8), 1.2), (0, rum, .9), (.02, rubble(1.8, 90), 1), (0, dust, .13), (.55, thud(64, .6, .8), .8)), 1.5), 1.2, .22, 4000)


@sound
def s_win():
    p = []
    beat = .165
    for i, g in enumerate([1, 0, .6, .7, 1, 0, .6, .7, 1, .7, 1, .7, 1.2]):
        if g:
            p.append((i * beat, kkwaenggwari(.75 if i == 12 else .28, 1), .42 * g))
    for i, g in [(0, 1), (3, .7), (4, .9), (7, .7), (8, .9), (10, .9), (12, 1.3)]:
        p.append((i * beat, buk(84, .9, .7), .85 * g))
    p.append((0, jing(118, 2.2), .4))
    p.append((12 * beat, jing(118, 3.2), .75))
    return room(mix(*p), 1.3, .24, 6000)


@sound
def s_lose():
    p = [(0, buk(64, 1.2, .3), 1), (.62, buk(62, 1.2, .3), .8), (1.4, buk(59, 1.8, .3), .7), (1.42, jing(82, 3.4), .6)]
    a = horn(146.8, 1.5, .06)
    t = T(len(a) / SR)
    drop = np.interp(np.cumsum(2 ** (-np.clip(t - .5, 0, 1) * 2.2 / 12)), np.arange(len(a)), a)
    return room(mix(*p, (.1, band(drop, 80, 900, .8), .4)), 2.0, .34, 3000)


# ───────────── 시간과 역사 ─────────────
@sound
def s_turn():
    return room(mix((0, buk(74, 1.2, .6)), (.05, jing(124, 2.4), .5)), 1.2, .25)


@sound
def s_story():
    return room(mix((0, jing(147, 3.0, .08), .8), (0, stone(588, 1.6), .1)), 1.8, .3)


@sound
def s_fork():
    return room(mix((0, bell(104, 6.0))), 2.2, .25, 3500)


@sound
def s_death():
    return room(mix((0, bell(82, 3.6, .3), .9), (1.7, bell(82, 4.6, .3), 1)), 2.4, .32, 2500)


@sound
def s_unify():
    a = mix((0, horn(174.6, 1.0)), (.01, horn(261.6, 1.0), .5))
    b = mix((0, horn(233.1, 2.1)), (.01, horn(174.6, 2.1), .7), (.015, horn(349.2, 2.05), .4))
    p = [(0, a, .5), (.95, b, .6), (3.0, bell(104, 5), .7), (0, jing(116, 2.5), .4), (.95, jing(116, 4), .7)]
    for at, g in [(0, 1), (.32, .5), (.48, .6), (.64, .7), (.95, 1.2), (1.6, .6), (1.8, .6), (2.0, .7), (2.2, .7), (2.36, .75), (2.52, .8), (2.66, .85), (2.8, .9), (3.0, 1.4)]:
        p.append((at, buk(74, 1.1, .7), g * .8))
    return room(mix(*p), 2.0, .3)


@sound
def s_gameover():
    return room(mix((0, rubble(1.6, 60), .45), (0, thud(50, 1, .7), .9), (.5, jing(74, 4), .7), (1.3, bell(74, 5.5, .3), .8)), 2.6, .34, 2500)


# ───────────── 마무리와 저장 ─────────────
def finish(x):
    x = x - x.mean(0)
    for c in range(2):
        x[:, c] = band(x[:, c], 32, 15500, .5)
    # 가장 큰 0.2초의 세기를 맞춘 뒤 꼭대기를 부드럽게 눌러 소리마다 크기를 고르게 한다
    w = int(.2 * SR)
    m = band(x.mean(1), 150, 9000, .9)
    e = np.convolve(np.pad(m ** 2, (0, w)), np.ones(w) / w, "valid") if len(m) < 4 * w else np.array([np.mean(m[i:i + w] ** 2) for i in range(0, len(m) - w, w // 4)])
    x = x * (10 ** (-15 / 20) / np.sqrt(e.max()))
    lim = .89
    x = np.where(np.abs(x) > lim * .6, np.sign(x) * (lim * .6 + lim * .4 * np.tanh((np.abs(x) - lim * .6) / (lim * .4))), x)
    # 뒤쪽 침묵 자르기
    loud = np.where(np.abs(x).max(1) > .0012)[0]
    x = x[:loud[-1] + 1]
    n = min(len(x), int(.03 * SR))
    x[-n:] *= np.linspace(1, 0, n)[:, None]
    return x


def main():
    global rng
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:] or SOUNDS:
        rng = np.random.default_rng(zlib.crc32(name.encode()))
        x = finish(SOUNDS[name]())
        pcm = (x * 32767).astype("<i2").tobytes()
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", "-",
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", "5", str(OUT / f"{name}.ogg")], input=pcm, check=True)
        rms = 20 * np.log10(np.sqrt((x ** 2).mean()))
        print(f"{name:10s} {len(x) / SR:5.2f}s  peak {np.abs(x).max():.2f}  rms {rms:6.1f} dB")


if __name__ == "__main__":
    main()
