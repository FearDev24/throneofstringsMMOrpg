"""Sound effects generator (D-048, docs/AUDIO.md): renders every SFX of the game as a
short 16-bit mono WAV into assets/audio/sfx/.

All sounds are ORIGINAL: each one is a recipe of oscillators, noise, pitch slides,
envelopes and filters (sfxr-style synthesis), written here. Seeds come from the sound's
name, so a rerun writes the same PCM data.

    python3 tools/audio/sfx_gen.py            # all
    python3 tools/audio/sfx_gen.py hit_ step_ # only ids starting with these prefixes

Needs numpy. The id list must match resources/data/audio.json (tests/unit/test_audio.gd).
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from synth import (SR, bandpass, crush, echo, env, fade_edges, highpass, lowpass, midi_hz, mix,
                   n_of, normalize, osc, place, seed_of, sweep, t_of, trim_tail, white, write_wav)

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "audio", "sfx")


def tone(dur, kind, f0, f1=None, rng=None, duty=0.5, attack=0.004, sustain=0.0, punch=0.0,
         curve=2.0, vib=0.0, vib_rate=0.0, lp=None, hp=None, gain=1.0):
    """One sfxr-style voice: waveform + pitch slide + vibrato + envelope + filters."""
    n = n_of(dur)
    f = sweep(n, f0, f1 if f1 is not None else f0)
    if vib > 0:
        f = f * (1 + vib * np.sin(2 * np.pi * vib_rate * t_of(n)))
    x = osc(kind, f, rng, duty) * env(n, attack, sustain=sustain, punch=punch, curve=curve)
    if lp is not None:
        x = lowpass(x, sweep(n, *lp, curve="exp") if isinstance(lp, tuple) else lp)
    if hp is not None:
        x = highpass(x, sweep(n, *hp, curve="exp") if isinstance(hp, tuple) else hp)
    return x * gain


def noise(dur, rng, lp=None, hp=None, attack=0.002, curve=2.0, sustain=0.0, punch=0.0, gain=1.0):
    n = n_of(dur)
    x = white(n, rng) * env(n, attack, sustain=sustain, punch=punch, curve=curve)
    if lp is not None:
        x = lowpass(x, sweep(n, *lp, curve="exp") if isinstance(lp, tuple) else lp)
    if hp is not None:
        x = highpass(x, sweep(n, *hp, curve="exp") if isinstance(hp, tuple) else hp)
    return x * gain


def at(x, sec):
    """Delay a layer by `sec` seconds."""
    return np.concatenate([np.zeros(n_of(sec)), x])


def bell(dur, f, rng=None, partials=(1.0, 2.76, 5.4), amps=(1.0, 0.45, 0.22), gain=1.0):
    """Inharmonic struck bell/metal: sines at non-integer ratios, higher ones die faster."""
    n = n_of(dur)
    out = np.zeros(n)
    for i, (p, a) in enumerate(zip(partials, amps)):
        out += a * np.sin(2 * np.pi * f * p * t_of(n)) * env(n, 0.002, curve=2.0 + i * 1.5)
    return out * gain


def crackle(dur, rng, density=60, lp=6000, gain=1.0):
    """Random short pops (fire, electricity, snow crunch)."""
    n = n_of(dur)
    out = np.zeros(n)
    for _ in range(int(density * dur)):
        pos = rng.randint(0, n)
        k = rng.randint(20, 90)
        out = place(out, white(k, rng) * np.linspace(1, 0, k) * rng.uniform(0.3, 1.0), pos)
    return lowpass(out, lp) * gain


def arp(notes, step, kind="square", dur=None, duty=0.5, gain=1.0, curve=2.5, lp=None):
    """Quick arpeggio of midi notes, `step` seconds apart."""
    dur = dur or step * 1.6
    out = np.zeros(n_of(step * len(notes) + dur))
    for i, m in enumerate(notes):
        out = place(out, tone(dur, kind, midi_hz(m), duty=duty, curve=curve, lp=lp), n_of(step * i))
    return out * gain


# ---- recipes ----------------------------------------------------------------------------
# Every function returns a float array; `r` is the sound's own seeded RandomState.

def step_grass(r):
    return mix(noise(0.07, r, lp=(3200, 900), hp=300, gain=0.8), at(noise(0.05, r, lp=2200, hp=500, gain=0.35), 0.03))

def step_stone(r):
    return mix(tone(0.06, "sine", 190, 90, punch=0.6, gain=0.9), noise(0.04, r, hp=1800, lp=7000, gain=0.45, curve=3))

def step_wood(r):
    return mix(tone(0.09, "tri", 260, 200, punch=0.4, curve=3, lp=2400), tone(0.07, "sine", 520, 440, curve=4, gain=0.3),
               noise(0.02, r, hp=1500, gain=0.25))

def step_dirt(r):
    return mix(tone(0.07, "sine", 120, 70, punch=0.4, gain=0.8), noise(0.08, r, lp=1300, hp=120, gain=0.7))

def step_sand(r):
    return noise(0.13, r, hp=2200, lp=(7000, 3000), attack=0.02, curve=1.5, gain=0.6)

def step_snow(r):
    return mix(crackle(0.12, r, density=260, lp=4500, gain=1.0), noise(0.1, r, lp=900, gain=0.25, attack=0.01))

def step_mud(r):
    return mix(tone(0.12, "sine", 320, 130, vib=0.08, vib_rate=40, gain=0.7, lp=1200), noise(0.09, r, lp=700, gain=0.5))

def step_water(r):
    return mix(noise(0.14, r, lp=(2500, 900), hp=250, attack=0.01, gain=0.6), tone(0.08, "sine", 700, 1100, curve=3, gain=0.2))

def hit_sword(r):
    return mix(noise(0.07, r, hp=2500, gain=0.8, curve=3), bell(0.22, 1480, gain=0.35),
               tone(0.05, "square", 1900, 1200, duty=0.25, gain=0.2, curve=3), tone(0.06, "sine", 160, 80, gain=0.5))

def hit_axe(r):
    return mix(tone(0.12, "sine", 150, 55, punch=0.8, gain=1.0), noise(0.1, r, lp=(3500, 900), gain=0.8),
               tone(0.06, "square", 620, 220, duty=0.5, gain=0.25, curve=3, lp=2500))

def hit_club(r):
    return mix(tone(0.16, "sine", 120, 42, punch=1.0, gain=1.0), noise(0.1, r, lp=(1400, 400), gain=0.7))

def hit_fist(r):
    return mix(tone(0.08, "sine", 190, 80, punch=0.6, gain=0.9), noise(0.05, r, lp=1600, gain=0.5))

def hit_claw(r):
    a = noise(0.06, r, hp=(1800, 3800), lp=8000, gain=0.7)
    return mix(a, at(noise(0.06, r, hp=(1500, 3200), lp=7000, gain=0.55), 0.05), tone(0.07, "sine", 150, 90, gain=0.4))

def hit_bite(r):
    return mix(tone(0.05, "square", 400, 180, duty=0.3, gain=0.35, lp=2000), noise(0.07, r, lp=2500, hp=300, gain=0.7),
               at(tone(0.06, "sine", 140, 70, punch=0.5, gain=0.7), 0.02))

def swing_miss(r):
    n = n_of(0.2)
    x = white(n, r) * env(n, 0.05, curve=1.6)
    return bandpass(x, 350, np.concatenate([sweep(n // 2, 700, 2600), sweep(n - n // 2, 2600, 900)])) * 1.4

def block(r):
    return mix(bell(0.3, 880, partials=(1.0, 1.51, 2.63, 3.9), amps=(1, 0.6, 0.35, 0.2)), noise(0.03, r, hp=2000, gain=0.6),
               tone(0.05, "sine", 180, 110, gain=0.4))

def bow_shot(r):
    pluck = tone(0.2, "tri", 230, 190, attack=0.001, curve=3, gain=0.8)
    pluck += tone(0.2, "square", 460, 380, duty=0.2, curve=4, gain=0.15, lp=1800)
    n = n_of(0.16)
    whoosh = bandpass(white(n, r) * env(n, 0.01, curve=1.5), 800, sweep(n, 4000, 1400)) * 0.8
    return mix(pluck, at(whoosh, 0.02))

def throw(r):
    n = n_of(0.16)
    return bandpass(white(n, r) * env(n, 0.03, curve=1.4), 500, sweep(n, 1600, 3200)) * 1.2

# element flavours shared by wand shots, casts and impacts
def _fire_whoosh(r, dur, rise=False):
    n = n_of(dur)
    cut = sweep(n, 600, 3500) if rise else sweep(n, 3500, 500)
    return mix(lowpass(white(n, r) * env(n, 0.02, curve=1.4), cut) * 1.6, crackle(dur, r, 40, gain=0.5))

def wand_fire(r):
    return mix(_fire_whoosh(r, 0.22), tone(0.14, "square", 700, 260, duty=0.25, gain=0.25, lp=2500))

def wand_ice(r):
    return mix(arp([88, 93, 97], 0.035, "sine", dur=0.12, gain=0.5), noise(0.16, r, hp=4500, gain=0.35, curve=2.5))

def wand_energy(r):
    return mix(tone(0.18, "square", 640, 900, duty=0.3, vib=0.25, vib_rate=55, gain=0.4, lp=4000),
               crackle(0.18, r, 120, lp=9000, gain=0.6))

def wand_earth(r):
    return mix(tone(0.18, "tri", 210, 110, punch=0.4, gain=0.8), noise(0.16, r, lp=900, hp=80, gain=0.6), crackle(0.12, r, 40, lp=2500, gain=0.4))

def wand_holy(r):
    return mix(arp([81, 85, 88, 93], 0.03, "sine", dur=0.14, gain=0.55), noise(0.12, r, hp=6000, gain=0.15))

def wand_death(r):
    return mix(tone(0.22, "saw", 300, 140, vib=0.06, vib_rate=11, gain=0.5, lp=1400), noise(0.2, r, lp=500, gain=0.35, attack=0.03))

def cast_physical(r):
    return mix(swing_miss(r) * 0.9, at(tone(0.12, "sine", 200, 90, punch=0.5, gain=0.6), 0.06))

def cast_fire(r):
    return mix(_fire_whoosh(r, 0.4, rise=True), tone(0.35, "square", 180, 420, duty=0.25, gain=0.2, lp=1800))

def cast_ice(r):
    return mix(arp([76, 83, 88, 91, 95], 0.045, "sine", dur=0.2, gain=0.5), noise(0.35, r, hp=(3000, 7000), attack=0.1, gain=0.3, curve=1.5))

def cast_energy(r):
    return mix(tone(0.38, "square", 180, 1200, duty=0.4, vib=0.15, vib_rate=35, gain=0.35, lp=5000, attack=0.05, curve=1.3),
               crackle(0.38, r, 90, lp=9000, gain=0.5))

def cast_earth(r):
    return mix(tone(0.4, "tri", 70, 140, attack=0.05, curve=1.3, gain=0.9), noise(0.4, r, lp=(300, 900), attack=0.08, curve=1.3, gain=0.7),
               crackle(0.35, r, 30, lp=2000, gain=0.4))

def cast_holy(r):
    return mix(arp([72, 76, 79, 84, 88], 0.05, "tri", dur=0.25, gain=0.55), bell(0.45, 1318, gain=0.2))

def cast_death(r):
    return mix(tone(0.45, "saw", 110, 70, vib=0.05, vib_rate=6, gain=0.55, lp=900, attack=0.08, curve=1.2),
               tone(0.45, "sine", 330, 250, vib=0.03, vib_rate=5, gain=0.2, attack=0.1, curve=1.2), noise(0.4, r, lp=400, gain=0.4, attack=0.1))

def impact_physical(r):
    return mix(tone(0.18, "sine", 140, 45, punch=1.0), noise(0.14, r, lp=(2500, 500), gain=0.8))

def impact_fire(r):
    return mix(tone(0.35, "sine", 90, 40, punch=0.6, gain=0.9), lowpass(white(n_of(0.45), r) * env(n_of(0.45), 0.005, curve=1.8), sweep(n_of(0.45), 3000, 300)) * 1.4,
               crackle(0.45, r, 60, gain=0.5))

def impact_ice(r):
    out = noise(0.3, r, hp=3500, gain=0.6, curve=3)
    for i in range(7):
        out = mix(out, at(bell(0.15, r.uniform(1800, 4200), gain=0.25), r.uniform(0, 0.18)))
    return out

def impact_energy(r):
    return mix(crackle(0.35, r, 220, lp=10000, gain=1.0), tone(0.3, "square", 110, 90, duty=0.5, gain=0.3, lp=1500),
               tone(0.12, "sine", 150, 60, punch=0.5, gain=0.5))

def impact_earth(r):
    out = mix(tone(0.4, "sine", 80, 35, punch=0.8), noise(0.45, r, lp=(900, 200), gain=0.9))
    for i in range(6):
        out = mix(out, at(tone(0.04, "tri", r.uniform(300, 700), 150, gain=0.25), 0.05 + i * r.uniform(0.02, 0.05)))
    return out

def impact_holy(r):
    return mix(bell(0.6, 1046, partials=(1.0, 2.0, 3.0, 4.2), amps=(1, 0.5, 0.3, 0.15), gain=0.6), bell(0.6, 1318, gain=0.35),
               noise(0.2, r, hp=5000, gain=0.2))

def impact_death(r):
    return mix(tone(0.5, "saw", 95, 45, gain=0.6, lp=700), noise(0.5, r, lp=(600, 150), attack=0.02, gain=0.8, curve=1.5),
               tone(0.4, "sine", 440, 220, vib=0.05, vib_rate=7, gain=0.15))

def rune_throw(r):
    return mix(throw(r) * 0.8, arp([91, 96], 0.04, "sine", dur=0.08, gain=0.3))

def field_burn(r):
    return mix(lowpass(white(n_of(0.6), r), 700) * env(n_of(0.6), 0.05, sustain=0.3, curve=1.2) * 0.9, crackle(0.6, r, 70, lp=5000, gain=0.8))

def field_zap(r):
    return mix(tone(0.5, "square", 118, 122, duty=0.5, attack=0.01, sustain=0.3, curve=1.2, gain=0.3, lp=2500),
               crackle(0.5, r, 160, lp=10000, gain=0.8))

def field_venom(r):
    out = noise(0.55, r, lp=1200, attack=0.05, sustain=0.3, curve=1.2, gain=0.4)
    for i in range(8):
        out = mix(out, at(tone(0.05, "sine", r.uniform(250, 450), r.uniform(600, 900), gain=0.3), r.uniform(0, 0.45)))
    return out

def barrier(r):
    return mix(tone(0.5, "tri", 220, 330, attack=0.1, curve=1.3, gain=0.5), tone(0.5, "sine", 660, 990, attack=0.15, curve=1.3, gain=0.25),
               noise(0.4, r, hp=5000, attack=0.2, gain=0.15))

def heal(r):
    return mix(arp([72, 76, 79, 84], 0.06, "tri", dur=0.25, gain=0.6), arp([84, 88, 91], 0.08, "sine", dur=0.2, gain=0.25),
               noise(0.4, r, hp=7000, attack=0.1, gain=0.1))

def buff(r):
    return mix(tone(0.4, "square", 330, 660, duty=0.25, vib=0.04, vib_rate=12, attack=0.03, curve=1.4, gain=0.3, lp=3000),
               tone(0.4, "sine", 660, 1320, attack=0.05, curve=1.4, gain=0.25))

def conjure(r):
    out = arp([79, 83, 86, 91, 95], 0.05, "sine", dur=0.18, gain=0.5)
    return mix(out, noise(0.45, r, hp=4000, attack=0.15, gain=0.2, curve=1.5), at(bell(0.3, 1568, gain=0.3), 0.25))

def mana_shield(r):
    return mix(bell(0.35, 1175, partials=(1.0, 1.5, 2.0), amps=(1, 0.4, 0.3), gain=0.5), tone(0.3, "tri", 294, 294, gain=0.3))

def bind(r):
    out = np.zeros(1)
    for i in range(5):
        out = mix(out, at(bell(0.08, 2000 - i * 180, partials=(1.0, 2.3), amps=(1, 0.4), gain=0.4), i * 0.05))
    return mix(out, noise(0.3, r, hp=3000, gain=0.2))

def level_up(r):
    lead = np.zeros(n_of(1.3))
    for i, (m, d) in enumerate([(67, 0.1), (72, 0.1), (76, 0.1), (79, 0.2), (76, 0.1), (84, 0.6)]):
        lead = place(lead, tone(d + 0.05, "square", midi_hz(m), duty=0.25, curve=1.4, gain=0.35),
                     n_of([0, 0.1, 0.2, 0.3, 0.5, 0.6][i]))
    bass = mix(tone(0.3, "tri", midi_hz(48), curve=1.2, gain=0.5), at(tone(0.7, "tri", midi_hz(55), curve=1.5, gain=0.5), 0.6))
    return mix(lead, bass, at(arp([84, 88, 91, 96], 0.04, "sine", dur=0.3, gain=0.2), 0.62))

def skill_up(r):
    return mix(arp([79, 86], 0.08, "square", dur=0.2, duty=0.25, gain=0.35), arp([91], 0.1, "sine", dur=0.3, gain=0.15))

def quest(r):
    return mix(arp([74, 79, 83, 86], 0.09, "square", dur=0.22, duty=0.25, gain=0.35),
               at(tone(0.5, "tri", midi_hz(55), curve=1.4, gain=0.45), 0.27))

def loot(r):
    return mix(noise(0.12, r, lp=2500, hp=300, attack=0.02, gain=0.5), at(tone(0.07, "square", 880, 1320, duty=0.25, gain=0.25), 0.08))

def coin(r):
    out = np.zeros(1)
    for i in range(3):
        out = mix(out, at(bell(0.18, r.uniform(2400, 3600), partials=(1.0, 2.4, 3.9), amps=(1, 0.5, 0.25), gain=0.35), 0.025 + i * r.uniform(0.04, 0.07)))
    return mix(out, noise(0.03, r, hp=4000, gain=0.2))

def equip(r):
    return mix(noise(0.14, r, lp=(3000, 900), hp=250, attack=0.02, gain=0.6), at(bell(0.1, 1900, partials=(1.0, 2.2), amps=(1, 0.4), gain=0.3), 0.1),
               at(tone(0.05, "sine", 180, 120, gain=0.4), 0.1))

def potion(r):
    out = noise(0.05, r, hp=1500, gain=0.25)                         # cork
    for i in range(3):
        out = mix(out, at(tone(0.08, "sine", 260 + i * 60, 520 + i * 70, curve=2.5, gain=0.5), 0.08 + i * 0.1))
    return mix(out, at(tone(0.1, "sine", 180, 110, gain=0.4), 0.4))

def ui_click(r):
    return tone(0.03, "square", 1300, 1100, duty=0.25, curve=3, gain=0.35, lp=5000)

def ui_open(r):
    return mix(arp([76, 83], 0.045, "tri", dur=0.07, gain=0.5), noise(0.08, r, hp=2500, lp=6000, attack=0.02, gain=0.15))

def ui_close(r):
    return mix(arp([83, 76], 0.045, "tri", dur=0.07, gain=0.5), noise(0.06, r, hp=2500, lp=6000, gain=0.1))

def ui_error(r):
    return mix(tone(0.08, "square", 200, 190, duty=0.5, gain=0.25, lp=2000), at(tone(0.1, "square", 160, 150, duty=0.5, gain=0.25, lp=2000), 0.09))

def hurt_small(r):
    return mix(tone(0.12, "square", 900, 1300, duty=0.25, vib=0.1, vib_rate=30, curve=2, gain=0.35, lp=4000), noise(0.05, r, hp=2000, gain=0.1))

def hurt_medium(r):
    return mix(tone(0.2, "saw", 190, 130, vib=0.05, vib_rate=25, gain=0.5, lp=(1600, 700)), noise(0.12, r, lp=900, gain=0.4))

def hurt_large(r):
    return mix(tone(0.35, "saw", 95, 70, vib=0.08, vib_rate=18, gain=0.7, lp=(1100, 500), attack=0.02),
               noise(0.3, r, lp=600, gain=0.6, attack=0.02), tone(0.3, "square", 190, 140, duty=0.3, gain=0.15, lp=900))

def death_small(r):
    return mix(tone(0.3, "square", 1100, 300, duty=0.25, vib=0.1, vib_rate=20, curve=1.5, gain=0.3, lp=3500), noise(0.15, r, lp=1500, gain=0.2))

def death_medium(r):
    return mix(tone(0.5, "saw", 220, 70, vib=0.06, vib_rate=14, curve=1.4, gain=0.55, lp=(1800, 400)),
               at(tone(0.15, "sine", 110, 45, punch=0.6, gain=0.6), 0.35), noise(0.5, r, lp=700, gain=0.3, attack=0.05))

def death_large(r):
    roar = tone(0.9, "saw", 120, 45, vib=0.07, vib_rate=9, attack=0.03, curve=1.3, gain=0.6, lp=(1200, 250))
    thud = at(mix(tone(0.4, "sine", 70, 30, punch=1.0, gain=1.0), noise(0.5, r, lp=(800, 150), gain=0.8)), 0.7)
    return mix(roar, thud, noise(0.9, r, lp=500, gain=0.35, attack=0.1, curve=1.2))

# ---- Orc Chief mechanics (D-087) ------------------------------------------------------------
def boss_warn(r):
    """A wind-up: a low growl rising, a metal scrape (the axe raised). Must be heard in a fight."""
    growl = tone(0.75, "saw", 70, 120, vib=0.08, vib_rate=11, attack=0.05, curve=1.1, gain=0.55, lp=(700, 1400))
    scrape = noise(0.55, r, hp=2500, gain=0.25, attack=0.2, curve=1.4)
    return mix(growl, scrape)

def boss_slam(r):
    thud = tone(0.5, "sine", 85, 28, punch=1.0, gain=1.0)
    crack = noise(0.35, r, lp=(3200, 400), gain=0.9, curve=2.2)
    ring_ = at(tone(0.4, "tri", 620, 560, gain=0.18, curve=2.0), 0.02)
    return mix(thud, crack, ring_)

def boss_rupture(r):
    out = mix(tone(0.8, "sine", 60, 25, punch=0.8, gain=1.0), noise(0.9, r, lp=(900, 120), gain=0.9, attack=0.01, curve=1.6))
    for i in range(6):
        out = mix(out, at(noise(0.08, r, lp=2500, gain=0.4), 0.08 + i * 0.09))     # rocks rattling
    return out

def boss_charge(r):
    run = mix(*[at(tone(0.07, "sine", 90, 50, punch=1.0, gain=0.7), i * 0.09) for i in range(5)])
    return mix(run, noise(0.6, r, lp=(1500, 300), gain=0.45, attack=0.05, curve=1.3))

def boss_roar(r):
    roar = tone(1.1, "saw", 140, 70, vib=0.06, vib_rate=7, attack=0.06, curve=1.0, gain=0.7, lp=(1600, 500))
    low = tone(1.1, "square", 70, 45, duty=0.3, attack=0.08, curve=1.1, gain=0.35, lp=600)
    return mix(roar, low, noise(1.0, r, lp=900, gain=0.3, attack=0.1, curve=1.2))

def boss_phase(r):
    """A war horn: two long brassy notes, the second higher."""
    n1 = tone(0.6, "saw", 147, 147, vib=0.02, vib_rate=5, attack=0.06, sustain=0.6, curve=1.0, gain=0.6, lp=1400)
    n2 = at(tone(0.9, "saw", 196, 196, vib=0.025, vib_rate=5, attack=0.06, sustain=0.6, curve=1.0, gain=0.6, lp=1600), 0.55)
    return mix(n1, n2, at(tone(0.5, "sine", 60, 40, punch=0.8, gain=0.7), 0.55))

def player_hurt(r):
    return mix(tone(0.14, "saw", 240, 170, gain=0.45, lp=(1500, 800), curve=1.8), noise(0.05, r, lp=1200, gain=0.3))

def player_death(r):
    lead = np.zeros(1)
    for i, m in enumerate([72, 68, 65, 60]):
        lead = mix(lead, at(tone(0.35 if i == 3 else 0.2, "square", midi_hz(m), duty=0.5, curve=1.5, gain=0.3, lp=2500), i * 0.18))
    return mix(lead, at(tone(0.6, "tri", midi_hz(41), curve=1.2, gain=0.5), 0.54))

def npc_greet(r):
    a = tone(0.1, "tri", 520, 610, vib=0.03, vib_rate=18, gain=0.45, attack=0.01)
    b = at(tone(0.14, "tri", 660, 560, vib=0.03, vib_rate=18, gain=0.45, attack=0.01), 0.12)
    return mix(a, b, arp([88], 0.1, "square", dur=0.05, duty=0.125, gain=0.08))

def door(r):
    n = n_of(0.35)
    creak = osc("saw", sweep(n, 110, 170) * (1 + 0.15 * np.sin(2 * np.pi * 33 * t_of(n)) + 0.05 * white(n, r)))
    creak = bandpass(creak * env(n, 0.05, curve=1.2), 400, 2500) * 0.5
    return mix(creak, at(tone(0.12, "sine", 110, 55, punch=0.8, gain=0.8), 0.33), at(noise(0.08, r, lp=1500, gain=0.4), 0.33))

def portal(r):
    n = n_of(0.8)
    sw = bandpass(white(n, r) * env(n, 0.25, curve=1.3), 300, sweep(n, 800, 6000)) * 1.3
    ph = tone(0.8, "tri", 160, 640, vib=0.02, vib_rate=7, attack=0.2, curve=1.3, gain=0.35)
    return mix(sw, ph, at(arp([84, 91, 96], 0.05, "sine", dur=0.2, gain=0.2), 0.5))

def heartbeat(r):
    lub = mix(tone(0.12, "sine", 70, 42, punch=0.5, gain=1.0), noise(0.05, r, lp=200, gain=0.3))
    dub = tone(0.1, "sine", 60, 38, punch=0.4, gain=0.7)
    return mix(lub, at(dub, 0.18))

def train_thud(r):
    return mix(tone(0.08, "tri", 200, 140, punch=0.4, curve=3, gain=0.6, lp=2000), noise(0.05, r, lp=1800, gain=0.3))


SOUNDS = {name: fn for name, fn in list(globals().items())
          if callable(fn) and not name.startswith("_") and fn.__module__ == __name__
          and name not in ("tone", "noise", "at", "bell", "crackle", "arp", "render", "main")}

# Loudness per sound (dBFS peak): quiet foley, louder impacts. The buses do the rest.
PEAK = {"step_": -9.0, "ui_": -8.0, "heartbeat": -3.0, "train_thud": -9.0, "hurt_small": -6.0}


def render(name):
    r = np.random.RandomState(seed_of(name))
    x = SOUNDS[name](r)
    x = crush(x / (np.max(np.abs(x)) or 1.0), 10) if not name.startswith("step_") else x   # a touch of 10-bit grit
    peak = next((v for k, v in PEAK.items() if name.startswith(k)), -1.0)
    x = fade_edges(trim_tail(normalize(x, peak)))
    write_wav(os.path.join(OUT, name + ".wav"), x)
    return len(x) / SR


def main(argv):
    names = sorted(SOUNDS)
    if argv:
        names = [n for n in names if any(n.startswith(p) for p in argv)]
    total = 0.0
    for n in names:
        total += render(n)
        print("  %-16s ok" % n)
    print("%d sounds, %.1f s of audio -> %s" % (len(names), total, os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
    main(sys.argv[1:])
