#!/usr/bin/env python3
"""Write a file into a CLAUDE.md between markers; re-running replaces only that block.

usage: append_block.py [--follow-links] <target CLAUDE.md> [<source file> [tag]]
       append_block.py [--follow-links] --remove TAG <target CLAUDE.md>
Markers are <!-- vibe-setup:begin --> / <!-- vibe-setup:end -->, or with a tag
<!-- vibe-setup:begin:TAG --> / <!-- vibe-setup:end:TAG -->, so rules and each profile get their own block.
Anything outside the markers in the target is never touched. --remove takes out one tagged block of this
repo's own, and nothing else.

A target that is a symlink is refused (exit 1) unless --follow-links is given: writing through a link edits
the file it points to, such as a project's own root CLAUDE.md or a dotfiles repository.

Blocks are kept above graphify's "# graphify" section (at the end when there is none): `graphify install`
rewrites that section down to the next "# " heading, so a begin marker below it was cut off and the next
run wrote a second copy. With only a target, blocks below that section are moved above it and nothing
else changes; bootstrap.sh does this before it runs `graphify install`.
"""
import pathlib
import re
import sys

BLOCK = re.compile(r"<!-- vibe-setup:begin((?::\S+)?) -->.*?<!-- vibe-setup:end\1 -->\n?", re.S)
MARKER = re.compile(r"<!-- vibe-setup:(?:begin|end)(?::\S+)? -->")
GRAPHIFY = re.compile(r"^[ \t]*# graphify[ \t\r]*$", re.M)
USAGE = ("usage: append_block.py [--follow-links] <target> [<source> [tag]]\n"
         "       append_block.py [--follow-links] --remove TAG <target>")


def above_graphify(text, extra=""):
    """Move the blocks below graphify's last heading (graphify uses the last one), then extra, just above it."""
    heads = list(GRAPHIFY.finditer(text))
    at = heads[-1].start() if heads else len(text)
    head, tail = text[:at], text[at:]
    blocks = [m.group(0).strip("\n") for m in BLOCK.finditer(tail)] + ([extra.strip("\n")] if extra else [])
    if not blocks:
        return text
    return "\n\n".join(p for p in (head.rstrip(), *blocks, BLOCK.sub("", tail).strip("\n")) if p) + "\n"


def block_re(suffix):
    begin, end = f"<!-- vibe-setup:begin{suffix} -->", f"<!-- vibe-setup:end{suffix} -->"
    return begin, end, re.compile(re.escape(begin) + r".*?" + re.escape(end) + r"\n?", re.S)


args = sys.argv[1:]
follow = "--follow-links" in args
args = [a for a in args if a != "--follow-links"]
remove = None
if args[:1] == ["--remove"]:
    if len(args) != 3 or not args[1]:
        sys.exit(USAGE)
    remove, args = args[1], args[2:]
if not 1 <= len(args) <= 3:
    sys.exit(USAGE)

target = pathlib.Path(args[0])
if target.is_symlink() and not follow:
    print(f"STOP: {target} is a symlink to {target.resolve()}; vibe-setup does not write through links "
          "(the change would land in that file). Replace the link with a file, or re-run with --force.",
          file=sys.stderr)
    sys.exit(1)
old = target.read_text(encoding="utf-8") if target.exists() else ""

if remove is not None:
    _, _, mine = block_re(f":{remove}")
    text = old
    m = mine.search(text)
    while m:  # close the gap where the block was, one blank line at most; the rest of the file is kept byte for byte
        before, after = text[:m.start()].rstrip("\n"), text[m.end():].lstrip("\n")
        text = before + ("\n\n" if before and after else "\n" if before else "") + after
        m = mine.search(text)
    if text != old:
        target.write_text(text, encoding="utf-8")
        print(f"{target}: block:{remove} removed")
    else:
        print(f"{target}: no block:{remove} to remove")
    sys.exit(0)

text = above_graphify(old)
suffix = ""
if len(args) > 1:
    suffix = f":{args[2]}" if len(args) > 2 else ""
    BEGIN, END, mine = block_re(suffix)
    block = f"{BEGIN}\n{pathlib.Path(args[1]).read_text(encoding='utf-8').rstrip()}\n{END}\n"
    m = mine.search(text)
    text = text[:m.start()] + block + mine.sub("", text[m.end():]) if m else above_graphify(text, block)

if MARKER.search(BLOCK.sub("", text)):
    print(f"WARN: {target} has a vibe-setup marker without its pair (an older run's `graphify install` "
          "cut the begin marker off); delete the leftover copy by hand")
if text != old:
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text, encoding="utf-8")
if len(args) > 1:
    print(f"{target}: block{suffix} written")
elif text != old:
    print(f"{target}: blocks moved above graphify's section")
