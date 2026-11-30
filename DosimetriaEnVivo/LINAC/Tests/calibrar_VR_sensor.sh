#!/usr/bin/env bash
# ============================================================================
# calibrar_VR_sensor.sh  -  Calibra la reduccion de varianza PARA EL SENSOR.
# ----------------------------------------------------------------------------
# PROBLEMA: la VR (split + ROI de ruleta rusa) estaba calibrada con un punto en
# AGUA (PointWater), no con el sensor fisico (cilindro BCF-10 de RMax 0.47 mm,
# HL 0.5 mm). Resultado: en la corrida de 50 M solo 64 cuentas en el sensor y
# error ~15%. Aqui barremos SplitNumber y ROIRadius con CORRIDAS CORTAS (una
# fuente, pocas historias) y medimos la EFICIENCIA real en el sensor:
#     figura de merito  FOM = 1 / (error^2 * tiempo)   (mayor = mejor)
# La config con mayor FOM es la que se llevara a produccion.
#
# No toca los archivos de produccion: genera copias temporales en Tests/vrcal/.
# USO (desde LINAC/):   bash Tests/calibrar_VR_sensor.sh
# ============================================================================
set -u
cd "$(dirname "$0")/.." || exit 1   # raiz LINAC/

HIST="${HIST:-3000000}"             # historias por prueba (una sola fuente)
WORK="Tests/vrcal"
mkdir -p "$WORK"

TOPAS_BIN="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/bin/topas"
export QT_QPA_PLATFORM_PLUGIN_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/Frameworks"
export TOPAS_G4_DATA_DIR="$HOME/Aplicaciones/GEANT4/G4DATA"
export LD_LIBRARY_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/lib:${LD_LIBRARY_PATH:-}"

# Configuraciones a probar:  "etiqueta SPLIT ROIRADIUS_cm"
# (SPLIT se aplica a los dos subcomponentes: "N N")
# Se pueden sobreescribir pasando CONFIGS_FILE=<archivo> (una config por linea).
if [ -n "${CONFIGS_FILE:-}" ] && [ -f "$CONFIGS_FILE" ]; then
    mapfile -t CONFIGS < <(grep -vE '^\s*(#|$)' "$CONFIGS_FILE")
else
CONFIGS=(
  "s20_R3   20 3.0"     # actual de produccion (referencia)
  "s20_R1.5 20 1.5"     # ROI mas estrecha: enfoca clones al sensor
  "s40_R1.5 40 1.5"     # mas clones + ROI estrecha
  "s40_R0.8 40 0.8"     # ROI muy estrecha, centrada al sensor diminuto
  "s80_R0.8 80 0.8"     # split alto + ROI muy estrecha
)
fi

RESULTS="$WORK/resultados_calibracion.csv"
echo "etiqueta,split,roi_cm,count_in_bin,sum_Gy,error_pct,tiempo_s,FOM" > "$RESULTS"

echo "============================================================"
echo " CALIBRACION VR DEL SENSOR  -  $HIST historias por prueba"
echo "============================================================"

for cfg in "${CONFIGS[@]}"; do
    read -r TAG SPLIT ROI <<< "$cfg"
    echo
    echo ">>> Probando $TAG  (split $SPLIT $SPLIT, ROI R=$ROI cm)"

    # --- SplittingBiasing temporal con el split/ROI de esta prueba -----------
    SB="$WORK/SB_${TAG}.txt"
    # Copiamos el de produccion PERO quitando las lineas que definen SplitNumber
    # y ROIRadius (TOPAS prohibe definir dos veces el mismo parametro en un mismo
    # archivo). Luego anadimos los valores de esta prueba.
    grep -vE '^\s*(iv:Vr/ParticleSplit/SplitNumber|d:Vr/ParticleSplit/RussianRoulette/ROIRadius)\b' \
        Includes/VarianceReductionTechniques/SplittingBiasing.txt > "$SB"
    cat >> "$SB" <<EOF

# ---- Valores de calibracion ($TAG) ----
iv:Vr/ParticleSplit/SplitNumber  = 2 $SPLIT $SPLIT
d:Vr/ParticleSplit/RussianRoulette/ROIRadius = $ROI cm
EOF

    # --- Main de prueba: una sola fuente, pocas historias, scorer del sensor -
    MAIN="$WORK/Main_${TAG}.txt"
    cat > "$MAIN" <<EOF
