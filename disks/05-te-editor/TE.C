/*      TE.C - THIS IS A MODIFIED VERSION OF TE 1.73

        TE is by Miguel Garcia / FloppySoftware: github.com/MiguelVis/te
        (commit 95d1d33, 21 June 2023), GNU GPL 2 or later: COPYING.TXT.
        Changed in 2026 by the authors of cpm68kmac, and on 29 December
        2026 for CP/M-68K on the Sinclair QL:
        - te_ql.c in place of te_ansi.c: console and keys of the QL, 25
          lines, reverse video, configuration in C
        - temac.h in place of the headers of MESCC
        - pointers of 32 bits, no Z80 code, other comments, and other names
          where the first 7 letters were the same, for the Alcyon C compiler
        - all the modules in this file
        The original files, the changes and tools/te.py, which applies them:
        github.com/alvaroalea/QL_CPM68K, third_party/te and src/te.
*/
/*      te_ql.c

        Text editor.

        Adaptation for CP/M-68K on the Sinclair QL, made from the
        one of cpm68kmac for the Macintosh, made from te_ansi.c.

        Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware
        Copyright (c) 2026 the cpm68mac authors, and the authors of
        CP/M-68K for the QL (this adaptation, December 2026)

        This program is free software; you can redistribute it and/or modify it
        under the terms of the GNU General Public License as published by the
        Free Software Foundation; either version 2, or (at your option) any
        later version.

        This program is distributed in the hope that it will be useful,
        but WITHOUT ANY WARRANTY; without even the implied warranty of
        MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
        GNU General Public License for more details.

        You should have received a copy of the GNU General Public License
        along with this program; if not, write to the Free Software
        Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

        Usage:

        te [filename]

        Compilation:

        make te (tools/mksoft.py): tools/te.py prepares the sources for Alcyon C.

        Notes:

        The BIOS draws 25 lines of 80, with the sequences of the VT52 and the
        Heath H19. The keys are TE's own (TE_ANSI.CF), except:
        - the arrows move the cursor and CTRL+LEFT (DEL) deletes to the left,
          so ^H ^J ^K ^L are no longer free
        - ^G deletes to the right, ^Y the line or the block, ^Q runs a macro
        - F1 is ESC (menu), F2 or ^N finds, F3 or ^Z finds the next one, F4
          or ^_ goes to a line, F5 clears the clipboard (^T)
*/

/* Default configuration values
   ----------------------------
*/
#define CRT_002 25
#define CRT_001 80

/* Options
   -------
*/
#define OPT_Z80   0     /* no Z80 code */
#define OPT_LWORD 0     /* Go to word on the left */
#define OPT_RWORD 0     /* Go to word on the right */
#define OPT_FIND  1     /* Find string */
#define OPT_GOTO  1     /* Go to line # */
#define OPT_BLOCK 1     /* Block selection */
#define OPT_MACRO 1     /* Enable macros */

#define CRT_CAN_REV 1   /* reverse video */

/* Include main code
   -----------------
*/
/*	te.c

	Text editor.

	Main module.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Notes:

	Change TE_VERSION in 'te.h' as required, before compilation.

	Changes:

	29 Apr 2015 : Start working.
	02 May 2015 : Added Amstrad PCW version (te_pcw.c).
	03 May 2015 : Added K. Murakami's CP/M emulator for Win32 version (te_em1.c).
	04 May 2015 : Added te.h file. Added forced entry. Nice ruler with tab stops.
	07 May 2015 : While porting it to Pelles C & Windows 32 bit, it was discovered
	              collateral efects in 3 pieces of code. Recoded and marked below.
	              Solved bug in ReadFile() - characters > 0x7F caused 'bad
	              character' errors.
	              Added checking for filenames too long in command line.
	08 May 2015 : v1.00 : Added BackupFile().
	12 May 2015 : v1.01 : Now K_CUT copies the line to the clipboard before deleting it.
	14 May 2015 : v1.02 : Added support for word left & word right cursor movement.
	                      You must define K_LWORD and K_RWORD in your CRT_FILE
	                      to activate them.
	15 May 2015 : v1.03 : Modified getch & putch to getchr & putchr.
	31 Aug 2015 : v1.04 : Minor changes in comments and ReadLine().
	02 Jun 2016 : v1.05 : Minor changes.
	10 Jun 2016 : v1.06 : Screen optimizations in Menu(). Removed BOX_COL.
	                      Removed lp_max, box_cols, ps_fname, ps_lin_cur, ps_lin_now, ps_lin_max,
	                      ps_col_cur, ps_col_now, ps_col_max.
	14 Jun 2016 : v1.07 : Hack for SamaruX.
	05 Jul 2017 : v1.08 : Optimizations in NULL comparisons. Include CC_FGETS.
	24 Jan 2018 : v1.09 : Added find string and find next string commands.
	20 Feb 2018 : v1.10 : Added command to execute macro from file. Split te.c in modules. Added go to line #.
	                      Disable code for macros from strings, for now.
	22 Feb 2018 : v1.11 : Ask for confirmation only if changes were not saved.
	06 Jan 2019 : Included te_lines module and modified related functions. Added LoopCut(), LoopPaste().
	13 Jan 2019 : Included te_misc module. Minor changes.
	15 Jan 2019 : Added LoopBlkStart(), LoopBlkEnd(), LoopBlkUnset(), LoopCopy().
	18 Jan 2019 : Added K_DELETE, LoopDelete().
	19 Jan 2019 : Added LoopUp(), LoopDown().
	22 Jan 2019 : Added te_keys module. Added support for key bindings.
	27 Jan 2019 : Added support for macros.
	29 Jan 2019 : Added K_CLRCLP. Show clipboard status.
	30 Jan 2019 : Removed support for SamaruX.
	14 Feb 2019 : Added help items layout.
	24 Dec 2019 : Added support for line numbers.
	26 Dec 2019 : Now K_INTRO is K_CR, LoopIntro() is LoopCr().
	01 Mar 2020 : Added fe_forced.
	02 Mar 2020 : Added automatic indentation.
	08 Mar 2020 : Support for CRT_LONG.
	22 Dec 2020 : Add default filetype to macro filenames.
	30 Dec 2020 : Solved bug in LoopCr() - bad column position after line break.
	              Solved bug in LoopDelete() - did nothing if no selection, must delete current line.
				  Added LoopBlkEx(), LoopDeleteEx().
				  Added automatic list.
	04 Jan 2021 : Use configuration variables.
	22 Feb 2021 : Removed CRT_ROWS, CRT_COLS.
	04 Apr 2021 : Move key bindings to configuration. Remove customized key names.
	30 Jun 2021 : Get CP/M version. Adjust auto rows and columns configuration values.
	01 Jul 2021 : Check if macro is running to avoid auto-indentation and lists side effects.
	06 Jul 2021 : Optimize LoopCr(), LoopLeftDel(), LoopRightDel() a bit.
	25 Sep 2021 : Add editln variable. Use SysLineEdit() when editing.
	01 Nov 2021 : Added macro raw mode.
	18 Nov 2021 : Added mac_indent, mac_list for AutoIndent, AutoList macros.
	20 Nov 2021 : Added mac_sym for macros.

	Notes:

	See FIX-ME notes.
*/

/* Libraries
   ---------
*/
#define CC_FGETS
#define CC_FPUTS

/*	temac.h

	TE for CP/M-68K on the QL (from cpm68kmac): what MESCC's headers gave TE, for
	Alcyon C.  It replaces TE's #include <mescc.h>, <string.h>, <ctype.h>,
	<fileio.h> and <sprintf.h> (see tools/te.py).

	Copyright (c) 2026 the cpm68mac authors.  Part of the port of TE, by
	Miguel Garcia / FloppySoftware.

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.
*/

#include <stdio.h>
#include <ctype.h>

/* Alcyon has 16-bit ints but 32-bit pointers: a null pointer passed to a
   function has to be a long, and TE's arrays of line pointers are arrays
   of pointers, not of MESCC's 16-bit WORDs */
#undef NULL
#define NULL 0L
#define WORD char *
#define SIZE040 2
#define SIZE041 4

#define FILENAME_MAX 16		/* "15:A:FILENAME.TYP" less the user */

/* What the library returns that is not an int */
char *malloc(), *strcpy(), *strcat(), *strchr(), *fgets();
FILE *fopen();
long __BDOS();

/* Alcyon's toupper() and tolower() are macros that use their argument
   twice, and TE calls toupper(getchr()): functions, in te_mac.c */
#undef toupper
#undef tolower

#define remove unlink
#define bdos_a(fn, arg) ((int)__BDOS((fn), (long)(arg)))

/* TE's own functions that return pointers */
char *AllocMem(), *CurrentFile(), *GetKeyName(), *GetKeyWhat();

/* TE definitions
   --------------
*/
/*	te.h

	Text editor.

	Definitions.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	04 May 2015 : 1st version.
	12 May 2015 : v1.01
	14 May 2015 : v1.02
	15 May 2015 : v1.03
	31 Aug 2015 : v1.04
	02 Jun 2016 : v1.05 : CRT_FILE, CRT_ENGLISH, CRT_SPANISH, etc. are now out of this file.
	10 Jun 2016 : v1.06 : Removed BOX_COL. Added PS_FNAME, PS_INF, PS_LIN_CUR, PS_LIN_NOW,
	                      PS_LIN_MAX, PS_COL_CUR, PS_COL_NOW, PS_COL_MAX.
	14 Jun 2016 : v1.07 : Hack for SamaruX.
	05 Jul 2017 : v1.08
	24 Jan 2018 : v1.09
	20 Feb 2018 : v1.10 : Defines for copyright and macros.
	22 Feb 2018 : v1.11
	26 Dec 2018 : v1.12 : Added MAC_SEP.
	23 Jan 2019 : Added key function and character control codes. Added support for key binding.
	27 Jan 2019 : Added support for macros.
	29 Jan 2019 : Added K_CLRCLP. Show clipboard status on information line.
	30 Jan 2019 : Removed support for SamaruX.
	15 Feb 2019 : v1.13
	24 Dec 2019 : Added MAX_DIGITS.
	26 Dec 2019 : Now K_INTRO is K_CR.
	27 Dec 2019 : v1.20
	29 Feb 2020 : Adjust KEYS_MAX.
	01 Mar 2020 : Added OPT_CLANG. Set default options.
	02 Mar 2020 : Added OPT_INDENT.
	04 Mar 2020 : v1.30
	08 Mar 2020 : v1.40 : Added CRT_CAN_REV.
	22 Dec 2020 : Added MAC_FTYPE.
	31 Dec 2020 : Added OPT_LIST, LIST_CHRS, NUM_SEP. Added default values for layout characters.
	05 Jan 2021 : Remove MAX_DIGITS.
	14 Jan 2021 : Remove OPT_NUM, TAB_COLS.
	18 Jan 2021 : v1.50
	22 Feb 2021 : Remove CRT_COLS.
	22 Feb 2021 : v1.60
	04 Apr 2021 : Added K_CR_NAME, K_ESC_NAME.
	05 Apr 2021 : Move key defs. to te_keys.h.
	09 Jun 2021 : Remove RULER_TAB, RULER_CHR, SYS_LINE_SEP, NUM_SEP.
	30 Jun 2021 : Add CRT_DEF_ROWS, CRT_DEF_COLS.
	01 Jul 2021 : v1.70
	05 Jul 2021 : Added OPT_Z80.
	06 Jul 2021 : Added MAC_SYM_SIZ. Remove MAX_LINES.
	25 Sep 2021 : v1.71
	01 Nov 2021 : v1.72
	20 Nov 2021 : v1.73

	Notes:

	Change TE_VERSION as required, before compilation.
*/

