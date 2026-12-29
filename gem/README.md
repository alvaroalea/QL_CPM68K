# GEM para CP/M-68K en el Sinclair QL

Port de [QL_GEM](https://github.com/alvaroalea/QL_GEM) (AES y Desktop de Digital
Research y un VDI propio para el QL) a CP/M-68K. No hay llamadas a QDOS ni capas
que imiten GEMDOS u otro sistema: los ficheros, la memoria y los programas van
con funciones del BDOS, y el dibujo con GSX (`trap #2`, d0 = 115).

Funciona en el emulador `qlemu`. **No se ha probado en un QL real.**

## Uso

`make gem` (`make gem GEMLANG=es` para los juegos y el bloc de notas en
español) crea en `build/gem/` dos discos nativos de CP/M:

- **`gem.img`**, para B: (vale cualquier unidad): GEM, Desktop, terminal, NOTEPAD,
  FONDO, DOODLE, MINES y KLONDIKE.
- **`gemapps.img`**: RCS, FREECELL y HELLO.

Hace falta el BIOS de este repositorio (`make`), porque usa las funciones 42 y 43,
y un ratón **QIMI**, **QIMSI** o **serie**.

| Orden | Qué hace |
|-------|----------|
| `B:GEM` | arranca el Desktop |
| `B:GEM MINES.APP` | arranca solo esa aplicación; al salir vuelve al CCP |

**File > Quit** vuelve al prompt de CP/M.

### El ratón

`MOUSE.SYS` es el driver del ratón, y al principio es el del QIMI. Para cambiarlo se
copia otro encima, una sola vez:

```
A>PIP B:MOUSE.SYS=B:QIMSI.MOU
```

| Driver | Ratón |
|--------|-------|
| `QIMI.MOU` | QIMI y compatibles |
| `QIMSI.MOU` | QIMSI (PS/2). Hecho a partir de la emulación de sQLux, sin probar en uno real |
| `SER1MICR.MOU`, `SER2MICR.MOU` | serie Microsoft (2 botones) en SER1 o SER2 |
| `SER1MSYS.MOU`, `SER2MSYS.MOU` | serie Mouse Systems (3 botones; el central no se usa) en SER1 o SER2 |

Los de serie van a 1200 baudios y solo se han probado en `qlemu`. Mientras corre GEM:

- El puerto del ratón es suyo: ningún programa debe usarlo, ni hay que cambiarle la velocidad o
  guardar la configuración con `SETUP` desde el terminal (guardaría 1200). Al salir de
  GEM se cierra y recupera su velocidad. Recuerda que `AUX:` es SER1 y `LST:` SER2.
- Con un **8049** solo hay una velocidad: el ratón se para si un programa abre el otro
  puerto, hasta que termina, y todo lo que se envíe (la impresora) sale a 1200 baudios. Con un
  **Hermes** cada puerto va a la suya.
- El cable tiene que alimentar el ratón con las líneas del puerto. El QL da muy poca
  corriente (10 mA según el manual de SERMouse, que trae el cableado).

### El terminal

**Options > CP/M Terminal** abre una ventana con el prompt de CP/M: el CCP de
siempre, con sus órdenes y sus programas. Es el mismo terminal que la
consola (80×25, los mismos códigos de control, colores de realce y vídeo inverso).

- Se cierra con `EXIT` (está en el disco de GEM: `B:EXIT` si se está en otra
  unidad) o con la caja de cierre, y se vuelve al Desktop.
- Doble clic en un `.68K` del Desktop: pide los parámetros y lo ejecuta ahí.
  **File > Format** ejecuta `QLFMT` también ahí.
- Los programas que dibujan con GSX se terminan con un aviso, y los de GEM hay
  que abrirlos desde el Desktop. Los que escriben directamente en la memoria de
  pantalla estropean la imagen.
- Un programa que calcula sin usar la consola no deja atender la ventana hasta
  que vuelva a usarla.

### Lo que CP/M no tiene

