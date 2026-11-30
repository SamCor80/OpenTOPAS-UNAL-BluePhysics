#!/usr/bin/env python3
# ============================================================================
# sumar_lotes.py  -  Combina los CSV de los lotes del protocolo por fuente en un
# unico resultado del sensor, con propagacion de incertidumbre correcta.
#
# USO:  python3 Tests/sumar_lotes.py Results/lotes [salida_prefijo]
#
# ---------------------------------------------------------------------------
# ESTADISTICA (por que el promedio es PONDERADO por historias):
# TOPAS reporta por lote i:  Sum_i, Mean_i, SD_i, Count_i.
#   * Sum_i   = dosis total acumulada en el lote (escala con las historias N_i).
#   * Mean_i  = Sum_i / N_i   (dosis media POR HISTORIA).
#   * SD_i    = DESVIACION ESTANDAR DE LA DISTRIBUCION (por historia), NO el error
#               de la media. FUENTE OFICIAL: "TOPAS Documentation, Release 4.0.0",
#               seccion 13.15.5 "Statistical Information" (pag. 182):
#                 "TOPAS calculates the variance (and hence the standard
#                  deviation) associated with the distribution of the quantity of
#                  interest (dose, fluence, etc)."
#                 "For the standard deviation of the mean value, divide the
#                  standard deviation from TOPAS by the square root of the total
#                  number of histories."
#               Por eso SD_i >> Mean_i (casi toda historia deposita 0 en el
#               sensor diminuto y unas pocas mucho); y SD_i es ~constante entre
#               lotes (propiedad de la distribucion, no depende de N).
#   * N_i     = Sum_i / Mean_i  (historias efectivas; = "Histories" del scorer).
#   * Count_i = "Count_In_Bin": historias que CONTRIBUYERON al bin (depositaron).
#
# El ERROR ESTANDAR DE LA MEDIA de un lote es:  SE_i = SD_i / sqrt(N_i).
#
# La magnitud fisica de interes es la dosis media por historia combinando TODOS
# los lotes como si fueran una sola corrida de N_tot = sum(N_i) historias:
#       Mean_comb = sum(Sum_i) / sum(N_i)                 (promedio ponderado)
#
# Varianza por historia combinada (pooled, ponderada por N_i):
#       s_pool^2 = sum(SD_i^2 * N_i) / sum(N_i)
# Error estandar de la media combinada (aplicando la regla oficial /sqrt(N_tot)):
#       SE_comb = s_pool / sqrt(N_tot) = sqrt( sum(SD_i^2 * N_i) ) / N_tot
# El ERROR RELATIVO reportado es SE_comb / Mean_comb.
#
# (Nota: la dosis "total" Sum depende de la normalizacion por historia de TOPAS
# y no es por si sola una dosis absoluta; lo comparable entre montajes es
# Mean_comb y su error relativo.)
# ============================================================================
import sys, os, glob, math

def leer_csv(path):
    datos = None
    with open(path) as f:
        for ln in f:
            ln = ln.strip()
            if not ln or ln.startswith('#'):
                continue
            partes = [x.strip() for x in ln.split(',') if x.strip() != '']
            if len(partes) >= 4:
                s, m, sd, c = float(partes[0]), float(partes[1]), float(partes[2]), float(partes[3])
                datos = (s, m, sd, int(c))
    return datos

def _hist_del_main(csv_path):
    """Recupera NumberOfHistoriesInRun del Main de lote asociado al CSV.
    El CSV es <dir>/<TAG>_SemiflexDose(.ToWater).csv y el Main es
    <dir>/Main_<TAG>.txt. Necesario cuando un lote dio 0 cuentas (Sum=Mean=0)
    y no se puede despejar N = Sum/Mean."""
    base = os.path.basename(csv_path)
    tag = base.replace("_SemiflexDoseToWater.csv", "").replace("_SemiflexDose.csv", "")
    main = os.path.join(os.path.dirname(csv_path), f"Main_{tag}.txt")
    if not os.path.isfile(main):
        return None
    for ln in open(main):
        ln = ln.strip()
        if ln.startswith("i:So/PhSp/NumberOfHistoriesInRun"):
            try:
                return float(ln.split("=")[1].split()[0])
            except (IndexError, ValueError):
                return None
    return None

