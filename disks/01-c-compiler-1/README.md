# Disco 01 – Compilador C (1/2): los pasos del compilador

Compilador **Alcyon C** de Digital Research, tal como viene en la distribución
binaria de CP/M-68K 1.3 (`dri/68kv1_3.zip`, discos 2, 3, 4 y 5).

| Fichero | Origen (disco DRI) | Función |
|---------|--------------------|---------|
| `CP68.68K`  | DISK4 `CP68.REL` | preprocesador C |
| `C068.68K`  | DISK5 `C068.REL` | parser (1.ª pasada) |
| `C168.68K`  | DISK5 `C168.REL` | generador de código (2.ª pasada) |
| `AS68.68K`  | DISK2 `AS68.REL` | ensamblador 68000 |
| `AS68INIT`  | DISK2 | datos de inicialización del ensamblador |
| `AS68SYMB.DAT` | generado con `AS68 -I AS68INIT` | tabla de símbolos del ensamblador (la necesita `AS68`) |
| `LO68.68K`  | DISK3 `LO68.REL` | enlazador |
| `C.SUB`, `CE.SUB` | DISK5 | scripts SUBMIT originales de DRI (referencia) |

El disco 02 contiene la librería, las cabeceras y utilidades. Documentación
completa en [`../README.md`](../README.md).
