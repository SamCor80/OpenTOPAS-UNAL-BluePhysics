#!/usr/bin/env python3
# ============================================================================
# sumar_lotes_binned.py  -  Combina los CSV de lotes de un scorer CON BINS (PDD,
# perfiles, mapa, fluencia del Caso A), sumando BIN A BIN con la estadistica
# correcta. Version "binned" de sumar_lotes.py (que es para scorers de 1 bin).
#
# USO:  python3 Tests/sumar_lotes_binned.py <dir_lotes> <sufijo>
#   ej. python3 Tests/sumar_lotes_binned.py Results/lotes_casoA PDD
#
# ---------------------------------------------------------------------------
# FORMATO de los CSV de TOPAS con binning (p. ej. PDD 3D):
#   columnas:  <idx bins...>, Sum, Mean, Standard_Deviation, Count_in_Bin
# El numero de indices de bin depende del scorer (PDD: X,Y,Z -> 3 indices;
# perfiles: 3; mapa: 3). Las 4 ultimas columnas son siempre Sum, Mean, SD, Count.
#
# ESTADISTICA POR BIN (misma base que sumar_lotes.py, ver alli la cita oficial
# de TOPAS doc 4.0 sec. 13.15.5): SD es la desv. estandar POR HISTORIA; el error
# de la media de un lote es SD/sqrt(N). N (historias totales del lote) es el
# MISMO para todos los bins de ese lote (es el total de la corrida), y se lee del
# Main de lote (NumberOfHistoriesInRun), porque con bins en 0 no se puede
# despejar de Sum/Mean.
#
# Para cada bin, combinando K lotes de N_i historias:
#   Mean_comb(bin) = sum_i(Sum_i(bin)) / sum_i(N_i)
#   s_pool^2(bin)  = sum_i(SD_i(bin)^2 * N_i) / sum_i(N_i)
#   SE_comb(bin)   = sqrt(s_pool^2(bin) / N_tot)
#   err_rel(bin)   = SE_comb(bin) / Mean_comb(bin)
#
# SALIDA: <dir>/COMBINADO_<sufijo>.csv con, por bin:
#   <idx...>, Sum_comb, Mean_comb, StdErr_comb, Count_total, Error_rel_pct
# ============================================================================
import sys, os, glob

def hist_del_main(csv_path):
    base = os.path.basename(csv_path)
    # <TAG>_<sufijo>.csv -> Main_<TAG>.txt
    tag = base.rsplit("_", 1)[0]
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

def leer_bins(path):
    """Lee un CSV de scorer con bins. Detecta del HEADER cuantos indices de bin
    hay (lineas '# X in ... bins', 'Y', 'Z') y cuantas columnas de reporte
    (linea '# <Quantity> ( u ) : Sum  Mean  ...'). Devuelve:
       filas = lista de (clave_bin_tuple, dict_columnas)   donde dict_columnas
               mapea nombre de columna de reporte -> valor (p.ej. {'Sum':..,'Standard_Deviation':..})
       header = lineas de comentario
    Asi funciona con cualquier Report (solo 'Sum', o 'Sum'+'Standard_Deviation', etc)."""
    header = []
    nidx = 0
    cols = None
    for ln in open(path):
        if ln.startswith('#'):
            header.append(ln.rstrip('\n'))
            import re
            if re.search(r'#\s*[XYZ]\s+in\s+\d+\s+bin', ln):
                nidx += 1
            m = re.search(r'\)\s*:\s*(.+)$', ln)  # "... ( Gy ) : Sum  Mean ..."
            if m and cols is None:
                cols = m.group(1).split()
    if cols is None:
        cols = ["Sum"]  # por defecto
    if nidx == 0:
        nidx = 3        # por defecto (X,Y,Z), TOPAS siempre escribe las 3

    filas = []
    for ln in open(path):
        if ln.startswith('#'):
            continue
        ln = ln.strip()
        if not ln:
            continue
        partes = [x.strip() for x in ln.split(',') if x.strip() != '']
        if len(partes) < nidx + 1:
            continue
        clave = tuple(partes[:nidx])
        vals = {}
        for i, nombre in enumerate(cols):
            j = nidx + i
            if j < len(partes):
                try:
                    vals[nombre] = float(partes[j])
                except ValueError:
                    vals[nombre] = 0.0
        filas.append((clave, vals))
    return filas, header, cols

