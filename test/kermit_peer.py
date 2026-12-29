#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""
kermit_peer.py [opts] send FILE...|recv DIR|get DIR NAME...|serve DIR|finish
The other end of the line for the Kermit tests: a small Kermit on stdin/stdout,
written from the protocol manual, that can damage or lose packets.
  -p       7 bit line with even parity (binary files with the 8th bit prefix)
  -c N     block check to ask for (1 2 3)
  -n       no repeat counts
  -e N     every Nth packet is damaged or lost, in both directions
Ends with status 0 if everything went well. Log in $KLOG.
"""
import getopt
import os
import select
import sys
import time

opts, args = getopt.getopt(sys.argv[1:], 'pc:ne:')
o = dict(opts)
PAR, CHK, REP, ERR = '-p' in o, int(o.get('-c', 3)), '-n' not in o, int(o.get('-e', 0))
log = open(os.environ.get('KLOG', os.devnull), 'w')
npk = 0


def crc(d):                             # CRC-16/KERMIT, bit by bit
    r = 0
    for b in d:
        r ^= b
        for _ in range(8):
            r = r >> 1 ^ (0x8408 if r & 1 else 0)
    return r


assert crc(b'123456789') == 0x2189


def bcheck(d, t):
    if t == 3:
        c = crc(d)
        return bytes([(c >> 12) + 32, (c >> 6 & 63) + 32, (c & 63) + 32])
    s = sum(d)
    if t == 2:
        return bytes([(s >> 6 & 63) + 32, (s & 63) + 32])
    return bytes([(s + (s >> 6 & 3) & 63) + 32])


def par(b):
    return bytes(c & 127 | (bin(c & 127).count('1') & 1) << 7 for c in b) if PAR else b


def bad():
    global npk
    npk += 1
    return ERR and npk % ERR == 0


last = b''
chk = 1
buf = b''


def put(raw):
    if bad():
        if npk // ERR % 2:
            print('-- lost out', file=log)
            return
        print('-- damaged out', file=log)
        raw = raw[:4] + bytes([raw[4] ^ 1]) + raw[5:]
    os.write(1, par(raw))


def spack(t, n, d=b'', ck=None):
    global last
    ck = ck or chk
    b = bytes([len(d) + 2 + ck + 32, n + 32]) + t.encode() + d
    last = b'\1' + b + bcheck(b, ck) + b'\r'
    print('>', t, n, d, file=log, flush=True)
    put(last)


def rpack(timeout=1.0):         # (the emulated QL goes 10 times faster)
    global buf
    end = time.time() + timeout
    while True:
        i = buf.find(b'\1')
        if i >= 0 and len(buf) > i + 1:
            n = buf[i + 1] - 32
            j = buf.find(b'\1', i + 1, i + 2 + max(n, 0))
            if j > 0:
                buf = buf[j:]
                continue
            if len(buf) >= i + 2 + n:
                p, buf = buf[i + 1:i + 2 + n], buf[i + 2 + n:]
                ck = 1 if p[2:3] in b'SI' else chk
                if bad() or n < 2 + ck or bcheck(p[:-ck], ck) != p[-ck:]:
                    print('-- damaged in', p, file=log)
                    return None, 0, b''
                print('<', chr(p[2]), p[1] - 32, p[3:-ck], file=log, flush=True)
                return chr(p[2]), p[1] - 32, p[3:-ck]
        left = end - time.time()
        if left <= 0 or not select.select([0], [], [], left)[0]:
            print('-- time out', file=log)
            return None, 0, b''
        d = os.read(0, 4096)
        if not d:
            sys.exit('line closed')
        buf += bytes(c & 127 for c in d) if PAR else d


def die(m):
    print('FAILED', m, file=log)
    sys.exit(m)


def xchg(t, n, d=b'', ck=None, tries=0):
    spack(t, n, d, ck)
    for _ in range(tries or 20):
        r, k, a = rpack()
        if r == 'E':
            die('E: %r' % a)
        if r == 'Y' and k == n:
            return a
        if r == 'N' and k == (n + 1 & 63) and t != 'S':
            return b''
        if r != 'Y':
            put(last)
    if tries:
        return b''
    die('too many errors')


def params(q, c, r):
    return bytes([94 + 32, 5 + 32, 32, 64, 13 + 32]) + b'#' + q + b'%d' % c + r


def encode(d, q, r):
    """list of pieces that cannot be split"""
    out, i = [], 0
    while i < len(d):
        k = 1
        while r and k < 94 and i + k < len(d) and d[i + k] == d[i]:
            k += 1
        k = k if k > 2 else 1
        c, s = d[i], b''
        if k > 1:
            s = b'~' + bytes([k + 32])
        if q and c > 127:
            s += b'&'
            c &= 127
        if c & 127 < 32 or c & 127 == 127:
            s += b'#' + bytes([c ^ 64])
        elif c & 127 in b'#' + (b'&' if q else b'') + (b'~' if r else b''):
            s += b'#' + bytes([c])
        else:
            s += bytes([c])
        out.append(s)
        i += k
    return out


def decode(d, q, r):
    out, i = bytearray(), 0
    while i < len(d):
        k, h = 1, 0
        if r and d[i] == ord('~'):
            k, i = d[i + 1] - 32, i + 2
        if q and d[i] == ord('&'):
            h, i = 128, i + 1
        c = d[i]
        i += 1
        if c == ord('#'):
            c = d[i]
            i += 1
            if 63 <= c & 127 <= 95:
                c ^= 64
        out += bytes([c | h]) * k
    return bytes(out)


def send(files):
    global chk
    chk = 1
    a = xchg('S', 0, params(b'&' if PAR else b'Y', CHK, b'~' if REP else b' '), 1)
    q = len(a) > 6 and (a[6:7] == b'&' or PAR and a[6:7] == b'Y')
    if PAR and not q:
        die('no 8th bit prefix')
    if len(a) > 7 and a[7:8] == b'%d' % CHK:
        chk = CHK
    r = REP and a[8:9] == b'~'
    size = min(a[0] - 32, 94) - 2 - chk
    n = 1
    for f in files:
        xchg('F', n, os.path.basename(f).encode())
        n = n + 1 & 63
        xchg('A', n, b'!!1')            # attributes: size in K
        n = n + 1 & 63
        d = b''
        for s in encode(open(f, 'rb').read(), q, r) + [None]:
            if s is None or len(d) + len(s) > size:
                if d:
                    xchg('D', n, d)
                    n = n + 1 & 63
                d = b''
            d += s or b''
        xchg('Z', n)
        n = n + 1 & 63
    # the files are safe by now: if the ACK of B is lost nobody will repeat it,
    # because the other side has already ended
    xchg('B', n, tries=3)


def recv(where, first=None):
    global chk
    chk, n, errs, f, name = 1, 0, 0, None, None
    q = r = False
    while True:
        t, k, d = first or rpack()
        first = None
        if t == 'E':
            die('E: %r' % d)
        if t is None or k != n:
            errs += 1
            if errs > 60:
                die('too many errors')
            if t and k == (n - 1 & 63):
                put(last)
            elif t is None:
                spack('N', n)
            continue
        if t == 'S':
            c = int(d[7:8] or b'1')
            c = c if c == CHK else 1
            q = d[6:7] == b'&' or PAR and d[6:7] == b'Y'
            r = REP and d[8:9] == b'~'
            spack('Y', n, params(b'Y' if d[6:7] == b'&' else b'&' if q else b'N',
                                 c, b'~' if r else b' '), 1)
            chk = c
        else:
            if t == 'F':
                name, f = d.decode(), bytearray()
            elif t == 'D':
                f += decode(d, q, r)
            elif t == 'Z':
                open(os.path.join(where, name), 'wb').write(f)
            elif t != 'B':
                die('packet ' + t)
            spack('Y', n)
        n = n + 1 & 63
        if t == 'B':
            # our last ACK may be lost: answer again if asked
            while True:
                t, k, d = rpack(2)
                if t != 'B':
                    return
                put(last)


cmd = args.pop(0)
if cmd == 'send':
    send(args)
elif cmd == 'recv':
    recv(args[0])
elif cmd == 'get':
    for name in args[1:]:
        chk = 1
        for _ in range(10):
            spack('R', 0, name.encode())
            p = rpack()
            if p[0]:
                break
        recv(args[0], p)
elif cmd == 'serve':
    while True:
        chk = 1
        t, k, d = rpack(30)
        if t == 'R':
            # (the C library of CP/M gives the arguments in lower case)
            send([os.path.join(args[0], f) for f in os.listdir(args[0])
                  if f.lower() == d.decode().lower()])
        elif t == 'S':
            recv(args[0], (t, k, d))
        elif t == 'G':
            spack('Y', k)
            break
elif cmd == 'finish':
    xchg('G', 0, b'F')
print('OK', file=log)
