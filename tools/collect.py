#!/usr/bin/env python3
"""Copies the setup of this PC into the repo, without anything private.

Only reads your config, only writes inside the repo. Run it after you changed something, then look at 'git diff'.
"""
import getpass, json, os, re, shutil, subprocess, sys
from pathlib import Path

HOME = Path.home()
REPO = Path(__file__).resolve().parent.parent
CONF = HOME / ".config"
SHELL = HOME / ".local/share/caelestia-app/etc/xdg/quickshell/caelestia"
CACHE = HOME / ".cache/dotfiles-build/collect"
VERSIONS = dict(re.findall(r"^(\w+)=(\S+)", (REPO / "versions.sh").read_text(), re.M))

# Words that must never be published, one per line. That file stays on this PC. Lines of hypr-user.lua with one of them are left out
PRIVATE = REPO / ".private-words"
ONLY_MINE = [w for w in PRIVATE.read_text().split("\n") if w.strip()] if PRIVATE.exists() else []


def out(rel, text):
    p = REPO / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(text)


def copy(src, rel):
    dst = REPO / rel
    if src.is_dir():
        shutil.rmtree(dst, ignore_errors=True)
        shutil.copytree(src, dst, ignore=shutil.ignore_patterns("__pycache__", "*.log"))
    else:
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)


def swap(text, old, new, where):
    if old not in text:
        sys.exit(f"{where}: '{old[:60]}' is not there any more. Update tools/collect.py")
    return text.replace(old, new)


PC = 'local ok, pc = pcall(require, "pc")\nif not ok then pc = {} end\n'


def hyprland():
    copy(CONF / "hypr", "hyprland/hypr")
    (REPO / "hyprland/hypr/scheme/current.lua").unlink(missing_ok=True)
    share = REPO / "hyprland/hypr/xdph.conf"
    share.write_text(swap(share.read_text(), str(HOME), "@HOME@", "xdph.conf"))

    keys = REPO / "hyprland/hypr/hyprland/keybinds.lua"
    t = keys.read_text()
    main = re.search(r'get_active_workspace\("([^"]+)"\)', t)
    if main:
        t = t.replace(main[0], 'get_active_workspace(pc.main)').replace("local ws = hl.get_active_workspace(pc.main) or", "local ws = pc.main and hl.get_active_workspace(pc.main) or")
        t = PC + t
    keys.write_text(t)

    inp = REPO / "hyprland/hypr/hyprland/input.lua"
    t = inp.read_text()
    for field, fallback in (("layout", "us"), ("variant", ""), ("model", "")):
        t, n = re.subn(rf'(kb_{field}\s*=\s*)"[^"]*"', lambda m: f'{m[1]}(pc.keyboard or {{}}).{field} or "{fallback}"', t)
        if n != 1:
            sys.exit(f"input.lua: kb_{field} not found once")
    inp.write_text(PC + t)

    blocks = re.split(r"\n{2,}", (CONF / "caelestia/hypr-user.lua").read_text().strip())
    kept = []
    for b in blocks:
        if "hl.monitor(" in b or "workspace_rule" in b or "hyprland.start" in b or b.startswith("-- Your own settings"):
            continue
        if "discord-toggle-deafen" in b:  # My own Discord key. F12 belongs to other things elsewhere
            continue
        lines = [l for l in b.split("\n") if not any(m in l for m in ONLY_MINE)]
        if any(l and not l.startswith("--") for l in lines):
            kept.append("\n".join(lines))
    text = "\n\n".join(kept)
    out("hyprland/caelestia/hypr-user.lua", (REPO / "hyprland/parts/head.lua").read_text() + "\n" + text + "\n\n" + (REPO / "hyprland/parts/tail.lua").read_text())

    copy(CONF / "caelestia/hypr-vars.lua", "hyprland/caelestia/hypr-vars.lua")
    for f in ("cli.json", "colours.txt", "terminal", "share"):
        copy(CONF / "caelestia" / f, f"hyprland/caelestia/{f}")
    shell = json.loads((CONF / "caelestia/shell.json").read_text())
    shell["bar"]["excludedScreens"] = []  # the installer puts your main monitor here
    shell.get("paths", {}).pop("sessionGif", None)  # made from a picture that is not ours to share
    out("hyprland/caelestia/shell.json", json.dumps(shell, indent=4) + "\n")
    copy(CONF / "xdg-desktop-portal/hyprland-portals.conf", "hyprland/hyprland-portals.conf")
    # Its colours are the ones of the wallpaper that is set right now. The repo keeps the default ones
    fuzzel = REPO / "hyprland/fuzzel.ini"
    default = fuzzel.read_text().rpartition("[colors]")[2]
    out("hyprland/fuzzel.ini", "".join((CONF / "fuzzel/fuzzel.ini").read_text().rpartition("[colors]")[:2]) + default)


