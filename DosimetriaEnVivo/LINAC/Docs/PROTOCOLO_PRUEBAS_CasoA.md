# Protocolo de pruebas del Caso A (ejecutar DESPUÉS de que termine el Caso C)

El Caso A ya está configurado y verificado de forma ESTÁTICA (sintaxis de
scripts, Main de lote generado correctamente, sumador bin-a-bin validado con
datos sintéticos). Falta la verificación EN EJECUCIÓN: confirmar que TOPAS
arranca de verdad con la VR del Caso A y los 5 scorers, y que la PDD ya NO sale
vacía (el problema que tenía la VR puntual del Caso B/C).

Estas pruebas NO se corrieron todavía para no competir por la RAM con el Caso C
en curso. **Ejecutarlas solo cuando el Caso C haya terminado** (comprobar con
`bash ver_avance.sh` o que no haya proceso `topas`).

---

## Paso 0 — Confirmar que el Caso C terminó
```bash
cd ~/Simulaciones/Proyectos/OpenTOPAS-UNAL-BP/DosimetriaEnVivo/LINAC
pgrep -x topas && echo "AÚN corriendo, esperar" || echo "libre, se puede probar"
ls Results/lotes_casoC/COMBINADO_resultado.csv   # debe existir si C terminó
```

## Paso 1 — Humo del Caso A (6 lotes de 1 M, ~5-8 min)
Confirma que TOPAS arranca con la VR del A y escribe los 5 CSV, y que la PDD
tiene dosis en TODO el rango (no vacía como con la VR puntual).
```bash
TOTAL_HIST=6000000 PASADAS=1 bash ejecutar_casoA_porLotes.sh
```
Qué mirar al terminar:
```bash
# (a) ¿la PDD tiene dosis en profundidad (no todo ceros/nan)?
grep -av '^#' Results/lotes_casoA/COMBINADO_PDD.csv | awk -F, '{if ($4+0>0) c++} END{print c, "bins con dosis (de ~305)"}'
# (b) ¿se generaron los 5 combinados?
ls Results/lotes_casoA/COMBINADO_*.csv
# (c) ¿la fluencia de fotones salió?
grep -av '^#' Results/lotes_casoA/COMBINADO_EnergyFluencePhotons.csv | head -3
```
CRITERIO DE ÉXITO: la PDD tiene dosis en la mayoría de los ~305 bins (no solo
cerca de 5 cm). Si estuviera vacía o solo con señal cerca de 5 cm, la VR estaría
matando voxels (no debería, porque la ruleta rusa está desactivada; avisar).

## Paso 2 — Vigilar la RAM durante el humo (en otra terminal)
La VR del A es modesta (split 8, sin ruleta) y debería usar POCA RAM. Confirmar:
```bash
# mientras corre el humo, de vez en cuando:
ps -C topas -o rss= | awk '{s+=$1} END{printf "RAM TOPAS: %d MB\n", s/1024}'
```
Esperado: bastante por debajo del tope de 6 GB (los voxels grandes + split
modesto consumen poco). Si se acercara al tope, bajar SplitNumber en
`Includes/VarianceReductionTechniques/SplittingBiasing_CasoA.txt` (de 8 8 a 4 4).

## Paso 3 — Si el humo va bien: limpiar y lanzar la corrida real
```bash
rm -rf Results/lotes_casoA          # borrar los lotes de 1 M del humo
bash ejecutar_casoA_porLotes.sh     # 250 M en 12 lotes (~21 M c/u), reanudable
```
Seguir el avance en otra terminal con `bash ver_avance.sh`.

## Paso 4 — Comparar con los resultados previos y entre casos
```bash
# PDD nueva (con VR del A) vs la previa con ruido (PhSp_PDD.csv):
#   comparar forma y nivel de ruido (columna Error_rel_pct del COMBINADO).
# Validación cruzada en el punto de 5 cm: dosis del voxel central del PDD (A) vs
#   PointWater (C) vs DoseToWater del sensor (B). Deberían concordar dentro de
#   sus incertidumbres combinadas.
```

---

## Qué revisar si algo falla

| Síntoma | Causa probable | Acción |
|---|---|---|
| PDD vacía / solo señal a 5 cm | la VR puntual se coló | confirmar que el Main de lote incluye `SplittingBiasing_CasoA.txt` y NO `SplittingBiasing.txt` |
| TOPAS aborta al leer parámetros | parámetro en dos cadenas de include | mirar el mensaje; suele pedir fijar algo en el top-level del Main de lote |
| RAM cerca del tope | split demasiado alto para los voxels | bajar SplitNumber a 4 4 en la VR del Caso A |
| Un COMBINADO no se genera | sufijo de CSV no coincide | revisar nombres en `ejecutar_casoA_porLotes.sh` vs los OutputFile de los scorers |

Archivos implicados (todos ya creados):
- `ejecutar_casoA_porLotes.sh` (organizador del Caso A)
- `Includes/VarianceReductionTechniques/SplittingBiasing_CasoA.txt` (VR propia)
- `Includes/Scoring/Scorer_EnergyFluenceA.txt` (fluencia de energía nueva)
- `Tests/sumar_lotes_binned.py` (combina bin a bin)
