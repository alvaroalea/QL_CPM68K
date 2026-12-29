/* SPDX-License-Identifier: GPL-2.0-or-later
 * Copyright (C) 2026 Alvaro Alea
 *
 * cad.h - CAD.68K, a 2D drawing program for CP/M-68K, GSX and the mouse of GEM
 * int is 16 bits. No static functions with the same name: c68asm.py joins all. */

typedef unsigned char uc;
typedef unsigned int ui;
typedef unsigned long ul;

/* the screen, as GSX says (v_open), and what is on it (v_layout): the size of
 * the letter of GSX rules the lines of text, the menu and the drawing area */
extern int scrw, scrh;                  /* pixels */
extern int wx1, wy0, wy1;               /* the drawing area */
extern int cw, chh, tcols, trows, cmdy; /* cell of the letter in use */
extern int menx, menn;
extern double asp;                      /* width / height of a pixel */
#define WX0 0
#define WX1 wx1
#define WY0 wy0
#define WY1 wy1
#define WCX ((WX1 + 1) >> 1)
#define WCY ((WY0 + WY1 + 1) >> 1)
#define ASP asp
#define CMDY cmdy                       /* the two lines of commands */
#define COLS tcols                      /* characters in a line */
#define ROWS trows
#define HCOL 130                        /* no more than these */
#define HROW 32
#define MENX menx                       /* menu at the right: 9 characters */
#define MENW 9
#define MENN menn

/* ---- the drawing: records one after another, all of them (ENT, data).
 * ulev = commands done. A record is there if born <= ulev and not
 * (0 < died <= ulev): U and REDO only change ulev */
#define T_DEAD 0
#define T_POINT 1       /* x y z */
#define T_LINE 2        /* x y z  x y z */
#define T_CIRCLE 3      /* x y z r */
#define T_ARC 4         /* x y z r a0 a1 (degrees) */
#define T_TEXT 5        /* x y z h rot width oblique ax ay, string; a, b: 72, 73 */
#define T_SOLID 6       /* 4 points, in the order of SOLID; a = 1: TRACE */
#define T_FACE 7        /* 4 points; a = hidden edges */
#define T_PLINE 8       /* VERT[a]; b = flags (70), c, d2 = 71, 72 */
#define T_INSERT 9      /* x y z sx sy sz rot dcol drow; a = block, b, c = columns, rows */
#define T_HATCH 10      /* x y [a]; b = pattern */
#define T_BLOCK 11      /* base x y z, and inside its records; a = number */

typedef struct ent {
        long size;              /* with this header and what is inside */
        uc type, fl;
        uc lay, col;            /* colour: 0 BYLAYER, 255 BYBLOCK */
        uc lt, sty;             /* line type: 0 BYLAYER, 255 BYBLOCK, n + 1 */
        ui born, died;
        int a, b, c, d2;
        int pad;
} ENT;
#define D(e) ((double *) ((e) + 1))
#define NEXT(e) ((ENT *) ((char *) (e) + (e)->size))
#define F_SEL 1

typedef struct { double x, y, z, bu; float w0, w1; } VERT;
#define V(e) ((VERT *) ((e) + 1))

typedef struct { char name[32]; int col; uc lt, off, frz, used; } LAYER;
#define MAXLAY 64
typedef struct { char name[32]; ENT *e; } BLOCK;
#define MAXBLK 120
typedef struct { char *name, *desc; int gsx; char *pat; } LTYPE;
#define NLT 9
typedef struct { char name[16]; char font[14]; double h, wf, ob; char *shx; } STYLE;
#define MAXSTY 8
typedef struct { char name[16]; double x, y, h, dir[3]; } VIEW;
#define MAXVIEW 12

/* matrix: x' = c0 x + c2 y + c4 z + t0, y' = c1 x + c3 y + c5 z + t1 */
typedef struct { ul m; int e, s; } XC;
typedef struct { XC c[6]; long t[4]; } XF;
typedef struct { double c[6], t[2]; XF x; } VM;

/* affine map of the edit commands: turn, scale, mirror and move */
typedef struct { double a, b, c, d, tx, ty, s, rot; int mir; double phi; } TR;

