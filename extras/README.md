# Extras (no incluidos en los discos)

Programas que se descargaron pero **no funcionan todavía** en este sistema.

- `f83/` – Forth F83 para CP/M-68K (dominio público). `F83.68K` está
  enlazado en la dirección absoluta $500 (el TPA de un CP/M-68K estándar);
  aquí el TPA empieza en $40000 y CP/M responde *Insufficient memory or bad
  file header*. `HUFFMAN.BLK` / `EXPAND68.BLK` son el compresor Huffman
  escrito en Forth. Para usarlo habría que regenerar el núcleo con
  `META68.BLK` en otra dirección. Origen: [`forth68k.zip`](http://cpm.retropc.se/cpm/download/forth68k.zip).
- `kermit/` – Kermit para CP/M-68K (Columbia University, uso no comercial).
  Arranca, pero la BIOS de este port no tiene puerto serie.
  Origen: [`kermit68.zip`](http://cpm.retropc.se/cpm/download/kermit68.zip).
