/* SPDX-License-Identifier: GPL-3.0-only
 * Copyright (C) 2026 Alvaro Alea */
/*
 * KERMIT.C - Kermit file transfer for CP/M-68K on the Sinclair QL
 *
 *   KERMIT S [options] FILE...    send files (wildcards allowed)
 *   KERMIT R [options]            receive files
 *   KERMIT G [options] NAME...    get files from a Kermit server
 *   KERMIT X [options]            be a server
 *   KERMIT F [options]            finish the other side's server
 *   KERMIT C [options]            terminal; CTRL+] or ALT+Q ends it
 * Options:
 *   -T          text: a file sent ends at its ^Z
 *   -1 / -2     use SER1 / SER2 (default: the port of AUX:)
 *   -B 4800     speed (75 300 600 1200 2400 4800 9600)
 *   -P E|O|M|S  7 bits with parity (even odd mark space); binary files are
 *               sent with the 8th bit prefixed
 *   -O          replace files that exist (default: a new name)
 *   -D          show the packets
 * CTRL+C stops a transfer.
 * CP/M does not keep the case of the command: G asks for names in lower case.
 *
 * Own implementation of the protocol, from the Kermit Protocol Manual (F. da
 * Cruz, 1986): basic Kermit with time-outs, block checks 1, 2 and 3 (CRC),
 * 8th bit and repeat count prefixes, attributes (ignored), server mode. It
 * uses the serial functions of the QL BIOS (32-38).
 */
#include <stdio.h>

struct bpb {                    /* BDOS 50: direct BIOS call */
    int   b_func;
    long  b_d1, b_d2;
};

#define MARK    1
#define MAXP    94              /* longest packet */
#define TRIES   10
#define MYTIME  8               /* seconds */
#define tochar(c) ((c) + 32)
#define unchar(c) ((c) - 32)
#define ctl(c)  ((c) ^ 64)

FILE *fopenb();
FILE *fp;

int  port;                      /* 0 SER1, 1 SER2 */
int  text, parity, over, debug;
int  stopped;                   /* CTRL+C */
long limit;                     /* time-out */

/* agreed with the other side */
int  xmax, xtime, xpad, xpadc, xeol, xqctl, xqbin, xchk, xrept;
int  myqbin;

int  seq;                       /* packet number */
int  schk;                      /* check of the packets now */
char spkt[MAXP + 10];           /* last packet sent */
int  slen;
char rdat[MAXP + 10];           /* data of the last packet received */
int  rlen, rseq;
char sdat[MAXP + 10];
int  ahead;                     /* next character of the file */
char pend[12];                  /* encoded, waiting for the next packet */
int  npend;
char cpbuf[14];                 /* result of cpname() */
long count;                     /* bytes of the file */

long bios(f, a, b)
int f;
long a, b;
{
    struct bpb p;
    long __BDOS();

    p.b_func = f;
    p.b_d1 = a;
    p.b_d2 = b;
    return __BDOS(50, (long)&p);
}

long now()                      /* seconds, from the clock of the QL */
{
    long *p, t;

    p = 0x18000L;
    do
        t = *p;
    while (t != *p);
    return t;
}

lower(c)
int c;
{
    return c >= 'A' && c <= 'Z' ? c + 32 : c;
}

upper(c)
int c;
{
    return c >= 'a' && c <= 'z' ? c - 32 : c;
}

/* ---- serial port */
putb(c)
int c;
{
    int i, p;

    if (parity) {
        c &= 127;
        for (p = 0, i = c; i; i >>= 1)
            p ^= i & 1;
        if (parity == 'm' || (parity == 'e' && p) || (parity == 'o' && !p))
            c |= 128;
    }
    bios(6, (long)(c & 255), 0L);
}

waiting()                       /* bytes received */
{
    return (int)(bios(34, (long)port, 0L) & 0xFFFFL);
}

