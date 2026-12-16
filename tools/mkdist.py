#!/usr/bin/env python3
"""
mkdist.py OUT.img - the CP/M-68K boot disk for the QL (QDOS format):
  boot          SuperBASIC: RESPR + LBYTES + CALL
  cpm68k_bin    loader + CP/M-68K system
  qlfmt_68k     QLFMT.68K, prepares CP/M disks
  sercfg_68k    SERCFG.68K, serial port configuration; serterm_68k: terminal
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
    out = sys.argv[1]
    args = ['%s=boot' % os.path.join(B, 'boot'),
            '%s=cpm68k_bin' % os.path.join(B, 'cpm68k_bin'),
            '%s=qlfmt_68k' % os.path.join(B, 'qlfmt.68k'),
            '%s=gsxdemo_68k' % os.path.join(B, 'gsxdemo.68k'),
            '%s=sercfg_68k' % os.path.join(B, 'sercfg.68k'),
            '%s=serterm_68k' % os.path.join(B, 'serterm.68k')]
    for src, qn in DRI_FILES:
        args.append('%s=%s' % (os.path.join(ROOT, 'dri', 'bin', src), qn))
    subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'mkqldisk.py'),
                    out, 'CPM68K'] + args, check=True)


if __name__ == '__main__':
    main()
