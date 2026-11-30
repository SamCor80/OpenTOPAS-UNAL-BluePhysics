# Legacy/ — Archivos históricos (obsoletos)

Archivos conservados solo como **referencia histórica**. No forman parte del
flujo actual; su función está cubierta por `../Main.txt` (Main unificado).

## Regla de ejecución

Si por algún motivo se ejecutan, hacerlo **desde la raíz `LINAC/`**
(`topas Legacy/<archivo>.txt`), porque sus `includeFile` son relativos a `LINAC/`.

## Contenido

| Archivo | Era | Reemplazado por |
|---------|-----|-----------------|
| `Main_Semiflex_Fase1.txt` | Caso mínimo detector + PhSp (Fase 1) | CASO B de `../Main.txt` |
| `Simulación_Sin_Detector.txt` | Flujo voxelizado standalone (Co-60) + patrón original de reducción de varianza | CASO A de `../Main.txt` |