/* Version
   -------
*/
#define VERSION "v1.73 / 20 Nov 2021 for CP/M"

/* Copyright
   ---------
*/
#define COPYRIGHT "(c) 2015-2021 Miguel Garcia / FloppySoftware"

/* Default options
   ---------------
*/
#ifndef CRT_002
#define CRT_002 24 /* Default screen rows */
#endif

#ifndef CRT_001
#define CRT_001 80 /* Default screen columns */
#endif

#ifndef OPT_Z80
#define OPT_Z80    1  /* Write some things as Z80 assembler */
#endif

#ifndef OPT_LWORD
#define OPT_LWORD  1  /* Go to word on the left */
#endif

#ifndef OPT_RWORD
#define OPT_RWORD  1  /* Go to word on the right */
#endif

#ifndef OPT_FIND
#define OPT_FIND   1  /* Find string */
#endif

#ifndef OPT_GOTO
#define OPT_GOTO   1  /* Go to line # */
#endif

#ifndef OPT_BLOCK
#define OPT_BLOCK  1  /* Block selection */
#endif

#ifndef OPT_MACRO
#define OPT_MACRO  1  /* Enable macros */
#endif

/* CRT defs.
   ---------
*/
#ifndef CRT_CAN_REV
#define CRT_CAN_REV 1
#endif

#ifndef CRT_LONG
#define CRT_LONG 1
#endif

/* Layout characters
   -----------------
*/
#if CRT_CAN_REV
#else
#ifndef BLOCK_CHR
#define BLOCK_CHR    '*'  /* Character to mark lines as selected, when CRT_CAN_REV == 0 */
#endif
#endif

/* More defs.
   ----------
*/
#define FORCED_MAX 128   /* Keyboard forced entry buffer size (for paste, tabs, etc.) */

#define FIND_MAX   32    /* Find string buffer size */

#define PS_ROW     0     /* Information position */
#define PS_FNAME   4     /* Filename - position in row */
#define PS_TXT     "--- | Lin:0000/0000/0000 Col:00/00 Len:00"  /* Information layout */
#define PS_INF     (cf_cols - 41)  /* Information layout - position in row */
#define PS_CLP     (cf_cols - 41)  /* Clipboard status */
#define PS_L035 (cf_cols - 31)  /* Current line # - position in row */
#define PS_L037 (cf_cols - 26)  /* How many lines # - position in row */
#define PS_L036 (cf_cols - 21)  /* Max. # of lines - position in row */
#define PS_C032 (cf_cols - 12)  /* Current column # - position in row */
#define PS_C034 (cf_cols -  2)  /* Line length - position in row */
#define PS_C033 (cf_cols -  9)  /* Max. line length - position in row */

#if CRT_LONG
#define BOX_ROW    2        /* Editor box position */
#else
#define BOX_ROW    1
#endif

#define getchr     GetKey   /* Get a character from the keyboard */
#define putchr     CrtOut   /* Print a character on screen */

#if OPT_MACRO

/* Macros
   ------
*/
#define MAC_START   '{'  /* Left delimiter for symbol names in macros */
#define MAC_END     '}'  /* Right delimiter for symbol names in macros */
#define MAC_SEP     ':'  /* Separator between symbol names and # of repeats */
#define MAC_ESCAPE  '\\' /* For escaped characters in macros */
#define MAC_022 10   /* Max. length of macro symbol name in characters */
#define MAC_023 11   /* MAC_SYM_MAX + '\0' */
#define MAC_FTYPE   ".m" /* Default filetype for macro files */

#endif

/*	te.h

	Text editor.

	Definitions.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	05 Apr 2021 : Moved from te.h.
	11 May 2021 : Remove default key names.
	
	Notes:

	This file is shared with TECF, the TE configuration tool.
*/

/* Key function codes
   ------------------
*/
#define K_UP	    1000
#define K_DOWN	    1001
#define K_LEFT	    1002
#define K_RIGHT	    1003
#define K_BEGIN	    1004
#define K_END	    1005
#define K_TOP       1006
#define K_BOTTOM    1007
#define K_PGUP	    1008
#define K_PGDOWN    1009
#define K_TAB       1010
#define K_CR	    1011
#define K_ESC	    1012
#define K_RDEL	    1013
#define K_LDEL      1014
#define K_CUT       1015
#define K_COPY      1016
#define K_PASTE     1017
#define K_DELETE    1018
#define K_CLRCLP    1019
#define K_FIND      1020
#define K_NEXT      1021
#define K_GOTO      1022
#define K_LWORD     1023
#define K_RWORD     1024
#define K_BLK_START 1025
#define K_BLK_END   1026
#define K_BLK_UNSET 1027
#define K_MACRO     1028

#define KEYS_MAX    29   /* Max. # of key bindings */

/* Control characters
   ------------------
*/
#define CTL_A 1
#define CTL_B 2
#define CTL_C 3
#define CTL_D 4
#define CTL_E 5
#define CTL_F 6
#define CTL_G 7
#define CTL_H 8
#define CTL_I 9
#define CTL_J 10
#define CTL_K 11
#define CTL_L 12
#define CTL_M 13
#define CTL_N 14
#define CTL_O 15
#define CTL_P 16
#define CTL_Q 17
#define CTL_R 18
#define CTL_S 19
#define CTL_T 20
#define CTL_U 21
#define CTL_V 22
#define CTL_W 23
#define CTL_X 24
#define CTL_Y 25
#define CTL_Z 26

#define ZERO  0
#define ESC   27
#define DEL   127

/* Operating system
   ----------------
*/
int cpm_ver;  /* CP/M version */

/* Array of text lines
   -------------------
*/
WORD *lp_arr; /* Text lines pointers array */
int   lp_now; /* How many lines are in the array */
int   lp_cur; /* Current line */
int   lp_chg; /* 0 if no changes are made */

/* Current line
   ------------
*/
char *ln_dat; /* Data buffer */
int   ln_max; /* Max. # of characters */

/* Clipboard & block selection
   ---------------------------
*/
#if OPT_BLOCK

int blk_start;   /* Start line # */
int blk_end;     /* End line # */
int blk_count;   /* # of lines */

WORD *clp_arr;   /* Multi-line */
int   clp_count; /* # of lines */

#else

char *clp_line;  /* Just one line */

#endif

/* Filename
   --------
*/
char file_name[FILENAME_MAX];

/* Editor box
   ----------
*/
int box_rows; /* Height in lines */
int box_shr;  /* Vertical   position of cursor in the box (0..box_rows - 1) */
int box_shc;  /* Horizontal position of cursor in the box (0..cf_cols - 1) */

/* Keyboard forced entry
   ---------------------
*/
int *fe_dat;   /* Data buffer */
int fe_now;    /* How many characters are now in the buffer */
int fe_set;    /* Set position */
int fe_get;    /* Get position */
int fe_forced; /* Flag: true if forced character on input */

/* System line
   -----------
*/
int sysln;    /* NZ when written - for Loop() */

/* Edit line
   ---------
*/
int editln;   /* NZ when editing line - for ErrLine() */

#if OPT_FIND

/* Find string
   -----------
*/
char find_str[FIND_MAX];

#endif

#if OPT_MACRO

/* Macros
   ------
*/
FILE *mac_fp;              /* FP for a file macro, or NULL */
/*char *mac_str;*/ /* Address for a string macro, or NULL */
int mac_raw;               /* NZ for raw mode */
unsigned char mac_indent;  /* Value of cf_indent */
unsigned char mac_list;    /* Value of cf_list */
char mac_sym[MAC_023]; /* Macro symbol */

#endif

/* Help items layout
   -----------------
*/
int help_items[] = {
	K_UP,        K_DOWN,    K_TAB,
	K_LEFT,      K_RIGHT,   K_CR,
	K_BEGIN,     K_END,     K_ESC,
	K_TOP,       K_BOTTOM,  K_MACRO,
	K_PGUP,      K_PGDOWN,  0,
	K_LWORD,     K_RWORD,   0,
	K_LDEL,      K_RDEL,    0,
	K_BLK_START, K_BLK_END, K_BLK_UNSET,
	K_CUT,       K_COPY,    K_PASTE,
	K_DELETE,    K_CLRCLP,  0,
	K_FIND,      K_NEXT,    K_GOTO,
	-1
};

/* TE modules
   ----------
*/
/*	te_ui.c

	Text editor.

	Configuration variables.

	Copyright (c) 2020-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	22 Oct 2020 : Start.
	22 Feb 2021 : Added screen rows and columns.
	04 Apr 2021 : Added key bindings.
	06 Apr 2021 : Added screen characters for various purposes.
	11 May 2021 : Default values.

	Notes:

	This file is shared with TECF, the TE configuration tool.
*/

/* Configuration variables
   -----------------------
*/
extern char cf_name[];
extern unsigned char cf_rows;
extern unsigned char cf_cols;
extern int cf_mx_lines;
extern unsigned char cf_tab_cols;
extern unsigned char cf_num;
extern unsigned char cf_clang;
extern unsigned char cf_indent;
extern unsigned char cf_list;
extern char cf_l051[];
extern char cf_cr_name[];
extern char cf_esc_name[];
extern unsigned char cf_keys[];
extern unsigned char cf_k050[];

extern unsigned char cf_r052;
extern unsigned char cf_r053;
extern unsigned char cf_vert_chr;
extern unsigned char cf_horz_chr;
extern unsigned char cf_lnum_chr;

extern unsigned int cf_start;
extern unsigned char cf_version;
extern int cf_bytes;

/*	te_ui.c

	Text editor.

	User interface.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	30 Jan 2018 : Extracted from te.c.
	22 Feb 2018 : Ask for confirmation only if changes were not saved. INTRO equals Y on confirmation.
	16 Jan 2019 : Modified Refresh() to show block selection. Added RefreshBlock().
	19 Jan 2019 : Added ShowFilename().
	23 Jan 2019 : Refactorized MenuHelp().
	30 Jan 2019 : Added putchrx().
	24 Dec 2019 : Modified some text messages. SysLineKey() is now SysLineCont(). Added support for numbered lines.
	26 Dec 2019 : Now K_INTRO is K_CR. Add SysLineWait(), SysLineBack().
	28 Feb 2020 : Minor changes.
	08 Mar 2020 : Support for CRT_LONG in menu, about and (ejem) help options.
	31 Dec 2020 : Use NUM_SEP instead of space to separate line numbers from text.
	04 Jan 2021 : Use configuration variables.
	22 Feb 2021 : Removed CRT_ROWS, CRT_COLS.
	04 Apr 2021 : Remove customized key names. Use key bindings from configuration.
	05 Apr 2021 : Adapt HELP to last changes.
	06 Apr 2021 : Use special screen characters from configuration instead of macros.
	08 Apr 2021 : Get adaptation (port) name from configuration.
	05 Jul 2021 : Support for OPT_Z80.
	25 Sep 2021 : Added SysLineEdit(). Fix URLs.
	01 Nov 2021 : Added menu option when macros are enabled: insert file.
*/

/* Read character from keyboard
   ----------------------------
*/
/* **************************** SEE #define
getchr()
{
	return GetKey();
}
******************************* */

/* Print character on screen
   -------------------------
*/
/* **************************** SEE #define
putchr(ch)
int ch;
{
	CrtOut(ch);
}
******************************* */

/* Print character on screen X times
   ---------------------------------
*/
#if OPT_Z80
/* putchrx(ch, n) */
/* int ch, n;     */
#else
putchrx(ch, n)
int ch, n;
{
	while(n--) {
		putchr(ch);
	}
}
#endif

