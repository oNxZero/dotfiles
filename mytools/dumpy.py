#!/usr/bin/env python3
import asyncio
import argparse
import os
import sys
import shutil
import re
from colorama import init, Fore, Style

init(autoreset=True)

HELP_TEXT = """Usage:
  dumpy HOST [COUNT]
  dumpy -h | --help

Arguments:
  HOST          Target IP address or hostname to monitor
  COUNT         Stop after N packets (default: unlimited)

Flags:
  -h, --help    Show this help message and exit

Examples:
  dumpy google.com
  dumpy 1.1.1.1 50
"""

BANNER = [
    "██████╗ ██╗   ██╗███╗   ███╗██████╗ ██╗   ██╗",
    "██╔══██╗██║   ██║████╗ ████║██╔══██╗╚██╗ ██╔╝",
    "██║  ██║██║   ██║██╔████╔██║██████╔╝ ╚████╔╝ ",
    "██║  ██║██║   ██║██║╚██╔╝██║██║╚══╝   ╚██╔╝  ",
    "██████╔╝╚██████╔╝██║ ╚═╝ ██║██║        ██║   ",
    "╚═════╝  ╚═════╝ ╚═╝     ╚═╝╚═╝        ╚═╝   "
]

COL_WIDTHS = {
    'time': 13,
    'src': 24,
    'arrow': 4,
    'dst': 24,
    'seq': 10
}

def clear_screen():
    if os.name == "nt":
        os.system("cls")
    else:
        os.system("clear")

def get_term_size():
    return shutil.get_terminal_size((80, 24))

def strip_ansi(text):
    ansi_escape = re.compile(r'\x1b\[[0-9;]*m')
    return ansi_escape.sub('', text)