/* cadasm.s */
extern int xf_pt(double *p, XF *x, long *out);
extern void v_seg(long *a, long *b);
extern int isin(ui a);
extern void s_clear(void);
extern int s_save(void), s_rest(void);
extern void s_cross(int x, int y);
extern void s_xline(int x0, int y0, int x1, int y1);
extern void gsx_go(long *pb);
extern int k_get(void), k_shift(void), v_clip(long *p);
extern long k_ticks(void);
extern int s_scroll(int n);
extern void k_idle(void), k_bell(void), k_mode(int on), con_reset(void), con_puts(char *s), digs8(char *b, long v);
extern int m_ok(void), m_load(char *fcb);
extern void m_guard(void), m_end(void);
extern long vwin[4], vext[4];
extern int vmode, vhit, vclip, vn, vbuf[], mx, my, mbut;
extern char *memtop;
#define VM_DRAW 0
#define VM_HIT 1
#define VM_WIN 2
#define VM_EXT 3

/* cpmlib.s */
extern int dos_open(char *n, int m), dos_create(char *n, int a), dos_close(int h);
extern int dos_delete(char *n), dos_rename(char *o, char *n);
extern int progdrv, f_drv;      /* drive of the program (1 = A:, 0 = current); of the file f_open found */
extern long dos_read(int h, int n, char *b), dos_write(int h, int n, char *b);
extern int dos_sdta(char *b), dos_sfirst(char *n, int a), dos_snext(void);
extern int DOS_ERR;
extern char bigbuf[];

/* libgem */
extern double sin(double x), cos(double x), atan2(double y, double x), sqrt(double x);
extern double tan(double x), floor(double x), fabs(double x), atan(double x);

/* util.c */
extern int slen(char *s), scmp(char *a, char *b), sncmpi(char *a, char *b, int n);
extern int scmpi(char *a, char *b);
extern int up_(int c);
extern void scpy(char *d, char *s, int max), upper(char *s), bcopy_(char *d, char *s, long n);
extern void bzero_(char *d, long n);
extern double str2d(char **pp), p10(int n);
extern int isnum(char *s);
extern char *fmtd(char *b, double v, int prec), *fmti(char *b, long v);
extern int fmtf(char *b, char *f, int *ap);
extern void pr(char *fmt, ...);
extern double hyp(double x, double y), ang(double x, double y), norm(double a);
extern double dmin(double a, double b), dmax(double a, double b);
#define PI 3.14159265358979323846
#define RAD(a) ((a) * 0.017453292519943296)
#define DEG(a) ((a) * 57.295779513082321)

/* db.c */
extern char *arena, *aend, *atop;
extern ui ulev, umax;
extern int modified;
extern LAYER layer[];
extern BLOCK block[];
extern LTYPE ltype[];
extern STYLE style[];
extern VIEW view[];
extern int nlay, nblk, nsty, nview, clay, ccol, clt, csty;
extern ENT *inblk;
extern int vis(ENT *e);
extern ENT *e_new(int type, long bytes), *e_dup(ENT *e), *e_line(double x0, double y0, double x1, double y1);
extern void e_kill(ENT *e), e_show(ENT *e), e_drop(ENT *e), e_like(ENT *e, ENT *o);
extern void u_new(void), db_new(void);
extern int u_step(int dir);
extern int lay_find(char *n), lay_get(char *n), blk_find(char *n), blk_get(char *n), lt_find(char *n);
extern int sty_get(char *n);
extern ENT *first(void), *more(ENT *e);
#define EACH(e) for (e = first(); e; e = more(e))

/* view.c */
extern void s_text(int x, int y, char *s, int n, int att);
extern void v_font(int big), v_layout(void);
extern double vcx, vcy, vsc, vdir[3], vax[3], vay[3], lim[4];
extern VM vm0;
extern int dlok, fcol, vbad;
extern double textsz, gridsp[2], snapsp[2];
extern long freemem(void);
extern void t_just(ENT *e), v_grid(void);
extern int grid, snap, ortho, fill, qtext, blips, plan;
extern void v_set(void), v_dir(double x, double y, double z), v_init(void), v_open(void), v_close(void);
extern void v_flush(void), v_ent(ENT *e), v_regen(void), v_redraw(void), v_frame(void);
extern void v_temp(ENT *e, int black);
extern void v_kill(ENT *e), v_log(ENT *e), v_hilite(ENT *e, int on);
extern int v_ext(double *box);
extern void v_ident(VM *m), v_insert(VM *o, VM *n, ENT *e, int i, int j);
extern void v_wpt(double *p, long *out), v_unproj(int px, int py, double *p);
extern int v_pick(int x0, int y0, int x1, int y1, int mode, ENT **out, int max);
extern int v_loadshx(STYLE *s);
extern double v_textw(ENT *e);
extern int v_fontok(void);
extern void v_fillpoly(long *p, int n, int style, int col);
extern int dlfull;
extern int aci2ql(int c);
#define NHPAT 13
extern char *hpat[];