/* Print string on screen
   ----------------------
*/
#if OPT_Z80
/* putstr(s) */
/* char *s;  */
#else
putstr(s)
char *s;
{
	while(*s)
		putchr(*s++);
}		
#endif		

/* Print string + '\n' on screen
   -----------------------------
*/
putln(s)
char *s;
{
	putstr(s); putchr('\n');
}

/* Print number on screen
   ----------------------
*/
putint(format, value)
char *format; int value;
{
	char r[7]; /* -12345 + ZERO */

	sprintf(r, format, value);

	putstr(r);
}

/* Print program layout
   --------------------
*/
Layout()
{
	int i, k, w;

	/* Clear screen */
	CrtC003();

	/* Header */
	putstr("te:");

	/* Information layout */
	CrtLocate(PS_ROW, PS_INF); putstr(PS_TXT);

	/* Max. # of lines */
	CrtLocate(PS_ROW, PS_L036); putint("%04d", cf_mx_lines);

	/* # of columns */
	CrtLocate(PS_ROW, PS_C033); putint("%02d", 1 + ln_max);

	/* Ruler */
#if CRT_LONG
	CrtLocate(BOX_ROW - 1, cf_num);

	w = cf_cols - cf_num;

	for(i = k = 0; i < w; ++i)
	{
		if(k++)
		{
			putchr(cf_r052);

			if(k == cf_tab_cols)
				k = 0;
		}
		else
			putchr(cf_r053);
	}

	/* System line separator */
	CrtLocate(cf_rows - 2, 0);

	putchrx(cf_horz_chr, cf_cols);
#endif
}

/* Print filename
   --------------
*/
ShowFilename()
{
	char *s;

	CrtLocate(PS_ROW, PS_FNAME);

	putstr((s = CurrentFile()));

	putchrx(' ', FILENAME_MAX - strlen(s) - 1);
}

/* Print message on system line
   ----------------------------
   Message can be NULL == blank line / clear system line.
*/
SysLine(s)
char *s;
{
	CrtC005(cf_rows - 1);

	if(s)
		putstr(s);

	/* Set flag for Loop() */
	sysln = 1;
}

/* Print message when editing
   --------------------------
*/
SysL046()
{
	SysLine(GetKeyName(K_ESC));	putstr(" = menu");
}

/* Print message on system line and wait
   for CR and / or ESC key press
   -------------------------------------
   Message can be NULL. Returns NZ if CR, else Z.
*/
SysL049(s, cr, esc)
char *s, *cr, *esc;
{
	int ch;

	SysLine(s);

	if(s)
		putstr(" (");

	if(cr)
	{
		putstr(GetKeyName(K_CR)); putstr(" = "); putstr(cr); putstr(", ");
	}

	if(esc)
	{
		putstr(GetKeyName(K_ESC)); putstr(" = "); putstr(esc);
	}

	if(s)
		putchr(')');

	putstr(": ");

	for(;;)
	{
		ch = getchr();

		if(cr && ch == K_CR)
			break;

		if(esc && ch == K_ESC)
			break;
	}

	SysLine(NULL);

	return (ch == K_CR);
}

/* Print message on system line and wait
   for ESC key press to CONTINUE
   -------------------------------------
   Message can be NULL.
*/
SysL045(s)
char *s;
{
	SysL049(s, NULL, "continue");
}

/* Print message on system line and wait
   for ESC key press to COMEBACK
   -------------------------------------
   Message can be NULL.
*/
SysL042(s)
char *s;
{
	SysL049(s, NULL, "back");
}

/* Print message on system line and wait
   for CONFIRMATION
   -------------------------------------
   Message can be NULL. Returns NZ if YES, else Z.
*/
SysL044(s)
char *s;
{
	return SysL049(s, "continue", "cancel");
}

/* Ask for a string
   ----------------
   Return NZ if entered, else Z.
*/
SysL048(what, buf, maxlen)
char *what, *buf; int maxlen;
{
	int ch;

	SysLine(what);
	putstr(" (");
	putstr(GetKeyName(K_ESC));
	putstr(" = cancel): ");

	ch = ReadLine(buf, maxlen);

	SysLine(NULL);

	if(ch == K_CR && *buf)
			return 1;

	return 0;
}

/* Ask for a filename
   ------------------
   Return NZ if entered, else Z.
*/
SysL047(fn)
char *fn;
{
	return SysL048("Filename", fn, FILENAME_MAX - 1);
}

/* Ask for confirmation on changes not saved
   -----------------------------------------
   Returns NZ if YES, else Z.
*/
SysL043()
{
	return SysL044("Changes will be lost!");
}

/* Read simple line
   ----------------
   Returns last character entered: INTRO or ESC.
*/
ReadLine(buf, width)
char *buf;
int width;
{
	int len;
	int ch;

	putstr(buf); len=strlen(buf);

	while(1)
	{
		switch((ch = getchr()))
		{
			case K_LDEL :
				if(len)
				{
					putchr('\b'); putchr(' '); putchr('\b');

					--len;
				}
				break;
			case K_CR :
			case K_ESC :
				buf[len] = 0;
				return ch;
			default :
				if(len < width && ch >= ' ')
					putchr(buf[len++] = ch);
				break;
		}
	}
}

/* Return name of current file
   ---------------------------
*/
char *CurrentFile()
{
	return (file_name[0] ? file_name : "-");
}

/* Clear the editor box
   --------------------
*/
ClearBox()
{
	int i;

	for(i = 0; i < box_rows; ++i)
		CrtC005(BOX_ROW + i);
}

/* Print centered text on the screen
   ---------------------------------
*/
CenterText(row, txt)
int row; char *txt;
{
	CrtLocate(row, (cf_cols - strlen(txt)) / 2);

	putstr(txt);
}

#if OPT_BLOCK

/* Refresh block selection in editor box
   -------------------------------------
   Set 'sel' to NZ for reverse print, else Z for normal print.
*/
Refr039(row, sel)
int row, sel;
{
	int i, line;

	line = GetFirstLine() + row;

	for(i = row; i < box_rows; ++i) {
		if(line >= blk_start) {
			if(line <= blk_end) {
#if CRT_CAN_REV
				CrtLocate(BOX_ROW + i, cf_num);
				CrtC004();

				if(sel) {
					CrtReverse(1);
				}

				putstr(lp_arr[line]);
				putchr(' ');

				if(sel) {

					CrtReverse(0);
				}
#else
				CrtLocate(BOX_ROW + i, cf_cols - 1); putchr(sel ? BLOCK_CHR : ' ');
#endif
			}
			else {
				break;
			}
		}

		++line;
	}
}

#endif

/* Refresh editor box
   ------------------
   Starting from box row 'row', line 'line'.
*/
Refresh(row, line)
int row, line;
{
	int i;
	char *format;

#if OPT_BLOCK

	int blk, sel;

	blk = (blk_count && blk_start <= GetLastLine() && blk_end >= GetFirstLine());
	sel = 0;

#endif

	if(cf_num) {
		format = "%?d";
		format[1] = '0' + cf_num - 1;
	}

	for(i = row; i < box_rows; ++i)
	{
		CrtC005(BOX_ROW + i);

		if(line < lp_now) {

			if(cf_num) {
						putint(format, line + 1);
						putchr(cf_lnum_chr);
			}

#if OPT_BLOCK

			if(blk) {
				if(line >= blk_start) {
					if(line <= blk_end) {
#if CRT_CAN_REV
						CrtReverse((sel = 1));
#else
						sel = 1;
#endif
					}
				}
			}

#endif

			putstr(lp_arr[line++]);

#if OPT_BLOCK

			if(sel) {
#if CRT_CAN_REV
				putchr(' ');

				CrtReverse((sel = 0));
#else
				sel = 0;

				CrtLocate(BOX_ROW + i, cf_cols - 1); putchr(BLOCK_CHR);
#endif
			}

#endif

		}
	}
}

/* Refresh editor box
   ------------------
*/
Refr038()
{
	Refresh(0, lp_cur - box_shr);
}

/* Show the menu
   -------------
   Return NZ to quit program.
*/
Menu()
{
	int run, row, stay, menu, ask;

	/* Setup some things */
	run = stay = menu = ask = 1;

	/* Loop */
	while(run)
	{
		/* Show the menu */
		if(menu)
		{
			row = BOX_ROW + 1;

			ClearBox();

			CenterText(row++, "OPTIONS");
			row++;
#if CRT_LONG
			CenterText(row++, "New");
			CenterText(row++, "Open");
			CenterText(row++, "Save");
			CenterText(row++, "save As");
#if OPT_MACRO
			CenterText(row++, "Insert");
#endif			
			CenterText(row++, "Help");
			CenterText(row++, "aBout te");
			CenterText(row  , "eXit te");
#else
#if OPT_MACRO
			CenterText(row++, "New     Open  Save      Save As");
			CenterText(row++, "Insert  Help  aBout te  eXit te");
#else
			CenterText(row++, "New   Open      Save     Save As");
			CenterText(row++, "Help  aBout te  eXit te         ");
#endif			
#endif
			menu = 0;
		}

		/* Ask for option */
		if(ask)
		{
			SysLine("Option (");
			putstr(GetKeyName(K_ESC));
			putstr(" = back): ");
		}
		else
		{
			ask = 1;
		}

		/* Do it */
		switch(toupper(getchr()))
		{
			case 'N'   : run = MenuNew(); break;
			case 'O'   : run = MenuOpen(); break;
			case 'S'   : run = Menu030(); break;
			case 'A'   : run = Menu031(); break;
#if OPT_MACRO
			case 'I'   : run = MenuInsert(); break;
#endif
			case 'B'   : MenuAbout(); menu = 1; break;
			case 'H'   : Menu028(); menu = 1; break;
			case 'X'   : run = stay = MenuExit(); break;
			case K_ESC : run = 0; break;
			default    : ask = 0; break;
		}
	}

	/* Clear editor box */
	ClearBox();

	SysLine(NULL);

	/* Return NZ to quit the program */
	return !stay;
}

/* Menu option: New
   ----------------
   Return Z to quit the menu.
*/
MenuNew()
{
	if(lp_chg)
	{
		if(!SysL043())
			return 1;
	}

	NewFile();

	return 0;
}

/* Menu option: Open
   -----------------
   Return Z to quit the menu.
*/
MenuOpen()
{
	char fn[FILENAME_MAX];

	if(lp_chg)
	{
		if(!SysL043())
			return 1;
	}

	fn[0] = 0;

	if(SysL047(fn))
	{
		if(ReadFile(fn))
			NewFile();
		else
			strcpy(file_name, fn);

		return 0;
	}

	return 1;
}

/* Menu option: Save
   -----------------
   Return Z to quit the menu.
*/
Menu030()
{
	if(!file_name[0])
		return Menu031();

	WriteFile(file_name);

	return 1;
}

/* Menu option: Save as
   --------------------
   Return Z to quit the menu.
*/
Menu031()
{
	char fn[FILENAME_MAX];

	strcpy(fn, file_name);

	if(SysL047(fn))
	{
		if(!WriteFile(fn))
			strcpy(file_name, fn);

		return 0;
	}

	return 1;
}

#if OPT_MACRO

/* Menu option: Insert
   -------------------
   Return Z to quit the menu.
*/
MenuInsert()
{
	char fn[FILENAME_MAX];

	fn[0] = 0;

	if(SysL047(fn))
	{
		return Macr026(fn, 1);
	}

	return 1;
}

#endif