def print_centered(text):
    width = get_term_size().columns
    clean = strip_ansi(text)
    padding = max(0, (width - len(clean)) // 2)
    print(" " * padding + text)

def input_centered(prompt):
    width = get_term_size().columns
    clean = strip_ansi(prompt)
    padding = max(0, (width - len(clean)) // 2)
    return input(" " * padding + prompt)

def calc_vertical_margin(content_lines):
    h = get_term_size().lines
    margin = max(0, (h - content_lines) // 2)
    return margin

def check_tcpdump():
    if not shutil.which("tcpdump"):
        print_centered(f"{Fore.RED}❌ tcpdump is not installed!{Style.RESET_ALL}")
        sys.exit(1)

def parse_packet(line):
    regex = r"(\d{2}:\d{2}:\d{2}\.\d+).*?IP6?\s+(\S+)\s+>\s+(\S+):\s+ICMP6?.*?[,:]\s+(.*?)[,:]?.*seq\s+(\d+)"

    match = re.search(regex, line)
    if not match:
        return None

    t, src, dst, desc, seq = match.groups()

    t = t[:11]
    dst = dst.rstrip(':')

    def smart_trim(text, limit):
        if len(text) <= limit: return text
        return text[:limit-1] + "…"

    src = smart_trim(src, COL_WIDTHS['src'])
    dst = smart_trim(dst, COL_WIDTHS['dst'])

    arrow_color = Fore.CYAN
    desc_lower = desc.lower()

    if "request" in desc_lower:
        arrow_color = Fore.YELLOW
    elif "reply" in desc_lower:
        arrow_color = Fore.GREEN
    elif "unreach" in desc_lower:
        arrow_color = Fore.RED

    row = (
        f"{t.center(COL_WIDTHS['time'])}"
        f"{src.center(COL_WIDTHS['src'])}"
        f"{arrow_color}{'->'.center(COL_WIDTHS['arrow'])}{Style.RESET_ALL}"
        f"{dst.center(COL_WIDTHS['dst'])}"
        f"{('Seq=' + seq).center(COL_WIDTHS['seq'])}"
    )
    return row

def parse_final_stats(stderr_output):
    captured = "0"
    received = "0"
    dropped = "0"

    if not stderr_output:
        return captured, received, dropped

    for line in stderr_output.split('\n'):
        if "captured" in line:
            m = re.search(r'(\d+)', line)
            if m: captured = m.group(1)
        elif "received by filter" in line:
            m = re.search(r'(\d+)', line)
            if m: received = m.group(1)
        elif "dropped" in line:
            m = re.search(r'(\d+)', line)
            if m: dropped = m.group(1)

    return captured, received, dropped

async def run_dumpy(host, count):
    clear_screen()

    cmd = ["sudo", "tcpdump", "-l", "-U", "--immediate-mode", "-n", "-i", "any",
           f"(icmp or icmp6) and host {host}"]

    if count > 0:
        cmd.extend(["-c", str(count * 2)])

    print("\n" * 2)

    header_raw = (
        f"{'TIME'.center(COL_WIDTHS['time'])}"
        f"{'SOURCE'.center(COL_WIDTHS['src'])}"
        f"{''.center(COL_WIDTHS['arrow'])}"
        f"{'DEST'.center(COL_WIDTHS['dst'])}"
        f"{'SEQ'.center(COL_WIDTHS['seq'])}"
    )
    print_centered(f"{Fore.WHITE}{header_raw}{Style.RESET_ALL}")
    print_centered(f"{Fore.WHITE}{'─' * len(header_raw)}{Style.RESET_ALL}")

    process = await asyncio.create_subprocess_exec(
        *cmd,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE
    )

    try:
        while True:
            try:
                line = await asyncio.wait_for(process.stdout.readline(), timeout=0.2)
            except asyncio.TimeoutError:
                if process.returncode is not None: break
                continue

            if not line:
                break

            decoded = line.decode('utf-8', errors='ignore').strip()
            if not decoded: continue

            formatted = parse_packet(decoded)
            term_w = get_term_size().columns

            if formatted:
                vis_len = len(strip_ansi(formatted))
                pad = max(0, (term_w - vis_len) // 2)
                print(" " * pad + formatted)
            else:
                if "listening on" in decoded: continue
                vis_len = len(decoded)
                pad = max(0, (term_w - vis_len) // 2)
                print(" " * pad + f"{Fore.CYAN}{decoded}{Style.RESET_ALL}")

    except asyncio.CancelledError:
        process.terminate()
    except Exception as e:
        print_centered(f"{Fore.RED}Error: {e}{Style.RESET_ALL}")
    finally:
        if process.returncode is None:
            process.terminate()

        err_bytes = await process.stderr.read()
        err_text = err_bytes.decode('utf-8', errors='ignore')

        captured, received, dropped = parse_final_stats(err_text)

        sep = '═' * 75
        print_centered(f"{Fore.WHITE}{sep}{Style.RESET_ALL}")

        config_line = f"Target: {Fore.WHITE}{host}{Style.RESET_ALL}"
        print_centered(config_line)

        stats_line = (
            f"Traffic: {Fore.WHITE}Captured={Fore.YELLOW}{captured}{Style.RESET_ALL}, "
            f"Received={Fore.GREEN}{received}{Style.RESET_ALL}, "
            f"Dropped={Fore.RED}{dropped}{Style.RESET_ALL}"
        )
        print_centered(stats_line)
        print_centered(f"{Fore.WHITE}{sep}{Style.RESET_ALL}")

async def main():
    clear_screen()
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("host", nargs="?")
    parser.add_argument("count", nargs="?", type=int, default=0)
    parser.add_argument("-h", "--help", action="store_true")

    args = parser.parse_args()

    if args.help:
        print(HELP_TEXT)
        sys.exit(0)

    if args.host:
        check_tcpdump()
        await run_dumpy(args.host, args.count)
        return

    content_h = len(BANNER) + 6
    top = calc_vertical_margin(content_h)

    print("\n" * top)
    for line in BANNER:
        print_centered(f"{Fore.WHITE}{line}{Style.RESET_ALL}")

    input_centered(f"{Fore.WHITE}Press [Enter] to start{Style.RESET_ALL}")

    check_tcpdump()

    while True:
        host = input_centered(f"{Fore.WHITE}Enter host or IP : {Style.RESET_ALL}").strip()
        if host: break
        print_centered(f"{Fore.RED}❌ Invalid host{Style.RESET_ALL}")

    c = input_centered(f"{Fore.WHITE}Packet Count [0=Inf]: {Style.RESET_ALL}").strip()
    count = int(c) if c.isdigit() else 0

    await run_dumpy(host, count)

if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n")
        print_centered(f"{Fore.RED}❌ Interrupted{Style.RESET_ALL}")
        sys.exit(0)