getb()                          /* next byte, -1 = time-out or stopped */
{
    int c;

    while (waiting() == 0) {
        if (bios(2, 0L, 0L) && ((int)bios(3, 0L, 0L) & 255) == 3) {
            stopped = 1;
            return -1;
        }
        if (now() > limit)
            return -1;
    }
    c = (int)bios(7, 0L, 0L) & 255;
    return parity ? c & 127 : c;
}

/* ---- packets */
unsigned crc(p, n)
char *p;
int n;
{
    unsigned r, q;
    int c;

    r = 0;
    while (n--) {
        c = *p++ & 255;
        q = (r ^ c) & 15;
        r = ((r >> 4) & 0xFFF) ^ (q * 4225);
        q = (r ^ (c >> 4)) & 15;
        r = ((r >> 4) & 0xFFF) ^ (q * 4225);
    }
    return r;
}

/* block check of n bytes as printable characters; returns how many */
check(p, n, out)
char *p, *out;
int n;
{
    unsigned s;
    int i;

    if (schk == 3) {
        s = crc(p, n);
        out[0] = tochar((s >> 12) & 15);
        out[1] = tochar((s >> 6) & 63);
        out[2] = tochar(s & 63);
        return 3;
    }
    for (s = 0, i = 0; i < n; i++)
        s += p[i] & 255;
    if (schk == 2) {
        out[0] = tochar((s >> 6) & 63);
        out[1] = tochar(s & 63);
        return 2;
    }
    out[0] = tochar((s + ((s >> 6) & 3)) & 63);
    return 1;
}

resend()
{
    int i;

    for (i = 0; i < xpad; i++)
        putb(xpadc);
    for (i = 0; i < slen; i++)
        putb(spkt[i]);
    putb(xeol);
}

spack(type, n, data, len)
int type, n, len;
char *data;
{
    int i;

    spkt[0] = MARK;
    spkt[1] = tochar(len + 2 + schk);
    spkt[2] = tochar(n);
    spkt[3] = type;
    for (i = 0; i < len; i++)
        spkt[4 + i] = data[i];
    slen = 4 + len + check(spkt + 1, 3 + len, spkt + 4 + len);
    if (debug)
        printf("> %c %d %.*s\n", type, n, len, data);
    resend();
}

/* a packet -> rdat, rlen, rseq. Returns its type, 0 = time-out or damaged */
rpack()
{
    char b[MAXP + 10], k[3];
    int c, i, n, t, sv;

    limit = now() + (xtime > 1 ? xtime : MYTIME);
start:
    do {
        if ((c = getb()) < 0)
            return 0;
    } while ((c & 127) != MARK);
again:
    if ((c = getb()) < 0)
        return 0;
    if (c == MARK)
        goto again;
    b[0] = c;
    n = unchar(c);
    if (n < 3 || n > MAXP)              /* (3 = long packet: not ours) */
        goto start;
    for (i = 1; i <= n; i++) {
        if ((c = getb()) < 0)
            return 0;
        if (c == MARK)
            goto again;
        b[i] = c;
    }
    sv = schk;                          /* S and I have the simple check */
    if (b[2] == 'S' || b[2] == 'I')
        schk = 1;
    n -= schk;                          /* number, type and data */
    t = n < 2 ? 0 : check(b, n + 1, k);
    schk = sv;
    if (t == 0)
        return 0;
    for (i = 0; i < t; i++)
        if (k[i] != b[n + 1 + i]) {
            if (debug)
                printf("< damaged\n");
            return 0;
        }
    rseq = unchar(b[1]) & 63;
    rlen = n - 2;
    for (i = 0; i < rlen; i++)
        rdat[i] = b[3 + i];
    rdat[rlen] = 0;
    if (debug)
        printf("< %c %d %s\n", b[2], rseq, rdat);
    return b[2] & 255;
}

/* end with an error, also for the other side */
fail(s)
char *s;
{
    spack('E', seq, s, strlen(s));
    printf("\n%s\n", s);
    return 0;
}