/* Menu option: Help
   -----------------
*/
Menu028()
{
	int i, k;
	char *s;

	ClearBox();

	CrtLocate(BOX_ROW + 1, 0);

	putln("HELP:\n");

#if CRT_LONG

	for(i = 0; help_items[i] != -1; ++i) {

		/* 123456789012345 (15 characters) */
		/* BlkEnd     ^B^E */

		if((k = help_items[i])) {
			if(*(s = GetKeyWhat(k)) == '?') {
				k = 0;
			}
		}

		if(k) {
			putstr(s); putchrx(' ', 11 - strlen(s));

			k -= 1000;

			Menu029(cf_keys[k]);
			Menu029(cf_k050[k]);
		}
		else {
			putchrx(' ', 15);
		}

		if((i + 1) % 3) {
			putchr(' '); putchr(cf_vert_chr); putchr(' ');
		}
		else {
			putchr('\n');
		}
	}

#else

	putstr("Sorry, no help is available.");

#endif

	SysL042(NULL);
}

Menu029(ch)
int ch;
{
	if(ch) {
		if(ch < 32 || ch == 0x7F) {
			putchr('^'); putchr(ch != 0x7F ? '@' + ch : '?');
		}
		else {
			putchr(ch); putchr(' ');
		}
	}
	else {
		putchr(' '); putchr(' ');
	}
}

/* Menu option: About
   ------------------
*/
MenuAbout()
{
	int row;

#if CRT_LONG
	row = BOX_ROW + 1;

	ClearBox();

	CenterText(row++, "te - Text Editor");
	row++;
	CenterText(row++, VERSION);
	row++;
	CenterText(row++, "Configured for");
	CenterText(row++, cf_name);
	row++;
	CenterText(row++, COPYRIGHT);
	row++;
	CenterText(row++, "http://www.floppysoftware.es");
	CenterText(row++, "https://cpm-connections.blogspot.com");
	CenterText(row  , "floppysoftware@gmail.com");
#else
	row = BOX_ROW;

	ClearBox();

	CenterText(row++, "te - Text Editor");
	CenterText(row++, VERSION);
	CenterText(row++, "Configured for");
	CenterText(row++, cf_name);
	CenterText(row++, COPYRIGHT);
	CenterText(row++, "www.floppysoftware.es");
#endif

	SysL042(NULL);
}

/* Menu option: Quit program
   -------------------------
*/
MenuExit()
{
	if(lp_chg)
	{
		return !SysL043();
	}

	/* Quit program */
	return 0;
}

/*	te_file.c

	Text editor.

	File I/O.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	30 Jan 2018 : Extracted from te.c.
	22 Feb 2018 : Check for buffer changes.
	09 Jan 2018 : Optimize ReadFile().
	16 Jan 2019 : Added support for block selection.
	19 Jan 2019 : Optimize WriteFile().
	04 Jan 2021 : Use configuration variables.
*/

/* Reset lines array
   -----------------
*/
ResetLines()
{
	int i;

	FreeArray(lp_arr, cf_mx_lines, 0);

	lp_cur = lp_now = lp_chg = box_shr = box_shc = 0;

#if OPT_BLOCK

	blk_start = blk_end = -1;
	blk_count = 0;

#endif

}

/* New file
   --------
*/
NewFile()
{
	/* Free current contents */
	ResetLines();

	/* No filename */
	file_name[0] = '\0';

	/* Build first line */
	InsertLine(0, NULL);
}

/* Read text file
   --------------
   Returns NZ on error.
*/
ReadFile(fn)
char *fn;
{
	FILE *fp;
	int ch, code, len, i, tabs, rare;
	unsigned char *p;

	/* Free current contents */
	ResetLines();

	/* Setup some things */
	code = tabs = rare = 0;

	/* Open the file */
	SysLine("Reading file... ");

	if(!(fp = fopen(fn, "r")))
	{
		ErrL008(); return -1;
	}

	/* Read the file */
	for(i = 0; i < 32000; ++i)
	{
		if(!fgets(ln_dat, ln_max + 2, fp)) /* ln_max + CR + ZERO */
			break;

		if(lp_now == cf_mx_lines)
		{
			ErrL009(); ++code; break;
		}

		len = strlen(ln_dat);

		if(ln_dat[len - 1] == '\n')
			ln_dat[--len] = 0;
		else if(len > ln_max)
		{
			ErrL006(); ++code; break;
		}

		if(!(lp_arr[lp_now] = AllocMem(len + 1)))
		{
			++code; break;
		}

		p = strcpy(lp_arr[lp_now++], ln_dat);

		/* Change TABs to SPACEs, and check characters */
		/*while((ch = (*p & 0xFF))) */
		while((ch = *p))
		{
			if(ch < ' ')
			{
				if(ch == '\t')
				{
					*p = ' '; ++tabs;
				}
				else
				{
					*p = '?'; ++rare;
				}
			}

			++p;
		}
	}

	/* Close the file */
	fclose(fp);

	/* Check errors */
	if(code)
		return -1;

	/* Check if empty file */
	if(!lp_now)
	{
		/* Build first line */
		InsertLine(0, NULL);
	}

	/* Check TABs */
	if(tabs)
		ErrLine("Tabs changed to spaces");

	/* Check rare chars. */
	if(rare)
		ErrLine("Illegal characters changed to '?'");

	/* Success */
	return 0;
}

/* Backup the previous file with the same name
   -------------------------------------------
   Return NZ on error.
*/
BackupFile(fn)
char *fn;
{
	FILE *fp;
	char *bkp;

	/* Check if file exists */
	/*if((fp = fopen(fn, "r")) != NULL) */
	if((fp = fopen(fn, "r")))
	{
		fclose(fp);

		bkp = "te.bkp";

		/* Remove the previous backup file, if exists */
		remove(bkp);

		/* Rename the old file as backup */
		rename(fn, bkp);
	}
}

/* Write text file
   ---------------
   Returns NZ on error.
*/
WriteFile(fn)
char *fn;
{
	FILE *fp;
	int i;

	SysLine("Writing file... ");

	/* Backup old file */
	BackupFile(fn);

	/* Open the file */

	if(!(fp = fopen(fn, "w")))
	{
		ErrL008(); return -1;
	}

	/* Write the file */
	for(i = 0; i < lp_now; ++i)
	{
		if(fputs(lp_arr[i], fp) == EOF || fputc('\n', fp) == EOF) {

			fclose(fp); remove(fn);

			ErrLine("Can't write");

			return -1;
		}
	}

	/* Close the file */
	if(fclose(fp) == EOF)
	{
		remove(fn);

		ErrLine("Can't close");

		return -1;
	}

	/* Success */
	return (lp_chg = 0);
}

/*	te_keys.c

	Text editor.

	Key bindings.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	22 Jan 2019 : Start.
	23 Jan 2019 : Added GetKeyWhat().
	29 Jan 2019 : Added K_CLRCLP.
	26 Dec 2019 : Now K_INTRO is K_CR. Add GetKeyName().
	04 Apr 2021 : Remove customized key names. Use key bindings from configuration.
	11 May 2021 : Update keys purposes.
	10 Jul 2021 : Remove SetKey().
*/

/* Return key name
   ---------------
*/
char *GetKeyName(key)
int key;
{
	switch(key)
	{
		case K_CR:  return cf_cr_name;
		case K_ESC: return cf_esc_name;
	}
	
	return "?";
}

/* Return key purpose
   ------------------
*/
char *GetKeyWhat(key)
int key;
{
	/* Max. length of 8 chars., see MenuHelp() */
	 
	switch(key)
	{
		case K_UP:      return "Up";
		case K_DOWN:    return "Down";
		case K_LEFT:    return "Left";
		case K_RIGHT:   return "Right";
		case K_BEGIN:   return "Begin";
		case K_END:     return "End";
		case K_TOP:     return "Top";
		case K_BOTTOM:  return "Bottom";
		case K_PGUP:    return "PgUp";
		case K_PGDOWN:  return "PgDown";
		case K_TAB:     return "Indent";
		case K_CR:      return "NewLine";
		case K_ESC:     return "Escape";
		case K_RDEL:    return "DelRight";
		case K_LDEL:    return "DelLeft";
		case K_CUT:     return "Cut";
		case K_COPY:    return "Copy";
		case K_PASTE:   return "Paste";
		case K_DELETE:  return "Delete";
		case K_CLRCLP:  return "ClearClip";
#if OPT_FIND
		case K_FIND:    return "Find";
		case K_NEXT:    return "FindNext";
#endif
#if OPT_GOTO
		case K_GOTO:    return "GoLine";
#endif
#if OPT_LWORD
		case K_LWORD:   return "WordLeft";
#endif
#if OPT_RWORD
		case K_RWORD:   return "WordRight";
#endif
#if OPT_BLOCK
		case K_BLK_START:  return "BlockStart";
		case K_BLK_END:    return "BlockEnd";
		case K_BLK_UNSET:  return "BlockUnset";
#endif
#if OPT_MACRO
		case K_MACRO:   return "Macro";
#endif
	}

	return "?";
}

/* Return key from keyboard, according to key bindings
   ---------------------------------------------------
*/
GetKey()
{
	int c, x, i, k;

	c = CrtIn();

	if(c > 31 && c != 127) {
		return c;
	}

	for(i = 0; i < KEYS_MAX; ++i) {
		if(cf_keys[i]) {
			if(c == cf_keys[i]) {
				if(cf_k050[i]) {
					x = toupper(CrtIn());
					
					/* TODO: try to optimize the following */

					for(k = i; k < KEYS_MAX; ++k) {
						if(c == cf_keys[k]) {
							if(x == cf_k050[k]) {
								return k + 1000;
							}
						}
					}
					break;
				}
				else {
					return i + 1000;
				}
			}
		}
	}

	return '?';
}

/*	te_edit.c

	Text editor.

	Edit line.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	30 Jan 2018 : Extracted from te.c.
	04 Feb 2018 : Support for macros. Go to line #.
	22 Feb 2018 : Check for buffer changes.
	26 Dec 2018 : Use TAB_COLS instead of 8.
	06 Jan 2019 : Speed improvements. Now cut deletes the line. Now paste inserts a new line before the current one.
	08 Jan 2019 : BfEdit() now uses ModifyLine().
	13 Jan 2019 : Minor optimizations.
	18 Jan 2019 : Unselect block if needed.
	18 Jan 2018 : Added K_DELETE.
	27 Jan 2019 : Added support for macros.
	29 Jan 2019 : Added K_CLRCLP.
	24 Dec 2019 : Added support for line numbers.
	26 Dec 2019 : Now K_INTRO is K_CR.
	01 Mar 2020 : Added CLANG support. Set fe_forced flag in ForceGetCh().
	04 Jan 2021 : Use configuration variables.
	25 Sep 2021 : Ignore '\0' characters comming from macro comments. Use editln variable.
*/