# Main de CALIBRACION ($TAG) - generado por calibrar_VR_sensor.sh
includeFile = Includes/Geometries/Detectors/SemiflexMC001/SemiflexMC001.txt
s:Sc/SemiflexPrefix = "Tests/vrcal/${TAG}_"
includeFile = Includes/Scoring/Scorer_SemiflexMC001.txt
d:Ge/FieldX = 5. cm
d:Ge/FieldY = 5. cm
b:Vr/UseVarianceReduction = "True"
includeFile = $SB
includeFile = Includes/Geometries/Jaws.txt
includeFile = Includes/Geometries/WaterPhantomBox.txt
s:Ge/SemiflexMC001/Parent = "Phantom"
d:Ge/MeasDepth            = 5.0 cm
d:Ge/MeasLateralX         = 0. cm
d:Ge/MeasLateralY         = 0. cm
d:Ge/WaterEntranceZ       = 15. cm
d:Ge/SemiflexSensorOffset = 0.95 cm
d:Ge/SemiflexMC001/RotX = 0.  deg
d:Ge/SemiflexMC001/RotY = 90. deg
d:Ge/SemiflexMC001/RotZ = 0.  deg
d:Ge/SemiflexMC001/TransX = Ge/MeasLateralX + Ge/SemiflexSensorOffset cm
d:Ge/SemiflexMC001/TransY = Ge/MeasLateralY cm
d:Ge/SemiflexMC001/TransZ = Ge/WaterEntranceZ - Ge/MeasDepth cm
# Fuente individual (un phsp), pocas historias:
s:Ge/PhSpComponent/Type = "Group"
s:Ge/PhSpComponent/Parent = "IEC_B"
d:Ge/PhSpComponent/TransX = 0. cm
d:Ge/PhSpComponent/TransY = 0. cm
dc:Ge/PhSpComponent/TransZ = 100. cm
d:Ge/PhSpComponent/RotX = 180. deg
s:So/PhSp/Type = "PhaseSpace"
s:So/PhSp/Component = "PhSpComponent"
s:So/PhSp/PhaseSpaceFileName = "PhaseSpaces/Varian_TrueBeam_6MV/Varian_TrueBeam6MV_01"
b:So/PhSp/PhaseSpacePreCheck = "False"
i:So/PhSp/PhaseSpaceMultipleUse = 0
b:So/PhSp/LimitedAssumeEveryParticleIsNewHistory = "True"
i:So/PhSp/NumberOfHistoriesInRun = $HIST
sv:Ph/Default/Modules = 1 "g4em-standard_opt4"
b:Ge/CheckForOverlaps = "False"
i:Ts/Seed = 1
i:Ts/ShowHistoryCountAtInterval = 1000000
i:Ts/NumberOfThreads = 3
b:Ts/ShowCPUTime = "True"
b:Gr/Enable = "False"
b:Ts/UseQt = "False"
b:Ts/PauseBeforeQuit = "False"
s:Ge/World/Material  = "Air"
d:Ge/World/LX = 5. m
d:Ge/World/LY = 5. m
d:Ge/World/LZ = 5. m
b:Ge/World/Invisible = "True"
d:Ge/SSD = 100. cm
dc:Ge/SecondaryColimationPosition = 27.5 cm
d:Ge/JawsX/SourceToUpstreamSurfaceDistance = Ge/SecondaryColimationPosition cm
d:Ge/JawsY/SourceToUpstreamSurfaceDistance = Ge/JawsX/SourceToUpstreamSurfaceDistance + 7.81 cm
d:Ge/JawsX/NegativeFieldSetting = -1. * Ge/FieldX cm
d:Ge/JawsX/PositiveFieldSetting = Ge/FieldX cm
d:Ge/JawsY/NegativeFieldSetting = -1. * Ge/FieldY cm
d:Ge/JawsY/PositiveFieldSetting = Ge/FieldY cm
s:Ge/IEC_F/Type = "Group"
s:Ge/IEC_F/Parent = "World"
d:Ge/IEC_F/TransX = 0. cm
d:Ge/IEC_F/TransY = 0. cm
d:Ge/IEC_F/TransZ = 0. cm
s:Ge/IEC_G/Type = "Group"
s:Ge/IEC_G/Parent = "IEC_F"
d:Ge/IEC_G/TransX = 0. cm
d:Ge/IEC_G/TransY = 0. cm
d:Ge/IEC_G/TransZ = 0. cm
dc:Ge/IEC_G/RotX = 0. deg
dc:Ge/IEC_G/RotY = 0. deg
s:Ge/IEC_B/Type = "Group"
s:Ge/IEC_B/Parent = "IEC_G"
d:Ge/IEC_B/TransX = 0. cm
d:Ge/IEC_B/TransY = 0. cm
dc:Ge/IEC_B/TransZ = 0. cm
dc:Ge/IEC_B/RotZ = 0. deg
s:Ge/IEC_S/Type = "Group"
s:Ge/IEC_S/Parent = "IEC_F"
d:Ge/IEC_S/TransX = 0. cm
dc:Ge/IEC_S/TransY = 0. cm
d:Ge/IEC_S/TransZ = 0. cm
dc:Ge/IEC_S/RotZ = 0. deg
s:Ge/IEC_P/Type = "Group"
s:Ge/IEC_P/Parent = "IEC_S"
dc:Ge/IEC_P/TransX = 0. cm
dc:Ge/IEC_P/TransY = 0. cm
dc:Ge/IEC_P/TransZ = -15. cm
dc:Ge/IEC_P/RotX = 0. deg
dc:Ge/IEC_P/RotY = 0. deg
dc:Ge/IEC_P/RotZ = 0. deg
EOF

    # --- Corre bajo tope de RAM (igual que produccion) ----------------------
    LOG="$WORK/log_${TAG}.log"
    T0=$(date +%s)
    systemd-run --user --scope --expand-environment=no --unit="vrcal_${TAG}_$$" \
        -p MemoryMax=6G -p MemorySwapMax=0 \
        "$TOPAS_BIN" "$MAIN" > "$LOG" 2>&1 &
    TOPAS_PID=$!
    # Muestreo de RAM pico del arbol de TOPAS mientras corre (RSS total en MB).
    PEAK_MB=0
    while kill -0 "$TOPAS_PID" 2>/dev/null; do
        RSS=$(ps -C topas -o rss= 2>/dev/null | awk '{s+=$1} END{print s+0}')
        MB=$((RSS/1024))
        [ "$MB" -gt "$PEAK_MB" ] && PEAK_MB=$MB
        sleep 2
    done
    wait "$TOPAS_PID"
    T1=$(date +%s)
    DT=$((T1 - T0))
    echo "    RAM pico de TOPAS: ${PEAK_MB} MB"

    # --- Lee el CSV del sensor y calcula error + FOM -----------------------
    CSV="Tests/vrcal/${TAG}_SemiflexDose.csv"
    python3 - "$CSV" "$DT" "$TAG" "$SPLIT" "$ROI" "$RESULTS" <<'PY'
