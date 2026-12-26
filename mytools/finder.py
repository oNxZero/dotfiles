#!/usr/bin/env python3
import socket
import os
import sys
import re
import shutil
import asyncio
from colorama import Fore, Style, init

init(autoreset=True)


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

def resolve_hostname(hostname):
    try:
        return socket.gethostbyname(hostname)
    except socket.gaierror:
        return None

BANNER = [
    "███████╗██╗███╗   ██╗██████╗ ███████╗██████╗ ",
    "██╔════╝██║████╗  ██║██╔══██╗██╔════╝██╔══██╗",
    "█████╗  ██║██╔██╗ ██║██║  ██║█████╗  ██████╔╝",
    "██╔══╝  ██║██║╚██╗██║██║  ██║██╔══╝  ██╔══██╗",
    "██║     ██║██║ ╚████║██████╔╝███████╗██║  ██║",
    "╚═╝     ╚═╝╚═╝  ╚═══╝╚═════╝ ╚══════╝╚═╝  ╚═╝"
]

def print_summary(hostname, ip):
    clear_screen()

    top = calc_vertical_margin(7)
    print("\n" * top)

    sep_width = 78
    sep = '═' * sep_width

    header_text = "Resolution Summary"
    dash_len = (sep_width - len(header_text) - 2) // 2
    header_line = f"{'═'*dash_len} {header_text} {'═'*dash_len}"

    if len(strip_ansi(header_line)) < sep_width:
        header_line += "═"

    print_centered(f"{Fore.WHITE}{header_line}{Style.RESET_ALL}")

    if ip:
        ip_str = f"{Fore.GREEN}{ip}{Style.RESET_ALL}"
    else:
        ip_str = f"{Fore.RED}Failed to resolve{Style.RESET_ALL}"

    line1 = f"Hostname : {Fore.YELLOW}{hostname}{Style.RESET_ALL}"
    line2 = f"Resolved : {ip_str}"

    print_centered(line1)
    print_centered(line2)

    print_centered(f"{Fore.WHITE}{sep}{Style.RESET_ALL}")
    print("\n" * 2)

async def main():
    clear_screen()

    if len(sys.argv) > 1:
        hostname = sys.argv[1].strip()
        ip = resolve_hostname(hostname)
        print_summary(hostname, ip)
        return

    content_h = len(BANNER) + 3
    top = calc_vertical_margin(content_h)

    print("\n" * top)
    for line in BANNER:
        print_centered(f"{Fore.WHITE}{line}{Style.RESET_ALL}")

    input_centered(f"{Fore.WHITE}Press [Enter] to start{Style.RESET_ALL}")

    while True:
        hostname = input_centered(f"{Fore.WHITE}Enter hostname : {Style.RESET_ALL}").strip()

        if hostname == "":
            print_centered(f"{Fore.RED}❌ Invalid hostname{Style.RESET_ALL}")
            continue

        ip = resolve_hostname(hostname)
        print_summary(hostname, ip)
        break

if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        print("\n")
        print_centered(f"{Fore.RED}❌ Interrupted{Style.RESET_ALL}")
        sys.exit(0)
