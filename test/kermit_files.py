#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
# Copyright (C) 2026 Alvaro Alea
"""Files for the Kermit test (t23): all the bytes, runs, prefixes, noise."""
import os
import random
D = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'build', 'kermit')
for d in ('in', 'out', 'noise', 'seven', 'got'):
    os.makedirs(os.path.join(D, d), exist_ok=True)
    for f in os.listdir(os.path.join(D, d)):
        os.remove(os.path.join(D, d, f))
random.seed(5)
b = bytes(range(256)) * 4 + bytes(500) + b'~&#' * 50 + b'A' * 300
b += bytes(random.randrange(256) for _ in range(3000))
b += b'\x1a' * (-len(b) % 128)
open(os.path.join(D, 'in', 'BIN.DAT'), 'wb').write(b)
open(os.path.join(D, 'in', 'TEXT.TXT'), 'wb').write(
    b''.join(b'line %d of the text\r\n' % i for i in range(150)))
