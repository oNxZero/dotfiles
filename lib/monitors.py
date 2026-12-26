#!/usr/bin/env python3
"""Finds the monitors, and writes the file with everything about this PC.

list                       name|width|height|hz, one per line
pc JSON                    prints pc.lua
rules JSON SRC             prints the KDE window rules for this screen size
"""
import glob, json, subprocess, sys


def run(*cmd):
    try:
        return json.loads(subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None


SCALE = {}  # Name: how much bigger things are drawn, as you had it in KDE


def fits(w, h, want):
    """The closest scale that gives whole pixels, others are refused by Hyprland."""
    good = [k / 120 for k in range(60, 481) if w * 120 % k == 0 and h * 120 % k == 0]
    return round(min(good, key=lambda s: abs(s - want)), 6)


def monitors():
    found = []
    for o in (run("kscreen-doctor", "-j") or {}).get("outputs", []):
        if o.get("connected") and o.get("modes"):
            size = lambda m: m["size"]["width"] * m["size"]["height"]
            best = max(o["modes"], key=lambda m: (size(m), m["refreshRate"]))
            found.append([o["name"], best["size"]["width"], best["size"]["height"], round(best["refreshRate"])])
            SCALE[o["name"]] = o.get("scale") or 1
    if found:
        return found
    for o in run("hyprctl", "monitors", "all", "-j") or []:
        found.append([o["name"], o["width"], o["height"], round(o["refreshRate"])])
        SCALE[o["name"]] = o.get("scale") or 1
    if found:
        return found
    for path in sorted(glob.glob("/sys/class/drm/card*-*")):
        try:
            if open(path + "/status").read().strip() != "connected":
                continue
            w, h = open(path + "/modes").read().split()[0].split("x")
        except (OSError, ValueError, IndexError):
            continue
        found.append([path.split("/")[-1].split("-", 1)[1], int(w), int(h.rstrip("i")), 0])  # 0: this place does not know the Hz
    return found


def lua(v, pad=""):
    if isinstance(v, bool):
        return str(v).lower()
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, dict):
        return "{ " + ", ".join(f"{k} = {lua(x)}" for k, x in v.items()) + " }"
    return "{" + "".join(f"\n{pad}    {lua(x)}," for x in v) + (f"\n{pad}" if v else "") + "}"


def place(cfg):
    """Where every monitor sits, seen from the main one. Nothing may be left of or above 0,0."""
    monitors()
    scale = {n: fits(w, h, SCALE.get(n, 1)) for n, w, h, _ in cfg["monitors"]}
    # Places are counted in scaled pixels
    mons = {n: [n, round(w / scale[n]), round(h / scale[n]), hz] for n, w, h, hz in cfg["monitors"]}
    real = {m[0]: m for m in cfg["monitors"]}
    spots, reach = {}, {}
    main = mons[cfg["main"]]
    spots[main[0]] = (0, 0)
    for name, side in cfg.get("sides", {}).items():
        _, w, h, _ = mons[name]
        gone = reach.get(side, 0)
        spots[name] = {"above": (0, -h - gone), "below": (0, main[2] + gone), "left": (-w - gone, 0), "right": (main[1] + gone, 0)}[side]
        reach[side] = gone + (h if side in ("above", "below") else w)
    dx, dy = min(x for x, _ in spots.values()), min(y for _, y in spots.values())
    out = []
    for name, (x, y) in spots.items():
        _, w, h, hz = real[name]
        m = {"output": name, "mode": f"{w}x{h}@{hz}" if hz else "preferred", "position": f"{x - dx}x{y - dy}", "scale": int(scale[name]) if scale[name] == int(scale[name]) else scale[name]}
        if name in cfg.get("flipped", []):
            m["transform"] = 2
        out.append(m)
    return out


def pc(cfg):
    lines = ["-- This PC. Written by the installer, change it as you like. 'hyprctl monitors' shows the names.", "return {"]
    if cfg.get("main"):
        lines.append(f"    main = {lua(cfg['main'])}, -- desktops 1 to 4 and the taskbar")
        if cfg.get("top"):
            lines.append(f"    top = {lua(cfg['top'])}, -- the bar")
        lines.append(f"    monitors = {lua(place(cfg), '    ')},")
    lines.append(f"    keyboard = {lua(cfg['keyboard'])},")
    lines.append(f"    autostart = {lua(cfg.get('autostart', []), '    ')},")
    return "\n".join(lines + ["}"])


def rules(cfg, src):
    """The rules were made on 2560x1440."""
    mons = {m[0]: m for m in cfg.get("monitors", [])}
    m = mons.get(cfg.get("top") or cfg.get("main"))
    fx, fy = (m[1] / 2560, m[2] / 1440) if m else (1, 1)
    for line in open(src):
        key, _, val = line.rstrip("\n").partition("=")
        if key in ("size", "position"):
            x, y = map(int, val.split(","))
            line = f"{key}={round(x * fx)},{round(y * fy)}\n"
        sys.stdout.write(line)


if __name__ == "__main__":
    if sys.argv[1] == "list":
        for m in monitors():
            print("|".join(map(str, m)))
    elif sys.argv[1] == "pc":
        print(pc(json.loads(sys.argv[2])))
    elif sys.argv[1] == "rules":
        rules(json.loads(sys.argv[2]), sys.argv[3])
