# Disco 03 – Juegos

Tres juegos clásicos del directorio `games` de **Unix V7** (Bell Labs, 1979),
portados a Alcyon C. Fuentes originales en
[retro11.de](https://retro11.de/ouxr/u7ed/usr/src/games/); las fuentes
portadas están en `src/games/`. Licencia: la licencia BSD con que Caldera
liberó Unix V7 en 2002.

| Fichero | Juego |
|---------|-------|
| `WUMP.68K`  | *Hunt the Wumpus*: caza al wumpus en un laberinto de 20 cuevas con murciélagos y pozos. Pregunta `Instructions? (y-n)`; mover `m`, disparar `s`. |
| `FISH.68K`  | *Go Fish* (las "familias") contra el ordenador. Pide cartas con `A 2 3 ... 10 J Q K`. |
| `ARITH.68K` | *Arithmetic*: aritmética de cabeza. `ARITH` sin parámetros suma números de 0 a 10; admite `+ - x /` y el rango (p. ej. `ARITH +- 20`). `^C` termina. |

Se ejecutan con el nombre (`WUMP`, `FISH`, `ARITH`).

## Cambios al portar (se compilaron con `tools/qlcc.py`)

- `wump.c`: la primera línea era un `#` suelto; faltaba `#include <stdio.h>`;
  el número aleatorio con coma flotante (`rand()/32768.0`) se sustituyó por
  aritmética entera `long`.
- `fish.c`: `getpid()` por `time()`, `rand()` limitado a 15 bits y se
  corrigió el orden de los parámetros de `mark()` (`mark(hand, cd)`), que
  en el original estaban cambiados.
- `arithmetic.c`: sin `signal()`, `sleep()` ni coma flotante.
- Todos: `rand()` de la librería de DRI puede devolver negativos (int de 16
  bits), de ahí `& 0x7fff`.

**Semilla aleatoria**: se usa `time()` de la BIOS; si la hora no cambia entre
arranques las partidas serán siempre iguales.

## No incluido

`hangman`, `backgammon` y `quiz` de la misma colección necesitan mucho más
trabajo (diccionario `/usr/dict/words`, `stat()`, terminal Unix...).
