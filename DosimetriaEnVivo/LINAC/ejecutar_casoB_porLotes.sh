#!/usr/bin/env bash
# ============================================================================
# ejecutar_casoB_porLotes.sh  -  CASO B en LOTES, una fuente phsp por proceso.
# ----------------------------------------------------------------------------
# POR QUE POR LOTES (no el Main.txt monolitico):
# Correr las 6 fuentes phsp en un solo proceso TOPAS acumula memoria (~76 MB por
# millon de historias POR FUENTE, medido en esta maquina) y agota la RAM de la
# VM de WSL: la corrida de 6 fuentes murio a ~12 M historias con pico >6 GB.
# Corriendo UNA fuente por proceso TOPAS:
#   - solo un phsp activo a la vez  -> mucho menos crecimiento de RAM,
#   - cada lote arranca limpio y LIBERA toda la RAM al terminar (el leak se
#     reinicia 12 veces), y
#   - cada lote va bajo un tope de RAM (systemd-run): si uno se pasa, muere SOLO
#     ese lote y el protocolo sigue con el siguiente; la VM de WSL no se cuelga.
#
# PLAN (camino A, 500 M totales):
#   12 lotes = 2 PASADAS x 6 phsp.  Historias por lote: 500M/12 ~ 41.67 M.
#   Cada lote ~3.2 GB de RAM pico (bajo el tope). Semilla distinta por lote para
#   que las dos pasadas del mismo phsp NO repitan la misma secuencia aleatoria.
#   Cada lote escribe su CSV en Results/lotes/. Al final se COMBINAN con
#   sumar_lotes.py (promedio ponderado por historias + propagacion de error).
#
# USO (desde LINAC/):
#     bash ejecutar_casoB_porLotes.sh                 # corre los 12 lotes y combina
#     TOTAL_HIST=300000000 bash ejecutar_casoB_porLotes.sh   # otro total
#     PASADAS=1 bash ejecutar_casoB_porLotes.sh       # 6 lotes (una pasada)
#     MEM_MAX=5G bash ejecutar_casoB_porLotes.sh      # otro tope de RAM
# Reanudar: si se interrumpe, los lotes con CSV ya escrito se SALTAN (resume).
# ============================================================================
set -u
cd "$(dirname "$0")" || exit 1

TOTAL_HIST="${TOTAL_HIST:-500000000}"   # historias totales objetivo
PASADAS="${PASADAS:-2}"                 # pasadas por cada uno de los 6 phsp
MEM_MAX="${MEM_MAX:-6G}"                # tope de RAM por lote
NPHSP=6
NLOTES=$((PASADAS * NPHSP))
HIST_POR_LOTE=$((TOTAL_HIST / NLOTES))

TOPAS_BIN="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/bin/topas"
export QT_QPA_PLATFORM_PLUGIN_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/Frameworks"
export TOPAS_G4_DATA_DIR="$HOME/Aplicaciones/GEANT4/G4DATA"
export LD_LIBRARY_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/lib:${LD_LIBRARY_PATH:-}"

PHSP_DIR="PhaseSpaces/Varian_TrueBeam_6MV"
OUTDIR="Results/lotes"
mkdir -p "$OUTDIR"

if pgrep -x topas >/dev/null 2>&1; then
    echo "[ABORTADO] Ya hay un proceso 'topas' corriendo."; exit 1
fi

STAMP="$(date '+%Y%m%d_%H%M')"
MASTERLOG="$OUTDIR/protocolo_${STAMP}.log"
echo "============================================================" | tee "$MASTERLOG"
echo " PROTOCOLO POR LOTES - CASO B" | tee -a "$MASTERLOG"
echo "   total objetivo : $TOTAL_HIST historias" | tee -a "$MASTERLOG"
echo "   lotes          : $NLOTES ($PASADAS pasadas x $NPHSP phsp)" | tee -a "$MASTERLOG"
echo "   por lote       : $HIST_POR_LOTE historias" | tee -a "$MASTERLOG"
echo "   tope RAM/lote  : $MEM_MAX (swap prohibido)" | tee -a "$MASTERLOG"
echo "   inicio         : $(date '+%Y-%m-%d %H:%M:%S')" | tee -a "$MASTERLOG"
echo "============================================================" | tee -a "$MASTERLOG"

