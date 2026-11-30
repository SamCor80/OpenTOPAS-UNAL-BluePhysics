# Calibración de la reducción de varianza (VR) para el sensor Semiflex

**Fecha:** 2026-11-21
**Script:** `Tests/calibrar_VR_sensor.sh`
**Motivo:** la corrida de producción de 50 M historias dio solo **64 cuentas**
en el sensor y un error de **~15 %**. Se sospechó que la VR (splitting + ROI de
ruleta rusa), calibrada originalmente con un punto en agua (PointWater), no
estaba optimizada para el sensor físico real (cilindro BCF-10, RMax 0.47 mm,
HL 0.5 mm, ≈0.7 mm³). Se barrieron `SplitNumber` y `ROIRadius` midiendo cuentas,
error y eficiencia **directamente en el sensor**.

Figura de mérito: **FOM = 1 / (error² × tiempo)** (mayor = más eficiente).

## Barrido corto (1 M hist/prueba — pocas cuentas, solo orientativo)

| Config    | split | ROI (cm) | cuentas | error | FOM   |
|-----------|-------|----------|---------|-------|-------|
| s20_R3    | 20    | 3.0      | 3       | 59 %  | 0.047 |
| s20_R1.5  | 20    | 1.5      | 2       | 72 %  | 0.035 |
| s40_R1.5  | 40    | 1.5      | 3       | 65 %  | 0.041 |
| s40_R0.8  | 40    | 0.8      | 3       | 65 %  | 0.041 |
| s80_R0.8  | 80    | 0.8      | 7       | 43 %  | 0.088 |

## Confirmación (6 M hist/prueba — estadística fiable, con RAM pico)

| Config    | split | ROI (cm) | cuentas | error  | RAM pico | FOM   |
|-----------|-------|----------|---------|--------|----------|-------|
| s80_R0.8  | 80    | 0.8      | 22      | 24.3 % | 619 MB   | 0.046 |
| s80_R3    | 80    | 3.0      | —       | MURIÓ por RAM (pico 6126 MB, OOM) | — |
| s120_R3   | 120   | 3.0      | —       | desborda la RAM (detenida) | — |

## Conclusiones

1. El FOM alto de `s80_R0.8` en el barrido corto era **ruido** de contar 7
   eventos. Con estadística fiable (6 M) su eficiencia (0.046) es **igual** a la
   config de producción `s20_R3` (0.047). No hay ganancia real cambiando split/ROI.
2. **Estrechar la ROI no ayuda** aquí: a split fijo, R=1.5 dio menos cuentas que
   R=3 (descarta fotones dispersados que aún alcanzarían el sensor).
3. **Subir el split con ROI amplia desborda la RAM**: split 80 + R3 llegó a
   6.1 GB y lo mató el OOM-killer. La RAM de ~7.7 GB de la VM de WSL es el techo.
   `s80_R0.8` solo cupo (619 MB) porque la ROI estrecha mata casi todos los
   clones por ruleta rusa → sin ganancia neta.

**Decisión:** se mantiene la config de producción **`split 20 20` + ROI `R=3 cm`**,
la más eficiente que cabe en esta máquina. Para bajar el error del sensor, el
único camino viable aquí es **subir el número de historias** (ver tabla
ERROR vs HISTORIAS en `Main.txt`). En una máquina con más RAM se podría
reexplorar split alto + ROI amplia.

Datos crudos en `resultados_calibracion.csv`.
