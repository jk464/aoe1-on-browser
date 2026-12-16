#!/usr/bin/env python3
"""UPatch HD's EMPIRESX.EXE with its up.dll inside it, for the recompiler.

    aoe1-upatch-merge.py <UPatch's EMPIRESX.EXE> <up.dll> <out EMPIRESX.EXE> [<UPatch's other builds> ...]

UPatch HD's exe imports 64 functions from up.dll (Init1..Init64): hooks with their own register conventions that
tell their callers apart by return address. The port recompiles one image and maps DLLs without running their code,
so up.dll becomes part of the exe: its image, relocated to just past the exe's (UP_BASE), as three sections (.upcode
executable, .uprdata and .updata), and
  - the exe's up.dll imports are bound in place (each IAT slot holds its export's address; the descriptor goes);
  - up.dll's own imports (KERNEL32, USER32, ADVAPI32) join the exe's import table (a new one, in .upimp), so the
    loader fills up.dll's IAT as Windows would;
  - an aligned table of up.dll's export addresses, for the lifter (its import slots in UPatch's exe are unaligned);
  - code sections' VirtualSize up to their raw size (UPatch's hooks use code in .text's padding);
  - the entry point is a stub in .upcode that calls up.dll's DllMain(exe's HINSTANCE, DLL_PROCESS_ATTACH, 0) as
    Windows' loader would before the exe starts, then jumps to the exe's own entry.
With UPatch's other builds of EMPIRESX.EXE (one a resolution) given too, a section .upvar lists where they differ
from this one: 'UPVR', a count, then (VA, length) pairs. The builds differ only in constants inside the same
instructions (widths, heights, layout numbers), so the lifter makes those instructions read their constant from
the image (patches/aoe1/0012) and one recompiled program runs any build's .UPM.
Run in aoe1-base (pefile). The result is a valid PE; the port maps and binds it as any other.
"""
import struct
import sys

import pefile

UP_BASE = 0x7F0000          # past the exe's last section (.rsrc ends at 0x7E4572)
SECT = 0x1000
FILE_ALIGN = 0x200


def align(v, a):
    return (v + a - 1) // a * a


def varying(exe, data, others):
    """(VA, length) runs where any of the other builds' bytes differ from data's."""
    diff = set()
    for path in others:
        o = open(path, "rb").read()
        if len(o) != len(data):
            sys.exit(f"{path}: {len(o)} bytes, not {len(data)}: not another build of the same exe")
        for c in range(0, len(data), 4096):                 # by block, then by byte where a block differs
            if o[c:c + 4096] != data[c:c + 4096]:
                diff.update(i for i in range(c, min(c + 4096, len(data))) if o[i] != data[i])
    runs = []
    for i in sorted(diff):
        va = exe.OPTIONAL_HEADER.ImageBase + exe.get_rva_from_offset(i)
        if runs and runs[-1][0] + runs[-1][1] == va: runs[-1][1] += 1
        else: runs.append([va, 1])
    return runs


