#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
# Copyright (C) 2026 Alvaro Alea
"""
build.py - CAD.68K and its CP/M disk (B:), build/cad/cad.img

The program is C (c68) and 68000 (vasm), built with gem/tools/mkgem.py. The mouse
drivers are the ones of GEM (gem/src/mouse). Everything in samples/ goes to the disk.
"""
import math
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CAD = os.path.dirname(HERE)
TOP = os.path.dirname(os.path.dirname(CAD))
SRC = os.path.join(CAD, 'src')
GEM = os.path.join(TOP, 'gem')
OUT = os.path.join(TOP, 'build', 'cad')
sys.path.insert(0, os.path.join(GEM, 'tools'))
import cpmprg  # noqa: E402

# driver, source in gem/src/mouse, definitions (the same as in gem/tools/build.py)
MICE = (('QIMI', 'qimi', ()), ('QIMSI', 'qimsi', ()),
        ('SER1MSYS', 'serial', ('PORT=0', 'MSYS=1')), ('SER2MSYS', 'serial', ('PORT=1', 'MSYS=1')),
        ('SER1MICR', 'serial', ('PORT=0', 'MSYS=0')), ('SER2MICR', 'serial', ('PORT=1', 'MSYS=0')))
FONTS = (('SIMPLEX', 'rowmans.jhf'), ('COMPLEX', 'timesr.jhf'))
SOURCES = ('cmds', 'ui', 'view', 'db', 'geom', 'draw', 'edit', 'dxf', 'dwg', 'plot', 'util')

README = """CAD for CP/M-68K on the Sinclair QL
===================================

  CAD            the main menu
  CAD COLUMBIA   a drawing: NAME.DXF or, if there is not one, NAME.DWG

It reads ASCII DXF and the DWG files of Release 10 (AC1006); it saves DXF.
PLOT draws in HPGL, on a plotter (LST:) or in a .PLT file.

It is used like AutoCAD Release 10: commands with the keyboard, points with the
mouse (left button: pick, right button: ENTER) or as x,y  @dx,dy  @dist<angle.
HELP lists the commands. ^C or ESC cancel, F1 shows the text, and QUIT or END leave.

The mouse is the one of MOUSE.SYS, at first the QIMI. For another one, once:

  PIP B:MOUSE.SYS=B:QIMSI.MOU

  QIMI.MOU       QIMI               QIMSI.MOU      QIMSI (PS/2)
  SER1MICR.MOU   Microsoft, SER1    SER2MICR.MOU   Microsoft, SER2
  SER1MSYS.MOU   Mouse Systems,     SER2MSYS.MOU   Mouse Systems,
                 SER1                              SER2

Without a mouse the cursor keys move the cross (with SHIFT, faster) and ENTER picks.

Fonts: SIMPLEX.SHX (sans serif) and COMPLEX.SHX (serif); the STYLE command chooses.
They come from the Hershey Fonts, which were originally created by Dr. A. V. Hershey
while working at the U. S. National Bureau of Standards.
"""


def out(n):
    return os.path.join(OUT, n)


def run(*a):
    subprocess.run([sys.executable] + list(a), check=True)


def asm_source():
    """cadasm.s with its tables inside (vasm only looks in gem/src/cpm)"""
    sin = ''.join('        dc.w    %d\n' % round(16384 * math.sin(math.pi / 2 * i / 256)) for i in range(257))
    text = open(os.path.join(SRC, 'cadasm.s')).read()
    font = open(os.path.join(SRC, 'font5x8.inc')).read()
    for name, inc in (('sintab.inc', sin), ('font5x8.inc', font)):
        mark = 'include "%s"' % name
        if text.count(mark) != 1:
            raise SystemExit('cadasm.s: ' + mark)
        text = text.replace(mark, '\n' + inc)
    with open(out('cadasm.s'), 'w') as f:
        f.write(text)
    return out('cadasm.s')


def main():
    os.makedirs(OUT, exist_ok=True)
    files = [out('CAD.68K')]
    run(os.path.join(GEM, 'tools', 'mkgem.py'), '-o', out('CAD.68K'),
        *[os.path.join(SRC, s + '.c') for s in SOURCES],
        os.path.join(SRC, 'cadfp.s'), asm_source(), '-I', SRC, '--stack', '16000', '--map', out('cad.map'))
    for name, src, defs in MICE:
        cpmprg.build(os.path.join(GEM, 'src', 'mouse', src + '.s'), out(name + '.MOU'),
                     [os.path.join(GEM, 'src', 'mouse'), os.path.join(GEM, 'src', 'cpm')], defs)
    shutil.copy(out('QIMI.MOU'), out('MOUSE.SYS'))
    files += [out('MOUSE.SYS')] + [out(m[0] + '.MOU') for m in MICE]
    for name, src in FONTS:
        run(os.path.join(HERE, 'mkshx.py'), os.path.join(CAD, 'fonts', src), out(name + '.SHX'), name)
        files.append(out(name + '.SHX'))
    samples = os.path.join(CAD, 'samples')
    for n in sorted(os.listdir(samples)):
        data = open(os.path.join(samples, n), 'rb').read().replace(b'\r', b'').replace(b'\n', b'\r\n')
        with open(out(n), 'wb') as f:
            f.write(data)
        files.append(out(n))
    with open(out('README.TXT'), 'wb') as f:
        f.write(README.replace('\n', '\r\n').encode())
    files.append(out('README.TXT'))
    img = out('cad.img')
    if os.path.exists(img):
        os.remove(img)
    run(os.path.join(TOP, 'tools', 'cpmdisk.py'), 'new', img, *files)
    run(os.path.join(TOP, 'tools', 'cpmdisk.py'), 'ls', img)


if __name__ == '__main__':
    main()
