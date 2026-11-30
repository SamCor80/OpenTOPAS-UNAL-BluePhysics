#!/usr/bin/env bash
# ============================================================================
# ver_avance.sh  -  Vistazo rapido al estado de la simulacion CASO B.
# Solo LEE informacion; no toca ni interfiere con la corrida.
# Uso (desde la carpeta LINAC/):   bash ver_avance.sh
# ============================================================================
cd "$(dirname "$0")" || exit 1

echo "============================================================"
echo "  ESTADO DE LA SIMULACION  -  $(date '+%Y-%m-%d %H:%M:%S')"
echo "============================================================"

# --- 1. Esta viva la simulacion? ---
if pgrep -x topas >/dev/null 2>&1; then
    echo "[CORRIENDO]  La simulacion sigue en marcha."
else
    echo "[TERMINADA o DETENIDA]  No hay proceso 'topas' activo."
    echo "   -> Si ya termino, revisa los CSV en Results/ (ver abajo)."
fi

# --- 2. CPU y RAM que consume TOPAS ---
echo
echo "--- Consumo de TOPAS ---"
ps -C topas -o pid,%cpu,rss --no-headers 2>/dev/null \
  | awk '{printf "   PID %-7s  CPU %5s%%  RAM %6.0f MB\n", $1, $2, $3/1024}'
ps -C topas -o rss --no-headers 2>/dev/null \
  | awk '{s+=$1} END {if(s>0) printf "   RAM TOTAL de TOPAS: %.0f MB\n", s/1024}'

# --- 3. RAM del sistema: la senal de alarma es el SWAP ---
echo
echo "--- Memoria del sistema (vigila SWAP; debe quedarse cerca de 0) ---"
free -h | grep -E "Mem|Swap" | sed 's/^/   /'

# --- 4. Progreso en numero de historias ---
echo
echo "--- Progreso (ultimas historias reportadas) ---"
LOG=$(ls -t Results/run_casoB_*.log 2>/dev/null | head -1)
if [ -n "$LOG" ]; then
    echo "   log: $LOG"
    # --- Progreso vs. TOTAL de historias pedidas ---------------------------
    # El contador "History:" del log es el ACUMULADO de la corrida combinada
    # (un solo Run: 0 reparte el muestreo entre los 6 phsp), NO es por fuente.
    # El total pedido = suma de los 6 NumberOfHistoriesInRun ACTIVOS en Main.txt
    # (se ignoran los comentados con '#'). Se lee de Main.txt para no desfasarse.
    TOTAL=$(grep -aE '^[[:space:]]*i:So/PhSp[0-9]+/NumberOfHistoriesInRun' Main.txt 2>/dev/null \
            | awk -F= '{gsub(/[^0-9]/,"",$2); s+=$2} END{print s}')
    DONE=$(grep -a "History:" "$LOG" | tail -1 | sed -E 's/.*History:[[:space:]]*([0-9]+).*/\1/')
    echo "   ultima historia reportada: ${DONE:-0}"
    if [ -n "$TOTAL" ] && [ "$TOTAL" -gt 0 ] && [ -n "$DONE" ]; then
        awk -v d="$DONE" -v t="$TOTAL" 'BEGIN{
            pct = 100.0*d/t;
            printf "   TOTAL pedido: %d historias  (6 fuentes)\n", t;
            printf "   PROGRESO: %.1f%%  ->  faltan %d historias (%.1f%%)\n", pct, t-d, 100.0-pct;
        }'
        # Estimacion de ritmo y tiempo restante a partir del nombre del log
        # (run_casoB_YYYYMMDD_HHMM.log marca el inicio) y su ultima escritura.
        START_EPOCH=$(echo "$LOG" | sed -E 's|.*run_casoB_([0-9]{8})_([0-9]{2})([0-9]{2})\.log|\1 \2:\3|' \
                      | awk '{print substr($1,1,4)"-"substr($1,5,2)"-"substr($1,7,2)" "$2}' \
                      | { read d; date -d "$d" +%s 2>/dev/null; })
        LOGMTIME=$(stat -c %Y "$LOG")
        if [ -n "$START_EPOCH" ] && [ "$LOGMTIME" -gt "$START_EPOCH" ] && [ "$DONE" -gt 0 ]; then
            ELAPSED=$((LOGMTIME - START_EPOCH))
            awk -v d="$DONE" -v t="$TOTAL" -v e="$ELAPSED" 'BEGIN{
                rate = d/e;                 # historias por segundo
                rem  = (t-d)/rate;          # segundos restantes (al ritmo actual)
                printf "   ritmo: %.0f hist/s  |  transcurrido: %dh%02dm\n", rate, int(e/3600), int((e%3600)/60);
                printf "   ETA restante (al ritmo actual): ~%dh%02dm\n", int(rem/3600), int((rem%3600)/60);
            }'
        fi
        echo "   (ultima escritura del log: $(date -d @"$LOGMTIME" '+%H:%M:%S'))"
    fi
    # Avisa si la corrida ya escribio el tiempo total de CPU (senal de fin)
    grep -a -i "Top of" "$LOG" | tail -1 | sed 's/^/   /'
else
    echo "   (no se encontro log run_casoB_*.log)"
fi

# --- 5. Resultados finales (si ya existen con contenido) ---
echo
echo "--- Resultados del sensor (CSV) ---"
for f in Results/Semiflex_SemiflexDose.csv Results/Semiflex_SemiflexDoseToWater.csv; do
    if [ -s "$f" ]; then
        echo "   [LISTO] $f"
    elif [ -f "$f" ]; then
        echo "   [vacio aun] $f  (0 bytes: la corrida todavia no escribio resultados)"
    fi
done

# --- 6. Progreso del PROTOCOLO POR LOTES (si se esta usando) ----------------
if [ -d Results/lotes ]; then
    echo
    echo "--- Protocolo por lotes (Results/lotes/) ---"
    NLOTES=$(ls Results/lotes/Main_*.txt 2>/dev/null | wc -l)
    LISTOS=$(ls Results/lotes/*_SemiflexDose.csv 2>/dev/null | grep -v COMBINADO | wc -l)
    echo "   lotes con CSV escrito: $LISTOS de $NLOTES generados"
    # Lote en curso (el ultimo Main sin CSV correspondiente)
    for m in $(ls -t Results/lotes/Main_*.txt 2>/dev/null); do
        tag=$(basename "$m" .txt | sed 's/^Main_//')
        if [ ! -s "Results/lotes/${tag}_SemiflexDose.csv" ]; then
            H=$(grep -a "History:" "Results/lotes/${tag}.log" 2>/dev/null | tail -1 | sed -E 's/.*History:[[:space:]]*([0-9]+).*/\1/')
            echo "   lote en curso: $tag  (historia ${H:-0})"
            break
        fi
    done
    if [ -s Results/lotes/COMBINADO_resultado.csv ]; then
        echo "   [COMBINADO LISTO] Results/lotes/COMBINADO_resultado.csv:"
        grep -av '^#' Results/lotes/COMBINADO_resultado.csv | sed 's/^/      /'
    fi
fi
echo "============================================================"
