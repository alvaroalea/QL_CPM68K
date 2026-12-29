#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""
mksoft.py [DISK...] - more utility disks for CP/M-68K, with software that is
not part of this repository: it is downloaded from the sites that keep it into
build/soft/cache, checked against the SHA-256 it had when this script was
written, and made into 720K images in build/disks/ (make soft).

  10-editors-basic     MicroEMACS 3.6, EhBASIC, ERAQ, COMP
  11-pascal-mt         Pascal/MT+ (Digital Research)
  12-svs-fortran       SVS FORTRAN-77
  13-svs-pascal        SVS Pascal
  14-svs-work          linker, examples and work disk of both SVS compilers
  15-cpm80-basic-games MBASIC and the Creative Computing games, under COM
  16-cpm80-infocom     Zork I, II, III and Enchanter, under COM
  17-cpm80-office      WordStar 3.0 and dBASE II, under COM
  18-cpm80-languages   ALGOL-M, C/80 and muLISP, under COM
  19-cpm80-games       Adventure, Hunt, Star Trek, Pac-Man, Othello..., COM

COM is an 8080 emulator (not Z80) that runs CP/M-80 programs; every one has a
small program with its name that starts it (src/run80.s): ZORK1 = COM ZORK1.
mksoft.py --te (make te) compiles the editor TE, which is free software and is
in this repository, into disks/05-te-editor.

Each disk has README.TXT and SOURCES.TXT (where each file comes from, its
license and what was changed).

Most of these programs are NOT free software: see LICENCES in disks/README.md.
The images are for your own use; do not publish them.

