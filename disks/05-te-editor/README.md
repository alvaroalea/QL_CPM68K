# Disco 05 – Editor TE

TE 1.73, de Miguel García / FloppySoftware
([github.com/MiguelVis/te](https://github.com/MiguelVis/te)), adaptado al QL.
Licencia **GNU GPL 2 o posterior**: el disco se puede redistribuir porque lleva
también la fuente completa y la licencia.

| Fichero | Función |
|---------|---------|
| `TE.68K` | el editor |
| `TE.C` | la fuente exacta de la que sale; empieza diciendo qué se ha cambiado |
| `COPYING.TXT` | la GPL 2 |
| `README.TXT` | teclas |

Los originales sin tocar están en [`third_party/te`](../../third_party/te/); la
adaptación, en `src/te` y `tools/te.py`. `make te` la compila y deja aquí los tres
primeros ficheros.
