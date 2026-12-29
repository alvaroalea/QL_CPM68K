/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * LZSS.C - LZSS file compressor / decompressor for CP/M-68K (Alcyon C)
 *
 * Usage:  LZSS e infile outfile     compress
 *         LZSS d infile outfile     decompress
 *
 * Own implementation of the LZSS scheme (Storer & Szymanski 1982, as
 * popularised by Haruhiko Okumura's public-domain LZSS.C): 4096 byte
 * window, matches of 3..18 bytes, one flag byte per 8 items. Written in
 * K&R C (16 bit int, no void, no prototypes) so that it builds with the
 * DRI Alcyon C compiler and with any modern C compiler.
 *
 * File format: "LZS1", length of the original (4 bytes, little endian),
 * then the items: flag byte (bit 0 first, 1 = literal) followed by the
 * literal byte, or two bytes  b0 = offset low 8 bits,
 * b1 = (offset high 4 bits << 4) | (length - 3).  Offset = distance - 1.
 *
 * CP/M files are a multiple of 128 bytes: the original is padded (by the
 * file system, with ^Z) and the extra bytes are compressed with the rest.
 */
#include <stdio.h>

#ifdef HOST                     /* test build on a modern system: cc -DHOST */
#define fopenb fopen
#else
FILE *fopenb();                 /* binary mode (no LF -> CR LF); the CP/M-68K */
#endif                          /* STDIO.H has no prototypes */

#define N       4096            /* window size */
#define F       18              /* longest match */
#define THRESH  3               /* shortest match */
#define HSIZE   4096            /* hash table, 3 byte hash */
#define CHAIN   24              /* longest hash chain examined */

unsigned char win[N + F];       /* ring buffer: window + look-ahead */
int head[HSIZE];                /* last position (mod N) with this hash */
int prev[N];                    /* previous position with the same hash */

FILE *fi, *fo;

hash(p)
int p;
{
    return (((win[p] << 4) ^ (win[(p + 1) & (N - 1)] << 2) ^
             win[(p + 2) & (N - 1)]) & (HSIZE - 1));
}

put4(v)
long v;
{
    int i;
    for (i = 0; i < 4; i++) {
        putc((int)(v & 255L), fo);
        v >>= 8;
    }
}

long get4()
{
    long v;
    int i;
    v = 0;
    for (i = 0; i < 4; i++)
        v |= ((long)(getc(fi) & 255)) << (8 * i);
    return v;
}

encode()
{
    int i, c, len, r, h, p, cnt, bestlen, bestpos, mask, n, k;
    long done;
    unsigned char buf[17];      /* flag byte + up to 8 items of 2 bytes */
    unsigned char look[F + 3];  /* look-ahead (linear) */
    int nlook, pos;

    fputs("LZS1", fo);
    put4(0L);                   /* the length is filled in at the end */
    for (i = 0; i < HSIZE; i++) head[i] = -1;
    for (i = 0; i < N; i++) prev[i] = -1;
    for (i = 0; i < N + F; i++) win[i] = 0;

    nlook = 0;
    pos = 0;                    /* next window position (mod N) */
    done = 0;
    mask = 1;
    n = 1;
    buf[0] = 0;
    for (;;) {
        while (nlook < F + 3 && (c = getc(fi)) != EOF)
            look[nlook++] = c;
        if (nlook == 0)
            break;
        /* put the look-ahead bytes into the window ahead of pos */
        for (i = 0; i < nlook; i++)
            win[(pos + i) & (N - 1)] = look[i];
        bestlen = 0;
        bestpos = 0;
        if (nlook >= THRESH) {
            h = hash(pos);
            p = head[h];
            cnt = 0;
            while (p >= 0 && cnt < CHAIN) {
                /* the look-ahead overwrites the oldest F+3 window bytes */
                if (((pos - p) & (N - 1)) > N - F - 3 ||
                    ((pos - p) & (N - 1)) == 0)
                    break;
                len = 0;
                while (len < F && len < nlook &&
                       win[(p + len) & (N - 1)] == look[len])
                    len++;
                if (len > bestlen) {
                    bestlen = len;
                    bestpos = p;
                    if (len == F)
                        break;
                }
                p = prev[p];
                cnt++;
            }
        }
        if (bestlen >= THRESH) {
            r = (pos - bestpos - 1) & (N - 1);
            buf[n++] = r & 255;
            buf[n++] = ((r >> 8) << 4) | (bestlen - THRESH);
            k = bestlen;
        } else {
            buf[0] |= mask;
            buf[n++] = look[0];
            k = 1;
        }
        /* insert the k consumed positions in the hash chains */
        for (i = 0; i < k; i++) {
            if (nlook - i >= THRESH) {
                int q;
                q = (pos + i) & (N - 1);
                h = hash(q);
                prev[q] = head[h];
                head[h] = q;
            }
        }
        pos = (pos + k) & (N - 1);
        for (i = k; i < nlook; i++)
            look[i - k] = look[i];
        nlook -= k;
        done += k;
        mask <<= 1;
        if (mask == 256) {
            for (i = 0; i < n; i++)
                putc(buf[i], fo);
            mask = 1;
            n = 1;
            buf[0] = 0;
        }
    }
    if (n > 1 || mask != 1)
        for (i = 0; i < n; i++)
            putc(buf[i], fo);
    fseek(fo, 4L, 0);
    put4(done);
}

decode()
{
    long outlen, done;
    int flags, mask, c, c2, r, len, i, pos;
    char magic[5];

    for (i = 0; i < 4; i++)
        magic[i] = getc(fi);
    magic[4] = 0;
    if (strncmp(magic, "LZS1", 4) != 0) {
        fputs("LZSS: not an LZSS file\n", stderr);
        return 1;
    }
    outlen = get4();
    for (i = 0; i < N; i++) win[i] = 0;
    pos = 0;
    done = 0;
    flags = 0;
    mask = 0;
    while (done < outlen) {
        if (mask == 0) {
            if ((flags = getc(fi)) == EOF)
                break;
            mask = 1;
        }
        if (flags & mask) {
            if ((c = getc(fi)) == EOF)
                break;
            putc(c, fo);
            win[pos] = c;
            pos = (pos + 1) & (N - 1);
            done++;
        } else {
            if ((c = getc(fi)) == EOF || (c2 = getc(fi)) == EOF)
                break;
            r = c | ((c2 & 0xF0) << 4);
            len = (c2 & 15) + THRESH;
            for (i = 0; i < len && done < outlen; i++) {
                c = win[(pos - r - 1) & (N - 1)];
                putc(c, fo);
                win[pos] = c;
                pos = (pos + 1) & (N - 1);
                done++;
            }
        }
        mask = (mask << 1) & 255;
    }
    if (done != outlen) {
        fputs("LZSS: file is truncated\n", stderr);
        return 1;
    }
    return 0;
}

main(argc, argv)
int argc;
char **argv;
{
    int rc;

    if (argc != 4 || (argv[1][0] != 'e' && argv[1][0] != 'd' &&
                      argv[1][0] != 'E' && argv[1][0] != 'D')) {
        fputs("LZSS - LZ compressor for CP/M-68K\n", stderr);
        fputs("usage: LZSS e infile outfile   compress\n", stderr);
        fputs("       LZSS d infile outfile   decompress\n", stderr);
        exit(1);
    }
    if ((fi = fopenb(argv[2], "r")) == NULL) {
        fputs("LZSS: cannot open input file\n", stderr);
        exit(1);
    }
    if ((fo = fopenb(argv[3], "w")) == NULL) {
        fputs("LZSS: cannot create output file\n", stderr);
        exit(1);
    }
    if (argv[1][0] == 'e' || argv[1][0] == 'E') {
        encode();
        rc = 0;
    } else
        rc = decode();
    fclose(fi);
    fclose(fo);
    exit(rc);
}
