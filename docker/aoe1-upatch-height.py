#!/usr/bin/env python3
"""A size UPatch HD has no build for: its build of the same width, made taller (2560x1600, 16:10, from 2560x1440).

    aoe1-upatch-height.py <game dir> <WxH> <WxH of UPatch's build> <its build number, ResNum>

Run in aoe1-base (pefile) by aoe1-upatch.sh, after it made upatch/<WxH>/ for UPatch's own sizes. It makes:

upatch/<WxH>/EMPIRESX.UPM  UPatch's builds differ only in constants (.upvar lists where, aoe1-upatch-merge.py). Two of
    one width, 1920x1080 and 1920x1200, differ in the height, the rows counted from the bottom and the main menu's
    rows: those are the constants changed here, each as much a row as from the one to the other. The rest (columns,
    the interface's art, which goes by width) stays. It opens the pictures below instead of inter_up.drs: the name is
    a string in the exe, of the same length.
upatch/<WxH>/EMPIRESX.EXE  UPatch's own for the width, unchanged: up.dll hashes it and takes only its own builds;
upatch/<WxH>/upatch.ini    ResNum, that build's number, for the host's registry (patches/aoe1/0020).
data2/int_<H>.drs  inter_up.drs with the pictures behind the menus at the new height, and without those of the other
    sizes. A picture is a list of rows, so a taller one is the same rows with some shown twice, as UPatch's own
    pictures are stretched from size to size (a table is painted into some, which the game writes over in places that
    go by the screen's size). The briefing's map table (n07) keeps its size and its
    distance from the bottom, as from 1920x1080 to 1920x1200: more black over it (its first row, repeated).
"""
import os
import re
import shutil
import struct
import sys

import pefile

PAIR = ("1920x1080", "1920x1200")
PICTURES = range(1, 10)                                      # 54000 + 100 * ResNum + these
BRIEFING = 7


def height(size):
    return int(size.split("x")[1])


def upm(game, size, donor, drs):
    def read(s):
        return bytearray(open(f"{game}/upatch/{s}/EMPIRESX.UPM", "rb").read())
    data, a, b = read(donor), read(PAIR[0]), read(PAIR[1])
    pe = pefile.PE(data=bytes(data), fast_load=True)
    base = pe.OPTIONAL_HEADER.ImageBase
    var = next(s for s in pe.sections if s.Name.rstrip(b"\0") == b".upvar").get_data()
    assert var[:4] == b"UPVR"
    name = re.search(rb"\0(up\d+\.bin)\0", data)             # one more difference: the build's number in a name. Kept
    assert name, "no upNN.bin"
    grow, step = height(size) - height(donor), height(PAIR[1]) - height(PAIR[0])
    heights = moved = 0
    for i in range(struct.unpack_from("<I", var, 4)[0]):
        va, n = struct.unpack_from("<II", var, 8 + 8 * i)
        o = pe.get_offset_from_rva(va - base)
        if a[o:o + n] == b[o:o + n] or name.start(1) <= o < name.end(1):
            continue
        assert n <= 2, f"{va:#x}: {n} bytes"                 # a number under 65536, or one byte
        v, va_, vb = (int.from_bytes(d[o:o + n], "little") for d in (data, a, b))
        v += round((vb - va_) * grow / step)
        if n == 1:
            v = min(v, 127)                                  # the one: the main menu's first row, a signed byte
        assert 0 <= v < 1 << 8 * n, f"{va:#x}: {v}"
        data[o:o + n] = v.to_bytes(n, "little")
        moved += 1
        heights += v == height(size)
    assert heights >= 10, f"only {heights} places hold the height: not the builds this was made for"
    old = b"\0Inter_up.drs\0"
    assert data.count(old) == 1 and len(drs) == 12
    data = data.replace(old, b"\0" + drs.encode() + b"\0")
    d = f"{game}/upatch/{size}"
    os.makedirs(d, exist_ok=True)
    open(f"{d}/EMPIRESX.UPM", "wb").write(data)
    return moved


def taller(slp, h, new_h, stretch):
    """An SLP of one whole-screen picture with new_h rows: the same rows, by a longer table of where each starts."""
    n, = struct.unpack_from("<I", slp, 4)
    cmds, edges, pal, prop, w, rows, hx, hy = struct.unpack_from("<IIIIiiii", slp, 32)
    assert n == 1 and rows == h, (n, rows)
    if stretch:
        pick = [y * h // new_h for y in range(new_h)]
    else:
        pick = [max(y - (new_h - h), 0) for y in range(new_h)]
    first = cmds + 4 * h                                     # the rows' own data, after both tables
    start = 64 + 8 * new_h
    start += -start % 16
    out = bytearray(slp[:32]) + struct.pack("<IIIIiiii", 64 + 4 * new_h, 64, pal, prop, w, new_h, hx, hy)
    out += b"".join(slp[edges + 4 * y:edges + 4 * y + 4] for y in pick)
    for y in pick:
        at, = struct.unpack_from("<I", slp, cmds + 4 * y)
        assert at >= first
        out += struct.pack("<I", at - first + start)
    return bytes(out) + b"\0" * (start - len(out)) + slp[first:]


def pictures(game, size, donor, resnum, drs):
    data = open(f"{game}/data2/inter_up.drs", "rb").read()
    kinds, _ = struct.unpack_from("<II", data, 56)
    tables, made = [], 0
    for t in range(kinds):
        ext, at, n = struct.unpack_from("<4sII", data, 64 + 12 * t)
        items = []
        for k in range(n):
            i, o, s = struct.unpack_from("<III", data, at + 12 * k)
            of, pic = divmod(i - 54000, 100)
            body = data[o:o + s]
            if ext == b" pls" and 1 <= of <= 12 and pic in PICTURES:
                if of != resnum:
                    continue
                body = taller(body, height(donor), height(size), pic != BRIEFING)
                made += 1
            items.append((i, body))
        tables.append((ext, items))
    assert made == 8, f"{made} pictures for build {resnum}"
    at = 64 + 12 * kinds
    body_at = at + 12 * sum(len(items) for _, items in tables)
    head, index, bodies = bytearray(data[:56]) + struct.pack("<II", kinds, body_at), b"", []
    for ext, items in tables:
        head += struct.pack("<4sII", ext, at, len(items))
        at += 12 * len(items)
        for i, body in items:
            index += struct.pack("<III", i, body_at, len(body))
            body_at += len(body)
            bodies.append(body)
    with open(f"{game}/data2/{drs}", "wb") as f:
        f.write(head + index + b"".join(bodies))
    return body_at


def main(game, size, donor, resnum):
    assert size.split("x")[0] == donor.split("x")[0], "another width"
    drs = f"int_{height(size)}.drs"
    moved = upm(game, size, donor, drs)
    shutil.copy2(f"{game}/upatch/{donor}/EMPIRESX.EXE", f"{game}/upatch/{size}/EMPIRESX.EXE")
    with open(f"{game}/upatch/{size}/upatch.ini", "w") as f:
        f.write(f"[UPatch]\nResNum={resnum}\nRes={size}\n")
    n = pictures(game, size, donor, int(resnum), drs)
    print(f"{size}: from UPatch's {donor}, {moved} constants; data2/{drs}, {n >> 20} MB")


if __name__ == "__main__":
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    main(*sys.argv[1:])