remote()                                /* E packet */
{
    printf("\nThe other side says: %s\n", rdat);
    return 0;
}

/* send a packet and wait for its ACK: 1 = ok (its data in rdat) */
xchg(type, data, len)
int type, len;
char *data;
{
    int try, t;

    spack(type, seq, data, len);
    for (try = 0; try < TRIES; ) {
        t = rpack();
        if (stopped)
            return fail("Stopped with CTRL+C");
        if (t == 'E')
            return remote();
        if (t == 'Y' && rseq == seq) {
            seq = (seq + 1) & 63;
            return 1;
        }
        if (t == 'N' && rseq == ((seq + 1) & 63) && type != 'S') {
            seq = rseq;                 /* NAK of the next one = ACK */
            rlen = 0;
            return 1;
        }
        if (t == 'Y')
            continue;                   /* an old one */
        try++;
        resend();
    }
    return fail("Too many errors");
}

/* ---- parameters */
start0()
{
    xmax = 80;
    xtime = MYTIME;
    xpad = xpadc = 0;
    xeol = 13;
    xqctl = '#';
    xqbin = 0;
    xrept = 0;
    xchk = 1;
    schk = 1;
}

params(d, qb, ck, rp)           /* my own */
char *d;
int qb, ck, rp;
{
    d[0] = tochar(MAXP);
    d[1] = tochar(MYTIME + 2);
    d[2] = tochar(0);
    d[3] = ctl(0);
    d[4] = tochar(13);
    d[5] = '#';
    d[6] = qb;
    d[7] = '0' + ck;
    d[8] = rp;
    return 9;
}

prefix(c)                       /* can it be a prefix character? */
int c;
{
    return (c > 32 && c < 63) || (c > 95 && c < 127);
}

/* the other side's, from rdat. reply = 1: answer for them in sdat */
agree(reply)
int reply;
{
    int q, c, r;

    q = rlen > 6 ? rdat[6] : 'N';
    c = rlen > 7 ? rdat[7] - '0' : 1;
    r = rlen > 8 ? rdat[8] : ' ';
    if (rlen > 0) {
        xmax = unchar(rdat[0]);
        if (xmax < 20 || xmax > MAXP) xmax = 80;
    }
    if (rlen > 1) xtime = unchar(rdat[1]);
    if (xtime < 2 || xtime > 60) xtime = MYTIME;
    if (rlen > 2) xpad = unchar(rdat[2]);
    if (rlen > 3) xpadc = ctl(rdat[3]);
    if (rlen > 4) xeol = unchar(rdat[4]);
    if (xeol < 1 || xeol > 31) xeol = 13;
    if (rlen > 5 && rdat[5] > 32) xqctl = rdat[5];
    if (c < 1 || c > 3) c = 1;
    if (reply) {
        xqbin = 0;
        myqbin = 'N';
        if (prefix(q)) {                /* it wants to use it */
            xqbin = q;
            myqbin = 'Y';
        } else if (q == 'Y' && parity)
            xqbin = myqbin = '&';
        xchk = c;
        xrept = prefix(r) ? r : 0;
        return params(sdat, myqbin, xchk, xrept ? xrept : ' ');
    }
    xqbin = 0;                          /* the answer to mine */
    if (prefix(q))
        xqbin = q;
    else if (q == 'Y' && myqbin == '&')
        xqbin = '&';
    xchk = rlen > 7 && rdat[7] == '3' ? 3 : 1;
    xrept = r == '~' ? '~' : 0;
    return 0;
}

/* ---- file -> data */
getf()
{
    int c;

    c = getc(fp);
    if (text && c == 26)
        c = EOF;
    if (c != EOF) {
        c &= 255;
        count++;
    }
    return c;
}

