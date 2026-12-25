#!/usr/bin/env python3
"""Art checks and profiles for ff. Run through ff.sh: ff help

A profile is a folder holding art.txt and config.jsonc. The built-in
"streetpunk" profile is the one in this repo, and is read-only.
"""
import argparse
import importlib.util
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path

HERE = Path(__file__).resolve().parent
HOME = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "ff"
PROFILES = HOME / "profiles"
ACTIVE = HOME / "active"
BUILTIN = "streetpunk"
INFO_COLS, SPARE_ROWS = 46, 3  # ff.sh keeps these free around the art
MIN_W, MIN_H = 24, 12          # below this, scaled Braille is unreadable


def die(message):
    sys.exit(f"ff: {message}")


# ── art ──────────────────────────────────────────────────────────────

def is_braille(lines):
    chars = set("".join(lines))
    return any("⠀" <= c <= "⣿" for c in chars) and all(
        c == " " or "⠀" <= c <= "⣿" for c in chars)


def check_art(path):
    """Return (errors, warnings, lines)."""
    try:
        text = Path(path).read_bytes().decode("utf-8")
    except UnicodeDecodeError:
        return ["not valid UTF-8"], [], []
    except OSError as e:
        return [f"cannot read: {e.strerror}"], [], []
    errors, warnings = [], []
    if text.startswith("﻿"):
        errors.append("starts with a byte order mark")
        text = text[1:]
    if "\r" in text:
        errors.append("has Windows line endings")
    lines = text.replace("\r\n", "\n").split("\n")
    if lines and lines[-1] == "":
        lines.pop()
    if not any(line.strip(" ⠀") for line in lines):
        return errors + ["is blank"], warnings, lines
    for number, line in enumerate(lines, 1):
        found = set()
        for ch in line:
            if ch == "\t":
                found.add("tab")
            elif ch == "\x1b":
                found.add("ANSI escape code")
            elif unicodedata.category(ch) in ("Cc", "Cf") and ch != "\r":
                found.add(f"control character U+{ord(ch):04X}")
            elif unicodedata.combining(ch):
                found.add(f"combining character U+{ord(ch):04X}")
            elif unicodedata.east_asian_width(ch) in ("W", "F"):
                found.add(f"double-width character U+{ord(ch):04X}")
        errors += [f"line {number}: {what}" for what in sorted(found)]
    if re.search(r"\$[1-9]", text):
        warnings.append("colour markers such as $1 will be shown as plain text")
    if not is_braille(lines) and any(ord(c) > 126 for c in "".join(lines)):
        warnings.append("not plain ASCII or Braille; alignment depends on the font")
    return errors, warnings, lines


def report(path):
    errors, warnings, lines = check_art(path)
    for e in errors:
        print(f"error: {e}")
    for w in warnings:
        print(f"warning: {w}")
    if errors:
        print(f"{path}: failed")
        return False
    width, height = max(map(len, lines)), len(lines)
    kind = "Braille" if is_braille(lines) else "text"
    print(f"{path}: OK ({kind}, {width} x {height})")
    print(f"full size needs a terminal of {width + INFO_COLS} x {height + SPARE_ROWS}")
    if kind == "Braille":
        print(f"shrinks to fit down to {MIN_W + INFO_COLS} x {MIN_H + SPARE_ROWS}")
    else:
        print("not shrunk: hidden in smaller terminals")
    return True


def render(path, max_w, max_h):
    """Print the art for fastfetch, or return False if it should be hidden."""
    errors, _, lines = check_art(path)
    if errors:
        print(f"ff: art hidden, run: ff check {shlex.quote(str(path))}", file=sys.stderr)
        return False
    if is_braille(lines):
        if max_w < MIN_W or max_h < MIN_H:
            return False
        spec = importlib.util.spec_from_file_location("scale_art", HERE / "scale-art.py")
        scaler = importlib.util.module_from_spec(spec)
        sys.dont_write_bytecode = True
        spec.loader.exec_module(scaler)
        sys.argv = ["scale-art.py", str(path), str(max_w), str(max_h)]
        scaler.main()
    else:
        if max(map(len, lines)) > max_w or len(lines) > max_h:
            return False
        for line in lines:
            print(line.replace("$", "$$"))  # fastfetch reads a lone $ as a colour
    return True


# ── profiles ─────────────────────────────────────────────────────────

def valid_name(name):
    if not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", name):
        die("profile names use a-z, 0-9, - and _")
    return name


def files(name):
    if name == BUILTIN:
        return HERE / "thoughtful.txt", HERE / "streetpunk.jsonc"
    folder = PROFILES / valid_name(name)
    return folder / "art.txt", folder / "config.jsonc"


def exists(name):
    return all(p.is_file() for p in files(name))


def need(name):
    if not exists(name):
        die(f"no profile called '{name}' (see: ff list)")
    return name


def active():
    try:
        return ACTIVE.read_text().strip() or BUILTIN
    except FileNotFoundError:
        return BUILTIN


def own(name):
    if need(name) == BUILTIN:
        die(f"'{BUILTIN}' is built in; copy it with: ff new NAME")
    return name