/* Edit current line
   -----------------
   Returns last character entered.
*/
BfEdit()
{
	int i, ch, len, run, upd_lin, upd_col, upd_now, upd_cur, spc, old_len;
	char *buf;
	
	/* Tell we are editing */
	editln = 1;

	/* Get current line contents */
	strcpy(ln_dat, lp_arr[lp_cur]);

	/* Setup some things */
	len = old_len = strlen(ln_dat);

	run = upd_col = upd_now = upd_cur = 1; upd_lin = spc = 0;

	/* Adjust column position */
	if(box_shc > len)
		box_shc = len;

	/* Loop */
	while(run)
	{
		/* Print line? */
		if(upd_lin)
		{
			upd_lin = 0;

			putstr(ln_dat + box_shc);

			/* Print a space? */
			if(spc)
			{
				putchr(' '); spc = 0;
			}
		}

		/* Print length? */
		if(upd_now)
		{
			upd_now = 0;

			CrtLocate(PS_ROW, PS_C034); putint("%02d", len);
		}

		/* Print column #? */
		if(upd_col)
		{
			upd_col = 0;

			CrtLocate(PS_ROW, PS_C032); putint("%02d", box_shc + 1);
		}

		/* Locate cursor? */
		if(upd_cur)
		{
			upd_cur = 0;

			CrtLocate(BOX_ROW + box_shr, box_shc + cf_num);
		}

		/* Get character and do action */
#if OPT_MACRO
		while((ch = ForceGetCh()) == 0)
			;
#else
		ch = ForceGetCh();
#endif

#if OPT_BLOCK

		/* Unselect block if needed: don't check blk_count, we want to unselect start and / or end block selection */
		if(blk_start != -1 || blk_end != -1) {
			if(ch < 1000) {
				upd_cur = 1;
			}
			else {
				switch(ch)
				{
					case K_CR :
					case K_TAB :
					case K_LDEL :
					case K_RDEL :
					case K_PASTE :
					case K_MACRO :
						upd_cur = 1;
						break;
				}
			}

			if(upd_cur) {
				Loop014();

				CrtLocate(BOX_ROW + box_shr, box_shc + cf_num);

				upd_cur = 0;
			}
		}

#endif

		if(ch < 1000)
		{
			if(len < ln_max)
			{
				putchr(ch);

				for(i = len; i > box_shc; --i)
				{
					ln_dat[i] = ln_dat[i - 1];
				}

				ln_dat[box_shc++] = ch; ln_dat[++len] = 0;

				++upd_lin; ++upd_now; ++upd_col;

				if(cf_clang) {
#if OPT_MACRO
					if(!Macr027())
					{
#endif
						switch(ch)
						{
							case '[' : Forc010(len, ']'); break;
							case '{' : Forc010(len, '}'); break;
							case '(' : Forc010(len, ')'); break;
							case '"' : Forc010(len, '"'); break;
							case '\'' : Forc010(len, '\''); break;
							case '*' : if(box_shc > 1 && ln_dat[box_shc - 2] == '/' && len + 1 < ln_max) { ForceStr("*/"); ForceCh(K_LEFT); ForceCh(K_LEFT);} break;
						}
#if OPT_MACRO
					}
#endif
				}
			}

			++upd_cur;
		}
		else
		{
			/* Note: This function does preliminary checks in some
			   keys for Loop(), to avoid wasted time. */
			switch(ch)
			{
				case K_LEFT :    /* Move one character to the left -------- */
					if(box_shc)
					{
						--box_shc; ++upd_col;
					}
					else if(lp_cur)
					{
						box_shc = 9999 /* strlen(lp_arr[lp_cur - 1]) */ ;

						ch = K_UP;

						run = 0;
					}
					++upd_cur;
					break;
				case K_RIGHT :   /* Move one character to the right ------- */
					if(box_shc < len)
					{
						++box_shc; ++upd_col;
					}
					else if(lp_cur < lp_now - 1)
					{
						ch = K_DOWN;

						box_shc = run = 0;
					}
					++upd_cur;
					break;
				case K_LDEL :   /* Delete one character to the left ------- */
					if(box_shc)
					{
						strcpy(ln_dat + box_shc - 1, ln_dat + box_shc);

						--box_shc; --len; ++upd_now; ++upd_lin; ++spc; ++upd_col;

						putchr('\b');
					}
					else if(lp_cur)
						run = 0;
					++upd_cur;
					break;
				case K_RDEL :   /* Delete one character to the right ----- */
					if(box_shc < len)
					{
						strcpy(ln_dat + box_shc, ln_dat + box_shc + 1);

						--len; ++upd_now; ++upd_lin; ++spc;
					}
					else if(lp_cur < lp_now -1)
						run = 0;
					++upd_cur;
					break;
				case K_UP :     /* Up one line --------------------------- */
					if(lp_cur)
						run = 0;
					++upd_cur;
					break;
				case K_DOWN :   /* One line down ------------------------- */
					if(lp_cur < lp_now - 1)
						run = 0;
					++upd_cur;
					break;
#if OPT_BLOCK
				case K_BLK_START : /* Set block start -------------------- */
				case K_BLK_END :   /* Set block end ---------------------- */
				case K_BLK_UNSET : /* Unset block  ----------------------- */
#endif

#if OPT_GOTO
				case K_GOTO :  /* Go to line # -------------------------- */
#endif

#if OPT_MACRO
				case K_MACRO :  /* Execute macro from file -------------- */
#endif
				case K_COPY :   /* Copy block/line to the clipboard ------ */
				case K_CUT :    /* Copy and delete block/line ------------ */
				case K_PASTE :  /* Paste clipboard before the current line */
				case K_DELETE : /* Delete block/line --------------------- */
				case K_CLRCLP : /* Clear the clipboard ------------------- */
				case K_ESC :    /* Escape: Show the menu ----------------- */
				case K_CR :     /* Insert CR (split the line) ------------ */
					run = 0;
					break;
				case K_PGUP :   /* Page up ------------------------------- */
				case K_TOP :    /* Document top -------------------------- */
					if(lp_cur || box_shc)
						run = 0;
					++upd_cur;
					break;

				case K_PGDOWN : /* Page down ----------------------------- */
				case K_BOTTOM : /* Document bottom ----------------------- */
					if(lp_cur < lp_now - 1 || box_shc != len)
						run = 0;
					++upd_cur;
					break;

				case K_BEGIN :  /* Begin of line ------------------------- */
					if(box_shc)
					{
						box_shc = 0; ++upd_col;
					}
					++upd_cur;
					break;
				case K_END :    /* End of line --------------------------- */
					if(box_shc != len)
					{
						box_shc = len; ++upd_col;
					}
					++upd_cur;
					break;
				case K_TAB :    /* Insert TAB (spaces) ------------------- */
					i = cf_tab_cols - box_shc % cf_tab_cols;

					while(i--)
					{
						if(ForceCh(' '))
							break;
					}
					break;
#if OPT_LWORD
				case K_LWORD :  /* Move one word to the left ------------ */

					if(box_shc)
					{
						/* Skip the current word if we are at its begining */
						if(ln_dat[box_shc] != ' ' && ln_dat[box_shc - 1] == ' ')
							--box_shc;

						/* Skip spaces */
						while(box_shc && ln_dat[box_shc] == ' ')
							--box_shc;

						/* Find the beginning of the word */
						while(box_shc && ln_dat[box_shc] != ' ')
						{
							/* Go to the beginning of the word */
							if(ln_dat[--box_shc] == ' ')
							{
								++box_shc; break;
							}
						}

						++upd_col;
					}

					++upd_cur;

					break;
#endif

#if OPT_RWORD
				case K_RWORD :  /* Move one word to the right ----------- */

					/* Skip current word */
					while(ln_dat[box_shc] && ln_dat[box_shc] != ' ')
						++box_shc;

					/* Skip spaces */
					while(ln_dat[box_shc] == ' ')
						++box_shc;

					++upd_col; ++upd_cur;

					break;
#endif

#if OPT_FIND
				case K_FIND :   /* Find string -------------------------- */
					run = 0;
					break;

				case K_NEXT :   /* Find next string --------------------- */
					if(find_str[0])
						run = 0;
					break;
#endif

			}
		}
	}

	/* Update changes if any */

	if(len == old_len)
	{
		/* Check for changes */
		if(memcmp(lp_arr[lp_cur], ln_dat, len))
		{
			/* Update the changes */
			strcpy(lp_arr[lp_cur], ln_dat);

			/* Changes are not saved */
			lp_chg = 1;
		}
	}
	else {
		ModifyLine(lp_cur, ln_dat); /* FIX-ME: Re-print the line with old contents in case of error? */

		/* Changes are not saved */
		lp_chg = 1;
	}
	
	/* Tell we are not editing */
	editln = 0;

	/* Return last character entered */
	return ch;
}

/* Add a character to forced entry buffer
   --------------------------------------
   Return Z on success, NZ on failure.
*/
ForceCh(ch)
int ch;
{
	if(fe_now < FORCED_MAX)
	{
		++fe_now;

		if(fe_set == FORCED_MAX)
			fe_set = 0;

		fe_dat[fe_set++] = ch;

		return 0;
	}

	return -1;
}

/* Add a string to forced entry buffer
   -----------------------------------
   Return Z on success, NZ on failure.
*/
ForceStr(s)
char *s;
{
	while(*s)
	{
		if(ForceCh(*s++))
			return -1;
	}

	return 0;
}

/* Return character from forced entry buffer, or keyboard
   ------------------------------------------------------
*/
ForceGetCh()
{
	if(fe_now)
	{
		--fe_now;

		if(fe_get == FORCED_MAX)
			fe_get = 0;

		fe_forced = 1;

		return fe_dat[fe_get++];
	}

#if OPT_MACRO

	if(Macr027()) {
		Macr024();

		if(fe_now) {
			return ForceGetCh();
		}
	}

#endif

	fe_forced = 0;

	return getchr();
}

/* Single character completion for C language, etc.
   ------------------------------------------------
*/
Forc010(len, ch)
int len, ch;
{
	if(!fe_forced)
	{
		if(len < ln_max)
		{
			ForceCh(ch); ForceCh(K_LEFT);
		}
	}
}

/*	te_lines.c

	Text editor.

	Operations with text lines.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	06 Jan 2019 : Extracted from te.c.
	07 Jan 2019 : Added InsertLine(), AppendLine(), SplitLine(), DeleteLine(), JoinLines().
	08 Jan 2019 : Added SetLine(), ModifyLine(), ClearLine(). Modified InsertLine().
	04 Jan 2021 : Use configuration variables.
*/

/* Return line # of first line printed on the editor box
   -----------------------------------------------------
*/
GetFirstLine()
{
	return lp_cur - box_shr;
}

/* Return line # of last line printed on the editor box
   ----------------------------------------------------
*/
GetLastLine()
{
	int last;

	last = GetFirstLine() + box_rows - 1;

	return last >= lp_now - 1 ? lp_now - 1 : last; /* min(lp_now - 1, last) */
}

/* Set text in line #
   ------------------
   Set 'text' to NULL for empty lines. Return NZ on success, else Z.
*/
SetLine(line, text, insert)
int line; char *text; int insert;
{
	char *p;
	int i;
	
	if(insert && lp_now >= cf_mx_lines) {
		ErrL009();
		
		return 0;
	}

	if(!text) {
		text = "";
	}

	if((p = AllocMem(strlen(text) + 1))) {
		if(insert) {
			for(i = lp_now; i > line; --i) {
				lp_arr[i] = lp_arr[i - 1];
			}

			++lp_now;
		}
		else {
			if(lp_arr[line]) {
				free(lp_arr[line]);
			}
		}

		lp_arr[line] = strcpy(p, text);

		return 1;
	}

	return 0;
}

/* Modify text in line #
   ---------------------
	Set 'text' to NULL for empty lines. Return NZ on success, else Z.
*/

ModifyLine(line, text)
int line; char *text;
{
	return SetLine(line, text, 0);
}

/* Clear text in line #
   --------------------
   Return NZ on success, else Z.
*/

ClearLine(line)
int line;
{
	return ModifyLine(line, NULL);
}

/* Insert new line before line #
   -----------------------------
   Set 'text' to NULL for empty lines. Return NZ on success, else Z.
*/
InsertLine(line, text)
int line; char *text;
{
	return SetLine(line, text, 1);
}

/* Append new line after line #
   -----------------------------
   Set 'text' to NULL for empty lines. Return NZ on success, else Z.
*/
AppendLine(line, text)
int line; char *text;
{
	return InsertLine(line + 1, text);
}