/* ui.c */
extern char ibuf[];             /* the last answer, as it was typed */
extern int inapos;
extern int textscr, coords, scripting, cancelled;
extern double lastpt[3];
extern int osmode, aperture, pickbox;
extern void u_puts(char *s), u_status(void), u_menu(char *page), u_graph(void), u_text(void);
extern void u_init(void), u_more(void), u_fresh(void);
extern int inmenu;
extern int u_key(void);         /* a key is waiting that means cancel? */
extern int getln(char *prompt, int flags, double *base, double *pt);
#define I_STR 1         /* blanks are text */
#define I_RECT 2        /* rubber rectangle from base, not a line */
#define I_NOPT 4        /* no point is wanted */
#define I_NORUB 8
#define I_NOORT 16
#define G_CAN (-1)
#define G_NUL 0
#define G_PT 1
#define G_STR 2
extern int getpt(char *prompt, double *base, double *pt);
extern int getrect(char *prompt, double *base, double *pt), oswords(char *s);
extern int getdist(char *prompt, double *base, double *v);
extern int getang(char *prompt, double *base, double *v);
extern int getnum(char *prompt, double *v), getint(char *prompt, int *v);
extern int getstr(char *prompt, char *b, int max);
extern int getkw(char *prompt, char *words);
extern int kw(char *words);
extern int parsept(char *s, double *pt);
extern int select_(ENT ***list);
extern ENT *pickone(char *prompt, double *pt);
extern double winp[4];
extern int wasx;
extern int script_open(char *name);
extern ENT *sel[];
extern int nsel, nprev;
extern void sel_off(void), prompt_(char *s);
#define MAXSEL 3000
extern void blip(double *p);

/* geom.c */
/* a segment, or an arc from a0, a1 degrees more (360 = circle) */
typedef struct { int arc; double x0, y0, x1, y1, cx, cy, r, a0, a1; } PRIM;
#define MAXPB 500
extern PRIM pbuf[MAXPB];
extern VERT pv[];
#define MAXPV 400
extern int prims(ENT *e, PRIM *p, int max);
extern int isect(PRIM *a, PRIM *b, double *out, int ext);
extern double nearest(PRIM *p, double x, double y, double *q);
extern int circ3(double *a, double *b, double *c, double *o, double *r);
extern int inarc(double a, double a0, double a1);
extern void bulge2arc(double x0, double y0, double x1, double y1, double b, PRIM *p);
extern int osnap(int mode, double *pt, double *base, int px, int py);
extern void xform(ENT *e, TR *t);
extern void tr_move(TR *t, double x, double y), tr_rot(TR *t, double x, double y, double deg);
extern void tr_scale(TR *t, double x, double y, double s), tr_mirror(TR *t, double *p, double *q);
#define OS_END 1
#define OS_MID 2
#define OS_CEN 4
#define OS_NOD 8
#define OS_QUA 16
#define OS_INT 32
#define OS_INS 64
#define OS_PER 128
#define OS_TAN 256
#define OS_NEA 512
#define OS_QUI 1024
#define OS_NON 2048

/* dxf.c */
extern int dxf_load(char *name, int merge), dxf_save(char *name);
extern int f_open(char *name), f_getc(void), f_create(char *name), f_close(void);
extern void f_close_r(void), rfont(char *d, char *s);
extern long f_read(char *b, int n);
extern int dwg_load(char *name);

/* plot.c: the lines and areas of view.c when "plotting" is on */
extern int plotting, plpen, plmask;
extern int pl_pen(int col);
extern void pl_poly(int *p, int n, int lt), pl_fill(int *p, int n, int style);
extern long labs_(long v);
extern int lst_ok(void);
extern void lst_out(int c), f_putc(int c), v_fix0(void), v_top(ENT *e);

/* the commands */
extern int tanc(PRIM *a, double *pa, PRIM *b, double *pb, double r, double *c);
extern void footof(PRIM *p, double *c, double *q);
extern int prim1(ENT *e, double *pt, PRIM *p);
extern ENT *mkarc(double cx, double cy, double r, double a0, double da);
extern ENT *mktext(double x, double y, double h, double rot, char *s, int a, int b);
extern ENT *mkpline(VERT *v, int n, int closed);
extern int flat(PRIM *p, double *o, int max, int rev);
/* draw.c edit.c cmds.c */
extern int docmd(char *name);
extern char dwgname[];
extern int quitting;
extern char *addext(char *name, char *ext);
