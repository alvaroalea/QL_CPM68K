#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 Alvaro Alea
"""
build.py [--lang en|es] - builds GEM for CP/M-68K and its disks (build/gem)

  gem.img       the disk for B: (or any drive): GEM.68K starts it
  gemapps.img   more applications: RCS, FREECELL, HELLO

It needs the BIOS of this project (functions 42 and 43) and `make` first: the
font of the QL ROM comes from build/font.bin. Tools: vasmm68k_mot, and qcc
(c68) for the programs in C.
"""
import os
import shutil
import struct
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
TOP = os.path.dirname(ROOT)
OUT = os.path.join(TOP, 'build', 'gem')
SRC = os.path.join(ROOT, 'src')
RSC = os.path.join(ROOT, 'rsc')
sys.path.insert(0, HERE)
import common  # noqa: E402
import cpmprg  # noqa: E402

CPM = os.path.join(SRC, 'cpm')
FONTS = ('IBMHSS10.FNT', 'IBMHSS14.FNT', 'IBMHSS18.FNT', 'IBMHSS36.FNT')
# the disks
# drivers in src/mouse: file, source, definitions. MOUSE.SYS is a copy of the first
MICE = (('QIMI', 'qimi', ()), ('QIMSI', 'qimsi', ()),
        ('SER1MSYS', 'serial', ('PORT=0', 'MSYS=1')), ('SER2MSYS', 'serial', ('PORT=1', 'MSYS=1')),
        ('SER1MICR', 'serial', ('PORT=0', 'MSYS=0')), ('SER2MICR', 'serial', ('PORT=1', 'MSYS=0')))
DISK1 = ['GEM.68K', 'DDQL.SYS', 'MOUSE.SYS', 'GEM.SYS', 'GEM.RSC', 'DESKTOP.APP', 'DESKTOP.RSC',
         'DESKTOP.INF', 'DESKLO.ICN', 'DESKHI.ICN', 'TERM.APP', 'EXIT.68K',
         'QLFMT.68K', 'NOTEPAD.APP', 'FONDO.APP', 'WALLPAPR.DAT', 'DOODLE.APP', 'DOODLE.RSC',
         'MINES.APP', 'KLONDIKE.APP', 'ASSIGN.SYS'] + [m[0] + '.MOU' for m in MICE] + list(FONTS) + ['README.TXT']
DISK2 = ['RCS.APP', 'RCS.RSC', 'FREECELL.APP', 'HELLO.APP']

INF = """#E 7B 
#W 00 00 0E 01 47 0B 00 @
#W 00 00 0E 0D 47 0B 00 @
#W 00 00 12 03 40 10 00 @
#W 00 00 0E 01 47 17 00 @
#M 00 00 01 FF A DISK A@ @ 
#M 00 01 01 FF B DISK B@ @ 
#T 06 04 03 FF   TRASH@ @ 
#F FF 19   @ *.*@ 
#D FF 02   @ *.*@ 
#G 08 FF   *.APP@ @ 
#P 08 FF   *.68K@ @ 
#P 08 FF   *.REL@ @ 
#P 08 FF   *.SUB@ @ 
#G 16 27   HELLO.APP@ @ 
#G 0C 1D   DOODLE.APP@ *.DOO@ 
#G 15 26   RCS.APP@ *.RSC@ 
#G 0D FF   FONDO.APP@ @ 
#G 17 FF   MINES.APP@ @ 
#G 0B FF   KLONDIKE.APP@ @ 
#G 09 FF   FREECELL.APP@ @ 
#G 0F 28   NOTEPAD.APP@ *.TXT@ 
#G 12 23   DESKTOP.APP@ @ 
"""

README = """GEM for CP/M-68K on the Sinclair QL
===================================

  B:GEM            starts the Desktop
  B:GEM MINES.APP  starts only that application

It needs the BIOS of this version of CP/M-68K and a mouse. MOUSE.SYS is its
driver: at first the one of the QIMI. To change it, copy another one, once:

  PIP B:MOUSE.SYS=B:QIMSI.MOU

  QIMI.MOU       QIMI               QIMSI.MOU      QIMSI (PS/2)
  SER1MICR.MOU   Microsoft, SER1    SER2MICR.MOU   Microsoft, SER2
  SER1MSYS.MOU   Mouse Systems,     SER2MSYS.MOU   Mouse Systems,
                 SER1                              SER2

Options > CP/M Terminal opens a window with the prompt of CP/M. The
programs that write text through CP/M work in it; EXIT, or the closing box of
the window, go back to the Desktop. A double click on a .68K file runs it
in that window too. The ones that draw with GSX or write in the screen memory
have to be run without GEM.

CP/M has no folders and no dates of files: "New Folder" cannot be used, and all
the files show the same date.
"""