def hex_colour(value):
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", value):
        raise argparse.ArgumentTypeError("use a colour like '#ff2a45'")
    return value.lower()


def rgb(colour):
    return "38;2;" + ";".join(str(int(colour[i:i + 2], 16)) for i in (1, 3, 5))


def recolour(config, accent, accent2):
    """Swap the two theme colours, in both the hex and the escape-code forms."""
    swaps = {}
    for new, pattern in ((accent, r'"keys":\s*"(#[0-9a-fA-F]{6})"'),
                         (accent2, r'"1":\s*"(#[0-9a-fA-F]{6})"')):
        if new is None:
            continue
        match = re.search(pattern, config)
        if not match:
            die("cannot find the colour to replace in the source config")
        old = match.group(1)
        swaps[old.lower()] = new
        swaps[rgb(old)] = rgb(new)
    if not swaps:
        return config
    # one pass, so that swapping the two colours with each other works
    return re.sub("|".join(map(re.escape, swaps)),
                  lambda m: swaps[m.group(0).lower()], config, flags=re.I)


def cmd_new(args):
    name = valid_name(args.name)
    if name == BUILTIN or (PROFILES / name).exists():
        die(f"'{name}' already exists")
    source = need(args.source)
    art, config = files(source)
    art = Path(args.art) if args.art else art
    if not report(art):
        die("profile not created")
    text = recolour(config.read_text(encoding="utf-8"), args.accent, args.accent2)
    PROFILES.mkdir(parents=True, exist_ok=True)
    # build aside, then rename, so a failure leaves no half-made profile
    with tempfile.TemporaryDirectory(dir=PROFILES, prefix=".new-") as tmp:
        staged = Path(tmp) / name
        staged.mkdir()
        shutil.copyfile(art, staged / "art.txt")
        (staged / "config.jsonc").write_text(text, encoding="utf-8")
        staged.rename(PROFILES / name)
    print(f"created '{name}'. Preview: ff show {name}   Switch: ff use {name}")


def cmd_list(_):
    others = sorted(p.name for p in PROFILES.glob("*")
                    if re.fullmatch(r"[a-z0-9][a-z0-9_-]*", p.name) and exists(p.name))
    for name in [BUILTIN] + [n for n in others if n != BUILTIN]:
        print(("* " if name == active() else "  ") + name)


def cmd_use(args):
    need(args.name)
    HOME.mkdir(parents=True, exist_ok=True)
    ACTIVE.write_text(args.name + "\n")
    print(f"now using '{args.name}'")


def cmd_show(args):
    name = need(args.name or active())
    sys.exit(subprocess.call(["sh", str(HERE / "ff.sh")],
                             env={**os.environ, "FF_PROFILE": name}))


def cmd_edit(args):
    art, config = files(own(args.name))
    editor = os.environ.get("VISUAL") or os.environ.get("EDITOR") or "vi"
    if subprocess.call(shlex.split(editor) + [str(config if args.config else art)]):
        die("the editor reported an error")
    if not args.config and not report(art):
        sys.exit(1)


def cmd_rm(args):
    name = own(args.name)
    if name == active():
        die(f"'{name}' is in use; switch first: ff use {BUILTIN}")
    if not args.yes:
        try:
            answer = input(f"Delete profile '{name}'? [y/N] ")
        except EOFError:
            answer = ""
        if answer.strip().lower() != "y":
            die("kept")
    shutil.rmtree(PROFILES / name)
    print(f"deleted '{name}'")


def cmd_paths(args):
    name = args.name or active()
    if not exists(name):
        print(f"ff: no profile called '{name}', using {BUILTIN}", file=sys.stderr)
        name = BUILTIN
    print(*files(name), sep="\n")


# ── help ─────────────────────────────────────────────────────────────

OVERVIEW = """\
usage: ff [--live] [fastfetch options]
       ff COMMAND [arguments]

fastfetch in your active profile, with the art shrunk to fit the terminal.

drawing:
  ff                  print once
  ff --live           redraw when the terminal is resized (Ctrl-C quits)
  ff [options]        other options go to fastfetch, e.g. ff --pipe true
  FF_PROFILE=NAME ff  draw another profile once, without switching

commands:
"""

NOTES = """
help:
  ff -h, --help       this text (also: ff help)
  ff help COMMAND     one command's arguments and examples (also: ff COMMAND -h)
  ff help live        how --live behaves
  command fastfetch --help
                      the help of fastfetch itself
"""

TOPICS = {"live": """\
usage: ff --live [fastfetch options]

Draws, then draws again each time the terminal changes size, so the art always
fits. The size is checked about three times a second. Ctrl-C quits.

Each redraw clears the screen and the scrollback, the first one too. Use it in
a pane of its own.

--live has to come first: ff --live --pipe true
"""}