import sys, math
csv, dt, tag, split, roi, out = sys.argv[1:7]
dt=float(dt)
try:
    line=[l for l in open(csv) if l.strip() and not l.startswith('#')][-1]
    sum_d, mean, sd, count = [float(x) for x in line.split(',')]
    count=int(count)
    N = sum_d/mean if mean else 0
    err = sd/(mean*math.sqrt(N)) if (mean and N>0) else float('nan')
    fom = 1.0/((err**2)*dt) if (err==err and err>0 and dt>0) else 0
    print(f"    count={count}  sum={sum_d:.4e} Gy  error={err*100:.2f}%  t={dt}s  FOM={fom:.4g}")
    with open(out,'a') as f:
        f.write(f"{tag},{split},{roi},{count},{sum_d:.6e},{err*100:.3f},{dt},{fom:.6g}\n")
except Exception as e:
    print(f"    [ERROR leyendo {csv}: {e}]")
    tail=open(csv.replace(f'{tag}_SemiflexDose.csv','') + f'log_{tag}.log' if False else '/dev/null').read() if False else ''
    with open(out,'a') as f:
        f.write(f"{tag},{split},{roi},ERROR,,,{int(dt)},\n")
PY
done

echo
echo "============================================================"
echo " RESUMEN (ordenado por FOM, mayor = mas eficiente):"
echo "============================================================"
{ head -1 "$RESULTS"; tail -n +2 "$RESULTS" | sort -t, -k8 -gr; } | column -t -s,
echo
echo "CSV completo: $RESULTS"
