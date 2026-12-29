/* qm_libc.c -- the few libc functions the games use, and the files, on the dos_* functions
 * of cpmlib.s (BDOS).
 * Compiled with the 16 bit int of libgem (the same as everything else): in a variable
 * argument list an int takes 2 bytes, a long and a pointer 4 (a char and a short are passed as ints). */
#include "qm.h"

extern int  dos_open(), dos_create(), dos_close(), dos_gdrv();
extern long dos_read(), dos_write(), dos_lseek();
extern unsigned int DOS_ERR;

int sprintf(char *buf, const char *fmt, ...)
{
    char *ap = (char *)&fmt + sizeof fmt;
    char *o = buf;
    char tmp[16];
    long v;
    int n, zero, width, neg, lng;
    const char *s;

    for (; *fmt; fmt++) {
        if (*fmt != '%') { *o++ = *fmt; continue; }
        fmt++;
        zero = 0; width = 0; lng = 0;
        if (*fmt == '0') { zero = 1; fmt++; }
        while (*fmt >= '0' && *fmt <= '9') { width = width * 10 + (*fmt - '0'); fmt++; }
        if (*fmt == 'l') { lng = 1; fmt++; }
        if (*fmt == 'd') {
            if (lng) { v = *(long *)ap; ap += sizeof(long); }
            else { v = *(int *)ap; ap += sizeof(int); }
            neg = 0;
            if (v < 0) { neg = 1; v = -v; }
            n = 0;
            do { tmp[n++] = (char)('0' + (int)(v % 10)); v /= 10; } while (v);
            if (neg) tmp[n++] = '-';
            while (n < width) tmp[n++] = zero ? '0' : ' ';
            while (n) *o++ = tmp[--n];
        } else if (*fmt == 's') {
            s = *(const char **)ap; ap += sizeof(char *);
            while (*s) *o++ = *s++;
        } else if (*fmt == 'c') {
            *o++ = (char)*(int *)ap; ap += sizeof(int);
        } else if (*fmt == '%') {
            *o++ = '%';
        } else if (*fmt == 0) {
            break;
        }
    }
    *o = 0;
    return (int)(o - buf);
}

long atol(const char *s)
{
    long v = 0;
    int neg = 0;

    while (*s == ' ') s++;
    if (*s == '-') { neg = 1; s++; }
    while (*s >= '0' && *s <= '9') v = v * 10 + (*s++ - '0');
    return neg ? -v : v;
}

int fputs(const char *s, void *f)
{
    (void)s; (void)f;
    return 0;
}

int str_len_(const char *s)
{
    int n = 0;

    while (s[n]) n++;
    return n;
}

void *memset(void *p, int c, unsigned long n)
{
    char *q = (char *)p;

    while (n--) *q++ = (char)c;
    return p;
}

void *memcpy(void *d, const void *s, unsigned long n)
{
    char *q = (char *)d;
    const char *r = (const char *)s;

    while (n--) *q++ = *r++;
    return d;
}

unsigned long strlen(const char *s)
{
    const char *p = s;

    while (*p) p++;
    return (unsigned long)(p - s);
}

/* files (the results: < 0 is an error) */
long qg_fopen(const char *name, int mode)
{
    int h = dos_open(name, mode);
    return DOS_ERR ? -1L : (long)h;
}
long qg_fcreate(const char *name, int attr)
{
    int h = dos_create(name, attr);
    return DOS_ERR ? -1L : (long)h;
}
long qg_fread(int h, long n, void *buf)
{
    char *p = (char *)buf;
    long done = 0, r;
    int k;

    while (n > 0) {                              /* (dos_read: the count is a word) */
        k = n > 16384L ? 16384 : (int)n;
        r = dos_read(h, k, p);
        if (DOS_ERR) return done ? done : -1L;
        done += r; p += r; n -= r;
        if (r < k) break;
    }
    return done;
}
long qg_fwrite(int h, long n, const void *buf)
{
    long r = dos_write(h, (int)n, buf);
    return DOS_ERR ? -1L : r;
}
void qg_fclose(int h)                             { dos_close(h); }
long qg_fseek(long off, int h, int mode)          { return dos_lseek(h, mode, off); }
int  qg_dgetdrv(void)                             { return dos_gdrv(); }