/* Split line # into two lines
   ---------------------------
   Return NZ on success, else Z.
*/
SplitLine(line, pos)
int line, pos;
{
	char *p, *p2;

	if((p = AllocMem(pos + 1))) {
		if(AppendLine(line, lp_arr[line] + pos)) {

			/* We don't have strncpy() nor arrays of pointers yet, then... */
			p2 = lp_arr[line];

			p2[pos] = '\0';

			strcpy(p, p2);

			free(p2);

			lp_arr[line] = p;

			return 1;
		}

		free(p);
	}

	return 0;
}

/* Delete line #
   -------------
   Return NZ on success, else Z.
*/
DeleteLine(line)
int line;
{
	int i;

	free(lp_arr[line]);

	--lp_now;

	for(i = line; i < lp_now; ++i) {
		lp_arr[i] = lp_arr[i + 1];
	}

	lp_arr[lp_now] = NULL;

	return 1;
}

/* Join two consecutive lines
   --------------------------
   Return NZ on success, else Z.
*/
JoinLines(line)
int line;
{
	char *p, *p1, *p2;
	int s1, s2;

	p1 = lp_arr[line];
	p2 = lp_arr[line + 1];

	s1 = strlen(p1);
	s2 = strlen(p2);

	if(s1 + s2 <= ln_max) {
		if((p = AllocMem(s1 + s2 + 1))) {

			/*
			strcpy(p, p1); strcat(p, p2);

			lp_arr[line] = p;
			*/

			/* */
			lp_arr[line] = strcat(strcpy(p, p1), p2);
			/* */

			/*lp_arr[line] = strcpy(strcpy(p, p1) + s1, p2);  FIXME - What's wrong with this? */

			free(p1);

			DeleteLine(line + 1);

			return 1;
		}
	}

	return 0;
}

/*	te_misc.c

	Miscelaneous tools and functions.

	Operations with text lines.

	Copyright (c) 2015-2019 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	13 Jan 2019 : Added AllocMem().
	19 Jan 2019 : Added FreeArray().
	30 Jan 2019 : Added MatchStr().
*/

/* Allocate memory
   ---------------
   Shows error message on failure. Returns same values as malloc(),
*/
char *AllocMem(bytes)
unsigned int bytes;
{
	char *p;

	if(!(p = malloc(bytes))) {
		ErrL007();
	}

	return p;
}

/* Free array
   ----------
   Deallocate array memory.
*/
FreeArray(arr, count, flag)
WORD *arr; int count, flag;
{
	int i;

	for(i = 0; i < count; ++i) {
		if(arr[i]) {
			free(arr[i]);

			arr[i] = NULL;
		}
	}

	if(flag) {
		free(arr);
	}

	return NULL;
}

#if OPT_MACRO

/* Test if two strings are equal
   -----------------------------
*/
MatchStr(s1, s2)
char *s1, *s2;
{
	return !strcmp(s1, s2);
}

#endif

/*	te_error.c

	Text editor.

	Errors.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	30 Jan 2018 : Extracted from te.c.
	25 Sep 2021 : Restore system message and cursor position when editing in ErrLine().
*/

/* Print error message and wait for a key press
   --------------------------------------------
*/
ErrLine(s)
char *s;
{
	SysL045(s);
	
	/* Restore system message and cursor position when editing */
	if(editln)
	{
		SysL046();
		
		sysln = 0;
		
		CrtLocate(BOX_ROW + box_shr, box_shc + cf_num);
	}
}

/* No memory error
   ---------------
*/
ErrL007()
{
	ErrLine("Not enough memory");
}

/* Line too long error
   -------------------
*/
ErrL006()
{
	ErrLine("Line too long");
}

/* Can't open file error
   ---------------------
*/
ErrL008()
{
	ErrLine("Can't open");
}

/* Too many lines error
   --------------------
*/
ErrL009()
{
	ErrLine("Too many lines");
}

#if OPT_MACRO

/*	te_macro.c

	Text editor.

	Macros.

	Copyright (c) 2015-2021 Miguel Garcia / FloppySoftware

	This program is free software; you can redistribute it and/or modify it
	under the terms of the GNU General Public License as published by the
	Free Software Foundation; either version 2, or (at your option) any
	later version.

	This program is distributed in the hope that it will be useful,
	but WITHOUT ANY WARRANTY; without even the implied warranty of
	MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
	GNU General Public License for more details.

	You should have received a copy of the GNU General Public License
	along with this program; if not, write to the Free Software
	Foundation, 675 Mass Ave, Cambridge, MA 02139, USA.

	Changes:

	30 Jan 2018 : Extracted from te.c.
	20 Feb 2018 : Disable code for macros from strings, for now.
	26 Dec 2018 : Allow # of repeats in macros - ie {up:12}. Rename MacroGetCh() to MacroGet().
	29 Dec 2018 : Added MacroRunning().
	26 Dec 2019 : Now K_INTRO is K_CR.
	01 Jul 2021 : Change macro symbol names to match key bindings names.
	06 Jul 2021 : Optimize MacroGet() a bit.
	25 Sep 2021 : Added MacroIsCmdChar(). Allow comments as {# comment}. Send '\0' from MacroStop().
	01 Nov 2021 : Modified MacroRunFile() to set raw mode and return success / error flag.
	              Modified MacroGetRaw() and MacroGet() to support raw mode.
				  Check in MacroGetRaw() for illegal characters.
	18 Nov 2021 : Added {AutoIndent}, {AutoList}.
	20 Nov 2021 : Added MatchSym().
*/

/* Run a macro from file
   ---------------------
   Returns NZ on error.
*/
Macr026(fname, raw)
char *fname;
int raw;
{
	if(!(mac_fp = fopen(fname, "r")))
	{
		ErrL008();
		
		return -1;
	}
	
	mac_raw = raw;
	
	/* Reset auto-indentation and auto-list */
	mac_indent = cf_indent;
	mac_list = cf_list;
	
	cf_indent = cf_list = 0;
	
	return 0;
}

/* Run a macro from string
   -----------------------
*/
/*
MacroRunStr(s)
char *s;
{
	mac_str = s;
}
*/

/* Tell if a macro is running
   --------------------------
*/
Macr027()
{
	return mac_fp != NULL /* || mac_str != NULL */;
}

/* Stop a macro
   ------------
*/
MacroStop()
{
	if(mac_fp)
	{
		fclose(mac_fp);
	}

	mac_fp = /*mac_str =*/ NULL;
	
	/* Restore auto-indentation and auto-list */
	cf_indent = mac_indent;
	cf_list = mac_list;

	/* Flag end of input */
	ForceCh('\0');
}

/* Read raw character from macro input
   -----------------------------------
*/
Macr025()
{
	int ch;

	if(mac_fp)
	{
		if(mac_raw)
		{
			/* Raw mode - translate some control chars. */
			switch(ch = fgetc(mac_fp))
			{
				case '\n' : ch = K_CR; break;
				case '\t' : ch = ' '; break;
			}
		}
		else
		{
			/* Normal mode: ignore new-lines */
			while((ch = fgetc(mac_fp)) == '\n')
				;
		}

		if(ch != EOF)
		{
			/* Translate control chars. */
			if(ch < 32 || ch == 127)
			{
				ch = '?';
			}
			
			return ch;
		}

		MacroStop();
	}
	/*
	else if(mac_str)
	{
		if(*mac_str)
		{
			return *mac_str++;
		}

		MacroStop();
	}
	*/

	/* No character available */
	return '\0';
}

/* Check if a character is legal for symbol name
   ---------------------------------------------
*/
MacroIsCmdChar(ch)
char ch;
{
	return isalpha(ch) || ch == '#' || ch == '+' || ch == '-';
}

/* Check if a string is a symbol
   -----------------------------
*/
MatchSym(s)
char *s;
{
	return MatchStr(mac_sym, s);
}

/* Process a macro input unit
   --------------------------
*/
Macr024()
{
	int i, n, ch;

	/* Continue if there is a character available */
	if((ch = Macr025()))
	{
		/* Return character if raw mode */
		if(mac_raw)
		{
			ForceCh(ch);
			
			return;
		}
		
		/* Return character if it's not the start of a symbol */
		if(ch != MAC_START)
		{
			/* Check for escaped characters */
			if(ch != MAC_ESCAPE)
			{
				ForceCh(ch);
			}
			else
			{
				if((ch = Macr025()))
				{
					ForceCh(ch);
				}
				else
				{
					/* Error: missing escaped character */
					ErrLine("Bad escape sequence");

					MacroStop();
				}
			}

			return;
		}

		/* Get symbol name like {up} or {up:12} --> "up" */
		for(i = 0; MacroIsCmdChar(ch = Macr025()) && i < MAC_022; ++i)
		{
			mac_sym[i] = tolower(ch);
		}

		if(i)
		{
			/* End of symbol name */
			mac_sym[i] = '\0';

			/* Get # of repeats if any - ie: {up:12} --> 12 */
			if(ch == MAC_SEP)
			{
				n = 0;

				while(isdigit(ch = Macr025()))
					n = n * 10 + ch - '0';

				if(n < 0 || n > FORCED_MAX)
				{
					n = -1;
				}
			}
			else
			{
				n = 1;
			}

			if(n >= 0)
			{
				/* Check for comments */
				if(ch == ' ')
				{
					if((MatchSym("#")))
					{
						while((ch = Macr025()))
						{
							if(ch == MAC_END)
							{
								ForceCh('\0');

								return;
							}
						}
					}
				}

				/* Check for commands */
				if(ch == MAC_END)
				{
					/* Do command action */
					ch = 0;

					if     (MatchSym("up"))         ch = K_UP;
					else if(MatchSym("down"))       ch = K_DOWN;
					else if(MatchSym("left"))       ch = K_LEFT;
					else if(MatchSym("right"))      ch = K_RIGHT;
					else if(MatchSym("begin"))      ch = K_BEGIN;
					else if(MatchSym("end"))        ch = K_END;
					else if(MatchSym("top"))        ch = K_TOP;
					else if(MatchSym("bottom"))     ch = K_BOTTOM;
					else if(MatchSym("newline"))    ch = K_CR;
					else if(MatchSym("indent"))     ch = K_TAB;
					else if(MatchSym("delright"))   ch = K_RDEL;
					else if(MatchSym("delleft"))    ch = K_LDEL;
					else if(MatchSym("cut"))        ch = K_CUT;
					else if(MatchSym("copy"))       ch = K_COPY;
					else if(MatchSym("paste"))      ch = K_PASTE;
					else if(MatchSym("delete"))     ch = K_DELETE;
					else if(MatchSym("clearclip"))  ch = K_CLRCLP;

#if OPT_BLOCK
					else if(MatchSym("blockstart")) ch = K_BLK_START;
					else if(MatchSym("blockend"))   ch = K_BLK_END;
#endif

					if(ch)
					{
						while(n--)
						{
							if(ForceCh(ch))
								break;
						}

						return;
					}

					/* Special commands */
					if(MatchSym("filename"))
					{
						while(n--)
							ForceStr(CurrentFile());

						return;
					}
					else if(MatchSym("autoindent")) {
						cf_indent = (n ? 1 : 0);
						
						ForceCh('\0');
						
						return;
					}
					else if(MatchSym("autolist")) {
						cf_list = (n ? 1 : 0);
						
						ForceCh('\0');
						
						return;
					}
				}
			}
		}

		/* Error: symbol name not found, bad formed, too large, bad # of repeats */
		ErrLine("Bad symbol");

		MacroStop();
	}
}

#endif

