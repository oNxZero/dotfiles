#!/usr/bin/env python3
"""Makes the colour themes and the wallpapers that belong to them. Everything here is drawn by this script.

themes.py colours FOLDER     one file per theme
themes.py wallpapers FOLDER  one picture per wallpaper, 3840x2160
"""
import sys
from pathlib import Path

# background, text, accent, red, orange, yellow, green, teal, blue, pink
THEMES = {
    "paper/light": "f7f7f5 0c0e12 20252d b8283c a84a15 835c00 2f7020 156a66 235a94 a13a64",
    "nord/dark": "2e3440 e5e9f0 88c0d0 e07b86 d08770 ebcb8b a3be8c 8fbcbb 81a1c1 d99bab",
    "kanagawa/dark": "1f1f28 dcd7ba e6c384 e46876 ffa066 e6c384 98bb6c 7aa89f 7e9cd8 d27e99",
    "forest/dark": "272e33 d3c6aa a7c080 e67e80 e69875 dbbc7f a7c080 83c092 7fbbb3 e0a3a8",
    "moon/dark": "0e1a2e dce6f2 ff8a85 f4707c f5a37c f2d08c 8fcfa0 6cc7cf 62a8e5 f2a3b0",
    "crimson/dark": "18181a ebe6e3 f2665f f2665f f0a070 e8cd80 9cc48a 86c5bd 8fb0dc eba0aa",
    "black/dark": "0b0b0c e8e8ea e8e8ea f0737c f0a070 e8cd80 93d08f 84cfc8 82b0ee eba8bb",
}


def rgb(h):
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]


def mix(a, b, t):
    return "".join(f"{round(x + (y - x) * t):02x}" for x, y in zip(rgb(a), rgb(b)))


def scheme(name):
    bg, text, accent, red, orange, yellow, green, teal, blue, pink = THEMES[name].split()
    light = name.endswith("light")
    on = "ffffff" if light else bg
    s = lambda t: mix(bg, text, t)
    quiet = lambda dark, bright: s(bright if light else dark)  # Grey text on white needs more ink to be easy to read
    c = {
        "background": bg, "onBackground": text, "surface": bg, "surfaceDim": mix(bg, "000000", .06 if light else .16), "surfaceBright": "ffffff" if light else s(.19),
        "surfaceContainerLowest": "ffffff" if light else mix(bg, "000000", .25), "surfaceContainerLow": s(.025), "surfaceContainer": s(.045),
        "surfaceContainerHigh": s(.1), "surfaceContainerHighest": s(.17), "onSurface": text, "surfaceVariant": s(.17), "onSurfaceVariant": quiet(.76, .86),
        "inverseSurface": text, "inverseOnSurface": bg, "outline": quiet(.45, .66), "outlineVariant": s(.19), "shadow": "000000", "scrim": "000000", "surfaceTint": accent,
    }
    for role, col in (("primary", accent), ("secondary", mix(accent, text, .45)), ("tertiary", mix(accent, text, .7))):
        up = role[0].upper() + role[1:]
        c |= {role: col, f"on{up}": on, f"{role}Container": mix(bg, col, .22), f"on{up}Container": text,
              f"{role}Fixed": col, f"{role}FixedDim": mix(col, bg, .15), f"on{up}Fixed": on, f"on{up}FixedVariant": s(.19), f"{role}_paletteKeyColor": col}
    c |= {"inversePrimary": mix(accent, bg, .5), "neutral_paletteKeyColor": s(.45), "neutral_variant_paletteKeyColor": s(.45)}
    for role, col in (("error", red), ("success", green)):
        up = role[0].upper() + role[1:]
        c |= {role: col, f"on{up}": on, f"{role}Container": mix(bg, col, .25), f"on{up}Container": mix(col, text, .6)}
    terms = [s(.19), red, green, yellow, blue, pink, teal, quiet(.8, .9), quiet(.36, .66), red, green, yellow, blue, pink, teal, quiet(.92, 1)]
    c |= {f"term{i}": t for i, t in enumerate(terms)}
    c |= {"rosewater": mix(pink, text, .6), "flamingo": mix(pink, text, .4), "pink": pink, "mauve": accent, "red": red, "maroon": mix(red, text, .2), "peach": orange,
          "yellow": yellow, "green": green, "teal": teal, "sky": mix(teal, blue, .4), "sapphire": mix(teal, blue, .7), "blue": blue, "lavender": accent}
    for k, col in (("klink", blue), ("kvisited", mix(blue, teal, .5)), ("knegative", red), ("kneutral", yellow), ("kpositive", green)):
        c |= {k: col, k + "Selection": col}
    c |= {"text": text, "subtext1": quiet(.88, .94), "subtext0": quiet(.76, .86), "overlay2": quiet(.65, .78), "overlay1": quiet(.55, .7), "overlay0": quiet(.45, .62), "surface2": s(.32), "surface1": s(.19),
          "surface0": s(.1), "base": bg, "mantle": mix(bg, "000000", .1), "crust": mix(bg, "000000", .2)}
    return "".join(f"{k} {v}\n" for k, v in c.items())