def main(exe_path, dll_path, out_path, *others):
    exe = pefile.PE(exe_path)
    dll = pefile.PE(dll_path)
    base = exe.OPTIONAL_HEADER.ImageBase
    assert base == 0x400000, hex(base)
    assert base + exe.OPTIONAL_HEADER.SizeOfImage <= UP_BASE, hex(exe.OPTIONAL_HEADER.SizeOfImage)
    dll.relocate_image(UP_BASE)
    dimg = bytearray(dll.get_memory_mapped_image())
    shift = UP_BASE - base                                   # a DLL RVA + shift = the same byte's RVA in the exe

    # up.dll's own imports: rebase the descriptors' RVAs and every by-name thunk (ILT and IAT)
    dll_desc = []
    for e in dll.DIRECTORY_ENTRY_IMPORT:
        d = e.struct
        for arr in (d.OriginalFirstThunk, d.FirstThunk):
            o = arr
            while True:
                v = struct.unpack_from("<I", dimg, o)[0]
                if v == 0:
                    break
                if not v & 0x80000000:
                    struct.pack_into("<I", dimg, o, v + shift)
                o += 4
        dll_desc.append((d.OriginalFirstThunk + shift, d.Name + shift, d.FirstThunk + shift))

    # up.dll's exports, at their new addresses
    exports = {s.name.decode(): UP_BASE + s.address for s in dll.DIRECTORY_ENTRY_EXPORT.symbols}
    dllmain = UP_BASE + dll.OPTIONAL_HEADER.AddressOfEntryPoint

    # the exe's imports: bind up.dll's in place, keep the rest
    data = bytearray(exe.__data__)
    keep = []
    bound = 0
    for e in exe.DIRECTORY_ENTRY_IMPORT:
        d = e.struct
        if e.dll.lower() == b"up.dll":
            for imp in e.imports:
                struct.pack_into("<I", data, exe.get_offset_from_rva(imp.address - base), exports[imp.name.decode()])
                bound += 1
            continue
        keep.append((d.OriginalFirstThunk, d.Name, d.FirstThunk))

    # the sections: up.dll's .text (+ the entry stub), .rdata, .data, and the new import table
    secs = {s.Name.rstrip(b"\0"): s for s in dll.sections}
    t, r, dd = secs[b".text"], secs[b".rdata"], secs[b".data"]
    code = bytearray(dimg[t.VirtualAddress:t.VirtualAddress + t.Misc_VirtualSize])
    stub_va = UP_BASE + t.VirtualAddress + align(len(code), 16)
    code += b"\xCC" * (stub_va - UP_BASE - t.VirtualAddress - len(code))
    orig_entry = base + exe.OPTIONAL_HEADER.AddressOfEntryPoint
    stub = bytearray()
    stub += b"\x6A\x00" + b"\x6A\x01" + b"\x68" + struct.pack("<I", base)          # push 0; push 1; push hinst
    stub += b"\xE8" + struct.pack("<i", dllmain - (stub_va + len(stub) + 5))         # call DllMain
    stub += b"\xE9" + struct.pack("<i", orig_entry - (stub_va + len(stub) + 5))      # jmp the exe's entry
    code += stub
    rdata = bytes(dimg[r.VirtualAddress:r.VirtualAddress + max(r.Misc_VirtualSize, r.SizeOfRawData)])
    ddata = bytes(dimg[dd.VirtualAddress:dd.VirtualAddress + max(dd.Misc_VirtualSize, dd.SizeOfRawData)])
    imp_rva = align(max(UP_BASE + dd.VirtualAddress + len(ddata), UP_BASE + dll.OPTIONAL_HEADER.SizeOfImage) - base, SECT)
    descs = keep + dll_desc
    imp = b"".join(struct.pack("<IIIII", oft, 0, 0, name, ft) for oft, name, ft in descs) + b"\0" * 20
    # Then each export's address once more, aligned: the lifter takes code addresses it finds in data as entries,
    # in aligned dwords only, and UPatch's exe keeps its up.dll import slots unaligned (in .rsrc, 0x7E441A for Init45)
    imp += b"".join(struct.pack("<I", v) for v in sorted(set(exports.values()))) + b"\0" * 4

    new = [(b".upcode", UP_BASE + t.VirtualAddress - base, bytes(code), 0x60000020),
           (b".uprdata", UP_BASE + r.VirtualAddress - base, rdata, 0x40000040),
           (b".updata", UP_BASE + dd.VirtualAddress - base, ddata, 0xC0000040),
           (b".upimp", imp_rva, imp, 0xC0000040)]
    runs = varying(exe, bytes(open(exe_path, "rb").read()), others) if others else []
    if runs:
        var = b"UPVR" + struct.pack("<I", len(runs)) + b"".join(struct.pack("<II", va, n) for va, n in runs)
        new.append((b".upvar", align(imp_rva + len(imp), SECT), var, 0x40000040))

    # append them: section headers after the last one, raw data at the end of the file
    nsec = exe.FILE_HEADER.NumberOfSections
    hdr_off = exe.sections[-1].get_file_offset() + 40
    assert hdr_off + 40 * len(new) <= exe.OPTIONAL_HEADER.SizeOfHeaders, "no room for the section headers"
    assert exe.get_overlay_data_start_offset() is None, "the exe has an overlay"
    raw = align(len(data), FILE_ALIGN)
    data += b"\0" * (raw - len(data))
    for i, (name, rva, body, ch) in enumerate(new):
        size = align(len(body), FILE_ALIGN)
        struct.pack_into("<8sIIIIIIHHI", data, hdr_off + 40 * i, name.ljust(8, b"\0"), len(body), rva, size, raw,
                         0, 0, 0, 0, ch)
        data += body + b"\0" * (size - len(body))
        raw += size
    last_rva, last_body = new[-1][1], new[-1][2]
    out = pefile.PE(data=bytes(data), fast_load=True)
    # Code sections as the loader maps them: UPatch's hooks jump to code it put in .text's padding, past its
    # VirtualSize (0x536795) but in its raw data (to 0x537000), which Windows maps; the lifter takes VirtualSize
    for sec in out.sections:
        if sec.Characteristics & 0x20000000 and sec.SizeOfRawData > sec.Misc_VirtualSize:
            sec.Misc_VirtualSize = sec.SizeOfRawData
    out.FILE_HEADER.NumberOfSections = nsec + len(new)
    out.OPTIONAL_HEADER.SizeOfImage = align(last_rva + len(last_body), SECT)
    out.OPTIONAL_HEADER.AddressOfEntryPoint = stub_va - base
    out.OPTIONAL_HEADER.SizeOfCode += sum(align(len(b), FILE_ALIGN) for _, _, b, c in new if c & 0x20)
    out.OPTIONAL_HEADER.CheckSum = 0
    d = out.OPTIONAL_HEADER.DATA_DIRECTORY
    d[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_IMPORT"]].VirtualAddress = imp_rva
    d[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_IMPORT"]].Size = len(imp)
    d[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_BOUND_IMPORT"]].VirtualAddress = 0
    d[pefile.DIRECTORY_ENTRY["IMAGE_DIRECTORY_ENTRY_BOUND_IMPORT"]].Size = 0
    out.write(out_path)

    chk = pefile.PE(out_path)                                # read back: the imports parse, up.dll is gone
    names = [e.dll.decode().lower() for e in chk.DIRECTORY_ENTRY_IMPORT]
    assert "up.dll" not in names, names
    print(f"merged: {bound} up.dll imports bound, DllMain 0x{dllmain:X}, entry stub 0x{stub_va:X} -> 0x{orig_entry:X}, "
          f"imports from {', '.join(names)}" + (f"; {len(runs)} runs differ in the other {len(others)} builds" if runs else ""))


if __name__ == "__main__":
    if len(sys.argv) < 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
