#!/usr/bin/env python3
"""Dumpy: shows the pings that come in and go out, live."""
import argparse
import collections
import json
import math
import os
import re
import select
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time

WINDOWS = os.name == "nt"
if WINDOWS:
    import msvcrt
else:
    import termios
    import tty

LOGO = [
    "██████╗ ██╗   ██╗███╗   ███╗██████╗ ██╗   ██╗",
    "██╔══██╗██║   ██║████╗ ████║██╔══██╗╚██╗ ██╔╝",
    "██║  ██║██║   ██║██╔████╔██║██████╔╝ ╚████╔╝ ",
    "██║  ██║██║   ██║██║╚██╔╝██║██║╚══╝   ╚██╔╝  ",
    "██████╔╝╚██████╔╝██║ ╚═╝ ██║██║        ██║   ",
    "╚═════╝  ╚═════╝ ╚═╝     ╚═╝╚═╝        ╚═╝   ",
]

HELP = """Usage:
  dumpy [HOST] [COUNT]
  dumpy -h | --help

Arguments:
  HOST          Only pings from and to this address or host. "all" shows every ping
  COUNT         Stop after this many packets (default: until you quit)

Flags:
  -h, --help    Show this help and exit

Controls:
  [SPACE]       Pause or resume
  [R]           Start over
  [Q]           Quit

Examples:
  dumpy
  dumpy google.com
  dumpy 1.1.1.1 50
  dumpy all

It listens with tcpdump, which needs your password.
"""


# Colours

def rgb(text):
    return int(text.lstrip("#"), 16)


def mix(a, b, t):
    """a, with t of b in it"""
    out = 0
    for shift in (16, 8, 0):
        x, y = a >> shift & 255, b >> shift & 255
        out |= round(x + (y - x) * t) << shift
    return out


def apart(a, b):
    return sum(abs((a >> s & 255) - (b >> s & 255)) for s in (16, 8, 0))


class Colours:
    """The colours of the wallpaper in Caelestia, else the ones of the terminal, else some that always work"""

    def __init__(self, asked):
        state = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
        self.file = os.path.join(state, "caelestia", "scheme.json") if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") else None
        self.asked = asked
        self.seen = None
        self.seen_before = False
        self.checked = 0
        self.use(self.find())

    def find(self):
        if self.file:
            try:
                self.seen = os.stat(self.file).st_mtime_ns
                with open(self.file, encoding="utf-8") as f:
                    c = json.load(f)["colours"]
                found = [rgb(c[k]) for k in ("surface", "onSurface", "primary", "error", "term3", "term2")]
                if self.seen_before or apart(self.asked.get("back", found[0]), found[0]) < 90:
                    self.seen_before = True
                    return found
                self.file = None  # This terminal does not follow the wallpaper
            except (OSError, ValueError, KeyError, TypeError):
                pass
        a = self.asked
        back, text = a.get("back", 0x11131A), a.get("text", 0xE6E9EF)
        return [back, text, a.get(4, 0x82B0EE), a.get(1, 0xF0737C), a.get(3, 0xE8CD80), a.get(2, 0x8BD17C)]

    def changed(self):
        """True when there is a new wallpaper"""
        now = time.monotonic()
        if not self.file or now - self.checked < 0.4:
            return False
        self.checked = now
        try:
            if os.stat(self.file).st_mtime_ns == self.seen:
                return False
        except OSError:
            return False
        self.use(self.find())
        return True

    def use(self, colours):
        self.back, self.text, self.main, self.bad, self.fair, self.good = colours
        self.dim = mix(self.text, self.back, 0.3 if self.back & 255 > 128 else 0.45)  # On white it needs to be stronger
        self.line = mix(self.text, self.back, 0.78)


# The screen: only what changed is sent to the terminal