SEED=0
for ((p=1; p<=PASADAS; p++)); do
  for ((k=1; k<=NPHSP; k++)); do
    SEED=$((SEED + 1))
    PHSP=$(printf "%s/Varian_TrueBeam6MV_%02d" "$PHSP_DIR" "$k")
    TAG=$(printf "p%d_phsp%02d_seed%02d" "$p" "$k" "$SEED")
    CSV="$OUTDIR/${TAG}_SemiflexDose.csv"
    LOG="$OUTDIR/${TAG}.log"

    # --- Resume: si el CSV ya existe y tiene datos, saltar este lote ---------
    if [ -s "$CSV" ] && grep -aq "," "$CSV"; then
        echo "[SALTADO] $TAG ya tiene CSV -> $CSV" | tee -a "$MASTERLOG"
        continue
    fi

    # --- Main del lote: COPIA de Main.txt con la fuente intercambiada --------
    # Se parte del Main.txt real (misma geometria/fisica/VR, todo en el top-level
    # para no crear conflictos de "parametro en dos cadenas de include"). Con sed:
    #   - comenta el includeFile de la fuente MULTIPLE y las 6 lineas de historias,
    #   - comenta i:Ts/Seed (se redefine por lote),
    # y al final se anade la fuente INDIVIDUAL de este lote + overrides.
    MAIN="$OUTDIR/Main_${TAG}.txt"
    sed -E \
        -e 's|^(includeFile = Includes/Source/PhaseSpaceSource_Multiple\.txt)|#\1  # (lote: fuente individual)|' \
        -e 's|^(i:So/PhSp0[1-6]/NumberOfHistoriesInRun.*)|#\1|' \
        -e 's|^(i:Ts/Seed[[:space:]].*)|#\1|' \
        Main.txt > "$MAIN"
    cat >> "$MAIN" <<EOF

# ============================================================================
# OVERRIDES DEL LOTE $TAG (pasada $p, phsp $k, seed $SEED)
# Anadido por ejecutar_casoB_porLotes.sh. Fuente INDIVIDUAL (un phsp) + salida
# propia del lote. Se combinan todos los lotes con Tests/sumar_lotes.py.
# ============================================================================
includeFile = Includes/Source/PhaseSpaceSource_OneByEnv.txt
s:So/PhSp/PhaseSpaceFileName     = "$PHSP"
i:So/PhSp/NumberOfHistoriesInRun = $HIST_POR_LOTE
i:Ts/Seed = $SEED
s:Sc/SemiflexDose/OutputFile        = "$OUTDIR/${TAG}_SemiflexDose"
s:Sc/SemiflexDoseToWater/OutputFile = "$OUTDIR/${TAG}_SemiflexDoseToWater"
EOF

    echo | tee -a "$MASTERLOG"
    echo ">>> LOTE $SEED/$NLOTES : $TAG  ($HIST_POR_LOTE hist, phsp $k)  $(date '+%H:%M:%S')" | tee -a "$MASTERLOG"

    systemd-run --user --scope --expand-environment=no --unit="casoB_${TAG}_$$" \
        -p MemoryMax="$MEM_MAX" -p MemorySwapMax=0 \
        "$TOPAS_BIN" "$MAIN" > "$LOG" 2>&1
    ST=$?

    if [ "$ST" -eq 0 ] && [ -s "$CSV" ]; then
        LINE=$(grep -av '^#' "$CSV" | tail -1)
        echo "    [OK] $TAG -> $CSV" | tee -a "$MASTERLOG"
        echo "         $LINE" | tee -a "$MASTERLOG"
    elif [ "$ST" -eq 137 ] || grep -aqiE "killed|out of memory|bad_alloc" "$LOG"; then
        echo "    [MEMORIA] $TAG murio por RAM (codigo $ST). Baja HIST_POR_LOTE o MEM_MAX." | tee -a "$MASTERLOG"
        echo "              El protocolo continua con el siguiente lote." | tee -a "$MASTERLOG"
    else
        echo "    [ERROR] $TAG salio con codigo $ST. Revisa $LOG" | tee -a "$MASTERLOG"
    fi
  done
done

echo | tee -a "$MASTERLOG"
echo "============================================================" | tee -a "$MASTERLOG"
echo " TODOS LOS LOTES PROCESADOS - combinando resultados..." | tee -a "$MASTERLOG"
echo "============================================================" | tee -a "$MASTERLOG"
python3 Tests/sumar_lotes.py "$OUTDIR" 2>&1 | tee -a "$MASTERLOG"
echo | tee -a "$MASTERLOG"
echo "Protocolo terminado: $(date '+%Y-%m-%d %H:%M:%S')" | tee -a "$MASTERLOG"
echo "Log maestro: $MASTERLOG"