encode(c, d)                    /* one character; returns the length */
int c;
char *d;
{
    int n, c7;

    n = 0;
    if (xqbin && (c & 128)) {
        d[n++] = xqbin;
        c &= 127;
    }
    c7 = c & 127;
    if (c7 < 32 || c7 == 127) {
        d[n++] = '#';
        c = ctl(c);
    } else if (c7 == '#' || (xqbin && c7 == xqbin) || (xrept && c7 == xrept))
        d[n++] = '#';
    d[n++] = c;
    return n;
}

fill()                          /* sdat; returns its length, 0 = end */
{
    int n, i, c, r, room;

    room = xmax - 2 - xchk;
    n = 0;
    for (;;) {
        if (npend == 0) {
            c = ahead;
            if (c == EOF)
                return n;
            r = 1;
            ahead = getf();
            if (xrept)
                while (ahead == c && r < 94) {
                    r++;
                    ahead = getf();
                }
            if (r > 3) {
                pend[0] = xrept;
                pend[1] = tochar(r);
                npend = 2 + encode(c, pend + 2);
            } else
                while (r--)
                    npend += encode(c, pend + npend);
        }
        if (n + npend > room)
            return n;
        for (i = 0; i < npend; i++)
            sdat[n++] = pend[i];
        npend = 0;
    }
}

/* ---- data -> file */
decode()                        /* rdat into the file; 0 = ok */
{
    int i, c, c7, r, h;

    for (i = 0; i < rlen; ) {
        r = 1;
        h = 0;
        c = rdat[i++] & 255;
        if (xrept && c == xrept) {
            r = unchar(rdat[i++]);
            c = rdat[i++] & 255;
        }
        if (xqbin && c == xqbin) {
            h = 128;
            c = rdat[i++] & 255;
        }
        if (c == xqctl) {
            c = rdat[i++] & 255;
            c7 = c & 127;
            if (c7 >= 63 && c7 <= 95)
                c = ctl(c);
        }
        c |= h;
        while (r-- > 0) {
            if (putc(c, fp) == EOF && ferror(fp))
                return -1;
            count++;
        }
    }
    return 0;
}

show()
{
    static int k;

    if (!debug && (++k & 7) == 0) {
        printf("\r%ld", count);
        fflush(stdout);
    }
}

/* ---- names */
char *cpname(s)                 /* any name -> 8.3 */
char *s;
{
    int i, n, dot;
    char *p;

    for (p = s; *p; p++)
        if (*p == '/' || *p == '\\' || *p == ':')
            s = p + 1;
    for (dot = -1, i = 0; s[i]; i++)
        if (s[i] == '.')
            dot = i;
    p = cpbuf;
    for (i = n = 0; s[i] && i != dot && n < 8; i++)
        if (okc(s[i])) {
            *p++ = upper(s[i]);
            n++;
        }
    if (n == 0)
        *p++ = 'X';
    if (dot >= 0 && s[dot + 1]) {
        *p++ = '.';
        for (i = dot + 1, n = 0; s[i] && n < 3; i++)
            if (okc(s[i])) {
                *p++ = upper(s[i]);
                n++;
            }
    }
    *p = 0;
    return cpbuf;
}