class Screen:
    def __init__(self, width, height, back):
        self.width, self.height = width, height
        self.back = back
        self.layers = {"text": {}}  # The later ones cover the others
        self.shown = [None] * (width * height)
        self.dirty = set(range(width * height))
        term = os.environ.get("TERM", "")
        self.full = WINDOWS or os.environ.get("COLORTERM") in ("truecolor", "24bit") or "kitty" in term or "direct" in term
        self.codes = {}

    def layer(self, name, lines):
        """lines: (x, y, [(text, colour, bold)])"""
        new = {}
        for x, y, parts in lines:
            if not 0 <= y < self.height:
                continue
            for text, colour, bold in parts:
                for ch in text:
                    if 0 <= x < self.width:
                        new[y * self.width + x] = (ch, colour, -1, bold)
                    x += 1
        self.show(name, new)

    def show(self, name, new):
        old = self.layers.get(name, {})
        if new != old:
            self.dirty.update(i for i in {*old, *new} if old.get(i) != new.get(i))
            self.layers[name] = new

    def code(self, colour, ground):
        key = (colour, ground)
        if key not in self.codes:
            kind = 48 if ground else 38
            if colour < 0:
                text = f"{kind + 1}"
            elif self.full:
                text = f"{kind};2;{colour >> 16 & 255};{colour >> 8 & 255};{colour & 255}"
            else:
                r, g, b = (colour >> s & 255 for s in (16, 8, 0))
                if max(r, g, b) - min(r, g, b) < 12:
                    grey = round(((r + g + b) / 3 - 8) / 10)
                    text = f"{kind};5;{232 + min(23, max(0, grey))}"
                else:
                    r, g, b = (0 if v < 48 else 1 if v < 115 else (v - 35) // 40 for v in (r, g, b))
                    text = f"{kind};5;{16 + 36 * r + 6 * g + b}"
            self.codes[key] = text
        return self.codes[key]

    def draw(self):
        out = []
        width, last, style = self.width, -2, None
        layers = [l for l in self.layers.values() if l]
        for i in sorted(self.dirty):
            for layer in reversed(layers):
                if i in layer:
                    cell = layer[i]
                    break
            else:
                cell = (" ", -1, -1, False)
            if cell == self.shown[i]:
                continue
            self.shown[i] = cell
            if i != last + 1 or i % width == 0:
                out.append(f"\x1b[{i // width + 1};{i % width + 1}H")
            if cell[1:] != style:
                style = cell[1:]
                out.append(f"\x1b[{1 if cell[3] else 22};{self.code(cell[1], False)};{self.code(cell[2], True)}m")
            out.append(cell[0])
            last = i
        self.dirty.clear()
        if out:
            sys.stdout.write("\x1b[?2026h" + "".join(out) + "\x1b[?2026l")  # All at once, so nothing flickers
            sys.stdout.flush()


class Terminal:
    """Keys in, and the terminal as it was afterwards"""

    def __enter__(self):
        self.asked = {}
        if WINDOWS:
            os.system("")  # Switches the colour codes on
            sys.stdout.reconfigure(encoding="utf-8")
        else:
            self.fd = sys.stdin.fileno()
            self.before = termios.tcgetattr(self.fd)
            tty.setcbreak(self.fd)
            self.ask()
        sys.stdout.write("\x1b[?25l")
        sys.stdout.flush()
        return self

    def page(self, on):
        """An empty page of its own. Afterwards everything that was there before is back"""
        sys.stdout.write("\x1b[?1049h\x1b[?7l\x1b[2J" if on else "\x1b[0m\x1b[?7h\x1b[?1049l")
        sys.stdout.flush()

    def __exit__(self, *_):
        sys.stdout.write("\x1b[0m\x1b[?7h\x1b[?25h")
        sys.stdout.flush()
        if not WINDOWS:
            termios.tcsetattr(self.fd, termios.TCSAFLUSH, self.before)

    def ask(self):
        """Which colours does the terminal have? The last question is one that every terminal answers"""
        sys.stdout.write("\x1b]10;?\x07\x1b]11;?\x07" + "".join(f"\x1b]4;{n};?\x07" for n in range(1, 5)) + "\x1b[c")
        sys.stdout.flush()
        answer, end = b"", time.monotonic() + 0.4
        while time.monotonic() < end and not re.search(rb"\x1b\[\?[\d;]*c", answer):
            if select.select([self.fd], [], [], 0.05)[0]:
                answer += os.read(self.fd, 4096)
        for what, r, g, b in re.findall(rb"\x1b\](10|11|4;\d+);rgb:([0-9a-fA-F]+)/([0-9a-fA-F]+)/([0-9a-fA-F]+)", answer):
            colour = int(b"".join((v * 2)[:2] for v in (r, g, b)), 16)
            self.asked[{b"10": "text", b"11": "back"}.get(what) or int(what[2:])] = colour

    def keys(self):
        found = []
        if WINDOWS:
            while msvcrt.kbhit():
                k = msvcrt.getwch()
                if k in "\x00\xe0":
                    k = {"H": "up", "P": "down"}.get(msvcrt.getwch(), "")
                found.append({"\r": "enter", "\t": "tab", "\b": "back", "\x1b": "esc", "\x03": "esc"}.get(k, k))
            return found
        data = b""
        while select.select([self.fd], [], [], 0)[0]:
            more = os.read(self.fd, 1024)
            if not more:
                return ["esc"]  # The terminal is gone
            data += more
        for k in re.findall(r"\x1b[\[O][\d;]*[A-Za-z~]|.", data.decode("utf-8", "ignore"), re.S):
            if len(k) > 1:
                found.append({"A": "up", "B": "down", "Z": "up"}.get(k[-1], ""))
            else:
                found.append({"\n": "enter", "\r": "enter", "\t": "tab", "\x7f": "back", "\b": "back", "\x1b": "esc"}.get(k, k))
        return found


# Looking up

def bare(host):
    """google.com out of https://google.com/maps"""
    host = host.strip()
    if "://" in host:
        host = host.split("://", 1)[1]
    host = host.split("/", 1)[0]
    if host.count(":") == 1:
        host = host.split(":")[0]
    return host.strip("[]")


def look_up(host):
    """(addresses, what went wrong)"""
    try:
        found = socket.getaddrinfo(host, None, type=socket.SOCK_DGRAM)
    except socket.gaierror as e:
        if e.errno == socket.EAI_AGAIN:
            return [], "No answer. Are you online?"
        return [], f"{host} was not found"
    except (OSError, UnicodeError):
        return [], f"{host} was not found"
    found.sort(key=lambda f: f[0] != socket.AF_INET)  # IPv4 first
    return list(dict.fromkeys(f[4][0] for f in found)), ""


# Listening

Packet = collections.namedtuple("Packet", "when way source target word colour seq ms")


class Listener(threading.Thread):
    """Runs tcpdump and reads what it says"""

    def __init__(self, addresses, count):
        super().__init__(daemon=True)
        what = "icmp or icmp6"
        if addresses:
            what = f"({what}) and (" + " or ".join(f"host {a.split('%')[0]}" for a in addresses) + ")"
        command = ["tcpdump", "-l", "-n", "-tt", "--immediate-mode", "-i", "any", what]
        # The shell ends tcpdump when this program closes the pipe. Nobody else may, it belongs to the administrator
        shell = ["sh", "-c", 'tcpdump=$1; shift; "$tcpdump" "$@" & p=$!; exec >&-; read -r _; kill -INT $p 2>/dev/null; wait $p', "dumpy"]
        self.process = subprocess.Popen((["sudo", "-n"] if os.geteuid() else []) + shell + command, stdin=subprocess.PIPE,
                                        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, errors="replace")
        self.new = collections.deque()
        self.left = count or -1
        self.reset()

    def reset(self):
        self.new.clear()
        self.open = {}  # Pings without an answer so far
        self.pings = self.answered = self.packets = 0
        self.times = []

    def run(self):
        for line in self.process.stdout:
            packet = self.read(line)
            if packet:
                self.packets += 1
                self.new.append(packet)
                self.left -= 1
                if not self.left:
                    break

    def read(self, line):
        found = re.match(r"([\d.]+) (?:(\S+)\s+(In|Out|\w)\s+)?IP6? (?:\(.*?\) )?(\S+) > (\S+): ICMP6?,? (.*)", line)
        if not found:
            return None
        when, card, way, source, target, what = found.groups()
        if card == "lo":
            way = ""  # From this computer to itself
        when, ms, number = float(when), None, re.search(r"id (\d+), seq (\d+)", what)
        way = {"In": "in", "Out": "out"}.get(way, "-")
        if "echo request" in what:
            word, colour = "ping", "fair"
            if number:
                key = (source, target, *number.groups())
                if key not in self.open:
                    self.pings += 1
                    self.open[key] = when
        elif "echo reply" in what:
            word, colour = "answer", "good"
            begin = self.open.pop((target, source, *number.groups()), None) if number else None
            if begin is not None:
                self.answered += 1
                if way != "out":  # Else it only says how fast this computer answers
                    ms = max(0.0, (when - begin) * 1000)
                    self.times.append(ms)
        elif "unreachable" in what:
            word, colour = "unreachable", "bad"
        elif "exceeded" in what:
            word, colour = "too far", "bad"
        else:
            word, colour = what.split(",")[0], "dim"
        return Packet(when, way, source, target, word, colour, number.group(2) if number else "-", ms)

    def end(self):
        """Stops it. Says what went wrong, if something did"""
        try:
            self.process.stdin.close()
        except OSError:
            pass
        try:
            said = self.process.stderr.read()
            self.process.wait(3)
        except (OSError, ValueError, subprocess.TimeoutExpired):
            return ""
        if not self.process.returncode:
            return ""
        said = [l for l in said.splitlines() if l.strip() and not re.search(r"listening on|verbose output|packets? (captured|received|dropped)|data link type", l)]
        return said[-1] if said else ""


def allowed():
    """Asks for the password if it is needed"""
    if not os.geteuid() or not subprocess.run(["sudo", "-n", "true"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
        return True
    return not subprocess.run(["sudo", "-v", "-p", "Password, to listen to the network: "]).returncode


# The screen

class App:
    def __init__(self, terminal, args):
        self.terminal, self.args = terminal, args
        self.colours = Colours(terminal.asked)
        self.problem = ""

    def size_now(self):
        try:
            return tuple(os.get_terminal_size(sys.stdout.fileno()))
        except OSError:
            return 80, 24

    def fit(self):
        """A new screen for the size the window has now. Waits while that is too small. False to quit"""
        while True:
            self.size = self.size_now()
            sys.stdout.write("\x1b[0m\x1b[2J")
            self.screen = Screen(*self.size, self.colours.back)
            if self.size[0] >= 34 and self.size[1] >= 12:
                return True
            text = "Make this window bigger"[:self.size[0]]
            self.screen.layer("text", [((self.size[0] - len(text)) // 2, self.size[1] // 2, [(text, self.colours.text, True)])])
            self.screen.draw()
            while self.size_now() == self.size:
                if {"q", "Q", "esc"} & set(self.terminal.keys()):
                    return False
                time.sleep(0.05)

    def middle(self, y, parts):
        return max(0, (self.size[0] - sum(len(p[0]) for p in parts)) // 2), y, parts

    def centre(self, groups, y):
        """As many of them as fit, with the same space between"""
        def long(g):
            return sum(len(p[0]) for p in g)
        while len(groups) > 1 and sum(map(long, groups)) + 3 * (len(groups) - 1) > self.size[0] - 2:
            groups = groups[:-1]
        parts = []
        for g in groups:
            parts += ([("   ", 0, False)] if parts else []) + g
        return self.middle(y, parts)

    def frame(self, x, y, wide, high, colour):
        """Lines of a box, with room for wide x high in it"""
        out = [(x, y, [("╭" + "─" * wide + "╮", colour, False)]), (x, y + high + 1, [("╰" + "─" * wide + "╯", colour, False)])]
        for i in range(high):
            out += [(x, y + 1 + i, [("│", colour, False)]), (x + wide + 1, y + 1 + i, [("│", colour, False)])]
        return out

    def form(self, rows, take, work=None):
        """rows: [name, text, shown while empty, only digits]. take(texts) says what is wrong with them, work() what went
        wrong while it looked something up. False to quit"""
        at, busy, answer = 0, None, []
        while self.fit():
            begin = time.monotonic()
            while self.size_now() == self.size:
                now = time.monotonic()
                for key in self.terminal.keys():
                    if key == "esc":
                        return False
                    if busy:
                        continue
                    if key in ("down", "tab"):
                        at = (at + 1) % len(rows)
                    elif key == "up":
                        at = (at - 1) % len(rows)
                    elif key == "back":
                        rows[at][1] = rows[at][1][:-1]
                    elif key == "enter":
                        self.problem = take([r[1].strip() for r in rows])
                        if not self.problem and not work:
                            return True
                        if not self.problem:
                            answer = []
                            busy = threading.Thread(target=lambda: answer.append(work()), daemon=True)
                            busy.start()
                    elif len(key) == 1 and key.isprintable() and len(rows[at][1]) < (6 if rows[at][3] else 200) and (key.isdecimal() or not rows[at][3]):
                        rows[at][1] += key
                        self.problem = ""
                if busy and answer:
                    busy, self.problem = None, answer[0]
                    if not self.problem:
                        return True
                if self.colours.changed():
                    self.screen.codes.clear()
                self.draw_form(rows, at, busy, now - begin)
                self.screen.draw()
                time.sleep(max(0.001, 1 / 40 - (time.monotonic() - now)))
        return False

    def draw_form(self, rows, at, busy, t):
        c, (width, height) = self.colours, self.size
        big = width >= len(LOGO[0]) + 4 and height >= len(rows) + 14
        logo = LOGO if big else ["d u m p y"] if height >= len(rows) + 9 else []
        wide = min(46, width - 4)
        x, y = (width - wide - 2) // 2, max(0, (height - len(logo) - len(rows) - 5) // 2)
        out = []
        for i, line in enumerate(logo):
            parts = []
            for j, ch in enumerate(line):
                wave = 0.5 + 0.5 * math.sin((j + i * 2) * 0.13 - t * 2)
                parts.append((ch, mix(c.main, c.back, round(wave * 12) * 0.035 + (0.35 if big and ch != "█" else 0)), True))
            out.append(self.middle(y + i, parts))
        y += len(logo) + 1 if logo else 0
        out += self.frame(x, y, wide, len(rows), c.line)
        for i, (name, text, empty, _) in enumerate(rows):
            here = i == at
            room = wide - 17
            mark = [("▏", c.main, True)] if here and t * 1.6 % 1 < 0.6 else [(" ", 0, False)]
            value = [(text[-room:], c.text, True)] + mark if text else (mark if here else []) + [(empty[:room], c.dim if here else c.line, False)]
            out.append((x + 1, y + 1 + i, [(" ❯ " if here else "   ", c.main, True), (f"{name:<12}", c.text if here else c.dim, here)] + value))
        y += len(rows) + 2
        if busy:
            out.append(self.middle(y, [("⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏"[int(t * 12) % 10], c.main, True), (" looking it up", c.dim, False)]))
        elif self.problem:
            out.append(self.middle(y, [(self.problem[:width - 2], c.bad, True)]))
        keys = [[("Enter", c.main, True), (" start", c.dim, False)], [("Esc", c.main, True), (" quit", c.dim, False)]]
        if len(rows) > 1:
            keys.insert(1, [("↑↓", c.main, True), (" change", c.dim, False)])
        out.append(self.centre(keys, min(height - 1, y + 1)))
        self.screen.layer("text", out)

    # The table

    def live(self, host, addresses, count):
        self.listener = l = Listener(addresses, count)
        table = self.table = PacketTable(l)
        table.head(host, addresses)
        l.start()
        paused = False
        while True:
            for key in self.terminal.keys():
                key = key.lower()
                if key in ("q", "esc"):
                    return
                if key == " ":
                    paused = not paused
                elif key == "r":
                    l.reset()
                    table.rows([], "")
                    table.head(host, addresses)
            alive = l.is_alive()
            new = [l.new.popleft() for _ in range(len(l.new))] if not paused or not alive else []
            table.rows(new, "Paused" if paused else "Listening")
            if not alive and not l.new:
                return
            time.sleep(0.03)


# The table

class Table:
    """Goes into the normal terminal line by line, so it stays there and you can scroll up. The colours are the ones of
    the terminal, so lines that are there already follow a new wallpaper too"""

    COLOURS = {"dim": "90", "bad": "31", "good": "32", "fair": "33", "main": "34", "bold": "1", "": "0"}

    def __init__(self):
        self.below = 0  # Lines of the footer that are there now
        self.shown = None

    def place(self, columns):
        """(wide, left, room) for a table with these columns in the middle of the window"""
        width = shutil.get_terminal_size().columns
        wide = sum(w for _, w in columns)
        left = max(0, (width - wide) // 2)
        return wide, left, width - left - 1

    def paint(self, parts, room):
        """parts: (text, colour). Never longer than the window, or it would break into two lines"""
        out = ""
        for text, colour in parts:
            text = text[:room]
            room -= len(text)
            out += f"\x1b[{self.COLOURS[colour]}m{text}\x1b[0m" if colour else text
        return out

    def put(self, lines, footer):
        out = "\x1b[?2026h\r" + (f"\x1b[{self.below - 1}A" if self.below > 1 else "") + "\x1b[J"
        out += "".join(line + "\r\n" for line in lines) + "\r\n".join(footer) + "\x1b[?2026l"
        self.below = len(footer)
        self.shown = footer
        sys.stdout.write(out)
        sys.stdout.flush()


class PacketTable(Table):
    def __init__(self, listener):
        super().__init__()
        self.listener = listener
        self.long = 17

    def columns(self):
        width = shutil.get_terminal_size().columns
        columns = [("TIME", 11), ("WAY", 6), ("FROM", self.long), ("TO", self.long), ("SEQ", 8), ("TOOK", 12), ("WHAT", 13)]
        for drop in ("SEQ", "TIME", "WAY"):
            if sum(w for _, w in columns) + 2 > width:
                columns = [c for c in columns if c[0] != drop]
        spare = sum(w for _, w in columns) + 2 - width
        if spare > 0:
            columns = [(n, max(8, w - (spare + 1) // 2) if n in ("FROM", "TO") else w) for n, w in columns]
        return columns

    def head(self, host, addresses):
        if any(":" in a for a in addresses) or not addresses:
            self.long = max(17, min(41, (shutil.get_terminal_size().columns - 52) // 2))
            self.long = min(self.long, max([28] + [len(a) + 2 for a in addresses]))
        columns = self.columns()
        wide, left, room = self.place(columns)
        title = [(host or "Every ping", "bold")]
        if addresses and addresses != [host]:
            title.append((f"  {addresses[0]}" + (f" and {len(addresses) - 1} more" if len(addresses) > 1 else ""), "dim"))
        self.put(["", " " * left + self.paint(title, room), "", " " * left + self.paint([(f"{name:<{w}}", "dim") for name, w in columns], room),
                  " " * left + self.paint([("─" * wide, "dim")], room)], [])

    def rows(self, new, state):
        l, columns = self.listener, self.columns()
        wide, left, room = self.place(columns)
        lines = []
        for p in new:
            took = "" if p.ms is None else f"{p.ms:.2f} ms"
            cells = {"TIME": (time.strftime("%H:%M:%S", time.localtime(p.when)), ""), "WAY": (p.way, "dim"), "FROM": (p.source, ""), "TO": (p.target, ""),
                     "SEQ": (p.seq, "dim"), "TOOK": (took, "bold")}
            parts = []
            for name, w in columns[:-1]:
                text, colour = cells[name]
                parts.append((f"{text if len(text) < w else text[:w - 2] + '…':<{w}}", colour))
            lines.append(" " * left + self.paint(parts + [("● ", p.colour), (p.word, "")], room))
        parts = []
        if state:
            parts = [("● ", "good" if state == "Listening" else "fair"), (f"{state}   ", "bold")]
        now = time.time()
        lost = sum(now - when > 2 for when in list(l.open.values()))
        parts += [(f"{l.pings}", "bold"), (" pings   ", "dim"), (f"{l.answered}", "bold"), (" answered   ", "dim"), (f"{lost}", "bad" if lost else "bold"), (" without answer", "dim")]
        times = list(l.times)
        if times:
            parts += [("   avg ", "dim"), (f"{sum(times) / len(times):.1f}", "bold"), (" ms", "dim")]
        footer = [" " * left + self.paint([("─" * wide, "dim")], room), " " * left + self.paint(parts, room)]
        if state:
            keys = []
            for k, what in (("Space", "resume" if state == "Paused" else "pause"), ("R", "restart"), ("Q", "quit")):
                keys += [(k, "main"), (f" {what}   ", "dim")]
            footer += ["", " " * left + self.paint(keys, room)]
        if lines or footer != self.shown:
            self.put(lines, footer)


def main():
    if "-h" in sys.argv or "--help" in sys.argv:
        print(HELP)
        return
    p = argparse.ArgumentParser(add_help=False)
    p.add_argument("host", nargs="?")
    p.add_argument("count", nargs="?", type=int, default=0)
    args = p.parse_args()
    if WINDOWS or not shutil.which("tcpdump"):
        sys.exit("dumpy: this needs tcpdump. On Fedora: sudo dnf install tcpdump")
    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        sys.exit("dumpy: this needs a terminal")
    host, count, addresses = args.host, max(0, args.count), []

    def stop(*_):
        sys.exit(0)
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGHUP, stop)

    def find(name):
        """Fills in host and addresses. Says what went wrong"""
        nonlocal host, addresses
        host = bare(name)
        if host.lower() in ("", "all"):
            host, addresses = "", []
            return ""
        addresses, problem = look_up(host)
        return problem
    if host is None:
        with Terminal() as terminal:
            terminal.page(True)
            try:
                rows = [["Host", "", "every ping", False], ["Packets", "", "until you quit", True]]
                ready = App(terminal, None).form(rows, lambda texts: "", lambda: find(rows[0][1]))
            finally:
                terminal.page(False)
        if not ready:
            return
        count = int(rows[1][1] or 0)
    else:
        problem = find(host)
        if problem:
            sys.exit(f"dumpy: {problem}")
    if not allowed():
        sys.exit("dumpy: without the password it cannot listen")
    app, problem = None, ""
    try:
        with Terminal() as terminal:
            app = App(terminal, None)
            try:
                app.live(host, addresses, count)
            except KeyboardInterrupt:
                pass
            finally:
                if hasattr(app, "listener"):
                    problem = app.listener.end()
                    app.table.rows([], "")
                    print("\r")
    except KeyboardInterrupt:
        pass
    if problem and not app.listener.packets:
        sys.exit(f"dumpy: {problem}")


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print()
        sys.exit(130)