def out(n):
    return os.path.join(OUT, n)


def asm(src, name, incs=(), defs=()):
    cpmprg.build(os.path.join(SRC, src), out(name), [os.path.dirname(os.path.join(SRC, src)), CPM]
                 + list(incs), defs, out(os.path.splitext(name)[0].lower() + '.map'))


def py(script, *a):
    subprocess.run([sys.executable, os.path.join(HERE, script)] + list(a), check=True)


def write(name, data):
    with open(out(name), 'wb') as f:
        f.write(data)


def main():
    args = sys.argv[1:]
    lang = args[args.index('--lang') + 1] if '--lang' in args else 'en'
    os.makedirs(OUT, exist_ok=True)
    common.sysfont(open(os.path.join(TOP, 'build', 'font.bin'), 'rb').read(), out('sysfont.bin'))
    asm('cpm/ddql.s', 'DDQL.SYS', [os.path.join(SRC, 'vdi'), OUT])
    for name, src, defs in MICE:
        asm('mouse/%s.s' % src, name + '.MOU', defs=defs)
    shutil.copy(out(MICE[0][0] + '.MOU'), out('MOUSE.SYS'))
    asm('dri/gem.s', 'GEM.SYS')
    asm('cpm/loader.s', 'GEM.68K')
    asm('dri/desktop.s', 'DESKTOP.APP')
    asm('dri/rcs.s', 'RCS.APP')
    asm('apps/exit.s', 'EXIT.68K')
    py('mkfondo.py', lang, out('fondo_tree.inc'))
    asm('apps/fondo.s', 'FONDO.APP', [OUT])
    apps = os.path.join(SRC, 'apps')
    py('mkgem.py', '-o', out('TERM.APP'), os.path.join(apps, 'term.c'),
       os.path.join(apps, 'term_rt.s'), '--map', out('term.map'))
    for n in ('hello', 'doodle'):
        py('mkgem.py', '-o', out(n.upper() + '.APP'), os.path.join(apps, n + '.c'), '-I', apps)
    for g, n in (('qmines', 'MINES'), ('qsol', 'KLONDIKE'), ('qfree', 'FREECELL'),
                 ('notepad', 'NOTEPAD')):
        py('mkgame.py', g, out(n + '.APP'), lang)

    for n in ('GEM.RSC', 'DOODLE.RSC', 'RCS.RSC'):
        shutil.copy(os.path.join(RSC, n), out(n))
    shutil.copy(os.path.join(TOP, 'build', 'qlfmt.68k'), out('QLFMT.68K'))
    for n in FONTS:
        shutil.copy(os.path.join(RSC, 'fonts', n), out(n))
    py('mkdeskrsc.py', os.path.join(RSC, 'DESKTOP.RSC'), out('DESKTOP.RSC'))
    py('mkicons.py', out('DESKLO.ICN'))
    shutil.copy(out('DESKLO.ICN'), out('DESKHI.ICN'))
    # green bricks, as FONDO saves it
    write('WALLPAPR.DAT', struct.pack('>8H', 0xFCFF, 0xFCFF, 0xFCFF, 0, 0xFFCF, 0xFFCF, 0xFFCF, 0))
    text = '; fonts for vst_load_fonts\n' + ''.join(n + '\n' for n in FONTS)
    write('ASSIGN.SYS', text.replace('\n', '\r\n').encode())
    write('DESKTOP.INF', INF.replace('\n', '\r\n').encode())
    write('README.TXT', README.replace('\n', '\r\n').encode())
    for img, names in (('gem.img', DISK1), ('gemapps.img', DISK2)):
        subprocess.run([sys.executable, os.path.join(TOP, 'tools', 'cpmdisk.py'), 'new', out(img)]
                       + [out(n) for n in names], check=True)
        used = sum((os.path.getsize(out(n)) + 2047) // 2048 * 2 for n in names)
        print('%s: %d files, %dK used, %dK free' % (img, len(names), used, 710 - used))


main()