# name: (one line, longer text, examples)
HELP = {
    "check": ("validate an art file",
              "Checks that FILE can be used as art, and says what terminal size it needs.\n"
              "Braille art is shrunk to fit; other text is hidden when it does not fit.\n"
              "Exits with 1 when the art cannot be used.",
              ["ff check art.txt"]),
    "new": ("create a profile",
            "Creates a profile: an art file and a fastfetch config of its own, copied\n"
            "from another profile. An existing profile is never overwritten. It does not\n"
            "switch to the new one.",
            ["ff new cat --art cat.txt",
             "ff new green --accent '#00ff00' --accent2 '#c77dff'",
             "ff new cat2 --from cat"]),
    "list": ("list profiles (* is active)", "Lists the profiles; * marks the active one.",
             ["ff list"]),
    "use": ("switch profile", "Makes NAME the profile that ff draws.",
            ["ff use cat", f"ff use {BUILTIN}"]),
    "show": ("preview a profile", "Draws a profile once, without switching to it.",
             ["ff show", "ff show cat"]),
    "edit": ("edit a profile's art or config",
             "Opens the art in $VISUAL or $EDITOR (else vi) and checks it afterwards.\n"
             f"The built-in '{BUILTIN}' cannot be edited; copy it with ff new.",
             ["ff edit cat", "ff edit cat --config"]),
    "rm": ("delete a profile",
           "Deletes a profile after asking. The active profile and the built-in one\n"
           "are kept.",
           ["ff rm cat", "ff rm cat --yes"]),
}


# what each command takes, for the overview
USAGE = {"check": "check FILE", "new": "new NAME [options]", "list": "list",
         "use": "use NAME", "show": "show [NAME]", "edit": "edit NAME [--config]",
         "rm": "rm NAME [-y]"}
NEW_OPTIONS = """\
                            --art FILE        --from PROFILE
                            --accent COLOUR   --accent2 COLOUR
"""


def build_parser():
    """The parser, and each command's own parser by name."""
    parser = argparse.ArgumentParser(prog="ff", add_help=False)
    sub = parser.add_subparsers(dest="command", required=True, metavar="COMMAND")
    commands = {}

    def add(name, run):
        options = {}
        if name in HELP:
            line, text, examples = HELP[name]
            options = {"help": line, "description": text,
                       "epilog": "examples:\n" + "".join(f"  {e}\n" for e in examples),
                       "formatter_class": argparse.RawDescriptionHelpFormatter}
        p = commands[name] = sub.add_parser(name, **options)
        p.set_defaults(run=run)
        return p

    add("check", lambda a: sys.exit(0 if report(a.file) else 1)).add_argument(
        "file", metavar="FILE", help="the art file to check")
    p = add("new", cmd_new)
    p.add_argument("name", metavar="NAME",
                   help="name of the new profile: a-z, 0-9, - and _")
    p.add_argument("--art", metavar="FILE",
                   help="art file to use (default: the art of --from)")
    p.add_argument("--from", dest="source", default=BUILTIN, metavar="PROFILE",
                   help="profile to copy (default: %(default)s)")
    p.add_argument("--accent", type=hex_colour, metavar="COLOUR",
                   help="colour of the labels, as '#rrggbb' (keep the quotes)")
    p.add_argument("--accent2", type=hex_colour, metavar="COLOUR",
                   help="colour of the art and headings, as '#rrggbb'")
    add("list", cmd_list)
    add("use", cmd_use).add_argument("name", metavar="NAME", help="profile to switch to")
    add("show", cmd_show).add_argument(
        "name", nargs="?", metavar="NAME", help="profile to draw (default: the active one)")
    p = add("edit", cmd_edit)
    p.add_argument("name", metavar="NAME", help="your profile to edit")
    p.add_argument("--config", action="store_true",
                   help="edit config.jsonc instead of the art")
    p = add("rm", cmd_rm)
    p.add_argument("name", metavar="NAME", help="your profile to delete")
    p.add_argument("-y", "--yes", action="store_true", help="delete without asking")
    # used by ff.sh, so left out of the help
    add("paths", cmd_paths).add_argument("name", nargs="?")
    p = add("render", lambda a: sys.exit(0 if render(a.file, a.width, a.height) else 1))
    p.add_argument("file")
    p.add_argument("width", type=int)
    p.add_argument("height", type=int)
    return parser, commands


def show_help(topic, commands):
    if topic is None:
        listing = "".join(
            f"  ff {USAGE[name]:<23}{HELP[name][0]}\n"
            + (NEW_OPTIONS if name == "new" else "") for name in HELP)
        print(OVERVIEW + listing + NOTES, end="")
    elif topic.lstrip("-") in TOPICS:
        print(TOPICS[topic.lstrip("-")], end="")
    elif topic in HELP:
        commands[topic].print_help()
    else:
        die(f"no help for '{topic}' (try: {', '.join([*HELP, *TOPICS])})")


def main():
    parser, commands = build_parser()
    argv = sys.argv[1:]
    if argv and argv[0] in ("help", "-h", "--help"):
        if len(argv) > 2:
            die("help takes one command, e.g. ff help new")
        show_help(argv[1] if len(argv) == 2 else None, commands)
        return
    args = parser.parse_args(argv)
    args.run(args)


if __name__ == "__main__":
    main()
