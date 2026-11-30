#!/usr/bin/env bash
# ============================================================================
# ejecutar_casoC_porLotes.sh  -  CASO C (referencia puntual en AGUA, SIN detector)
# por LOTES, una fuente phsp por proceso. Mismo motor que el Caso B.
# ----------------------------------------------------------------------------
# QUE ES EL CASO C: scorer virtual (mundo paralelo, IsParallel) con la forma y
# volumen EXACTOS del sensor (cilindro R=0.47 mm, L=1.0 mm), en agua pura, a 5 cm,
# SIN el detector fisico. Mide D_agua,pura = la dosis que recibiria el agua sin
# el detector. Es el DENOMINADOR del factor de perturbacion del detector:
#     f = D_medio (Caso B) / D_agua,pura (Caso C)
# Ver Docs/CASOS_Y_DOSIMETRIA.md para la justificacion completa.
#
# VR: usa la MISMA reduccion de varianza del Caso B (SplittingBiasing.txt). La VR
# NO depende del detector; su ROI apunta al punto a 5 cm, que es justo donde esta
# el PointWater -> el Caso C es el escenario IDEAL para esa VR puntual (aqui la VR
# "brilla"). Mundo paralelo del scorer: no afecta la fisica (TOPAS doc 4.0, sec.
# 10.3 "Parallel Worlds", pag. 74).
#
# COMO SE CONSTRUYE CADA LOTE: se parte de Main.txt (misma geometria base/fisica/
# VR, todo en el top-level) y con sed se DESACTIVA el detector y se ACTIVA el
# PointWater:
#   - comenta los includeFile del detector (SemiflexMC001.txt) y su scorer,
#   - comenta el bloque de posicionamiento del detector (Ge/SemiflexMC001/*,
#     Ge/Meas*, Ge/WaterEntranceZ, Ge/SemiflexSensorOffset),
#   - comenta la fuente MULTIPLE, las 6 historias y Ts/Seed,
#   - AÑADE el includeFile del Scorer_PointWater, la fuente INDIVIDUAL del lote y
#     los overrides (phsp, historias, semilla, OutputFile propio del lote).
#
# USO (desde LINAC/):
#     bash ejecutar_casoC_porLotes.sh                 # 500 M en 12 lotes y combina
#     TOTAL_HIST=300000000 bash ejecutar_casoC_porLotes.sh
#     PASADAS=1 bash ejecutar_casoC_porLotes.sh
#     MEM_MAX=5G bash ejecutar_casoC_porLotes.sh
# Reanudable: los lotes con CSV ya escrito se SALTAN.
# ============================================================================
set -u
cd "$(dirname "$0")" || exit 1

TOTAL_HIST="${TOTAL_HIST:-500000000}"
PASADAS="${PASADAS:-2}"
MEM_MAX="${MEM_MAX:-6G}"
NPHSP=6
NLOTES=$((PASADAS * NPHSP))
HIST_POR_LOTE=$((TOTAL_HIST / NLOTES))

TOPAS_BIN="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/bin/topas"
export QT_QPA_PLATFORM_PLUGIN_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/Frameworks"
export TOPAS_G4_DATA_DIR="$HOME/Aplicaciones/GEANT4/G4DATA"
export LD_LIBRARY_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/lib:${LD_LIBRARY_PATH:-}"

PHSP_DIR="PhaseSpaces/Varian_TrueBeam_6MV"
OUTDIR="Results/lotes_casoC"
mkdir -p "$OUTDIR"

if pgrep -x topas >/dev/null 2>&1; then
    echo "[ABORTADO] Ya hay un proceso 'topas' corriendo."; exit 1
fi