/* Program entry
   -------------
*/
main(argc, argv)
int argc; char *argv[];
{
	int i;
	
	/* Get CP/M version */
	cpm_ver = bdos_a(0x0C, 0x0000);
	
	/* Adjust auto rows and columns configuration values */
	cf_rows = GetScrConf(0, cf_rows, CRT_002);
	cf_cols = GetScrConf(1, cf_cols, CRT_001);
	
	/* Setup CRT */
	CrtSetup();
	
	/* Setup some globals */
#if CRT_LONG	
	box_rows = cf_rows - 4;
#else
	box_rows = cf_rows - 2;
#endif
		
	/* Max. width of lines */
	ln_max = cf_cols - cf_num - 1;

	/* Print layout */
	Layout();

	/* Allocate buffers -- FIXME -- use AllocMem() ?? */
	ln_dat = malloc(ln_max + 2);

	fe_dat = malloc(FORCED_MAX * SIZE040);

	lp_arr = malloc(cf_mx_lines * SIZE041);

	i = 1;

	if(ln_dat && fe_dat && lp_arr) {

#if OPT_BLOCK
#else

		if((clp_line = malloc(ln_max + 1))) {

#endif

			i = 0;

#if OPT_BLOCK
#else

		}

#endif

	}

	if(i)
	{
		ErrL007(); CrtReset(); return 1;
	}

	/* Setup clipboard */
#if OPT_BLOCK

	clp_arr = NULL;
	clp_count = 0;

#else

	*clp_line = '\0';

#endif

	/* Setup lines */
	for(i = 0; i < cf_mx_lines; ++i) {
		lp_arr[i] = NULL;
	}

	/* Check command line */
	if(argc == 1)
	{
		NewFile();
	}
	else if(argc == 2)
	{
		if(strlen(argv[1]) > FILENAME_MAX - 1)
		{
			ErrLine("Filename too long");

			NewFile();
		}
		else if(ReadFile(argv[1]))
			NewFile();
		else
			strcpy(file_name, argv[1]);
	}
	else
	{
		ErrLine("Bad command line. Use: te [filename]");

		NewFile();
	}

	/* Main loop */
	Loop();

	/* Clear & reset CRT */
	CrtC003();
	CrtReset();

	/* Exit */
	return 0;
}

/* Get # of rows / columns on auto configuration value
   ---------------------------------------------------
*/
GetScrConf(n, val, def_val)
int n, val, def_val;
{
	unsigned char scb_pb[2];
	
	if(val == 0) {
		val = def_val;
		
		if(cpm_ver >= 0x30) {
			scb_pb[0] = (n == 0 ? 0x1C : 0x1A);
			scb_pb[1] = 0;

			val = bdos_a(0x31, scb_pb) + 1;
		}
	}
	
	return val;
}

/* Main loop
   ---------
*/
Loop()
{
	int run, ch;

	/* Setup forced entry */
	fe_now = fe_get = fe_set = 0;

	/* Setup more things */
	run = sysln = 1;

	/* Print filename */
	ShowFilename();

	/* Refresh editor box */
	Refr038();

	/* Loop */
	while(run)
	{
		/* Refresh system line message if it changed */
		if(sysln)
		{
			SysL046();

			sysln = 0;
		}

		/* Print clipboard status */
		CrtLocate(PS_ROW, PS_CLP);

#if OPT_BLOCK

	putstr(clp_count ? "CLP" : "---");

#else

	putstr(*clp_line ? "CLP" : "---");

#endif

		/* Print current line number, etc. */
		CrtLocate(PS_ROW, PS_L035); putint("%04d", lp_cur + 1);
		CrtLocate(PS_ROW, PS_L037); putint("%04d", lp_now);

		/* Edit the line */
		ch = BfEdit();

		/* Note: BfEdit() does previous checks for following
		   actions, to not waste time when an action is not
		   possible */

		/* Check returned control character */
		switch(ch)
		{
			case K_UP :    /* Up one line --------------------- */
				LoopUp();
				break;
			case K_DOWN :  /* Down one line ------------------- */
				LoopDown();
				break;
			case K_CR :    /* Insert CR ----------------------- */
				LoopCr();
				break;
			case K_LDEL :  /* Delete CR on the left ----------- */
				LoopLeftDel();
				break;
			case K_RDEL :  /* Delete CR on the right ---------- */
				LoopRightDel();
				break;
			case K_PGUP :  /* Page up ------------------------- */
				LoopPgUp();
				break;
			case K_PGDOWN :/* Page down ----------------------- */
				LoopPgDown();
				break;
			case K_TOP :   /* Top of document ----------------- */
				LoopTop();
				break;
			case K_BOTTOM :/* Bottom of document -------------- */
				LoopBottom();
				break;
			case K_COPY :   /* Copy line or block ------------- */
				Loop015();
				break;
			case K_CUT :    /* Copy and delete line or block -- */
				LoopCut();
				break;
			case K_PASTE :  /* Paste line or block ------------ */
				LoopPaste();
				break;
			case K_DELETE : /* Delete line or block ----------- */
				Loop017();
				break;
			case K_CLRCLP : /* Clear the clipboard ------------ */
				LoopClrClp();
				break;

#if OPT_BLOCK
			case K_BLK_START : /* Set block start ------------- */
				Loop013();
				break;
			case K_BLK_END :   /* Set block end --------------- */
				Loop011();
				break;
			case K_BLK_UNSET : /* Unset block ----------------- */
				Loop014();
				break;
#endif

#if OPT_FIND
			case K_FIND :  /* Find string --------------------- */
				Loop020();
				break;
			case K_NEXT :  /* Find next string ---------------- */
				Loop021();
				break;
#endif

#if OPT_GOTO
			case K_GOTO :  /* Go to line # -------------------- */
				LoopGoLine();
				break;
#endif

#if OPT_MACRO
			case K_MACRO : /* Execute macro from file --------- */
				LoopMacro();
				break;
#endif

			case K_ESC :   /* Show the menu ------------------- */
				if(Menu()) {
					run = 0;
				}
				else {
					ShowFilename(); /* Refresh filename */
					Refr038();   /* Refresh editor box */
				}
				break;
		}
	}
}

/* Go one line up
   --------------
*/
LoopUp()
{
	--lp_cur; /* FIXME -- check if we are on the 1st line? */

	if(box_shr)
		--box_shr;
	else
		Refresh(0, lp_cur);
}

/* Go one line down
   ----------------
*/
LoopDown()
{
	++lp_cur; /* FIXME -- check if we are on the last line? */

	if(box_shr < box_rows - 1)
		++box_shr;
	else
		Refresh(0, lp_cur - box_rows + 1);
}

/* Go to document top
   ------------------
*/
LoopTop()
{
	int first;

	first = GetFirstLine();

	lp_cur = box_shr = box_shc = 0;

	if(first > 0) {
		Refr038();
	}
}

/* Go to document bottom
   ---------------------
*/
LoopBottom()
{
	int first, last;

	first = GetFirstLine();
	last = GetLastLine();

	lp_cur = lp_now - 1;
	box_shc = 999;

	if(last < lp_now - 1) {
		box_shr = box_rows - 1;
		Refr038();
	}
	else {
		box_shr = last - first;
	}
}

/* Page up
   -------
*/
LoopPgUp()
{
	int first, to;

	first = GetFirstLine();

	if(first)
	{
		if((to = first - box_rows) < 0) /* max(to, 0) */
			to = 0;

		lp_cur = to; box_shr = box_shc = 0;

		Refr038();
	}
	else
		LoopTop();
}

/* Page down
   ---------
*/
LoopPgDown()
{
	int to;

	if(GetLastLine() < lp_now - 1)
	{
		to = GetFirstLine() + box_rows;

		if(to >= lp_now)
			to = lp_now - 1;

		lp_cur = to; box_shr = box_shc = 0;

		Refr038();
	}
	else
		LoopBottom();
}

/* Insert CR
   ---------
*/
LoopCr()
{
	int ok;
	int i, k;
	
	if(box_shc) {
		if(ln_dat[box_shc]) {
			/* Cursor is in the middle of the line */
			if((ok = SplitLine(lp_cur, box_shc))) {
				CrtC004();
			}
		}
		else {
			/* Cursor is at the end of the line */
			ok = AppendLine(lp_cur, NULL);
		}
	}
	else {
		/* Cursor is in first column */
		if((ok = InsertLine(lp_cur, NULL))) {
			if(ln_dat[0]) {
				/* Line is not empty */
				CrtC004();
			}
			/* else { */
				/* Line is empty */
			/* } */
		}
	}

	if(ok) {

		++lp_cur;
		
		k = 0;
		
		if(box_shc) {
			
			i = 0;
			
			if(cf_indent) {
				while(ln_dat[i] == ' ') {
					++i;
				}
			}

			if(cf_list) {
				if(strchr(cf_l051, ln_dat[i]) && ln_dat[i + 1] == ' ') {
					i += 2;
				}
			}

			if(i) {
				k = i;
				
				strcpy(ln_dat + i, lp_arr[lp_cur]);

				ModifyLine(lp_cur, ln_dat);
			}
		}

		if(box_shr < box_rows - 1) {

			++box_shr;

			Refresh(box_shr, lp_cur);
		}
		else {
			Refresh(0, lp_cur - box_rows + 1);
		}

		box_shc = k;

		lp_chg = 1;
	}
}

#if OPT_BLOCK

/* Set block start
   ---------------
*/
Loop013()
{
	if(blk_start != -1 || (blk_end != -1 && lp_cur > blk_end)) {
		Loop014();
	}

	blk_start = lp_cur;

	if(blk_end != -1) {
		Refr039(box_shr, 1);

		blk_count = blk_end - blk_start + 1;
	}
}

/* Set block end
   -------------
*/
Loop011()
{
	if(blk_end != -1 || (blk_start != -1 && lp_cur < blk_start) ) {
		Loop014();
	}

	blk_end = lp_cur;

	if(blk_start != -1) {
		Refr039(0, 1);  /* FIXME -- optimize */

		blk_count = blk_end - blk_start + 1;
	}
}

/* Unset block
   -----------
*/
Loop014()
{
	if(blk_count) {
		if(blk_start <= GetLastLine() && blk_end >= GetFirstLine()) {
			Refr039(0, 0);  /* FIXME -- optimize */
		}
	}

	blk_start = blk_end = -1;
	blk_count = 0;
}

Loop012()
{
	if(!blk_count) {
		blk_start = blk_end = lp_cur;
		blk_count = 1;
	}
}

#endif

/* Copy line
   ---------
*/
Loop015()
{

#if OPT_BLOCK

	Loop012();
	
	if(Loop016()) {
		Loop014();
	}

#else

	strcpy(clp_line, ln_dat);

#endif

}

#if OPT_BLOCK

Loop016()
{
	int i;

	LoopClrClp();

	if((clp_arr = AllocMem(blk_count * SIZE041))) {
		for(i = 0; i < blk_count; ++i) {
			if((clp_arr[i] = AllocMem(strlen(lp_arr[blk_start + i]) + 1))) {
				strcpy(clp_arr[i], lp_arr[blk_start + i]);
			}
			else {
				FreeArray(clp_arr, i, 1);

				return 0;
			}
		}

		clp_count = blk_count;

		return 1;
	}

	return 0;
}

#endif

/* Delete line
   -----------
*/
Loop017()
{

#if OPT_BLOCK

	Loop012();
	Loop018();
	
#else

	if(lp_cur != lp_now - 1) {
			DeleteLine(lp_cur);
	}
	else {
		ClearLine(lp_cur);
	}

	Refresh(box_shr, lp_cur);

	box_shc = 0;

	lp_chg = 1;

#endif

}

#if OPT_BLOCK