- No hay carpetas: «New Folder» da un aviso.
- No hay fechas de ficheros: todos salen con la misma.
- El tamaño es múltiplo de 128 bytes. Los textos terminan en ^Z.
- «To Output» necesita `OUTPUT.APP`, que no está.
- Solo hay una aplicación en memoria. `shel_write` ejecuta la siguiente al terminar
  la actual, nunca encima, y no hay accesorios de escritorio.

## Cómo está hecho

| Fichero en el disco | Fuente | Qué es |
|---------------------|--------|--------|
| `GEM.68K` | `src/cpm/loader.s` | carga los tres siguientes al final de la TPA (BDOS 59), baja su límite (BDOS 63) y salta al AES |
| `DDQL.SYS` | `src/cpm/ddql.s`, `src/vdi/` | driver GSX cargable: el VDI |
| `MOUSE.SYS` | `src/mouse/` | driver del ratón |
| `GEM.SYS` | `src/dri/gem.s`, `src/cpm/aescpm.s` | el AES |
| `DESKTOP.APP` | `src/dri/desktop.s`, `src/cpm/appcpm.s` | el Desktop |
| `TERM.APP` | `src/apps/term.c`, `term_rt.s` | el terminal |
| `EXIT.68K` | `src/apps/exit.s` | cierra el terminal |

- **`src/cpm/cpmlib.s`**: las funciones `dos_*` de la librería de DRI escritas
  sobre el BDOS (FCB, registros, directorio). La enlazan el AES, el Desktop, el
  driver y las aplicaciones.
- **`trap #2`** es a la vez el BDOS (0-63), GSX (115) y el AES (200 y 201). El AES
  se pone delante con la función 22 del BIOS.
- **Las aplicaciones** son programas de CP/M-68K corrientes y terminan con BDOS 0. Se
  cargan de una en una al principio de la TPA.
- **Los errores de disco** del BDOS (Abort, Retry...) se convierten en los avisos
  del AES.
- **El BIOS** (`src/gem.s` del repositorio) añade dos funciones. La 42 da el teclado con
  códigos de tecla, el contador de 50 Hz y el timbre. La 43 da la dirección de un bloque de
  ganchos: driver GSX, interrupciones, consola y arranque en caliente. Con los
  ganchos a cero, el BIOS se comporta como siempre.
- **El ratón** no está en el BIOS, que solo pasa la interrupción externa y la de 50 Hz.
  Para otro ratón basta un fichero en `src/mouse/` con `m_init` y `m_tick` (ver
  `mouse.inc`) y su nombre en `MICE` de `tools/build.py`. El QIMI no puede dejar de pedir
  interrupciones después del primer uso: por eso su driver deja en el BIOS (`gh_ack`) la
  dirección que hay que leer para atenderlas, y se puede salir de GEM y volver a entrar.
- **TERM.APP** se carga al final de la TPA y pone sus rutinas en los ganchos de la
  consola. El CCP y los programas corren debajo sin modificar.

`src/libgem` es la librería para escribir programas en C con c68;
`tools/mkgem.py` compila y enlaza (`python3 gem/tools/mkgem.py -o X.APP x.c`).

### Cambios en el código original

Además de la adaptación, se corrigen estos fallos, que vienen de los fuentes de partida:

- Los movimientos del ratón llenaban la cola del AES cuando la aplicación
  estaba ocupada, y se perdían los últimos.
- Los avisos de disco enseñaban basura tras la letra de la unidad, y el de formatear no
  enseñaba la letra.
- `argv` llegaba mal a los programas en C: NOTEPAD no abría el documento.
- NOTEPAD y los juegos tomaban como clic en la ventana el que elegía en un menú.

## Licencias

El AES, el Desktop, RCS, DOODLE, HELLO, los recursos y las fuentes de letra son
de Digital Research, liberados por Caldera con GPL v2:
[`LICENSE.gemport`](LICENSE.gemport). El código nuevo de esta carpeta es **GPL 2 o
posterior**, para poder enlazarse con ellos. Los juegos y NOTEPAD vienen de QL_Mac (GPL 3).