def shell_patch():
    """Everything that was changed in the shell, against the exact version it was made for."""
    def git(*a, **kw):
        return subprocess.run(["git", "-C", str(CACHE), *a], check=True, capture_output=True, **kw).stdout
    commit = VERSIONS["SHELL_COMMIT"]
    CACHE.mkdir(parents=True, exist_ok=True)
    git("init", "-q")
    if subprocess.run(["git", "-C", str(CACHE), "cat-file", "-e", commit], capture_output=True).returncode:
        git("fetch", "-q", "--depth", "1", VERSIONS["SHELL_REPO"], commit)
    git("checkout", "-q", "-f", commit)
    git("clean", "-qfdx")
    for d in ("assets", "components", "daemons", "modules", "services", "utils"):
        shutil.rmtree(CACHE / d)
        shutil.copytree(SHELL / d, CACHE / d, ignore=shutil.ignore_patterns("__pycache__"))
    # The build switches this off again
    (CACHE / "shell.qml").write_text((SHELL / "shell.qml").read_text().replace("settings.watchFiles: false", "settings.watchFiles: true"))
    git("-c", "core.fileMode=false", "add", "-A")
    patch = git("-c", "core.fileMode=false", "diff", "--cached", "--binary", commit).decode()
    out("hyprland/shell.patch", patch)
    # caelestia-update on this PC puts the same changes on a new version. The package has that one setting off already
    mine = CONF / "caelestia/top-bar.patch"
    if mine.exists():
        mine.write_text(patch.replace("settings.watchFiles: true", "settings.watchFiles: false"))


def groups(text):
    """An ini file as a list of [header, lines]."""
    res = [["", []]]
    for line in text.splitlines():
        if line.startswith("["):
            res.append([line, []])
        elif line:
            res[-1][1].append(line)
    return res


def join(gs):
    return "\n\n".join("\n".join(([h] if h else []) + ls) for h, ls in gs if h or ls) + "\n"


def kde():
    panels = []
    for h, ls in groups((CONF / "plasma-org.kde.plasma.desktop-appletsrc").read_text()):
        if "[ConfigDialog]" in h or h == "[ScreenMapping]":
            continue
        kind = re.match(r"\[Containments\]\[(\d+)\]", h)
        desktop = kind and int(kind[1]) in (141, 142)
        if desktop and ("[Applets]" in h or "[a2n.blur]" in h):
            continue  # a widget with your folders
        ls = [l for l in ls if not re.match(r"(ItemGeometries|changedPositions|positions|lastResolution|popup(Height|Width))", l)]
        ls = [l.split("=")[0] + "=" + ",".join(i for i in l.split("=", 1)[1].split(",") if i.startswith("org.kde.")) if re.match(r"(hidden|shown)Items=", l) else l for l in ls]
        ls = ["activityId=@ACTIVITY@" if re.match(r"activityId=.", l) else "Image=@WALLPAPER@" if l.startswith("Image=") else l for l in ls]
        if h == "[Containments][193]":
            ls = ["lastScreen=@TOPSCREEN@" if l.startswith("lastScreen=") else l for l in ls]
        if h.startswith("[Containments][168][Applets][171][Configuration][General]"):
            ls = ["launchers=@LAUNCHERS@" if l.startswith("launchers=") else l for l in ls]
        # Panel Colorizer remembers every tray icon it ever saw. It finds them again by itself
        ls = ["panelWidgets=" + json.dumps([w for w in json.loads(l[13:]) if not w.get("inTray")], separators=(",", ":")) if l.startswith("panelWidgets=[") else l for l in ls]
        if ls:
            panels.append([h, ls])
    out("kde/panels.template", join(panels))
    out("kde/plasmashellrc", join([g for g in groups((CONF / "plasmashellrc").read_text()) if g[0].startswith("[PlasmaViews]")]))

    # Window manager: everything but the tiling of these exact monitors
    kwin = [g for g in groups((CONF / "kwinrc").read_text()) if not re.match(r"\[Tiling\]\[[^]]+\]\[[^]]+\]", g[0]) and g[0] != "[Xwayland]"]
    out("kde/kwinrc", join(kwin))

    # Window rules that help everybody. Sizes are for 2560x1440, the installer converts them
    keep = {"kitty": "kitty", "discord": "Discord", "\\sdiscord": "Discord", "\\sspotify": "Spotify"}
    rules = []
    for h, ls in groups((CONF / "kwinrulesrc").read_text()):
        cls = next((l[8:] for l in ls if l.startswith("wmclass=")), None)
        if cls in keep or "Description=Global Transparency" in ls:
            rules.append([h, ls])
    # Fedora comes with a hidden helper window for screen sharing. The transparency rule would make it a black box, so it gets its own rule first
    rules.insert(0, ["[b0c5b7a4-1f0e-4c57-9f0b-6d1f3f0e7a11]", ["Description=Keep the screen sharing helper hidden", "opacityactive=0", "opacityactiverule=2",
        "opacityinactive=0", "opacityinactiverule=2", "wmclass=xwaylandvideobridge", "wmclassmatch=2"]])
    ids = [h[1:-1] for h, _ in rules]
    out("kde/kwinrulesrc", join(rules + [["[General]", [f"count={len(ids)}", "rules=" + ",".join(ids)]]]))

    # Shortcuts that are set, without the ones of other apps
    want = ("[kwin]", "[plasmashell]", "[ksmserver]", "[kmix]", "[mediacontrol]", "[org_kde_powerdevil]", "[KDE Keyboard Layout Switcher]", "[services][kitty.desktop]", "[services][org.kde.kate.desktop]", "[services][org.kde.krunner.desktop]", "[services][org.kde.spectacle.desktop]")
    out("kde/kglobalshortcutsrc", join([g for g in groups((CONF / "kglobalshortcutsrc").read_text()) if g[0] in want]))

    for f in ("breezerc", "krunnerrc"):
        copy(CONF / f, f"kde/{f}")
    share = HOME / ".local/share"
    copy(share / "plasma/plasmoids/luisbocanegra.panel.colorizer", "kde/plasmoids/luisbocanegra.panel.colorizer")
    copy(share / "plasma/plasmoids/org.dhruv8sh.kara", "kde/plasmoids/org.dhruv8sh.kara")
    copy(share / "plasma/look-and-feel/a2n.kuro", "kde/look-and-feel/a2n.kuro")
    copy(share / "kwin/tabbox/modern_informative", "kde/tabbox/modern_informative")
    copy(share / "color-schemes/CatppuccinMacchiato.colors", "look/CatppuccinMacchiato.colors")