def main():
    if len(sys.argv) < 3:
        print("uso: sumar_lotes_binned.py <dir_lotes> <sufijo>  (p.ej. PDD)")
        sys.exit(1)
    d, suf = sys.argv[1], sys.argv[2]
    archivos = sorted(a for a in glob.glob(os.path.join(d, f"*_{suf}.csv"))
                      if "COMBINADO" not in os.path.basename(a))
    if not archivos:
        print(f"   (no se encontraron CSV *_{suf}.csv en {d})")
        return

    # Acumuladores por bin
    sum_bin = {}     # clave -> suma de Sum_i
    numS2_bin = {}   # clave -> suma de SD_i^2 * N_i  (solo si hay Standard_Deviation)
    count_bin = {}   # clave -> suma de Count_i       (solo si hay Count_in_Bin)
    orden = []
    N_tot = 0.0
    nlotes = 0
    cols_ref = None

    for a in archivos:
        N_i = hist_del_main(a)
        if N_i is None:
            print(f"   [AVISO] sin N para {os.path.basename(a)} (no hay Main de lote); se omite")
            continue
        filas, header, cols = leer_bins(a)
        if cols_ref is None:
            cols_ref = cols
        N_tot += N_i
        nlotes += 1
        for clave, vals in filas:
            if clave not in sum_bin:
                sum_bin[clave] = 0.0; numS2_bin[clave] = 0.0; count_bin[clave] = 0
                orden.append(clave)
            sum_bin[clave]   += vals.get("Sum", 0.0)
            if "Standard_Deviation" in vals:
                numS2_bin[clave] += (vals["Standard_Deviation"] ** 2) * N_i
            if "Count_in_Bin" in vals:
                count_bin[clave] += int(vals["Count_in_Bin"])
            elif "Count_In_Bin" in vals:
                count_bin[clave] += int(vals["Count_In_Bin"])

    if N_tot == 0:
        print(f"   No hay lotes validos para {suf}.")
        return

    tiene_sd = cols_ref is not None and "Standard_Deviation" in cols_ref
    out = os.path.join(d, f"COMBINADO_{suf}.csv")
    import math
    nbins_con_dosis = 0
    err_prom = 0.0; nerr = 0
    with open(out, "w") as f:
        f.write(f"# COMBINADO de {nlotes} lotes, N_total={N_tot:.0f}  (sumar_lotes_binned.py)\n")
        if tiene_sd:
            f.write("# indices_bin..., Sum_comb, Mean_comb, StdErr_comb, Count_total, Error_rel_pct\n")
        else:
            # Sin Standard_Deviation (p.ej. el mapa, Report solo "Sum"): no hay error.
            f.write("# indices_bin..., Sum_comb, Mean_comb   (Report sin Standard_Deviation: sin error por bin)\n")
        for clave in orden:
            s = sum_bin[clave]
            mean = s / N_tot
            if mean > 0:
                nbins_con_dosis += 1
            if tiene_sd:
                s_pool2 = numS2_bin[clave] / N_tot
                se = math.sqrt(s_pool2 / N_tot)
                err = (se / mean * 100) if mean > 0 else float('nan')
                if mean > 0 and err == err:
                    err_prom += err; nerr += 1
                f.write(", ".join(clave) +
                        f", {s:.6e}, {mean:.6e}, {se:.6e}, {count_bin[clave]}, {err:.3f}\n")
            else:
                f.write(", ".join(clave) + f", {s:.6e}, {mean:.6e}\n")
    if tiene_sd:
        print(f"   {suf}: {nlotes} lotes, N_total={N_tot:.0f}, {nbins_con_dosis} bins con dosis, "
              f"error medio por bin ~{(err_prom/nerr) if nerr else float('nan'):.2f}%")
    else:
        print(f"   {suf}: {nlotes} lotes, N_total={N_tot:.0f}, {nbins_con_dosis} bins con dosis "
              f"(Report solo 'Sum': sin error por bin, es un mapa de forma)")
    print(f"   -> {out}")

if __name__ == "__main__":
    main()