def combinar(archivos, etiqueta):
    sum_total = 0.0
    N_total = 0.0
    count_total = 0
    num_s2 = 0.0   # acumulador de s_i^2 * N_i
    usados = []
    for a in sorted(archivos):
        d = leer_csv(a)
        if d is None:
            print(f"   [omitido, sin datos] {os.path.basename(a)}")
            continue
        s, m, sd, c = d
        # Un lote con Mean=0 (ninguna cuenta en el sensor) SI aporta historias:
        # su dosis fue 0, lo que baja la media combinada. Hay que contar su N.
        # Recuperamos N del Main de lote generado (NumberOfHistoriesInRun), porque
        # con Sum=0 y Mean=0 no se puede despejar N = Sum/Mean.
        if m == 0:
            Ni = _hist_del_main(a)
            if Ni is None:
                print(f"   [omitido, Mean=0 y sin N recuperable] {os.path.basename(a)}")
                continue
            # dosis 0, varianza 0 (sin eventos): aporta solo historias al denominador.
            sum_total += 0.0
            N_total   += Ni
            count_total += c
            # num_s2 += 0  (sin contribucion a la varianza por historia)
            usados.append((os.path.basename(a), Ni, 0.0, 0.0, c))
            print(f"   [N={Ni:,.0f}, 0 cuentas] {os.path.basename(a)}")
            continue
        Ni = s / m
        # SD_i de TOPAS es la desviacion POR HISTORIA -> su cuadrado ya es la
        # varianza por historia del lote (NO hay que multiplicar por N_i).
        var_hist_i = sd ** 2
        sum_total += s
        N_total   += Ni
        count_total += c
        num_s2 += var_hist_i * Ni     # pooled: sum(SD_i^2 * N_i)
        usados.append((os.path.basename(a), Ni, m, sd, c))
    if N_total == 0:
        print(f"   No hay lotes validos para {etiqueta}.")
        return None

    mean_comb = sum_total / N_total
    s_pool2 = num_s2 / N_total        # varianza por historia combinada
    se_comb = math.sqrt(s_pool2 / N_total)  # error estandar de la media combinada
    err_rel = se_comb / mean_comb if mean_comb else float('nan')

    print(f"\n   === {etiqueta} ===")
    print(f"   lotes combinados     : {len(usados)}")
    print(f"   N total (historias)  : {N_total:,.0f}")
    print(f"   Count_in_Bin total   : {count_total}")
    print(f"   Dosis media/historia : {mean_comb:.6e} Gy")
    print(f"   Error estandar       : {se_comb:.6e} Gy")
    print(f"   ERROR RELATIVO       : {err_rel*100:.2f} %")
    return dict(etiqueta=etiqueta, nlotes=len(usados), N=N_total, count=count_total,
                mean=mean_comb, se=se_comb, err_rel=err_rel, sum=sum_total,
                usados=usados)

def main():
    args = sys.argv[1:]
    # Opcion --quantity <nombre>: define el sufijo de CSV a combinar (p. ej.
    # "PointWaterDose" para el Caso C). Se puede repetir para varias cantidades.
    # Sin ella, el modo por defecto combina las dos del Caso B (sensor).
    quantities = []
    posic = []
    i = 0
    while i < len(args):
        if args[i] == "--quantity" and i + 1 < len(args):
            quantities.append(args[i + 1]); i += 2
        else:
            posic.append(args[i]); i += 1
    if not posic:
        print("uso: sumar_lotes.py <dir_lotes> [prefijo_salida] [--quantity SUFIJO]...")
        print("  ej. Caso B (defecto): sumar_lotes.py Results/lotes")
        print("  ej. Caso C:           sumar_lotes.py Results/lotes_casoC --quantity PointWaterDose")
        sys.exit(1)
    d = posic[0]
    outpref = posic[1] if len(posic) > 1 else os.path.join(d, "COMBINADO")

    # Pares (etiqueta_fisica, sufijo_de_archivo). Por defecto, las del Caso B.
    if quantities:
        pares = [(q, q) for q in quantities]
    else:
        pares = [("DoseToMedium", "SemiflexDose"),
                 ("DoseToWater",  "SemiflexDoseToWater")]

    print("============================================================")
    print(" COMBINACION DE LOTES")
    print(f" directorio: {d}")
    print("============================================================")

    res = {}
    for etiqueta, suf in pares:
        archivos = glob.glob(os.path.join(d, f"*_{suf}.csv"))
        archivos = [a for a in archivos if "COMBINADO" not in os.path.basename(a)]
        if not archivos:
            print(f"\n   (no se encontraron CSV *_{suf}.csv)")
            continue
        r = combinar(archivos, etiqueta)
        if r:
            res[etiqueta] = r

    # --- Escribir CSV combinado ---
    out = outpref + "_resultado.csv"
    with open(out, "w") as f:
        f.write("# Resultado COMBINADO de los lotes (sumar_lotes.py)\n")
        f.write("# Quantity, N_total, Count_in_Bin, Mean_Gy, StdErr_Gy, Error_rel_pct, nlotes\n")
        for q, r in res.items():
            f.write(f"{q}, {r['N']:.0f}, {r['count']}, {r['mean']:.6e}, "
                    f"{r['se']:.6e}, {r['err_rel']*100:.3f}, {r['nlotes']}\n")
    print(f"\n   CSV combinado escrito en: {out}")

    if "DoseToMedium" in res and "DoseToWater" in res:
        ratio = res["DoseToWater"]["mean"] / res["DoseToMedium"]["mean"]
        print(f"\n   Cociente DoseToWater/DoseToMedium = {ratio:.4f}")

if __name__ == "__main__":
    main()