def terminal():
    for f in ("kitty.conf", "hyde.conf", "theme.conf"):
        copy(CONF / "kitty" / f, f"terminal/kitty/{f}")
    ff = (CONF / "fastfetch/config.jsonc").read_text()
    out("terminal/fastfetch/config.jsonc", ff)
    cava = re.sub(r"(?m)^source\s*=.*", "source = auto", (CONF / "cava/config").read_text())
    out("terminal/cava/config", cava)
    copy(CONF / "cava/shaders", "terminal/cava/shaders")
    btop = re.sub(r'(?m)^color_theme\s*=.*', 'color_theme = "monochrome"', (CONF / "btop/btop.conf").read_text())
    out("terminal/btop/btop.conf", btop)
    copy(CONF / "btop/themes/monochrome.theme", "terminal/btop/themes/monochrome.theme")

    # Only these parts of .bashrc, by name. Everything else in there stays private
    rc = (HOME / ".bashrc").read_text()
    parts = ["# Prompt and shortcuts. Loaded from ~/.bashrc.d, so your own .bashrc stays as it is"]
    parts += re.findall(r"(?m)^PS1=.*$", rc)[-1:]
    parts.append("")
    for name in ("ls", "..", "...", "fastfetch", "matrix", "pipes"):
        found = re.findall(rf"(?m)^alias {re.escape(name)}=.*$", rc)
        if not found:
            sys.exit(f".bashrc: the shortcut '{name}' is not there any more. Update tools/collect.py")
        parts.append(found[-1])
    fix = re.search(r"(?ms)^resolvefix\(\) \{.*?^\}$", rc)
    if not fix:
        sys.exit(".bashrc: resolvefix is not there any more. Update tools/collect.py")
    parts += ["", "# Makes a video that DaVinci Resolve on Linux can open", fix[0]]
    out("terminal/shortcuts.sh", "\n".join(parts) + "\n")
    copy(HOME / ".local/bin/tools", "terminal/tools.sh")
    for t in ("dumpy", "finder"):
        copy(Path("/usr/local/bin") / t, f"mytools/{t}.py")
    themes = re.findall(r"(?m)^--theme=.*$", (CONF / "bat/config").read_text())
    out("terminal/bat/config", (themes[-1] if themes else '--theme="base16"') + "\n")


def check():
    """Stops when something private got in."""
    git = lambda k: subprocess.run(["git", "config", "--global", k], capture_output=True, text=True).stdout.strip()
    words = {str(HOME), getpass.getuser(), git("user.email"), os.uname().nodename.split(".")[0]}
    words |= set(ONLY_MINE)
    words = {w for w in words if len(w) > 3 and w not in ("fedora", "localhost")}
    bad = []
    for p in REPO.rglob("*"):
        if not p.is_file() or ".git" in p.relative_to(REPO).parts or p.name == ".private-words":
            continue
        data = p.read_bytes().lower()
        bad += [f"  {p.relative_to(REPO)}: {w}" for w in words if w.lower().encode() in data]
        if re.search(rb"alsa_(out|in)put\.usb|gh[pousr]_[a-z0-9]{20}|sk-[a-z0-9-]{20}|begin [a-z ]*private key", data):
            bad.append(f"  {p.relative_to(REPO)}: looks like a device or a secret")
    if bad:
        sys.exit("Private things got in. Do not publish this:\n" + "\n".join(sorted(bad)))
    print("Collected. Nothing private found.")


if __name__ == "__main__":
    if sys.argv[1:] != ["--check"]:
        hyprland()
        shell_patch()
        kde()
        terminal()
    check()