The list of sources, the settings of WordStar for the H19 and the fixes to
MicroEMACS come from cpm68kmac (see LICENSE.cpm68kmac).
"""
import hashlib
import io
import os
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(ROOT, 'build', 'soft', 'cache')
WORK = os.path.join(ROOT, 'build', 'soft')
OUT = os.path.join(ROOT, 'build', 'disks')
D1 = os.path.join(ROOT, 'disks', '01-c-compiler-1')
D2 = os.path.join(ROOT, 'disks', '02-c-compiler-2')
ROM = os.environ.get('QLROM', os.path.expanduser(
    '~/kicad/QL_Ordago/ref/Minerva_1.98a1.bin'))
CPMDISK = [sys.executable, os.path.join(ROOT, 'tools', 'cpmdisk.py')]

Z80 = 'http://www.cpm.z80.de/download/'
RETRO = 'http://www.retroarchive.org/cpm/'
GH = 'https://raw.githubusercontent.com/'
ATARI = GH + ('teiram/atari-st-cpm/'
              'ec4c0e27d1c3c17e89e8b52daaa9e429efff7428/ports/')
M68 = GH + 'davidly/m68/f1c2d7e11f299098a437a11783c3cdef443b73ba/'

# name in the cache: URL, SHA-256, what it is, license
SOURCES = {
    'eraq68.zip': (Z80 + 'eraq68.zip',
        'e569aa258002037d3892b12ccca22505636e17caac17be0bc141a376b99abdf8',
        'ERAQ, erase with query', 'no license stated'),
    'comp68k.zip': (Z80 + 'comp68k.zip',
        '21de784a69a3712d8a1d4b69e23f7f10a8f79537248abdcfd5d8c3391d2f4a36',
        'COMP, file compare', 'no license stated'),
    'mtplus68.zip': (Z80 + 'mtplus68.zip',
        '887494730a561e2ed163fbab591f790e1e540838528a69265dadd141839bb7e6',
        'Pascal/MT+ 3.3, Digital Research',
        'proprietary, kept by The Unofficial CP/M Web Site'),
    'svsftn.zip': (Z80 + 'fortran77/SVS-FORTRAN-77-PATCHED-TO-WORK.zip',
        'be6ba3390e808ee5d410b37abdff320a4e225d00cadcb619a22eb4f91df73f14',
        'SVS FORTRAN-77, Silicon Valley Software, patched to work',
        'proprietary, no permission known'),
    'svspas.zip': (Z80 + 'pascal/SVSPAS21-PATCHED-TO-WORK.zip',
        '96a8e06a7e80e591fcb85beb22cf72d73b7b922137c5bc5cdd7c44f3529328ba',
        'SVS Pascal 2.1, Silicon Valley Software, patched to work',
        'proprietary, no permission known'),
    'em.rel': (ATARI + 'uemacs/em.rel',
        '81a2272e3a6b843e851af0db44df385fc4c0b57f03fa5f6c7422486667468353',
        'MicroEMACS 3.6, from the Atari ST port of CP/M-68K', 'Apache-2.0'),
    'emacs.hlp': (ATARI + 'uemacs/emacs.hlp',
        '01f64ea97f70f6a60c387b9e2c26ca6dadc67783055f8eaa7e37fecd5994d1aa',
        'help of MicroEMACS 3.6', 'Apache-2.0'),
    'ehbasic.s': (ATARI + 'ehbasic/ehbasic.s',
        'fb184374fc0d6004dcab304dd244c268e6fca476449917ccce3a3f0a5b283664',
        'EhBASIC 3.52, Lee Davison, from the Atari ST port of CP/M-68K',
        'free for personal use only, no commercial use'),
    'COM.68K': (M68 + 'com/COM.68K',
        '96a07111503b558de8d5c2b26e6c071138cd059344b7b77b123949041cdbfcac',
        'COM, the CP/M-80 emulator (8080), from github.com/davidly/m68',
        'no license stated'),
    'MBASIC.COM': (M68 + 'com/MBASIC.COM',
        'faba5453f953d0493ba80d75c23093f76e70de40b60bb85fbee25e34fa973ccd',
        'Microsoft BASIC-80 for CP/M-80', 'proprietary, no permission known'),
    'zork123_80.zip': (RETRO + 'games/zork123_80.zip',
        '88525a3db436a29b41738eb6a724b6a09cbe69c61858dc126b8e7ad236e895b3',
        'Zork I, II and III, Infocom', 'proprietary, no permission known'),
    'manygame.zip': (RETRO + 'games/manygame.zip',
        '0e7f893ea5c4aa194f091b5d844229b56beb16fd1ca73b2c983ac5e3ba7516fd',
        'a collection of CP/M games (with Enchanter, Infocom)',
        'mixed; Enchanter is proprietary'),
    'ccgames.zip': (RETRO + 'games/ccgames.zip',
        '864a981d170d52d5247333d3530ffc0cbf8f7a20ba0d6eb576d47a649a7c624d',
        'BASIC Computer Games, Creative Computing, David H. Ahl',
        'no license stated'),
    'WS30.ZIP': (RETRO + 'text/WS30.ZIP',
        '2d9cf91f1de90d3805038b134d48e8c714f062ed84924f04184d95a76f59ea6e',
        'WordStar 3.0, MicroPro', 'proprietary, no permission known'),
    'dbaseii.zip': (RETRO + 'dbase/dbaseii.zip',
        'ef9354f843ec08bab69da2ae5cc8488afef7c3085138cf6fbc0a6ed04afc4b61',
        'dBASE II 2.43, Ashton-Tate', 'proprietary, no permission known'),
    'ALGOL-M.ZIP': (RETRO + 'lang/ALGOL-M.ZIP',
        '262be9da41188223a842344bfd51865be206922857ee0162d8fcc2d028b42df3',
        'ALGOL-M, Naval Postgraduate School', 'no license stated'),
    'c80v31.zip': (RETRO + 'lang/c80v31.zip',
        '4b92d3e0da55a33c7bb13ad6da15e93d8e2bd7883140d6ba78b5a4b0adc31df3',
        'C/80 3.1, The Software Toolworks',
        'proprietary, no permission known'),
    'lisp80.zip': (RETRO + 'lang/lisp80.zip',
        '9d5db9644d6869836a3d91511f11b5eb8f97221f495adbca43969df51ecd3fc2',
        'muLISP-80, The Soft Warehouse', 'proprietary, no permission known'),
}

# WordStar 3.0 as INSTALL leaves WSU.COM for a Heath H19 (terminal, printer
# "teletype-like with backspace", no protocol, LST:): offset, old, new.
# From cpm68kmac.
WS_H19 = [
    (0x0090, '49424d2033313031205465726d696e616c2020202020202020202020',
             '4865617468206f72205a656e69746820483839205465726d696e616c'),
    (0x00b4, '492f4f204d6173746572202f204f2e452e4d2e205072696e74657220',
             '4261636b73706163696e67205454592d6c696b65207072696e746572'),
    (0x00d8, '224554582f41434b22202070726f746f636f6c20202020202020',
             '4e6f20636f6d6d756e69636174696f6e732070726f746f636f6c'),
    (0x016d, '000000', '021b4b'),
    (0x0174, '000000', '021b4d'),
    (0x017b, '000000', '021b4c'),
    (0x0184, '000000', '021b70'),
    (0x018b, '000000', '021b71'),
    (0x01ae, '10', '0a'),
    (0x01cf, '03091940', '02041020'),
    (0x02e9, '55', '20'),
    (0x0590, '0102', '0003'),
    (0x0629, '0500e601ee01', 'e500e640ee40'),
    (0x0634, '0400c9db0500e602ee0237c0db04', 'e000c9dbe500e601ee0137c0dbe0'),
    (0x0686, '01', '00'),
]


def sha256(d):
    return hashlib.sha256(d).hexdigest()


def fetch(name):
    url, want = SOURCES[name][:2]
    path = os.path.join(CACHE, name)
    if not os.path.exists(path) or sha256(open(path, 'rb').read()) != want:
        print('download', url)
        req = urllib.request.Request(url, headers={'User-Agent': 'mksoft'})
        data = urllib.request.urlopen(req, timeout=120).read()
        if sha256(data) != want:
            raise SystemExit('%s: it is not the file this script knows '
                             '(SHA-256 %s): not used' % (url, sha256(data)))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, 'wb').write(data)
    return open(path, 'rb').read()


def text(s):
    return s.replace('\n', '\r\n').encode('latin-1') + b'\x1a'


def patch(data, changes, what):
    data = bytearray(data)
    for off, old, new in changes:
        old, new = bytes.fromhex(old), bytes.fromhex(new)
        if data[off:off + len(old)] != old:
            raise SystemExit('cannot patch %s at %04X' % (what, off))
        data[off:off + len(new)] = new
    return bytes(data)


class Disk:
    """the files of a disk, and where they come from"""
    def __init__(self):
        self.files = {}
        self.src = {}

    def add(self, name, data, origin, note=''):
        name = name.upper()
        if name in self.files:
            raise SystemExit('twice: ' + name)
        self.files[name] = data
        self.src.setdefault(origin, []).append(
            name + (' (%s)' % note if note else ''))

    def add80(self, name, data, origin, note=''):
        """a CP/M-80 program, with its launcher"""
        if 'COM.68K' not in self.files:
            self.add('COM.68K', fetch('COM.68K'), 'COM.68K')
        self.add(name, data, origin, note)
        base = name.upper().split('.')[0]
        run = open(os.path.join(ROOT, 'build', 'run80.68k'), 'rb').read()
        at = run.index(b'@NAME80@')
        self.add(base + '.68K', run[:at] + base.encode().ljust(8, b'\0') +
                 run[at + 8:], 'own')

    def zip(self, zipname, prefix='', only=None, skip=(), com=True):
        """the files of a zip"""
        for n, d in unzip(zipname, prefix):
            if (only is not None and n not in only) or n in skip:
                continue
            if n.endswith('.COM') and com:
                self.add80(n, d, zipname)
            elif n.endswith('.REL') and d[:1] == b'\x60':
                self.add(n[:-4] + '.68K', d, zipname, 'was ' + n)
            else:
                self.add(n, d, zipname)

    def dri(self, *names):
        for n in names:
            for d in (D1, D2):
                p = os.path.join(d, n)
                if os.path.exists(p):
                    self.add(n, open(p, 'rb').read(), 'dri')
                    break
            else:
                raise SystemExit('no ' + n)

    def write(self, name, readme):
        if max(map(len, readme.split('\n'))) > 74:
            raise SystemExit(name + ': README lines too long for TE')
        self.add('README.TXT', text(readme), 'own')
        s = 'WHERE THESE FILES COME FROM\n'
        for o, files in self.src.items():
            if o == 'own':
                s += '\nWritten for CP/M-68K for the QL (RUN80: from cpm68kmac, MIT)\n'
            elif o == 'dri':
                s += ('\nCP/M-68K 1.3, Digital Research (license of DRDOS, '
                      'Inc., 2022)\n')
            else:
                url, sha, what, lic = SOURCES[o]
                s += '\n%s\n  license: %s\n  %s\n  SHA-256 %s\n' % (
                    what, lic, url, sha)
            line = '  files:'
            for f in files:
                if len(line) + len(f) > 74:
                    s += line + '\n'
                    line = '   '
                line += ' ' + f
            s += line + '\n'
        self.files['SOURCES.TXT'] = text(s)
        tmp = tempfile.mkdtemp(prefix='soft')
        paths = []
        for f, d in self.files.items():
            paths.append(os.path.join(tmp, f))
            open(paths[-1], 'wb').write(d)
        os.makedirs(OUT, exist_ok=True)
        img = os.path.join(OUT, name + '.img')
        if os.path.exists(img):
            os.remove(img)
        subprocess.run(CPMDISK + ['new', img] + paths, check=True,
                       stdout=subprocess.DEVNULL)
        print('%s: %d files, %dK' % (img, len(paths),
              sum((len(d) + 2047) // 2048 * 2 for d in self.files.values())))


def unzip(zipname, prefix=''):
    """(NAME, data) of the files in a zip whose names are good for CP/M"""
    z = zipfile.ZipFile(io.BytesIO(fetch(zipname)))
    out = []
    for i in z.infolist():
        if i.is_dir() or not i.filename.startswith(prefix):
            continue
        name = os.path.basename(i.filename).upper()
        base, _, ext = name.partition('.')
        if not base or len(base) > 8 or len(ext) > 3 or name[0] == '-':
            continue
        if i.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
            data = z.read(i)
        else:                           # methods of PKZIP 1: unzip knows them
            data = subprocess.run(
                ['unzip', '-p', os.path.join(CACHE, zipname), i.filename],
                check=True, capture_output=True).stdout
        out.append((name, data))
    return out


def unsqueeze(data):
    """a file squeezed with SQ (.?Q?): its name and contents"""
    if data[:2] != b'\x76\xff':
        raise SystemExit('not a squeezed file')
    end = data.index(b'\0', 4)
    name = data[4:end].decode('ascii').upper()
    at = end + 1
    count = int.from_bytes(data[at:at + 2], 'little')
    at += 2
    nodes = [[int.from_bytes(data[at + 4 * i + j:at + 4 * i + j + 2],
                             'little', signed=True) for j in (0, 2)]
             for i in range(count)]
    at += 4 * count
    out, node, bit, rep = bytearray(), 0, 0, False
    while True:
        node = nodes[node][data[at + bit // 8] >> (bit % 8) & 1]
        bit += 1
        if node >= 0:
            continue
        c, node = -node - 1, 0
        if c == 256:
            return name, bytes(out)
        if rep:                         # c, 90, n = n times c; 90, 0 = 90
            rep = False
            if c == 0:
                out.append(0x90)
            else:
                out.extend(out[-1:] * (c - 1))
        elif c == 0x90:
            rep = True
        else:
            out.append(c)


# ---- programs that have to be compiled ----------------------------------

def emulate(files, lines, get):
    """run CP/M command lines (command, milliseconds) in the emulator with
    files on C: and the compiler disk on B:"""
    tmp = tempfile.mkdtemp(prefix='soft')
    img = os.path.join(tmp, 'w.img')
    subprocess.run(CPMDISK + ['new', img] + files, check=True,
                   stdout=subprocess.DEVNULL)
    s = ['disk 0 ' + os.path.join(ROOT, 'build', 'cpm68k_boot.img'),
         'disk 1 ' + os.path.join(OUT, '01-c-compiler-1.img'),
         'disk 2 ' + img, 'start 0xF0000', 'wait A> 5000', 'type C:\\n',
         'run 3000']
    for l, ms in lines:
        s += ['type %s\\n' % l, 'run %d' % ms]
    s += ['screen', 'save 2 ' + img]
    script = os.path.join(tmp, 'script')
    open(script, 'w').write('\n'.join(s) + '\n')
    r = subprocess.run([os.path.join(ROOT, 'emu', 'qlemu'), ROM,
                        os.path.join(ROOT, 'build', 'cpm68k_bin'), script],
                       capture_output=True, text=True)
    out = os.path.join(tmp, 'out')
    if subprocess.run(CPMDISK + ['get', img, get, out],
                      capture_output=True).returncode:
        raise SystemExit(r.stdout + '\nmksoft: no ' + get)
    return open(out, 'rb').read()


def cached(name, parts, make):
    """make(), unless build/soft/name is already made from the same parts"""
    key = sha256(b''.join(parts))
    path = os.path.join(WORK, name)
    if not (os.path.exists(path) and os.path.exists(path + '.key') and
            open(path + '.key').read() == key):
        print('compile', name)
        data = make()
        open(path, 'wb').write(data)
        open(path + '.key', 'w').write(key)
    return open(path, 'rb').read()


def dfile(n):
    p = os.path.join(D2, n)
    return p if os.path.exists(p) else os.path.join(D1, n)


def te():
    """TE, for disks/05-te-editor (make te), from third_party/te and src/te"""
    d = os.path.join(WORK, 'te')
    subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'te.py'),
                    os.path.join(ROOT, 'third_party', 'te'),
                    os.path.join(ROOT, 'src', 'te'), d], check=True)
    src = os.path.join(d, 'TE.C')
    hdr = [os.path.join(D2, h) for h in os.listdir(D2) if h.endswith('.H')]
    prog = cached('TE.68K', [open(src, 'rb').read()], lambda: emulate(
        [src, dfile('S.O'), dfile('CLIB')] + hdr,
        [('B:CP68 -I C: TE.C TE.I', 300000),
         ('B:C068 TE.I TE.1 TE.2 TE.3 -F', 900000), ('ERA TE.I', 3000),
         ('B:C168 TE.1 TE.2 TE.S', 900000), ('ERA TE.1', 3000),
         ('ERA TE.2', 3000), ('B:AS68 -L -U -S B: TE.S', 900000),
         ('ERA TE.S', 3000),
         ('B:LO68 -R -U_NOFLOAT -O TE.68K S.O TE.O CLIB', 200000)],
        'TE.68K'))
    out = os.path.join(ROOT, 'disks', '05-te-editor')
    open(os.path.join(out, 'TE.68K'), 'wb').write(prog)
    open(os.path.join(out, 'TE.C'), 'wb').write(open(src, 'rb').read())
    lic = open(os.path.join(ROOT, 'third_party', 'te', 'copying.txt'), 'rb').read()
    lic = lic.replace(b'\r', b'').rstrip(b'\x1a').replace(b'\n', b'\r\n')
    open(os.path.join(out, 'COPYING.TXT'), 'wb').write(lic + b'\x1a')
    print(out, 'done')


def ehbasic():
    fetch('ehbasic.s')
    src = os.path.join(WORK, 'EHBASIC.S')
    subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'ehbasic.py'),
                    os.path.join(CACHE, 'ehbasic.s'), src], check=True)
    return cached('EHBASIC.68K', [open(src, 'rb').read()], lambda: emulate(
        [src], [('B:AS68 -U -S B: EHBASIC.S', 1500000),
                ('B:LO68 -R -O EHBASIC.68K EHBASIC.O', 100000)],
        'EHBASIC.68K'))


def microemacs():
    """its bios() helper takes the high word of the long parameter, so every
    character was a NUL: MOVE.L in place of MOVE.W"""
    return patch(fetch('em.rel'), [(28 + 0x81EC, '302f0004322f0006',
                                    '302f0004222f0006')], 'MicroEMACS')


# ---- the disks -----------------------------------------------------------

def editors():
    d = Disk()
    d.add('EM.68K', microemacs(), 'em.rel', 'patched: sends characters whole')
    d.add('EMACS.HLP', fetch('emacs.hlp'), 'emacs.hlp')
    d.add('EHBASIC.68K', ehbasic(), 'ehbasic.s', 'changed by tools/ehbasic.py')
    d.zip('eraq68.zip')
    d.zip('comp68k.zip')
    return d, '''EDITORS, EHBASIC AND TOOLS

EM FILE.TXT     MicroEMACS 3.6 (EMACS.HLP): ^X^S saves, ^X^C leaves
EHBASIC         Enhanced BASIC 3.52, upper case. ^C stops, ^Z leaves,
                SAVE and LOAD ask for the name. Only for personal use.
ERAQ68 *.BAK    erase asking for each file (ERAQ68.DOC)
COMP68 A B      compare two files (COMP68.DOC)
'''


def pascal_mt():
    d = Disk()
    d.zip('mtplus68.zip')
    d.dri('LINK68.68K')
    d.add('MT.SUB', text('mt68 $1\nlink68 $1,paslib.l68\nera $1.o\n'), 'own')
    return d, '''PASCAL/MT+ 3.3, DIGITAL RESEARCH

SUBMIT MT TEST1 compiles TEST1.PAS into TEST1.68K; TEST1 runs it. By hand:

  MT68 TEST1
  LINK68 TEST1,PASLIB.L68

A program with real numbers is linked with FPREALS.L68 too. READ.ME has
the notes of the version.
'''


SVS_FILES = ('EXAMPLE.FOR', 'EXAMPLE.PAS', 'FTNCTERR.SRC', 'FTNRTERR.SRC',
             'PASCTERR.SRC', 'F.SUB', 'P.SUB')


def svs(zipname, what):
    d = Disk()
    d.zip(zipname, skip=SVS_FILES)
    return d, '''SVS %s FOR CP/M-68K: the compiler

This disk goes in A: (after starting CP/M) and 14-svs-work in B:, with the
linker, the examples and the README that tells how to compile.
''' % what


def svs_work():
    d = Disk()
    d.zip('svsftn.zip', only=('EXAMPLE.FOR', 'FTNCTERR.SRC', 'FTNRTERR.SRC'))
    for n, data in unzip('svspas.zip'):
        if n == 'EXAMPLE.PAS':
            d.add('EXAMPLEP.PAS', data, 'svspas.zip', 'was EXAMPLE.PAS')
        elif n == 'PASCTERR.SRC':
            d.add(n, data, 'svspas.zip')
    d.dri('LO68.68K', 'S.O', 'CLIB')
    for sub, comp, ext in (('F', 'fortran', 'for'), ('P', 'pascal', 'pas')):
        d.add(sub + '.SUB', text(
            'a:%s $1.%s\na:code $1.i\n'
            'a:ulinker -l $1.o $1.obj a:ftnlib.obj a:paslib.obj\nera $1.obj\n'
            'lo68 -r -o $1.68k s.o $1.o clib\nera $1.o\n' % (comp, ext)), 'own')
    return d, '''SVS FORTRAN-77 AND SVS PASCAL: linker, examples and work disk

Start CP/M, put 12-svs-fortran or 13-svs-pascal in A: and this disk in B:

  B:
  SUBMIT F EXAMPLE      compiles EXAMPLE.FOR (with 12-svs-fortran)
  SUBMIT P EXAMPLEP     compiles EXAMPLEP.PAS (with 13-svs-pascal)

and EXAMPLE or EXAMPLEP runs it. The steps: the compiler, CODE (code
generator), ULINKER (SVS libraries), LO68 (makes the program; it says that
__optoff is not defined: ignore it). The manual is in www.cpm.z80.de.
'''


def wrap(names):
    s = ''
    for i, n in enumerate(names):
        s += n.ljust(10) + ('\n' if i % 7 == 6 else '')
    return s + '\n'


def basic_games():
    d = Disk()
    d.add80('MBASIC.COM', fetch('MBASIC.COM'), 'MBASIC.COM')
    names = []
    for n, data in unzip('ccgames.zip', 'DISK1/') + unzip('ccgames.zip', 'DISK2/'):
        if n != 'MENU.BAS' and n not in d.files and n.endswith('.BAS'):
            d.add(n, data, 'ccgames.zip')
            names.append(n[:-4])
    return d, '''MBASIC AND THE GAMES OF CREATIVE COMPUTING

MBASIC          Microsoft BASIC-80, under COM; SYSTEM leaves it
MBASIC NAME     runs NAME.BAS:

''' + wrap(names)


def infocom():
    d = Disk()
    d.zip('zork123_80.zip', only=['ZORK%d.%s' % (i, e) for i in (1, 2, 3)
                                  for e in ('COM', 'DAT')])
    many = dict(unzip('manygame.zip', 'ZORK/'))
    d.add80('ENCHANTE.COM', many['EZENITH.COM'][:256] +
            many['ENCHANTE.COM'][256:], 'manygame.zip',
            'set for the Heath H19 with the start of EZENITH.COM')
    d.add('ENCHANTE.DAT', many['ENCHANTE.DAT'], 'manygame.zip')
    return d, '''INFOCOM ADVENTURES, CP/M-80 versions under COM

ZORK1  ZORK2  ZORK3  ENCHANTE

SAVE and RESTORE keep the game on the disk, QUIT leaves.
'''


def office():
    d = Disk()
    ws = dict(unzip('WS30.ZIP'))
    ws.pop('WS.COM')                    # without a terminal
    d.add80('WS.COM', patch(ws['WSU.COM'], WS_H19, 'WordStar'), 'WS30.ZIP',
            'WSU.COM installed for a Heath H19')
    for n, data in ws.items():
        (d.add80 if n == 'INSTALL.COM' else d.add)(n, data, 'WS30.ZIP')
    for n, data in unzip('dbaseii.zip'):
        if n == 'DBASE.COM':
            d.add80(n, data, 'dbaseii.zip')
        elif not n.endswith(('.ZIP', '.ZPR')) and n[:3] != 'ZIP':
            d.add(n, data, 'dbaseii.zip')
    return d, '''WORDSTAR 3.0 AND DBASE II, under COM

WS              WordStar, installed for a Heath H19 (24 lines). D opens a
                document, N a text; ^K X saves and leaves.
INSTALL         changes the settings of WordStar (WSU.COM to WS.COM)
DBASE           dBASE II 2.43: CREATE, USE, APPEND, LIST, QUIT
'''


def languages80():
    d = Disk()
    d.zip('ALGOL-M.ZIP', skip=(
        'PIP.COM', 'LIST.COM', 'STAT.COM', 'SUBMIT.COM', 'ZDT.COM', 'WSU.COM',
        'SEND8.COM', 'ADM3.MOD'))
    d.zip('c80v31.zip', skip=['PIP.COM'] + list(d.files))
    d.zip('lisp80.zip', skip=list(d.files))
    return d, '''LANGUAGES FOR CP/M-80, under COM

ALGOL-M   ALGOLM HANOI compiles HANOI.ALG, RUNALG HANOI runs it
          (ALGINTRO.TXT, ALGSTART.TXT)
C/80      C -VB: HELLO compiles HELLO.C (-VB: is the drive of
          CLIBRARY.ASM, A: if not given), AS HELLO assembles it,
          COM HELLO runs it (INFO.TXT)
muLISP    MULISP; (RDS NAME LIB) loads NAME.LIB (NOTE)
LISP/80   LISP_80, another LISP
'''


def games80():
    d = Disk()
    for n, data in unzip('manygame.zip', 'ADVENT~2/'):
        if n in ('USQ.COM', 'MAKEADV.BAS', 'ADVEN80.MAC', 'ADVEN80.DOC',
                 'SAMPADV.AQV'):
            continue
        if n == 'ADVENTUR.MQG':
            d.add(*unsqueeze(data), 'manygame.zip', 'was ADVENTUR.MQG')
        elif n.endswith('.COM'):
            (d.add80 if n == 'ADVENTUR.COM' else d.add)(n, data, 'manygame.zip')
        else:
            d.add(n, data, 'manygame.zip')
    games = unzip('manygame.zip', 'GAMES/')
    bas = []
    for n, data in games:
        if n in ('HUNT.COM', 'STAR.COM', 'PACMAN95.COM'):
            d.add80(n, data, 'manygame.zip')
        elif n in ('HUNT.DOC', 'PACMAN.DOC', 'MONSTER.DOC') or \
                n.endswith('.BAS'):
            d.add(n, data, 'manygame.zip')
            if n.endswith('.BAS'):
                bas.append(n[:-4])
    users = dict(unzip('manygame.zip', 'GAMES&~6/D2/'))
    d.add('BIGTREK.BAS', users['BIGTREK.BAS'], 'manygame.zip')
    d.add('TREKINFO.DOC', users['TREKINFO.DOC'], 'manygame.zip')
    d.add80('OTHELLO.COM', dict(unzip('manygame.zip', 'GAMES&~6/D1/'))
            ['OTHELLO.COM'], 'manygame.zip')
    d.add80('MBASIC.COM', fetch('MBASIC.COM'), 'MBASIC.COM')
    return d, '''CP/M-80 GAMES, under COM

ADVENTUR        Colossal Cave Adventure (ADVENTUR.DOC)
HUNT            hunt the Wumpus (HUNT.DOC)
STAR            Star Trek
PACMAN95        Pac-Man for the Heath H19 (PACMAN.DOC)
OTHELLO         against the computer
MBASIC NAME     runs a BASIC game (SYSTEM leaves it):

''' + wrap(bas + ['BIGTREK'])


DISKS = {
    '10-editors-basic': editors,
    '11-pascal-mt': pascal_mt,
    '12-svs-fortran': lambda: svs('svsftn.zip', 'FORTRAN-77'),
    '13-svs-pascal': lambda: svs('svspas.zip', 'PASCAL 2.1'),
    '14-svs-work': svs_work,
    '15-cpm80-basic-games': basic_games,
    '16-cpm80-infocom': infocom,
    '17-cpm80-office': office,
    '18-cpm80-languages': languages80,
    '19-cpm80-games': games80,
}


def main():
    want = sys.argv[1:]
    subprocess.run([os.environ.get('VASM', 'vasmm68k_mot'), '-quiet',
                    '-m68000', '-Fbin', '-o',
                    os.path.join(ROOT, 'build', 'run80.68k'),
                    os.path.join(ROOT, 'src', 'run80.s')], check=True)
    os.makedirs(WORK, exist_ok=True)
    subprocess.run([sys.executable, os.path.join(ROOT, 'tools', 'mkdisks.py')],
                   check=True, stdout=subprocess.DEVNULL)
    if want == ['--te']:
        return te()
    for n, make in DISKS.items():
        if not want or any(w in n for w in want):
            d, readme = make()
            d.write(n, readme)


if __name__ == '__main__':
    main()
