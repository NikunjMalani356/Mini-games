"""Builds every sound in assets/sfx from scratch (no samples, no licences).
Run: python3 tool/make_sounds.py   (needs numpy)"""
import numpy as np, wave, os
SR = 44100
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sfx')
rng = np.random.default_rng(7)

def T(d): return np.arange(int(SR * d)) / SR
def env(t, a=.004, d=.2): return np.minimum(t / a, 1) * np.exp(-t / d)
def sweep(f0, f1, dur, k=1.0):
    t = T(dur); f = f1 + (f0 - f1) * np.exp(-t * k * 5 / dur)
    return t, np.sin(2 * np.pi * np.cumsum(f) / SR)
def bell(f, dur=.6, d=.22, bright=.35):
    t = T(dur)
    s = np.sin(2*np.pi*f*t) + bright*np.sin(2*np.pi*f*2.0*t)*np.exp(-t/.09) + bright*.6*np.sin(2*np.pi*f*3.01*t)*np.exp(-t/.05)
    return s * env(t, .003, d)
def marimba(f, dur=.5):
    t = T(dur)
    return (np.sin(2*np.pi*f*t)*np.exp(-t/.16) + .3*np.sin(2*np.pi*f*3.93*t)*np.exp(-t/.035)) * np.minimum(t/.002, 1)
def bubble(f0, f1, dur):
    """A round, soft drop: the tone climbs quickly and fades, with a warm octave below."""
    t = T(dur); f = f0 + (f1 - f0) * (1 - np.exp(-t / .018)); p = 2 * np.pi * np.cumsum(f) / SR
    return (np.sin(p) + .35*np.sin(p / 2) + .1*np.sin(2 * p)*np.exp(-t/.012)) * env(t, .003, dur * .24)
def noise(dur): return rng.uniform(-1, 1, int(SR * dur))
def lp(x, fc):
    fc = np.broadcast_to(fc, x.shape); a = 1 - np.exp(-2*np.pi*fc/SR); y = np.empty_like(x); s = 0.0
    for i in range(len(x)):
        s += a[i] * (x[i] - s); y[i] = s
    return y
def mix(*parts):
    n = max(int(o * SR) + len(s) for o, s in parts); r = np.zeros(n)
    for o, s in parts: i = int(o * SR); r[i:i+len(s)] += s
    return r
