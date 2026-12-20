#!/usr/bin/env python3
"""Edit unit fields in an AoE1 / Rise of Rome empires.dat (VER 3.7, raw deflate).

Unit records are found by their head: type byte, name length, unit id (the name comes
later in the record; here only the head is used). Offsets are from the record's start.
Known (checked on Farm, id 50, type 0x50): +18 hit points (u16), +20 line of sight (f32),
+25/+29 SizeRadius x/y (f32), +39 dead unit id (u16), +62/+66 EditorRadius x/y (f32).

  aoe1-datpatch.py IN OUT --unit 50 --set 25:f32=0 --set 29:f32=0
  aoe1-datpatch.py IN --unit 50 --show
"""
import argparse, re, struct, sys, zlib

FMT = {'u8': 'B', 'u16': '<H', 'i16': '<h', 'u32': '<I', 'f32': '<f'}

def heads(d, uid, typ):
    # head: type, namelen u16, id u16 (id twice in later fields is not needed)
    pat = re.compile(re.escape(bytes([typ])) + rb'.\x00' + re.escape(struct.pack('<H', uid)), re.S)
    out = []
    for m in pat.finditer(d):
        s, n = m.start(), d[m.start() + 1]
        nm = d[s + 5 + 0:]  # name position unknown from head alone; check later
        out.append(s)
    return out

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('src'); ap.add_argument('dst', nargs='?')
    ap.add_argument('--unit', type=int, required=True)
    ap.add_argument('--type', type=lambda x: int(x, 0), default=0x50)
    ap.add_argument('--name', required=True, help='unit name, to tell real records from chance matches')
    ap.add_argument('--namepos', type=int, default=159, help='offset of the name from the record start')
    ap.add_argument('--set', action='append', default=[], metavar='OFF:TYPE=VAL')
    ap.add_argument('--show', action='store_true')
    a = ap.parse_args()
    d = bytearray(zlib.decompress(open(a.src, 'rb').read(), -15))
    if d[:8] != b'VER 3.7\0': sys.exit('not a VER 3.7 empires.dat')
    nm = a.name.encode() + b'\0'
    recs = [s for s in heads(d, a.unit, a.type) if d[s + a.namepos:s + a.namepos + len(nm)] == nm]
    if not recs: sys.exit('no record found')
    print(len(recs), 'records (one per civilisation with it)')
    for s in recs:
        if a.show: print(s, d[s:s + a.namepos].hex(' '))
        for item in a.set:
            off, rest = item.split(':'); t, v = rest.split('=')
            f = FMT[t]; val = float(v) if t == 'f32' else int(v, 0)
            struct.pack_into(f, d, s + int(off), val)
    if a.dst:
        open(a.dst, 'wb').write(zlib.compress(bytes(d), 9)[2:-4])  # raw deflate
        print('wrote', a.dst)

main()
