# Extras (no incluidos en los discos)

- [`cad/`](cad/README.md) – CAD.68K, dibujo 2D al estilo de AutoCAD 10, con GSX y el ratón de
  GEM. Funciona; `make cad` hace su disco, `build/cad/cad.img`. Los cambios se hacen en
  [QL_ACad](https://github.com/alvaroalea/QL_ACad), y `make` los trae aquí.

Programas que se descargaron pero **no funcionan todavía** en este sistema.

- `f83/` – Forth F83 para CP/M-68K (dominio público). `F83.68K` está
  enlazado en la dirección absoluta $500 (el TPA de un CP/M-68K estándar);
  aquí el TPA empieza en $40000 y CP/M responde *Insufficient memory or bad
  file header*. `HUFFMAN.BLK` / `EXPAND68.BLK` son el compresor Huffman
  escrito en Forth. Para usarlo habría que regenerar el núcleo con
  `META68.BLK` en otra dirección. Origen: [`forth68k.zip`](http://cpm.retropc.se/cpm/download/forth68k.zip).
- `kermit/` – Kermit 0.02 para CP/M-68K (Columbia University, uso no
  comercial). Arranca, pero elige el puerto con el IOBYTE, no tiene límites de
  tiempo y desborda algún búfer. Lo sustituye uno propio, `KERMIT.68K`,
  que está en el disco de arranque (`src/c/KERMIT.C`).
  Origen: [`kermit68.zip`](http://cpm.retropc.se/cpm/download/kermit68.zip).
