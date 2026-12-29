TE 1.73, A TEXT EDITOR FOR CP/M

By Miguel Garcia / FloppySoftware (www.floppysoftware.es), adapted to the
Sinclair QL. Free software: GNU GPL 2 or later (COPYING.TXT). TE.C is the
complete source of TE.68K; its first lines tell what was changed.

TE FILE.TXT     edits a file

  F1 or ESC     menu (Open, Save, save As, eXit...)
  arrows        move the cursor         CTRL+LEFT  delete left
  ^R ^C         page up, page down      ^G         delete right
  ^V ^A         start, end of line      ^Y         delete line or block
  ^P ^F         start, end of the text  ^Q         run a macro
  F2 or ^N      find                    ^B S  ^B E  ^B U   start, end,
  F3 or ^Z      find next                          forget a block
  F4            go to line              ^U ^O ^W   cut, copy, paste
  F5 or ^T      clear the clipboard

Lines of up to 74 characters. Saving keeps the old file as TE.BKP.
