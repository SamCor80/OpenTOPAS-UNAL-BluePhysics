#!/usr/bin/env bash
# ============================================================================
# ejecutar_casoA_porLotes.sh  -  CASO A (fantoma voxelizado, SIN detector) por
# LOTES, una fuente phsp por proceso. Mismo motor que B y C.
# ----------------------------------------------------------------------------
# QUE ES EL CASO A: mide dosis "del paciente" SIN detector, en mundos paralelos:
#   - PDD (columna 5x5 mm, 305 bins de 1 mm en profundidad)
#   - Perfiles transversales X e Y (a 5 cm de profundidad)
#   - Mapa superficial de dosis
#   - Fluencia de energia de fotones en profundidad (para comparar con Caso D)
#
# VR ESPECIFICA DEL CASO A (NO la del B/C):
#   includeFile = Includes/VarianceReductionTechniques/SplittingBiasing_CasoA.txt
#   Splitting geometrico MODESTO (split 8 8) y ruleta rusa DESACTIVADA, para
#   mejorar la estadistica en TODOS los voxels por igual SIN vaciar ninguno (una
#   ROI puntual, como la del B/C, vaciaria la PDD). RAM baja. Ver ese archivo y
#   Docs/CASOS_Y_DOSIMETRIA.md.
#
# COMO SE CONSTRUYE CADA LOTE: se parte de Main.txt y con sed se DESACTIVA el
# detector, se SUSTITUYE la VR del B/C por la del A, la fuente multiple por una
# individual, y se AÑADEN los 5 scorers del Caso A con salida propia del lote.
#
# USO (desde LINAC/):
#     bash ejecutar_casoA_porLotes.sh
#     TOTAL_HIST=500000000 bash ejecutar_casoA_porLotes.sh   # mas estadistica
#     PASADAS=1 bash ejecutar_casoA_porLotes.sh
#     MEM_MAX=5G bash ejecutar_casoA_porLotes.sh
# Reanudable: los lotes cuyo PDD ya este escrito se SALTAN.
# Combinacion: al final llama a Tests/sumar_lotes_binned.py (suma bin a bin).
# ============================================================================
set -u
cd "$(dirname "$0")" || exit 1

TOTAL_HIST="${TOTAL_HIST:-250000000}"   # 250 M: compromiso elegido para el Caso A
                                        # (PDD ~3.2%, perfiles ~5%, fluencia <1%, punto
                                        # de 5 cm comparable con el Caso C que corrio a
                                        # 500M). Subir a 500M solo mejora ~x1.4. Ver
                                        # Docs/CASOS_Y_DOSIMETRIA.md / INTERPRETACION.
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
OUTDIR="Results/lotes_casoA"
mkdir -p "$OUTDIR"

if pgrep -x topas >/dev/null 2>&1; then
    echo "[ABORTADO] Ya hay un proceso 'topas' corriendo."; exit 1
fi

