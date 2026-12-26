#!/usr/bin/env python3
"""For KDE config files.

merge SRC DST    puts every setting of SRC into DST and leaves everything else in DST alone
drop FILE GROUP  removes a group and everything below it
"""
import re, sys
from pathlib import Path


def read(p):
    gs = [["", []]]
    for line in p.read_text().splitlines() if p.exists() else []:
        if re.fullmatch(r"(\[[^]]*\])+(\[\$\w+\])?", line):
            gs.append([line, []])
        elif line.strip():
            gs[-1][1].append(line)
    return gs


def merge(src, dst):
    out = read(dst)
    at = {g[0]: g for g in out}
    for head, lines in read(src):
        if not lines:
            continue
        if head not in at:
            at[head] = [head, []]
            out.append(at[head])
        have = at[head][1]
        for line in lines:
            key = line.split("=", 1)[0]
            # Newer KDE keeps the list of window rules in "Order"
            if head == "[General]" and dst.name == "kwinrulesrc" and any(l.startswith("Order=") for l in have):
                if key == "rules":
                    i = next(i for i, l in enumerate(have) if l.startswith("Order="))
                    ids = [r for r in (have[i].split("=", 1)[1] + "," + line.split("=", 1)[1]).split(",") if r]
                    have[i] = "Order=" + ",".join(dict.fromkeys(ids))
                continue
            i = next((i for i, l in enumerate(have) if l.split("=", 1)[0] == key), None)
            if head == "[General]" and key == "rules" and dst.name == "kwinrulesrc" and i is not None:
                ids = [r for r in (have[i].split("=", 1)[1] + "," + line.split("=", 1)[1]).split(",") if r]
                ids = list(dict.fromkeys(ids))
                have[i] = "rules=" + ",".join(ids)
                have[:] = [l for l in have if not l.startswith("count=")] + [f"count={len(ids)}"]
            elif i is None:
                have.append(line)
            elif not (key == "count" and dst.name == "kwinrulesrc"):
                have[i] = line
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text("\n\n".join("\n".join(([h] if h else []) + ls) for h, ls in out if h or ls) + "\n")


def drop(path, group):
    gs = [g for g in read(path) if not g[0].startswith(group)]
    path.write_text("\n\n".join("\n".join(([h] if h else []) + ls) for h, ls in gs if h or ls) + "\n")


if __name__ == "__main__":
    if sys.argv[1] == "drop":
        drop(Path(sys.argv[2]), sys.argv[3])
    else:
        merge(Path(sys.argv[2]), Path(sys.argv[3]))
