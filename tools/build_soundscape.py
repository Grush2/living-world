"""Generate original non-musical game ambience and Foley. Run once from repo root."""
from pathlib import Path
import wave
import numpy as np

OUT = Path("assets/audio/field")
OUT.mkdir(parents=True, exist_ok=True)
R = 22050
rng = np.random.default_rng(128982)


def band(seconds, low, high):
    n = round(seconds * R)
    f = np.fft.rfftfreq(n, 1/R)
    mask = (1 - np.exp(-(f/low)**4)) * np.exp(-(f/high)**2)
    a = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * mask, n)
    return a / np.std(a)


def add(track, at, event):
    idx = (round(at * R) + np.arange(len(event))) % len(track)
    track[idx] += event


def write(name, a, peak):
    a = a - np.mean(a)
    if peak > 0.6:
        ramp = np.linspace(0, 1, 150)
        a[:150] *= ramp
        a[-150:] *= ramp[::-1]
    a *= peak / np.max(np.abs(a))
    print(name, round(10*np.log10(np.mean(a*a)), 1), 'dB RMS')
    with wave.open(str(OUT / (name + ".wav")), "wb") as w:
        w.setparams((1, 2, R, 0, "NONE", ""))
        w.writeframes((32767*a).round().astype("<i2").tobytes())


def tone(hz):
    return np.sin(2*np.pi*np.cumsum(hz)/R)


def time(sec):
    return np.arange(round(sec*R))/R


for name in ("canopy", "dusk", "brook", "embers"):
    length = 20 if name in ("canopy", "dusk") else 10
    sway = np.tanh(band(length, 0.08, 0.23))
    a = band(length, 88, 440)*(0.72 + 0.18*sway)
    if name in ("canopy", "dusk"):
        a += band(length, 550, 2650)*(0.21 + 0.12*sway)
        if name == "canopy":
            for at in (0.8, 6.7, 9.5, 16.3):
                base = rng.uniform(1250, 2030)
                for k in range(rng.integers(2, 5)):
                    t = time(rng.uniform(0.13, 0.32))
                    x = t/t[-1]
                    chirp = tone(base*(1+0.2*np.sin(4*x+k)+0.014*np.sin(110*t)))
                    add(a, at, chirp*np.sin(np.pi*x)**3 * rng.uniform(.24,.57))
                    at += t[-1]+rng.uniform(.015,.14)
        else:
            for at in (2, 7, 14, 17):
                t = time(1.7)
                trill = (0.5+0.5*np.sin(2*np.pi*rng.uniform(11,19)*t))**3
                add(a, at, .27*trill*tone(3240+60*np.sin(t*23))*np.sin(np.pi*t/1.7)**2)
            for at in (10, 10.83):
                t = time(.66)
                add(a, at, .56*tone(389+42*np.sin(6*t))*np.sin(np.pi*t/.66)**2)
    elif name == "brook":
        a += band(length, 510, 3250)*(.75+.23*sway)
        for _ in range(3400):
            t = time(.075)
            f = rng.uniform(340, 2750)
            bubble = tone(f*(1+.07*(1-np.exp(-125*t))))*t*225*np.exp(-rng.uniform(60,175)*t)
            add(a, rng.uniform(0,length), bubble*rng.uniform(.03,.3))
    else:
        a += band(length, 340, 1950)*(.42+.15*sway)
        for _ in range(220):
            t = time(.09)
            add(a, rng.uniform(0,length), band(.09, 520, rng.uniform(950,4100)) *
                np.exp(-rng.uniform(45,180)*t)*(1-np.exp(-1100*t))*rng.uniform(.18,1.85))
    write(name,a,.53)

for name in ("step", "sole", "leaves", "knap", "timber", "bundle", "pour"):
    a = time(.74)*0
    if name in ("step", "sole", "leaves", "bundle"):
        for k in range(22):
            t = time(.15)
            add(a, rng.uniform(.02,.17 if name in ("step","sole") else .51),
                band(.15, 350, rng.uniform(980,3900))*np.sin(np.pi*t/.15)**3*rng.uniform(.1,.45))
        if name != "leaves":
            t = time(.34)
            add(a, .01, 6*band(.34, 68, 228 if name!="bundle" else 370)*(1-np.exp(-43*t))*np.exp(-22*t))
    elif name == "pour":
        for _ in range(48):
            t = time(.08)
            add(a,rng.uniform(.02,.56),tone(rng.uniform(340,960)*(1+6*t))*np.sin(np.pi*t/.08)**2)
    else:
        for at, level in ((.04,1),(.265,.59 if name=="knap" else .08)):
            t = time(.39)
            hz = 835 if name=="knap" else 126
            strike = band(.39, 130, 3300)*np.exp(-65*t)
            for ratio in (1,1.53,2.77,4.32):
                strike += .6*tone(hz*ratio*(1+.11*np.exp(-80*t)))*np.exp(-ratio*31*t)/ratio
            add(a,at,level*strike*(1-np.exp(-620*t)))
            add(a,at,level*band(.39,85,1100)*(1-np.exp(-88*t))*np.exp(-22*t))
    if name in ("step", "sole"):
        # Muffle the transient and the low thump of a footfall in leaf litter.
        f = np.fft.rfftfreq(len(a), 1/R)
        response = (1 - .68*np.exp(-(f/245)**2))*np.exp(-(f/1600)**2)
        a = np.fft.irfft(np.fft.rfft(a)*response, len(a))
        a *= (1 - np.exp(-time(.74)*30))
    write(name,a,.76)