okc(c)
int c;
{
    c = lower(c);
    return (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' ||
           c == '-' || c == '$';
}

exists(s)
char *s;
{
    FILE *f;

    if ((f = fopenb(s, "r")) == NULL)
        return 0;
    fclose(f);
    return 1;
}

newname(s)                      /* a name that does not exist: last digit */
char *s;
{
    char d[14], *p, *e;
    int i, n;

    if (over || !exists(s))
        return 0;
    for (n = 0; s[n] && s[n] != '.'; n++)
        ;
    e = s + n;
    for (i = 0; i < 10; i++) {
        strcpy(d, s);
        p = d + (n < 8 ? n : 7);
        *p++ = '0' + i;
        strcpy(p, e);
        if (!exists(d)) {
            strcpy(s, d);
            return 0;
        }
    }
    return -1;
}

/* ---- send: argv ends with n files */
send(n, name)
int n;
char **name;
{
    int len, got;
    char *p;

    start0();
    seq = 0;
    myqbin = parity ? '&' : 'Y';
    len = params(sdat, myqbin, 3, '~');
    if (!xchg('S', sdat, len))
        return 0;
    agree(0);
    schk = xchk;
    for (got = 0; n--; name++) {
        if ((fp = fopenb(*name, "r")) == NULL) {
            printf("%s: not found\n", *name);
            continue;
        }
        p = cpname(*name);
        printf("%s\n", p);
        if (!xchg('F', p, strlen(p)))
            return 0;
        count = 0;
        npend = 0;
        ahead = getf();
        while ((len = fill()) > 0) {
            if (!xchg('D', sdat, len))
                return 0;
            show();
            if (rlen == 1 && (rdat[0] == 'X' || rdat[0] == 'Z')) {
                printf("\nThe other side does not want it\n");
                break;
            }
        }
        fclose(fp);
        if (!xchg('Z', "D", len > 0))
            return 0;
        printf("\r%ld bytes sent\n", count);
        got++;
    }
    return xchg('B', "", 0) && got;
}

/* ---- receive. first = type of a packet already in rdat, or 0 */
receive(first)
int first;
{
    int t, try, n, open;
    char name[14];

    open = 0;
    try = 0;
    seq = 0;
    if (!first)
        start0();
    for (;;) {
        t = first ? first : rpack();
        first = 0;
        if (stopped) {
            n = fail("Stopped with CTRL+C");
            break;
        }
        if (t == 'E') {
            n = remote();
            break;
        }
        if (t == 0 || rseq != seq) {
            if (++try > 3 * TRIES) {
                n = fail("Too many errors");
                break;
            }
            if (t && rseq == ((seq + 63) & 63))
                resend();               /* our ACK was lost */
            else if (t == 0)
                spack('N', seq, "", 0);
            continue;
        }
        try = 0;
        n = 0;
        if (t == 'S') {
            schk = 1;
            n = agree(1);
        } else if (t == 'F') {
            strcpy(name, cpname(rdat));
            if (newname(name) != 0) {
                n = fail("The file exists");
                break;
            }
            if ((fp = fopenb(name, "w")) == NULL) {
                n = fail("Cannot create the file");
                break;
            }
            open = 1;
            count = 0;
            printf("%s\n", name);
            strcpy(sdat, name);
            n = strlen(sdat);
        } else if (t == 'D') {
            if (!open || decode() != 0) {
                n = fail("Write error: disk full?");
                break;
            }
            show();
        } else if (t == 'Z') {
            if (rlen == 1 && rdat[0] == 'D') {
                printf("\nIncomplete, deleted\n");
                fclose(fp);
                unlink(name);
            } else {
                for (n = (int)count & 127; n && n < 128; n++)
                    putc(26, fp);       /* CP/M records */
                n = 0;
                if (fflush(fp) == EOF || ferror(fp) || fclose(fp) == EOF) {
                    n = fail("Write error: disk full?");
                    break;
                }
                printf("\r%ld bytes received\n", count);
            }
            open = 0;
        } else if (t != 'A' && t != 'B') {
            n = fail("Packet not expected");
            break;
        }
        spack('Y', seq, sdat, n);
        seq = (seq + 1) & 63;
        if (t == 'S')
            schk = xchk;                /* (the ACK had the simple one) */
        if (t == 'B')
            return 1;
    }
    if (open) {                         /* damaged: do not leave it there */
        fclose(fp);
        unlink(name);
    }
    return n;
}

/* ---- client and server */
get(name)
char *name;
{
    start0();
    seq = 0;
    spack('R', 0, name, strlen(name));
    return receive(0);
}

server()
{
    int t, n;
    char name[40], *p;

    printf("Server. CTRL+C ends it\n");
    for (;;) {
        start0();
        seq = 0;
        t = rpack();
        if (stopped)
            return 1;
        if (t == 0)
            continue;
        if (t == 'I') {
            n = agree(1);
            spack('Y', 0, sdat, n);
        } else if (t == 'S')
            receive('S');
        else if (t == 'R') {
            strcpy(name, rdat);
            p = name;
            if (exists(name))
                send(1, &p);
            else
                fail("File not found");
        } else if (t == 'G' && (rdat[0] == 'F' || rdat[0] == 'L')) {
            spack('Y', 0, "", 0);
            return 1;
        } else if (t != 'N' && t != 'Y' && t != 'E')
            fail("Not available in this server");
        if (stopped)
            return 1;
    }
}

terminal()
{
    int c, n;

    printf("Connected to SER%d. CTRL+] or ALT+Q ends\n", port + 1);
    for (;;) {
        for (n = waiting(); n > 0; n--) {
            c = (int)bios(7, 0L, 0L) & (parity ? 127 : 255);
            bios(4, (long)c, 0L);
        }
        if (bios(2, 0L, 0L)) {
            c = (int)bios(3, 0L, 0L) & 255;
            if (c == 0x1D || c == ('q' | 128) || c == ('Q' | 128))
                return 1;
            putb(c);
        }
    }
}

usage()
{
    printf("Kermit for CP/M-68K on the QL\n");
    printf("KERMIT S files  send        KERMIT R  receive\n");
    printf("KERMIT G files  get from a server\n");
    printf("KERMIT X  be a server       KERMIT F  finish the other server\n");
    printf("KERMIT C  terminal (CTRL+] or ALT+Q ends)\n");
    printf("Options: -T text  -1 -2 port  -B baud  -P E|O|M|S 7 bits, parity\n");
    printf("         -O replace files that exist  -D show packets\n");
    exit(1);
}

main(argc, argv)
int argc;
char **argv;
{
    int i, n, cmd, ok, c;
    long map, baud, old, atol();
    char *file[64];

    cmd = n = 0;
    port = -1;
    baud = 0;
    for (i = 1; i < argc; i++) {
        if (argv[i][0] == '-') {
            c = lower(argv[i][1]);
            if (c == 't') text = 1;
            else if (c == 'o') over = 1;
            else if (c == 'd') debug = 1;
            else if (c == '1' || c == '2') port = c - '1';
            else if (c == 'b' && i + 1 < argc) baud = atol(argv[++i]);
            else if (c == 'p' && i + 1 < argc) parity = lower(argv[++i][0]);
            else usage();
        } else if (!cmd) {
            cmd = lower(argv[i][0]);
            if (argv[i][1]) usage();
        } else if (n < 64)
            file[n++] = argv[i];
    }
    if (!cmd || ((cmd == 's' || cmd == 'g') && n == 0))
        usage();
    map = bios(38, 2L, 0L);             /* AUX | LST << 8 */
    if (port < 0)
        port = map & 1;
    bios(33, (long)port, (map >> 8) & 1);
    old = bios(38, (long)port, 0L);
    if (baud && bios(32, (long)port, baud) != 0L)
        usage();
    bios(36, (long)port, 1L);           /* open the receiver, empty */
    if (cmd != 'r' && cmd != 'c')
        bios(35, (long)port, 0L);
    start0();
    ok = 0;
    switch (cmd) {
    case 's': ok = send(n, file); break;
    case 'r': ok = receive(0); break;
    case 'g':
        for (ok = 1, i = 0; i < n && ok; i++)
            ok = get(file[i]);
        break;
    case 'x': ok = server(); break;
    case 'f': ok = xchg('G', "F", 1); break;
    case 'c': ok = terminal(); break;
    default:  usage();
    }
    if (!(old & 0x20000L))
        bios(36, (long)port, 0L);
    if (baud)
        bios(32, (long)port, old & 0xFFFFL);
    bios(33, map & 1, (map >> 8) & 1);
    if (cmd != 'c')
        printf(ok ? "Done\n" : "NOT DONE\n");
    exit(!ok);
}