def save(name, x, peak=.8, sr=SR):
    x = x / (np.abs(x).max() + 1e-9) * peak
    n = min(200, len(x)//4); x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes((x * 32767).astype('<i2').tobytes())
def note(n): return 440 * 2 ** ((n - 69) / 12)

os.makedirs(OUT, exist_ok=True)
save('tap', bubble(430, 760, .11), .5)
t, s = sweep(420, 900, .11); save('pop', s*env(t,.003,.035), .6)
t, s = sweep(300, 150, .13); save('place', s*env(t,.002,.04) + .25*lp(noise(.13), 1800)*env(t,.001,.012), .7)
t = T(.16); save('slide', lp(noise(.16), 900 + 2600*t/.16)*np.sin(np.pi*t/.16)**1.5, .4)
t = T(.26); w = np.sign(np.sin(2*np.pi*150*t))*.3 + np.sin(2*np.pi*150*t) + np.sin(2*np.pi*142*t); save('wrong', lp(w, 900.)*env(t,.004,.09), .55)
save('select', mix((0, bubble(430, 760, .11)), (.055, bubble(640, 1080, .15)*.8)), .5)
t = T(.32); save('whoosh', lp(noise(.32), 300 + 3500*np.sin(np.pi*t/.32)**2)*np.sin(np.pi*t/.32)**2, .5)
t = T(.09); save('flip', lp(noise(.09), 5000.)*env(t,.002,.018) + .5*sweep(700,350,.09)[1]*env(t,.002,.02), .5)
t, s = sweep(260, 110, .16); save('bounce', s*env(t,.002,.05), .7)
t = T(.07); save('hit', (np.sin(2*np.pi*1900*t)+.6*np.sin(2*np.pi*2750*t)+.3*noise(.07))*env(t,.0008,.011), .6)
t, s = sweep(330, 70, .3); save('pocket', s*env(t,.003,.09) + .3*lp(noise(.3), 700.)*env(t,.01,.06), .75)
t = T(.5); save('splash', lp(noise(.5), 3800*np.exp(-t/.16)+300)*env(t,.012,.15), .6)
t, s = sweep(150, 38, .6); save('boom', s*env(t,.002,.2) + .8*lp(noise(.6), 1800*np.exp(-t/.12)+90)*env(t,.002,.17), .85)
t, s = sweep(190, 60, .15); save('kick', s*env(t,.001,.05) + .3*noise(.15)*env(t,.0008,.006), .8)
save('coin', mix((0, bell(note(88), .3, .06)), (.07, bell(note(93), .5, .16))), .45)
save('star', mix((0, bell(note(84), .6, .2)), (.05, bell(note(91), .6, .22)*.7)), .55)
save('hint', mix(*[(i*.06, bell(note(n), .5, .16)) for i, n in enumerate((76, 80, 83, 88))]), .5)
t, s = sweep(520, 300, .12); save('undo', s*env(t,.003,.04), .5)
save('clear', mix(*[(i*.045, marimba(note(n))) for i, n in enumerate((72, 76, 79, 84))], (0, lp(noise(.25), 5000.)*env(T(.25),.02,.07)*.2)), .65)
save('combo', mix(*[(i*.05, bell(note(n), .5, .14)) for i, n in enumerate((76, 79, 83, 86, 91))]), .6)
save('win', mix(*[(o, bell(note(n), 1.1, .3)*g) for o, n, g in ((0,67,1),(.1,72,1),(.2,76,1),(.3,79,1),(.44,84,1.2),(.44,76,.6),(.44,67,.6),(.44,60,.5))]), .7)
save('goal', mix(*[(o, bell(note(n), .9, .28)) for o, n in ((0,72),(.12,72),(.24,79),(.24,76),(.38,84))], (0, lp(noise(1.1), 1500.)*np.sin(np.pi*T(1.1)/1.1)**1.2*.55)), .7)
save('lose', mix(*[(o, marimba(note(n), .7)) for o, n in ((0,67),(.16,64),(.32,60),(.5,55))]), .6)
save('start', mix(*[(o, marimba(note(n), .6)) for o, n in ((0,60),(.08,67),(.16,72),(.24,76))]), .55)
save('hard', mix(*[(o, bell(note(n), .8, .25, .6)) for o, n in ((0,57),(0,60),(.18,57),(.18,63),(.36,56),(.36,62))]), .6)
t = T(.05); save('tick', np.sin(2*np.pi*1300*t)*env(t,.001,.008), .35)
t, s = sweep(500, 760, .08); save('paint', s*env(t,.003,.03), .35)
t = T(.4); save('shatter', sum(np.sin(2*np.pi*f*t+p)*np.exp(-t/d) for f,p,d in ((2300,0,.05),(3100,1,.07),(4200,2,.05),(5400,.5,.04)))*.4 + noise(.4)*np.exp(-t/.03), .5)
for i, n in enumerate((60, 62, 64, 67, 69, 72, 74, 76, 79, 81)):
    save(f'merge{i}', mix((0, marimba(note(n+5))), (.03, bell(note(n+17), .3, .07)*.35)), .62)

# Calm looping background music: soft pads with a sparse marimba line.
sr2 = 22050; beat = 60/76; bars = 16; L = int(sr2*beat*4*bars); m = np.zeros(L)
def add(o, s):
    i = int(o*sr2); idx = (i + np.arange(len(s))) % L; np.add.at(m, idx, s)   # wraps, so the loop has no seam
chords = [(48,55,64,67),(45,52,60,67),(41,53,60,64),(43,55,59,62),(48,55,64,71),(40,52,59,67),(41,53,57,64),(43,50,59,65)]
pent = [72,74,76,79,81,84]
r = np.random.default_rng(21)
for b in range(bars):
    d = beat*4; t = np.arange(int(sr2*(d+1.2)))/sr2
    e = np.minimum(t/.9, 1)*np.clip((d+1.2-t)/1.2, 0, 1)
    for n in chords[b % 8]:
        f = note(n); add(b*d, (np.sin(2*np.pi*f*t)+.5*np.sin(2*np.pi*f*1.004*t)+.12*np.sin(4*np.pi*f*t))*e*.055)
    prev = r.integers(0, 6)
    for q in range(8):
        if r.random() < (.62 if q % 2 == 0 else .3):
            prev = int(np.clip(prev + r.integers(-2, 3), 0, 5)); f = note(pent[prev])
            tt = np.arange(int(sr2*1.4))/sr2
            add(b*d + q*beat/2, (np.sin(2*np.pi*f*tt)*np.exp(-tt/.35)+.2*np.sin(2*np.pi*f*4*tt)*np.exp(-tt/.05))*np.minimum(tt/.004,1)*.13*(.7+.3*r.random()))
save_n = m/np.abs(m).max()*.5
with wave.open(os.path.join(OUT, 'music.wav'), 'wb') as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr2); w.writeframes((save_n*32767).astype('<i2').tobytes())
