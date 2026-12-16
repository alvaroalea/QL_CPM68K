#!/usr/bin/env python3
"""
build.py - build CP/M-68K for the Sinclair QL (Trump Card + QICT OS card)

  1. link the DRI BDOS/CCP library (dri/CPMLIB + dri/CLIB) with drilink.py
  2. assemble the BIOS (src/bios.s) right after it, at the top of 1MB
  3. assemble the QDOS loader (src/loader.s) with the system image inside
  4. write build/cpm68k_bin (loader+image), build/boot (SuperBASIC) and
     build/cpm68k_boot.img (720K QL5A disk image with both + DRI tools)

Usage: build.py [--rom QLROM]   (the font is taken from a QL ROM image)
"""
import argparse
import reloc
import os
import re
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SRC = os.path.join(ROOT, 'src')
BUILD = os.path.join(ROOT, 'build')
DRI = os.path.join(ROOT, 'dri')
VASM = os.environ.get('VASM', 'vasmm68k_mot')
BASES = (0x41000, 0x53000, 0x65000)    # build addresses (for relocation; the low
                                       # word must not be 0: vasm would use
                                       # moveq+swap for some of them)
MIN_TPA = 16 * 1024     # the loader refuses to start with less
EXP_RAM = 0x40000       # expansion RAM: the system must run there (the
                        # internal RAM is too slow for the WD1770 loop)
BUFBASE = 0x28000       # BIOS buffers in the QL internal RAM


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        sys.stderr.write(r.stdout + r.stderr)
        raise SystemExit('failed: ' + ' '.join(cmd))
    return r.stdout + r.stderr


def drilink(base, init, out, mapf):
    run([sys.executable, os.path.join(HERE, 'drilink.py'), '-b', hex(base),
         '-D', '_init=%#x' % init, '-u', 'cpm', '-o', out, '-m', mapf,
         os.path.join(DRI, 'CPMLIB'), os.path.join(DRI, 'CLIB')])
    syms = {}
    for l in open(mapf):
        p = l.split()
        if len(p) == 2 and not l.startswith('#'):
            syms[p[0]] = int(p[1], 16)
    return syms


def vasm(src, out, defs, listing=None, incs=()):
    cmd = [VASM, '-quiet', '-m68000', '-Fbin', '-o', out]
    for i in list(incs) + [SRC, BUILD]:
        cmd += ['-I', i]
    for k, v in defs.items():
        cmd += ['-D%s=%s' % (k, v)]
    if listing:
        cmd += ['-L', listing, '-Lnf']
    cmd.append(src)
    run(cmd)
    syms = {}
    if listing:
        for l in open(listing, errors='replace'):
            m = re.match(r'^(\w+)\s+[A-Z]:([0-9A-F]+)$', l.strip())
            if m:
                syms[m.group(1)] = int(m.group(2), 16)
            m = re.match(r'^([0-9A-F]{8}) [A-Z]+ (\w+)$', l.strip())
            if m:
                syms[m.group(2)] = int(m.group(1), 16)
    return syms


def build_cpm(base, cpm_size):
    """CP/M (BDOS+CCP, then the BIOS) linked for base -> image, syms, bios"""
    s = drilink(base, base + cpm_size, os.path.join(BUILD, 'cpm.bin'),
                os.path.join(BUILD, 'cpm.map'))
    write_inc(os.path.join(BUILD, 'cpmsyms.inc'),
              {'CPM_BASE': base, 'BIOS_BASE': base + cpm_size,
               '_ccp': s['_ccp'], '_ro_dsk': s['_ro_dsk'], 'BUFBASE': BUFBASE})
    b = vasm(os.path.join(SRC, 'bios.s'), os.path.join(BUILD, 'bios.bin'), {},
             os.path.join(BUILD, 'bios.lst'))
    cpm = open(os.path.join(BUILD, 'cpm.bin'), 'rb').read()
    bios = open(os.path.join(BUILD, 'bios.bin'), 'rb').read()
    image = cpm + bytes(cpm_size - len(cpm)) + bios
    image += bytes(-len(image) & 3)
    return image, s, b


