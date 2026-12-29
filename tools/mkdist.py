#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""
mkdist.py [--base] OUT.img - the CP/M-68K boot disk for the QL (QDOS format):
  boot          SuperBASIC: RESPR + LBYTES + CALL
  cpm68k_bin    loader + CP/M-68K system
  qlfmt_68k     QLFMT.68K, prepares CP/M disks
  sercfg_68k    SERCFG.68K, serial port configuration; serterm_68k: terminal
  setup_68k     SETUP.68K (keyboard, colours, serial ports) and its setup_dat
  qdosdir_68k qdosread_68k qdoswrit_68k   directory of / copy from / to QDOS
                disks. These and SETUP are compiled from src/c by make
                with the C compiler of disks/ into build/bin/
  kermit_68k    KERMIT.68K, file transfer over the serial port (the same)
  (--base: without these, to compile them)
  + DRI utilities of the 1.3 distribution (dri/bin, from dri/68kv1_3.zip,
    which uses PKZIP "implode": unpack it with 7z or unzip if needed)
The DRI .REL files are relocatable command files; CP/M-68K runs them
directly when called *.68K.
"""
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
B = os.path.join(ROOT, 'build')
DRI_FILES = [('PIP.REL', 'pip_68k'), ('STAT.REL', 'stat_68k'),
             ('ED.REL', 'ed_68k'), ('DUMP.REL', 'dump_68k'),
             ('DDT.REL', 'ddt_68k'), ('DDT68000.68K', 'ddt68000_68k'),
             ('README.TXT', 'readme_txt')]


def main():
    base = sys.argv[1] == '--base'
    out = sys.argv[-1]
    args = ['%s=boot' % os.path.join(B, 'boot'),
            '%s=cpm68k_bin' % os.path.join(B, 'cpm68k_bin'),
            '%s=qlfmt_68k' % os.path.join(B, 'qlfmt.68k'),
            '%s=gsxdemo_68k' % os.path.join(B, 'gsxdemo.68k'),
            '%s=sercfg_68k' % os.path.join(B, 'sercfg.68k'),
            '%s=serterm_68k' % os.path.join(B, 'serterm.68k'),
            '%s=setup_dat' % os.path.join(B, 'setup.dat')]
    for n in () if base else ('setup', 'qdosdir', 'qdosread', 'qdoswrit',
                              'kermit'):
        args.append('%s=%s_68k' % (os.path.join(B, 'bin',
                                                n.upper() + '.68K'), n))
    for src, qn in DRI_FILES:
        args.append('%s=%s' % (os.path.join(ROOT, 'dri', 'bin', src), qn))
    subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'mkqldisk.py'),
                    out, 'CPM68K'] + args, check=True)


if __name__ == '__main__':
    main()
