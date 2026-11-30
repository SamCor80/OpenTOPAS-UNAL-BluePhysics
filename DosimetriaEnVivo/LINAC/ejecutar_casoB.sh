#!/usr/bin/env bash
# ============================================================================
# ejecutar_casoB.sh  -  Lanza la simulacion (Main.txt) con un TOPE DE MEMORIA.
# ----------------------------------------------------------------------------
# POR QUE ESTE LANZADOR (no "topas Main.txt" a secas):
# Esta corre en WSL. Los ~7.7 GB que ve Linux son un limite que WSL reserva de
# la RAM de Windows, NO memoria dedicada. Cuando TOPAS + las pistas clonadas de
# la reduccion de varianza agotan esa RAM y el swap, la VM de WSL entera entra
# en thrashing y se vuelve irresponsiva (terminales colgadas, 'wsl' nuevo que no
# arranca). Fue lo que colgo la corrida hacia las 17 M historias.
#
# SOLUCION: correr TOPAS dentro de un "scope" de systemd con:
#   - MemoryMax     = tope duro de RAM para TOPAS (deja aire al sistema + Kiro).
#   - MemorySwapMax = 0  -> PROHIBE el swap de TOPAS. Asi, si TOPAS se pasa del
#     tope, el OOM-killer lo MATA SOLO A EL de inmediato, en vez de arrastrar a
#     toda la VM de WSL al thrashing. No pierdes terminales ni la sesion de Kiro.
#
# Si TOPAS muere por memoria veras en pantalla/el codigo de salida una senal de
# OOM (137 / "Killed"); baja entonces NumberOfThreads o SplitNumber y reintenta.
#
# USO (desde la carpeta LINAC/):
#     bash ejecutar_casoB.sh            # tope por defecto (6 GB), semilla de Main.txt
#     MEM_MAX=5G bash ejecutar_casoB.sh # cambia el tope de RAM
#     SEED=2 bash ejecutar_casoB.sh     # sobrescribe Ts/Seed (util para lotes)
# ============================================================================
set -u
cd "$(dirname "$0")" || exit 1

# --- Parametros ajustables por variable de entorno -------------------------
MEM_MAX="${MEM_MAX:-6G}"          # tope de RAM para TOPAS (de los ~7.7 GB totales)
INPUT="${INPUT:-Main.txt}"        # archivo de entrada de TOPAS
SEED="${SEED:-}"                  # si se define, sobrescribe Ts/Seed de Main.txt

TOPAS_WRAPPER="$HOME/shellScripts/topas"   # wrapper que exporta el entorno TOPAS/G4

# --- No lanzar dos corridas a la vez ---------------------------------------
if pgrep -x topas >/dev/null 2>&1; then
    echo "[ABORTADO] Ya hay un proceso 'topas' corriendo. Revisa con ver_avance.sh."
    exit 1
fi

# --- Comprobaciones basicas -------------------------------------------------
[ -f "$INPUT" ]          || { echo "[ERROR] No existe el input '$INPUT'."; exit 1; }
[ -x "$TOPAS_WRAPPER" ]  || { echo "[ERROR] No encuentro el wrapper $TOPAS_WRAPPER."; exit 1; }

mkdir -p Results
STAMP="$(date '+%Y%m%d_%H%M')"
LOG="Results/run_casoB_${STAMP}.log"

# --- Entorno de TOPAS (lo mismo que hace el wrapper ~/shellScripts/topas) ---
export QT_QPA_PLATFORM_PLUGIN_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/Frameworks"
export TOPAS_G4_DATA_DIR="$HOME/Aplicaciones/GEANT4/G4DATA"
export LD_LIBRARY_PATH="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/lib:${LD_LIBRARY_PATH:-}"
TOPAS_BIN="$HOME/Aplicaciones/TOPAS/OpenTOPAS-install/bin/topas"

# --- Semilla opcional (lotes con semillas distintas) ------------------------
# TOPAS 4.0 NO tiene flag de override: cualquier argumento extra se interpreta
# como OTRO archivo de parametros, que se carga DESPUES y puede redefinir
# valores del Main. Por eso, si se pide SEED, generamos un include temporal que
# solo redefine Ts/Seed y lo pasamos como 2o archivo. (Ts/Seed es modificable.)
SEED_FILE=""
EXTRA_ARGS=()
cleanup() { [ -n "$SEED_FILE" ] && rm -f "$SEED_FILE"; }
trap cleanup EXIT
if [ -n "$SEED" ]; then
    SEED_FILE="$(mktemp --suffix=.txt)"
    echo "i:Ts/Seed = $SEED" > "$SEED_FILE"
    EXTRA_ARGS=("$SEED_FILE")
    echo "   (semilla sobrescrita: Ts/Seed=$SEED  via $SEED_FILE)"
fi

echo "============================================================"
echo "  LANZANDO CASO B con tope de memoria"
echo "    input    : $INPUT"
echo "    log      : $LOG"
echo "    MemoryMax: $MEM_MAX   (swap PROHIBIDO para TOPAS)"
echo "    inicio   : $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================================"
echo "  Sigue el avance en OTRA terminal con:  bash ver_avance.sh"
echo "  (o:  tail -f $LOG )"
echo "============================================================"

# --- Lanzamiento dentro del scope de systemd con tope de RAM ---------------
# --scope     : ejecuta en primer plano, dentro de un cgroup transitorio.
# MemoryMax   : tope duro de RAM del scope (TOPAS + sus hilos).
# MemorySwapMax=0 : sin swap -> OOM mata TOPAS en vez de thrashing de la VM.
systemd-run --user --scope \
    --expand-environment=no \
    --unit="topas_casoB_${STAMP}" \
    -p MemoryMax="$MEM_MAX" \
    -p MemorySwapMax=0 \
    "$TOPAS_BIN" "$INPUT" "${EXTRA_ARGS[@]}" 2>&1 | tee "$LOG"

STATUS=${PIPESTATUS[0]}
echo "============================================================"
if [ "$STATUS" -eq 0 ]; then
    echo "[OK] TOPAS termino sin error (codigo 0) a las $(date '+%H:%M:%S')."
    echo "     Revisa los CSV del sensor con:  bash ver_avance.sh"
elif [ "$STATUS" -eq 137 ] || grep -aqiE "killed|out of memory|std::bad_alloc" "$LOG"; then
    echo "[MEMORIA] TOPAS fue TERMINADO por falta de memoria (codigo $STATUS)."
    echo "     -> Baja Ts/NumberOfThreads (p.ej. a 2) o el SplitNumber de la VR,"
    echo "        o sube MEM_MAX si queda RAM libre, y reintenta."
    echo "     La VM de WSL siguio viva: NO hace falta reiniciar."
else
    echo "[ERROR] TOPAS salio con codigo $STATUS. Revisa el final de $LOG."
fi
echo "============================================================"
exit "$STATUS"
