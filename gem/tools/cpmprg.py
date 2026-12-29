#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 Alvaro Alea
"""
cpmprg.py - assembles a program and writes it as a relocatable CP/M-68K one

usage: cpmprg.py SRC.s OUT [-I DIR]... [-D NAME[=V]]... [--map FILE]

The source is assembled (vasm) at three addresses (BASE): the longs that move
with it are the relocations. Its labels __data, __end_data and __bss_end
(or __bss_size) give the segments. In the file every word of the program has
a relocation word: 0 absolute, 5 high half of a long, 2 low half (text based).
"""
import os
import re
import struct
import subprocess
import sys
import tempfile

VASM = os.environ.get('VASM', 'vasmm68k_mot')
BASES = (0x41000, 0x53000, 0x85000)


def assemble(src, base, incs, defs, tmp):
    out = os.path.join(tmp, '%x.bin' % base)
    lst = os.path.join(tmp, '%x.lst' % base)
    wrap = os.path.join(tmp, 'wrap.s')      # (vasm does not list the symbols nobody uses)
    with open(wrap, 'w') as f:
        f.write('        include "%s"\n' % os.path.abspath(src))
        for s in ('__data', '__end_data', '__bss_end'):
            f.write('        ifeq    %s\n        endc\n' % s)
    cmd = [VASM, '-quiet', '-m68000', '-Fbin', '-no-opt', '-nowarn=51', '-DBASE=%d' % base]
    for i in incs:
        cmd += ['-I', i]
    for d in defs:
        cmd += ['-D' + d]
    r = subprocess.run(cmd + ['-o', out, '-L', lst, '-Lnf', wrap], capture_output=True, text=True)
    if r.returncode or not os.path.exists(out):
        sys.stderr.write((r.stdout + r.stderr)[:6000])
        raise SystemExit('vasm failed on ' + src)
    syms = {}
    for l in open(lst, errors='replace'):
        m = re.match(r'^(\S+)\s+[A-Z]:([0-9A-Fa-f]+)$', l.strip())
        if m:
            syms[m.group(1)] = int(m.group(2), 16)
        m = re.match(r'^([0-9A-Fa-f]{8}) [A-Z]+ (\S+)$', l.strip())
        if m:
            syms[m.group(2)] = int(m.group(1), 16)
    return open(out, 'rb').read(), syms


def relocations(images):
    """offsets of the longs that move with the base; images = [(base, bytes)...]"""
    b0, i0 = images[0]
    n = len(i0)
    if any(len(i) != n for b, i in images):
        raise SystemExit('the size depends on the base')
    offs, k = [], 0
    while k < n:
        if all(i[k] == i0[k] for b, i in images):
            k += 1
            continue
        for s in (k & ~1, (k & ~1) - 2):
            if s < 0 or s + 4 > n or (offs and s < offs[-1] + 4):
                continue
            v = struct.unpack_from('>L', i0, s)[0]
            if all((struct.unpack_from('>L', i, s)[0] - v) & 0xFFFFFFFF == b - b0
                   for b, i in images):
                offs.append(s)
                k = s + 4
                break
        else:
            raise SystemExit('byte +%X moves with the base but is not a long' % k)
    return offs


def pack(image, offs, base, tsize, bss):
    """image (built at base) -> the bytes of the .68K file"""
    img = bytearray(image)
    if len(img) & 1:
        img.append(0)
    rel = [0] * (len(img) // 2)
    for o in offs:
        v = struct.unpack_from('>L', img, o)[0]
        struct.pack_into('>L', img, o, (v - base) & 0xFFFFFFFF)
        rel[o // 2] = 5
        rel[o // 2 + 1] = 2
    head = struct.pack('>HLLLLLLH', 0x601A, tsize, len(img) - tsize, (bss + 1) & ~1, 0, 0, 0, 0)
    return head + bytes(img) + struct.pack('>%dH' % len(rel), *rel)


def build(src, out, incs=(), defs=(), mapf=None):
    with tempfile.TemporaryDirectory(prefix='cpmprg') as tmp:
        images = []
        for b in BASES:
            i, s = assemble(src, b, incs, defs, tmp)
            if not images:
                syms = s
            images.append((b, i))
    base = BASES[0]
    offs = relocations(images)
    end = syms['__end_data'] - base
    if len(images[0][1]) != end:
        raise SystemExit('%s: %d bytes, __end_data = %d' % (src, len(images[0][1]), end))
    bss = syms['__bss_end'] - syms['__end_data']
    data = pack(images[0][1], offs, base, syms['__data'] - base, bss)
    with open(out, 'wb') as f:
        f.write(data)
    if mapf:
        with open(mapf, 'w') as f:
            for k, v in sorted(syms.items(), key=lambda x: x[1]):
                f.write('%s %x\n' % (k, v - base))
    print('%s: %d + %d bss, %d relocations, file %d' % (
        os.path.basename(out), end, bss, len(offs), len(data)))
    return syms


def main():
    args, incs, defs, pos, mapf = sys.argv[1:], [], [], [], None
    while args:
        a = args.pop(0)
        if a == '-I':
            incs.append(args.pop(0))
        elif a == '-D':
            defs.append(args.pop(0))
        elif a == '--map':
            mapf = args.pop(0)
        else:
            pos.append(a)
    if len(pos) != 2:
        raise SystemExit(__doc__)
    build(pos[0], pos[1], [os.path.dirname(os.path.abspath(pos[0]))] + incs, defs, mapf)


if __name__ == '__main__':
    main()