Loop018()
{
	/*if(blk_count) { */
		LoopGo(blk_start);

		while(blk_count--) {
			if(blk_start != lp_now - 1) {
				DeleteLine(blk_start);
			}
			else {
				ClearLine(blk_start);
			}

			--blk_end;

			Refresh(box_shr, lp_cur);
		}

		blk_start = blk_end = -1;
		blk_count = 0;

		box_shc = 0;

		lp_chg = 1;
	/*} */
}

#endif

/* Copy and delete line
   --------------------
*/
LoopCut()
{

#if OPT_BLOCK

	Loop012();
	
	if(Loop016()) {
		Loop018();
	}

#else

	strcpy(clp_line, ln_dat);

	Loop017();

#endif

}

/* Paste line
   ----------
*/
LoopPaste()
{

#if OPT_BLOCK

	int i;

	if(clp_count) {
		for(i = 0; i < clp_count; ++i) {
			if(InsertLine(lp_cur, clp_arr[i])) {
				Refresh(box_shr, lp_cur);
				LoopDown();
			}
			else {
				break;
			}
		}

		box_shc = 0;

		lp_chg = 1;
	}

#else

	if((InsertLine(lp_cur, clp_line))) {
		Refresh(box_shr, lp_cur);
		LoopDown();

		box_shc = 0;

		lp_chg = 1;

	}

#endif

}

/* Clear the clipboard
   -------------------
*/
LoopClrClp()
{

#if OPT_BLOCK

	if(clp_count) {
		FreeArray(clp_arr, clp_count, 1);

		clp_count = 0;
	}

#else

	*clp_line = '\0';

#endif

}

/* Delete CR on the left
   ---------------------
*/
LoopLeftDel()
{
	char *p;
	int ok, rs, pos;

	if(ln_dat[0]) {
		/* Line is not empty */
		
		p = lp_arr[lp_cur - 1];

		if(*p) {
			/* Previous line is not empty */
			
			pos = strlen(p);

			if((ok = JoinLines(lp_cur - 1))) {
				rs = 0;
			}
		}
		else {
			/* Previous line is empty */
			
			if((ok = DeleteLine(lp_cur - 1))) {
				rs = 0;
				pos = 0;
			}
		}
	}
	else {
		/* Line is empty */
		
		if((ok = DeleteLine(lp_cur))) {
			rs = 1;
			pos = 999;
		}
	}

	if(ok) {

		--lp_cur;

		if(box_shr)	{

			--box_shr;

			Refresh(box_shr + rs, lp_cur + rs);
		}
		else {
			Refresh(0, lp_cur);
		}

		box_shc = pos;

		lp_chg = 1;
	}
}

/* Delete CR on the right
   ----------------------
*/
LoopRightDel()
{
	char *p;
	int ok, rs;
	
	p = lp_arr[lp_cur + 1];

	if(ln_dat[0]) {
		/* Line is not empty */

		if(*p) {
			/* Next line is not empty */
			
			if((ok = JoinLines(lp_cur))) {
				rs = 0;
			}
		}
		else {
			/* Next line is empty */
			
			if((ok = DeleteLine(lp_cur + 1))) {
				rs = 1;
			}
		}
	}
	else {
		/* Line is empty */
		
		if((ok = DeleteLine(lp_cur))) {

			if(*p) {
				/* Next line is not empty */
				
				rs = 0;
			}
			else {
				/* Next line is empty */
				
				rs = 1;
			}
		}
	}

	if(ok) {
		if(box_shr + rs < box_rows) {
			Refresh(box_shr + rs, lp_cur + rs);
		}

		lp_chg = 1;
	}
}

#if OPT_FIND

/* Find string
   -----------
*/
Loop019()
{
	int slen, flen, line, row, col, i;
	char *p;

	row  = box_shr;
	col  = box_shc;
	flen = strlen(find_str);

	for(line = lp_cur; line < lp_now; ++line)
	{
		for(slen = strlen((p = lp_arr[line])); flen <= (slen - col) && col < slen; ++col)
		{
			for(i = 0; i < flen && find_str[i] == p[col + i]; ++i)
				;

			if(i == flen)
			{
				/* Found, set new cursor position and refresh the screen if needed */
				lp_cur = line;
				box_shc = col;

				if(row < box_rows)
					box_shr = row;
				else
					Refresh((box_shr = 0), lp_cur);

				return 1;
			}
		}

		++row; col = 0;
	}

	/* Not found */
	return 0;
}

/* Find first string
   -----------------
*/
Loop020()
{
	find_str[0] = '\0';

	if(SysL048("Find", find_str, FIND_MAX - 1))
	{
		Loop019();
	}
}

/* Find next string
   ----------------
*/
Loop021()
{
	int old_box_shc;

	if(find_str[0])
	{
		old_box_shc = box_shc;

		/* Skip current character */
		if(box_shc < strlen(lp_arr[lp_cur]))
			++box_shc;

		/* Set old cursor position on find failure */
		if(!Loop019())
			box_shc = old_box_shc;
	}
}

#endif

#if OPT_GOTO

/* Go to line # (1..X)
   -------------------
*/
LoopGoLine()
{
	char buf[6];
	int line, first, last;

	buf[0] = '\0';

	if(SysL048("Go to line #", buf, 5))
	{
		line = atoi(buf);

		if(line > 0 && line <= lp_now)
		{
			/*
			first = GetFirstLine();
			last = GetLastLine();

			lp_cur = line - 1;
			box_shc = 0;

			if(lp_cur >= first && lp_cur <= last)
				box_shr = lp_cur - first;
			else
				Refresh((box_shr = 0), lp_cur);
			*/

			LoopGo(line - 1);
		}
	}
}

#endif

/* Go to line # (0..X)
   -------------------
*/
LoopGo(line)
int line;
{
	int first, last;

	first = GetFirstLine();
	last = GetLastLine();

	lp_cur = line;
	box_shc = 0;

	if(lp_cur >= first && lp_cur <= last)
		box_shr = lp_cur - first;
	else
		Refresh((box_shr = 0), lp_cur);
}

#if OPT_MACRO

/* Execute macro from file
   -----------------------
*/
LoopMacro()
{
	char fn[FILENAME_MAX];
	int len_type;

	fn[0] = '\0';

	if(SysL048("Macro", fn, FILENAME_MAX - 1))
	{
		len_type = (strchr(fn, '.') ? 0 : strlen(MAC_FTYPE));

		if(len_type)
		{
			if(strlen(fn) + len_type < FILENAME_MAX)
			{
				strcat(fn, MAC_FTYPE);
			}
		}
	
		Macr026(fn, 0);
	}
}

#endif

/* Configuration: what the TE_CONF block in te_conf.c holds, and TECF
   patches in the CP/M-80 versions, with the values of TE_ANSI.CF
   ------------------------------------------------------------------
*/
unsigned int cf_start;
unsigned char cf_version = 2;
char cf_name[32] = "Sinclair QL";
unsigned char cf_rows = 25;
unsigned char cf_cols = 80;
int cf_mx_lines = 4096;         /* 16K of pointers */
unsigned char cf_tab_cols = 4;
unsigned char cf_num = 5;       /* 4 digits and the separator */
unsigned char cf_clang = 1;
unsigned char cf_indent = 1;
unsigned char cf_list = 1;
char cf_l051[8] = "-*>";
unsigned char cf_r052 = '.';
unsigned char cf_r053 = '!';
unsigned char cf_vert_chr = '|';
unsigned char cf_horz_chr = '-';
unsigned char cf_lnum_chr = '|';
char cf_cr_name[8] = "RETURN";
char cf_esc_name[8] = "ESC";

/* Key bindings, in the order of K_UP .. K_MACRO in te_keys.h */
unsigned char cf_keys[KEYS_MAX] = {
        CTL_E, CTL_X, CTL_S, CTL_D,     /* up down left right */
        CTL_V, CTL_A, CTL_P, CTL_F,     /* begin end top bottom */
        CTL_R, CTL_C,                   /* page up, page down */
        CTL_I, CTL_M, ESC,              /* tab, return, escape */
        CTL_G, CTL_H,                   /* delete right, delete left */
        CTL_U, CTL_O, CTL_W,            /* cut copy paste */
        CTL_Y, CTL_T,                   /* delete, clear clipboard */
        CTL_N, CTL_Z, 31,               /* find, find next, go to line */
        0, 0,                           /* word left, word right */
        CTL_B, CTL_B, CTL_B,            /* block start, end, unset */
        CTL_Q                           /* macro */
};
unsigned char cf_k050[KEYS_MAX] = {
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0,
        'S', 'E', 'U',
        0
};

int cf_bytes;

/* Console: BDOS direct console I/O, which neither waits nor echoes
   ----------------------------------------------------------------
*/
#define DCONIO 6

/* Setup CRT: Used when the editor starts
   --------------------------------------
*/
CrtSetup()
{
}

/* Reset CRT: Used when the editor exits
   -------------------------------------
*/
CrtReset()
{
}

/* Output character to the CRT
   ---------------------------
   All program output is done with this function.
   On '\n' outputs '\n' + '\r'.
*/
CrtOut(ch)
int ch;
{
        __BDOS(DCONIO, (long)(ch & 0xFF));
        if(ch == '\n')
                __BDOS(DCONIO, (long)'\r');
}

/* Input character from the keyboard
   ---------------------------------
   All program input is done with this function.
*/
CrtIn()
{
        int ch;

        while(!(ch = (int)__BDOS(DCONIO, 0xFFL) & 0xFF))
                ;

        if(ch == ESC) {                 /* F1-F5 are ESC P .. ESC T, together */
                if(__BDOS(11, 0L) == 0L)
                        return ESC;
                switch((int)__BDOS(DCONIO, 0xFFL) & 0xFF) {
                        case 'Q' : return CTL_N;
                        case 'R' : return CTL_Z;
                        case 'S' : return 31;
                        case 'T' : return CTL_T;
                }
                return ESC;
        }
        switch(ch) {
                case 0x0B : return CTL_E;       /* up arrow */
                case 0x0A : return CTL_X;       /* down arrow */
                case 0x08 : return CTL_S;       /* left arrow */
                case 0x0C : return CTL_D;       /* right arrow */
                case 0x7F : return CTL_H;       /* CTRL+LEFT */
        }

        return ch;
}

/* Clear screen and send cursor to 0,0
   -----------------------------------
*/
CrtC003()
{
        CrtOut(ESC); CrtOut('H');
        CrtOut(ESC); CrtOut('J');
}

/* Locate the cursor (HOME is 0,0)
   -------------------------------
*/
CrtLocate(row, col)
int row, col;
{
        CrtOut(ESC); CrtOut('Y'); CrtOut(row + 32); CrtOut(col + 32);
}

/* Erase line and cursor to row,0
   ------------------------------
*/
CrtC005(row)
int row;
{
        CrtLocate(row, 0); CrtC004();
}

/* Erase from the cursor to the end of the line
   --------------------------------------------
*/
CrtC004()
{
        CrtOut(ESC); CrtOut('K');
}

/* Turn on / off reverse video
   ---------------------------
*/
CrtReverse(on)
int on;
{
        CrtOut(ESC); CrtOut(on ? 'p' : 'q');
}

/* What MESCC's library had and Alcyon's has not, or as a macro
   ------------------------------------------------------------
*/
toupper(ch)
int ch;
{
        return ch >= 'a' && ch <= 'z' ? ch - 'a' + 'A' : ch;
}

tolower(ch)
int ch;
{
        return ch >= 'A' && ch <= 'Z' ? ch - 'A' + 'a' : ch;
}

memcmp(s1, s2, n)
char *s1, *s2; int n;
{
        while(n--) {
                if(*s1 != *s2)
                        return (*s1 & 0xFF) - (*s2 & 0xFF);
                ++s1; ++s2;
        }
        return 0;
}