def font_from_rom(rom):
    """QL ROM font: header $1F,$60 then 97 chars x 9 bytes ('A' known)."""
    d = open(rom, 'rb').read()
    A = bytes([0x38, 0x44, 0x44, 0x7C, 0x44, 0x44, 0x44, 0x00, 0x00])
    for i in range(len(d) - 900):
        if d[i] == 0x1F and d[i + 1] == 0x60:
            f = d[i + 2:i + 2 + 97 * 9]
            if f[(0x41 - 0x1F) * 9:(0x42 - 0x1F) * 9] == A:
                return f
    raise SystemExit('font not found in ' + rom)


def write_inc(path, syms):
    with open(path, 'w') as f:
        for k, v in syms.items():
            f.write('%-16s equ     $%X\n' % (k, v))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--rom', default=os.path.expanduser(
        '~/kicad/QL_Ordago/ref/Minerva_1.98a1.bin'))
    a = ap.parse_args()
    os.makedirs(BUILD, exist_ok=True)
    open(os.path.join(BUILD, 'font.bin'), 'wb').write(font_from_rom(a.rom))

    # the system is built at three addresses: the differences give the
    # relocation table, and the loader moves it to the top of the RAM found
    s0 = drilink(0, 0, os.path.join(BUILD, 'cpm0.bin'),
                 os.path.join(BUILD, 'cpm0.map'))
    cpm_size = (s0['_end'] + 0xFF) & ~0xFF
    builds = []
    for base in BASES:
        image, s, b = build_cpm(base, cpm_size)
        builds.append((base, image))
        if base == BASES[0]:
            first = image, s, b
    offs = reloc.find(builds)
    image, s, b = first
    base = BASES[0]
    open(os.path.join(BUILD, 'cpm68k.sys'), 'wb').write(image)
    open(os.path.join(BUILD, 'reloc.bin'), 'wb').write(reloc.table(offs))
    span = b['SYS_END'] - base
    print('system: %d bytes + variables = %d bytes, %d relocations'
          % (len(image), span, len(offs)))
    print('BUF   %06X-%06X' % (BUFBASE, b['BUF_END']))
    need = max(EXP_RAM + span + 0x400, b['TPA_LOW'] + MIN_TPA + span + 0x400)
    print('needs RAM up to at least %06X (%dK)' % (need, need >> 10))

    # loader with the image inside
    defs = {'IMG_BASE': base, 'IMG_LEN': len(image),
            'CLR_END': b['SYS_END'], 'IMG_ENTRY': s['cpm'],
            'TPA_LOW': b['TPA_LOW'], 'MIN_TPA': MIN_TPA}
    write_inc(os.path.join(BUILD, 'image.inc'), defs)
    vasm(os.path.join(SRC, 'loader.s'), os.path.join(BUILD, 'cpm68k_bin'),
         {}, os.path.join(BUILD, 'loader.lst'))
    ldr = os.path.getsize(os.path.join(BUILD, 'cpm68k_bin'))
    print('loader cpm68k_bin: %d bytes' % ldr)
    vasm(os.path.join(SRC, 'qlfmt.s'), os.path.join(BUILD, 'qlfmt.68k'), {})
    vasm(os.path.join(SRC, 'gsxdemo.s'), os.path.join(BUILD, 'gsxdemo.68k'), {})
    vasm(os.path.join(SRC, 'sercfg.s'), os.path.join(BUILD, 'sercfg.68k'), {})
    vasm(os.path.join(SRC, 'serterm.s'), os.path.join(BUILD, 'serterm.68k'), {})
    with open(os.path.join(BUILD, 'boot'), 'w', newline='\n') as f:
        f.write('100 REMark CP/M-68K for QL + Trump Card + QICT OS card\n')
        f.write('110 a=RESPR(%d)\n' % ((ldr + 1023) & ~1023))
        f.write('120 LBYTES flp1_cpm68k_bin,a\n')
        f.write('130 CALL a\n')
        f.write('140 PRINT "CP/M-68K: QICT OS card not found"\n')
    subprocess.run([sys.executable, os.path.join(HERE, 'mkdist.py'),
                    os.path.join(BUILD, 'cpm68k_boot.img')], check=True)


if __name__ == '__main__':
    main()
