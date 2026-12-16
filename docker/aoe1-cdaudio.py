#!/usr/bin/env python3
"""The music: a disc image's audio tracks, as MPEG-1 Layer II files the port plays.

    aoe1-cdaudio.py <game dir> <image.cue>...

Of the cue sheets given, uses the disc the game came on: the one whose data track holds EMPIRESX.EXE (The Rise of
Rome's disc: 15 tracks, its own music, and a track 15 the game plays only from a 15-track disc), else the one with the
most audio tracks (the original Age of Empires disc: 14). Writes <game>/cdaudio/trackNN.mpg, NN as on the disc, and
cdaudio/.source naming the cue; already made from that cue: nothing to do. A different disc replaces the folder whole.

Raw-sector images (2352 bytes a sector), one file for the disc or one a track (as Redump's), INDEX 01 to the next
track's start. Red Book audio is 44.1 kHz stereo s16le; each file is a program stream with one MP2 audio stream
(pl_mpeg's format, as the cinematics). Run in aoe1-base (ffmpeg).
"""
import os
import re
import shutil
import subprocess
import sys

SECTOR = 2352


def msf(s):
    m, sec, f = (int(x) for x in s.split(":"))
    return (m * 60 + sec) * 75 + f


def tracks_of(cue):
    """[(number, kind, bin path, first sector, end sector)] in disc order."""
    here = os.path.dirname(cue)
    out, cur = [], None
    for line in open(cue, encoding="latin-1"):
        if m := re.match(r'\s*FILE\s+"?(.+?)"?\s+BINARY\s*$', line, re.I):
            cur = os.path.join(here, m[1])
        elif m := re.match(r"\s*TRACK\s+(\d+)\s+(\S+)", line, re.I):
            out.append([int(m[1]), m[2].upper(), cur, None, None, None])     # number, kind, file, idx00, idx01, end
        elif (m := re.match(r"\s*INDEX\s+(\d+)\s+(\d+:\d+:\d+)", line, re.I)) and out:
            if int(m[1]) in (0, 1):
                out[-1][3 + int(m[1])] = msf(m[2])
    for i, t in enumerate(out):
        nxt = out[i + 1] if i + 1 < len(out) else None
        if nxt and nxt[2] == t[2]:
            t[5] = nxt[3] if nxt[3] is not None else nxt[4]
        else:
            t[5] = os.path.getsize(t[2]) // SECTOR
    return [(n, k, f, s, e) for n, k, f, _, s, e in out]


def has_game(tracks):
    """The data track's first 4 MB name EMPIRESX.EXE (its directory record)."""
    data = [t for t in tracks if t[1] != "AUDIO"]
    if not data:
        return False
    _, _, f, s, e = data[0]
    with open(f, "rb") as fh:
        fh.seek(s * SECTOR)
        raw = fh.read(min(e - s, 2048) * SECTOR)
    return b"EMPIRESX.EXE;1" in raw


def main(game, cues):
    discs = []
    for c in cues:
        t = tracks_of(c)
        audio = [x for x in t if x[1] == "AUDIO"]
        if audio:
            discs.append((has_game(t), len(audio), c, audio))
    if not discs:
        sys.exit("no cue sheet with audio tracks")
    _, _, cue, audio = max(discs, key=lambda d: (d[0], d[1]))
    name = os.path.basename(cue)
    dst = os.path.join(game, "cdaudio")
    try:
        if open(os.path.join(dst, ".source"), encoding="utf-8").read().strip() == name:
            print(f"cdaudio: already from {name}")
            return
    except OSError:
        pass
    part = dst + ".part"
    shutil.rmtree(part, ignore_errors=True)
    os.makedirs(part)
    for num, _, f, s, e in audio:
        with open(f, "rb") as fh:
            fh.seek(s * SECTOR)
            pcm = fh.read((e - s) * SECTOR)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", "44100", "-ac", "2", "-i", "-",
                        "-c:a", "mp2", "-b:a", "192k", "-f", "mpeg", os.path.join(part, f"track{num:02d}.mpg")],
                       input=pcm, check=True)
        print(f"track {num}: {(e - s) / 75:.0f} s")
    with open(os.path.join(part, ".source"), "w", encoding="utf-8") as o:
        o.write(name + "\n")
    shutil.rmtree(dst, ignore_errors=True)
    os.replace(part, dst)
    print(f"cdaudio: {len(audio)} tracks from {name}")


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2:])