STAMP="$(date '+%Y%m%d_%H%M')"
MASTERLOG="$OUTDIR/protocolo_${STAMP}.log"
echo "============================================================" | tee "$MASTERLOG"
echo " PROTOCOLO POR LOTES - CASO A (fantoma voxelizado, sin detector)" | tee -a "$MASTERLOG"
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
    PDDCSV="$OUTDIR/${TAG}_PDD.csv"
    LOG="$OUTDIR/${TAG}.log"

    if [ -s "$PDDCSV" ] && grep -aq "," "$PDDCSV"; then
        echo "[SALTADO] $TAG ya tiene PDD -> $PDDCSV" | tee -a "$MASTERLOG"
        continue
    fi

    # --- Main del lote: Main.txt SIN detector, VR del A, 5 scorers del A -----
    MAIN="$OUTDIR/Main_${TAG}.txt"
    sed -E \
        -e 's|^(includeFile = Includes/Geometries/Detectors/SemiflexMC001/SemiflexMC001\.txt)|#\1  # (caso A: sin detector)|' \
        -e 's|^(includeFile = Includes/Scoring/Scorer_SemiflexMC001\.txt)|#\1  # (caso A: sin scorer de detector)|' \
        -e 's|^(includeFile = Includes/VarianceReductionTechniques/SplittingBiasing\.txt)|#\1  # (caso A: usa VR propia)|' \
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
# OVERRIDES DEL LOTE $TAG (CASO A: PDD + perfiles + mapa + fluencia, sin detector)
# Anadido por ejecutar_casoA_porLotes.sh. VR propia del A + 5 scorers + fuente
# individual + salida propia del lote. Se combinan con sumar_lotes_binned.py.
# ============================================================================
includeFile = Includes/VarianceReductionTechniques/SplittingBiasing_CasoA.txt
includeFile = Includes/Scoring/Scorer_PDD.txt
includeFile = Includes/Scoring/Scorer_TransversalProfiles.txt
includeFile = Includes/Scoring/Scorer_SurfaceMap.txt
includeFile = Includes/Scoring/Scorer_EnergyFluenceA.txt
includeFile = Includes/Source/PhaseSpaceSource_OneByEnv.txt
s:So/PhSp/PhaseSpaceFileName     = "$PHSP"
i:So/PhSp/NumberOfHistoriesInRun = $HIST_POR_LOTE
i:Ts/Seed = $SEED
s:Sc/PDD/OutputFile     = "$OUTDIR/${TAG}_PDD"
s:Sc/PerfilX/OutputFile = "$OUTDIR/${TAG}_PerfilX"
s:Sc/PerfilY/OutputFile = "$OUTDIR/${TAG}_PerfilY"
s:Sc/SurfMap/OutputFile = "$OUTDIR/${TAG}_MapaSuperficial"
s:Sc/FluenceA/OutputFile = "$OUTDIR/${TAG}_EnergyFluencePhotons"
EOF

    echo | tee -a "$MASTERLOG"
    echo ">>> LOTE $SEED/$NLOTES : $TAG  ($HIST_POR_LOTE hist, phsp $k)  $(date '+%H:%M:%S')" | tee -a "$MASTERLOG"

    systemd-run --user --scope --expand-environment=no --unit="casoA_${TAG}_$$" \
        -p MemoryMax="$MEM_MAX" -p MemorySwapMax=0 \
        "$TOPAS_BIN" "$MAIN" > "$LOG" 2>&1
    ST=$?

    if [ "$ST" -eq 0 ] && [ -s "$PDDCSV" ]; then
        echo "    [OK] $TAG (PDD, perfiles, mapa, fluencia escritos)" | tee -a "$MASTERLOG"
    elif [ "$ST" -eq 137 ] || grep -aqiE "killed|out of memory|bad_alloc" "$LOG"; then
        echo "    [MEMORIA] $TAG murio por RAM (codigo $ST). Baja SplitNumber (VR del A) o MEM_MAX." | tee -a "$MASTERLOG"
    else
        echo "    [ERROR] $TAG salio con codigo $ST. Revisa $LOG" | tee -a "$MASTERLOG"
    fi
  done
done

echo | tee -a "$MASTERLOG"
echo "============================================================" | tee -a "$MASTERLOG"
echo " TODOS LOS LOTES PROCESADOS - combinando (suma bin a bin)..." | tee -a "$MASTERLOG"
echo "============================================================" | tee -a "$MASTERLOG"
for suf in PDD PerfilX PerfilY MapaSuperficial EnergyFluencePhotons; do
    echo "--- combinando $suf ---" | tee -a "$MASTERLOG"
    python3 Tests/sumar_lotes_binned.py "$OUTDIR" "$suf" 2>&1 | tee -a "$MASTERLOG"
done
echo | tee -a "$MASTERLOG"
echo "Protocolo CASO A terminado: $(date '+%Y-%m-%d %H:%M:%S')" | tee -a "$MASTERLOG"
echo "Log maestro: $MASTERLOG"