STAMP="$(date '+%Y%m%d_%H%M')"
MASTERLOG="$OUTDIR/protocolo_${STAMP}.log"
echo "============================================================" | tee "$MASTERLOG"
echo " PROTOCOLO POR LOTES - CASO C (referencia en agua, sin detector)" | tee -a "$MASTERLOG"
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
    CSV="$OUTDIR/${TAG}_PointWaterDose.csv"
    LOG="$OUTDIR/${TAG}.log"

    if [ -s "$CSV" ] && grep -aq "," "$CSV"; then
        echo "[SALTADO] $TAG ya tiene CSV -> $CSV" | tee -a "$MASTERLOG"
        continue
    fi

    # --- Main del lote: Main.txt SIN detector + CON PointWater --------------
    MAIN="$OUTDIR/Main_${TAG}.txt"
    sed -E \
        -e 's|^(includeFile = Includes/Geometries/Detectors/SemiflexMC001/SemiflexMC001\.txt)|#\1  # (caso C: sin detector)|' \
        -e 's|^(includeFile = Includes/Scoring/Scorer_SemiflexMC001\.txt)|#\1  # (caso C: sin scorer de detector)|' \
        -e 's|^(s:Ge/SemiflexMC001/.*)|#\1|' \
        -e 's|^(d:Ge/SemiflexMC001/.*)|#\1|' \
        -e 's|^(d:Ge/Meas[A-Za-z]+.*)|#\1|' \
        -e 's|^(d:Ge/WaterEntranceZ.*)|#\1|' \
        -e 's|^(d:Ge/SemiflexSensorOffset.*)|#\1|' \
        -e 's|^(includeFile = Includes/Source/PhaseSpaceSource_Multiple\.txt)|#\1|' \
        -e 's|^(i:So/PhSp0[1-6]/NumberOfHistoriesInRun.*)|#\1|' \
        -e 's|^(i:Ts/Seed[[:space:]].*)|#\1|' \
        Main.txt > "$MAIN"
    cat >> "$MAIN" <<EOF

# ============================================================================
# OVERRIDES DEL LOTE $TAG (CASO C: referencia puntual en agua, sin detector)
# Anadido por ejecutar_casoC_porLotes.sh. Scorer PointWater + fuente INDIVIDUAL
# + salida propia del lote. Se combinan con Tests/sumar_lotes.py (--caso C).
# ============================================================================
includeFile = Includes/Scoring/Scorer_PointWater.txt
includeFile = Includes/Source/PhaseSpaceSource_OneByEnv.txt
s:So/PhSp/PhaseSpaceFileName     = "$PHSP"
i:So/PhSp/NumberOfHistoriesInRun = $HIST_POR_LOTE
i:Ts/Seed = $SEED
s:Sc/PtWaterDose/OutputFile = "$OUTDIR/${TAG}_PointWaterDose"
EOF

    echo | tee -a "$MASTERLOG"
    echo ">>> LOTE $SEED/$NLOTES : $TAG  ($HIST_POR_LOTE hist, phsp $k)  $(date '+%H:%M:%S')" | tee -a "$MASTERLOG"

    systemd-run --user --scope --expand-environment=no --unit="casoC_${TAG}_$$" \
        -p MemoryMax="$MEM_MAX" -p MemorySwapMax=0 \
        "$TOPAS_BIN" "$MAIN" > "$LOG" 2>&1
    ST=$?

    if [ "$ST" -eq 0 ] && [ -s "$CSV" ]; then
        LINE=$(grep -av '^#' "$CSV" | tail -1)
        echo "    [OK] $TAG -> $CSV" | tee -a "$MASTERLOG"
        echo "         $LINE" | tee -a "$MASTERLOG"
    elif [ "$ST" -eq 137 ] || grep -aqiE "killed|out of memory|bad_alloc" "$LOG"; then
        echo "    [MEMORIA] $TAG murio por RAM (codigo $ST). Baja HIST_POR_LOTE o MEM_MAX." | tee -a "$MASTERLOG"
    else
        echo "    [ERROR] $TAG salio con codigo $ST. Revisa $LOG" | tee -a "$MASTERLOG"
    fi
  done
done

echo | tee -a "$MASTERLOG"
echo "============================================================" | tee -a "$MASTERLOG"
echo " TODOS LOS LOTES PROCESADOS - combinando resultados..." | tee -a "$MASTERLOG"
echo "============================================================" | tee -a "$MASTERLOG"
python3 Tests/sumar_lotes.py "$OUTDIR" --quantity PointWaterDose 2>&1 | tee -a "$MASTERLOG"
echo | tee -a "$MASTERLOG"
echo "Protocolo CASO C terminado: $(date '+%Y-%m-%d %H:%M:%S')" | tee -a "$MASTERLOG"
echo "Log maestro: $MASTERLOG"