def wallpapers(folder):
    import numpy as np
    from PIL import Image
    W, H = 3840, 2160
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    col = lambda h: np.array(rgb(h), np.float32)

    def line(seed, base, height, rough=.5, start=2, octaves=9):
        """One mountain or wave line: a sum of finer and finer smooth noise."""
        r, x, y = np.random.default_rng(seed), np.linspace(0, 1, W), np.zeros(W)
        amp, n = 1., start
        for _ in range(octaves):
            p = r.uniform(-1, 1, n + 3)
            f = x * n
            i = f.astype(int)
            t = f - i
            t = t * t * (3 - 2 * t)
            y += amp * (p[i] * (1 - t) + p[i + 1] * t)
            amp *= rough
            n *= 2
        return (base - height * y).astype(np.float32)

    def down(top, bottom, a=0., b=1.):
        t = np.clip((yy / H - a) / (b - a), 0, 1)[..., None]
        return col(top) * (1 - t) + col(bottom) * t

    def below(img, y, colour, fade=None, reach=600, amount=.7):
        """Fills everything under a line. With fade it gets misty towards the bottom."""
        cover = np.clip(yy - y[None] + .5, 0, 1)[..., None]
        c = col(colour)
        if fade:
            t = np.clip((yy - y[None]) / reach, 0, 1)[..., None] * amount
            c = c * (1 - t) + col(fade) * t
        return img * (1 - cover) + c * cover

    def disc(img, x, y, r, colour, glow=0., wide=500):
        d = np.hypot(xx - x, yy - y)
        g = np.exp(-np.clip(d - r, 0, None) / wide)[..., None] * glow
        img = img * (1 - g) + col(colour) * g
        c = np.clip(r - d + .5, 0, 1)[..., None]
        return img * (1 - c) + col(colour) * c

    def stars(img, seed, n, colour, until):
        r = np.random.default_rng(seed)
        for _ in range(n):
            x, y = int(r.integers(6, W - 6)), int(r.integers(6, until))
            s, a = r.uniform(.8, 2.1), r.uniform(.15, .8) * (1 - y / until * .7)
            v, u = np.mgrid[-6:7, -6:7]
            k = np.exp(-(u * u + v * v) / (2 * s * s))[..., None] * a
            img[y - 6:y + 7, x - 6:x + 7] = img[y - 6:y + 7, x - 6:x + 7] * (1 - k) + col(colour) * k
        return img

    def trees(seed, base, tall, gap):
        """The top line of a row of firs."""
        r, y, x = np.random.default_rng(seed), base.copy(), -50.
        while x < W + 50:
            h = tall * r.uniform(.55, 1.15)
            half = h * r.uniform(.17, .23)
            a, b = int(max(0, x - half)), int(min(W, x + half))
            if b > a:
                foot = base[min(W - 1, max(0, int(x)))]
                d = np.abs(np.arange(a, b) - x) / half
                steps = 7
                level = d * steps  # branches: down in steps, each one sweeping out a bit
                up = 1 - (np.floor(level) + (level % 1) ** 2.2 * .75) / steps
                y[a:b] = np.minimum(y[a:b], foot - h * up)
            x += gap * r.uniform(.45, 1.4)
        return y

    def nord_mountains():
        img = stars(down("272d38", "56657d", 0, .75), 3, 420, "eceff4", 1000)
        img = disc(img, 2850, 520, 92, "eceff4", .16, 420)
        for seed, base, h, c, f in ((11, 1130, 330, "5a6a83", "7a8ba4"), (12, 1330, 300, "4a586f", "66768f"), (13, 1560, 260, "3c485c", "53627a"), (14, 1800, 210, "303a4a", "404c60"), (15, 2010, 150, "242b37", "2b3340")):
            img = below(img, line(seed, base, h, .5, 3), c, f, 520)
        return img

    def nord_aurora():
        img = down("1d232e", "35425a")
        x = np.arange(W) / W
        for seed, base, c, a in ((21, 1050, "8fbcbb", .62), (22, 820, "88c0d0", .5), (23, 1230, "a3be8c", .36)):
            y = line(seed, base, 260, .42, 2, 4)
            ray = 1 + .35 * np.interp(np.arange(W), np.arange(0, W + 24, 24), np.random.default_rng(seed).uniform(-1, 1, W // 24 + 1))
            d = y[None] - yy
            glow = np.where(d > 0, np.exp(-np.clip(d, 0, None) / 330), np.exp(np.clip(d, -2000, 0) / 38))
            g = (glow * ray * (.35 + .65 * np.sin(np.pi * np.clip(x * 1.15 - .05, 0, 1)) ** 1.3))[..., None] * a
            img = img * (1 - g) + col(c) * g
        img = stars(img, 5, 520, "eceff4", 1500)
        img = below(img, line(24, 1760, 190, .5, 3), "252c39", "2e3747", 500)
        return below(img, line(25, 1990, 120, .5, 4), "191e27")

    def paper_hills():
        img = disc(down("ffffff", "eceded"), 2700, 640, 210, "ffffff", .5, 700)
        img = disc(img, 2700, 640, 210, "f3e3dc")
        for seed, base, h, c in ((31, 1130, 230, "e3e6ea"), (32, 1330, 230, "d3d8de"), (33, 1560, 210, "bfc6cf"), (34, 1800, 170, "a4adb9"), (35, 2010, 120, "818c9b")):
            img = below(img, line(seed, base, h, .47, 2), c, "f5f6f6", 620, .85)
        return img

    def paper_folds():
        img = np.broadcast_to(col("fbfbfa"), (H, W, 3)).copy()
        x = np.arange(W, dtype=np.float32)
        for i in range(9):
            y = (330 + i * 235 + 170 * np.sin(x / W * 4.1 + i * .55) + 80 * np.sin(x / W * 9.3 - i * .8)).astype(np.float32)
            d = y[None] - yy
            shade = np.where(d > 0, np.exp(-np.clip(d, 0, None) / 60) * .13, 0)[..., None]
            img = below(img * (1 - shade), y, mix("fbfbfa", "dfe3e8", i / 8), "ffffff", 260, .6)
        return img

    def kanagawa_waves():
        img = stars(down("16161d", "363646", 0, .7), 6, 320, "dcd7ba", 900)
        img = disc(img, 2760, 620, 170, "e6c384", .2, 480)
        x = np.arange(W, dtype=np.float32) / W
        for seed, base, h, c, f, p in ((41, 1250, 110, "49506e", "363c55", .4), (42, 1450, 150, "3a4260", "2a3048", 1.7), (43, 1690, 170, "2d3450", "20243a", 3.1), (44, 1930, 160, "1c2033", "16161d", 4.5)):
            y = (base - h * np.abs(np.sin(x * 7.5 + p)) ** 1.3 + line(seed, 0, h * .1, .4, 2, 3)).astype(np.float32)
            foam = np.exp(-((yy - y[None] - 5) / 4) ** 2)[..., None] * .55
            img = below(img, y, c, f, 340, .9)
            img = img * (1 - foam) + col("dcd7ba") * foam
        return img

    def crimson_moon():
        img = disc(down("1b1b1e", "5a5254", 0, .7), 2560, 720, 330, "e2473f", .3, 620)
        for seed, base, h, c, f in ((61, 1180, 280, "4d4749", "6a5f60"), (62, 1400, 250, "393538", "544c4e"), (63, 1650, 200, "28262a", "3c373a")):
            img = below(img, line(seed, base, h, .5, 3), c, f, 480)
        return below(img, trees(64, line(64, 2060, 80, .45, 2), 330, 88), "121214")

    def forest_mist():
        img = disc(down("8fa39a", "c6cdb8", 0, .6), 2500, 560, 120, "f0ead2", .4, 600)
        for seed, base, h, tall, gap, c, f in ((51, 1120, 120, 130, 34, "7d938b", "a9b6a6"), (52, 1340, 130, 200, 50, "5f776f", "8da096"), (53, 1590, 120, 290, 72, "435951", "6c8279"), (54, 1860, 100, 400, 104, "2e3f3a", "43564f"), (55, 2160, 70, 520, 150, "1c2724", None)):
            img = below(img, trees(seed, line(seed, base, h, .45, 2), tall, gap), c, f, 520, .85)
        return img

    def moon_night():
        img = stars(down("0a1424", "2b4a70", 0, .85), 8, 620, "dce6f2", 1500)
        for i in range(7):  # From new to full and back
            t = (i - 3) / 3
            x, y, r = W / 2 + t * 1380, 560 + 210 * t * t, 150 - 46 * abs(t)
            img = disc(img, x, y, r, "1b2c47", .1 * (1 - abs(t)), 260)
            u, v = (xx - x) / r, (yy - y) / r
            edge = np.sqrt(np.clip(1 - v * v, 0, None))
            lit = (u - edge * (1 if t < 0 else -1) * (1 - 2 * (1 - abs(t)))) * (1 if t < 0 else -1)
            k = (np.clip(lit * r / 1.5 + .5, 0, 1) * np.clip(r - np.hypot(xx - x, yy - y) + .5, 0, 1))[..., None]
            img = img * (1 - k) + col("f3ead8" if t else "ff8a85") * k
        for seed, base, h, c, f in ((81, 1330, 260, "2a466b", "38597f"), (82, 1560, 230, "1f3553", "2b4668"), (83, 1800, 190, "162740", "1f3553")):
            img = below(img, line(seed, base, h, .5, 3), c, f, 480)
        return below(img, trees(84, line(84, 2080, 80, .45, 2), 300, 84), "0a1424")

    def black_lines():
        r, f = np.random.default_rng(71), np.zeros((H, W), np.float32)
        for _ in range(16):
            x, y, s = r.uniform(-300, W + 300), r.uniform(-300, H + 300), r.uniform(320, 900)
            f += r.uniform(-1, 1) * np.exp(-((xx - x) ** 2 + (yy - y) ** 2) / (2 * s * s))
        v = f * 13
        gy, gx = np.gradient(v)
        d = np.abs(v - np.round(v)) / (np.hypot(gx, gy) + 1e-6)
        k = np.clip(1.9 - d, 0, 1)[..., None] * np.where(np.round(v) % 5 == 0, .34, .13)[..., None]
        return col("0b0b0c") * (1 - k) + col("e8e8ea") * k

    folder.mkdir(parents=True, exist_ok=True)
    for f in (nord_mountains, nord_aurora, paper_hills, paper_folds, kanagawa_waves, crimson_moon, forest_mist, moon_night, black_lines):
        img = f() + np.random.default_rng(1).normal(0, .7, (H, W, 1))  # a little noise, or the sky gets stripes
        Image.fromarray(np.clip(img + .5, 0, 255).astype(np.uint8)).save(folder / (f.__name__.replace("_", "-") + ".jpg"), quality=93, subsampling=0)


if __name__ == "__main__" and len(sys.argv) == 3 and sys.argv[1] in ("colours", "wallpapers"):
    to = Path(sys.argv[2])
    if sys.argv[1] == "wallpapers":
        wallpapers(to)
    else:
        for name in THEMES:
            p = to / (name + ".txt")
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(scheme(name))
else:
    sys.exit(__doc__)
