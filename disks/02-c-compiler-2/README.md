# Disco 02 – Compilador C (2/2): librerías, cabeceras y utilidades

| Fichero | Función |
|---------|---------|
| `CLIB` | librería C estándar (archivo AR68) |
| `LIBF.A`, `LIBE.A` | coma flotante (`LIBF`: 32 bits; `LIBE`: 64 bits) |
| `S.O` | módulo de arranque (`crt0`) |
| `*.H` | `STDIO.H`, `CTYPE.H`, `SETJMP.H`, `SIGNAL.H`, `ASSERT.H`, `ERRNO.H`, `OPTION.H`, `OSIF.H`, `OSATTR.H`, `OSIFERR.H`, `PORTAB.H` |
| `AR68.68K`, `NM68.68K`, `SIZE68.68K` | gestor de librerías, tabla de símbolos, tamaño de un ejecutable |
| `LINK68.68K` | enlazador de DRI (formato `.SUB`/`.INP`, más complejo que `LO68`) |
| `FIND.68K`, `MORE.68K` | búsqueda en ficheros / paginador |
| `CLINK.SUB`, `CLINKE.SUB`, `CLINKF.SUB` | scripts de enlace originales de DRI (referencia) |
| `HELLO.C` | programa de prueba |

Origen: disquetes originales 3, 4 y 6 de Digital Research (`dri/68kv1_3.zip`). Ver [`../README.md`](../README.md).
