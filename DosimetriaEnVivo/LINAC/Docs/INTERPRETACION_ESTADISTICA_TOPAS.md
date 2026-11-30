# Interpretación estadística de los resultados de TOPAS (y cómo combinar lotes)

Documento de referencia para leer correctamente los CSV de los scorers de TOPAS
y combinar corridas (lotes). Nace de un **error real** que cometimos al combinar
los lotes del Caso B: interpretamos mal la columna `Standard_Deviation` y el
error relativo salió ~30000 % (absurdo). Aquí queda la interpretación correcta,
**respaldada con la documentación oficial**, para que no se repita.

---

## 1. Qué reporta cada columna del CSV

Los scorers piden las columnas con `sv:Sc/<scorer>/Report`. En este proyecto:
```
sv:Sc/SemiflexDose/Report = 4 "Sum" "Mean" "Standard_Deviation" "Count_in_Bin"
```
y el CSV tiene una línea de datos:
```
# DoseToMedium ( Gy ) : Sum   Mean   Standard_Deviation   Count_in_Bin
1.777e-06, 4.266e-14, 4.427e-11, 56
```

| Columna | Significado | En el ejemplo |
|---|---|---|
| `Sum` | Suma de la cantidad (dosis) sobre **todas** las historias. Escala con N. | 1.777e-06 Gy |
| `Mean` | Media **por historia** = `Sum / N`. | 4.266e-14 Gy |
| `Standard_Deviation` | **Desv. estándar de la DISTRIBUCIÓN** (por historia), NO el error de la media. | 4.427e-11 Gy |
| `Count_In_Bin` | Nº de historias que **contribuyeron** a ese bin (las que depositaron algo). | 56 |

También existen `Histories` (nº total de historias con el scorer activo),
`Second_Moment`, `Variance`, `Min`, `Max`.

---

## 2. El punto crítico: `Standard_Deviation` NO es el error de la media

### Cita oficial
**TOPAS Documentation, Release 4.0.0 — sección 13.15.5 "Statistical Information"
(pág. 182)** (archivo `OpenTOPAS-UNAL-BP/TOPAS Documentation.pdf`):

> "TOPAS calculates the variance (and hence the standard deviation) associated
>  with the **distribution** of the quantity of interest (dose, fluence, etc)."
>
> "For the standard deviation of the **mean value**, divide the standard
>  deviation from TOPAS by the square root of the total number of histories."
>
> "For the standard deviation of the **sum**, multiply the standard deviation
>  from TOPAS by the square root of the total number of histories."

La varianza se calcula con el algoritmo numéricamente estable de Knuth
(*The Art of Computer Programming*, vol. 2, p. 232):
```
variance = M2 / (n - 1)
standard deviation = sqrt(variance)
```

### Qué implica
- `Standard_Deviation` describe **cuánto varía la dosis entre historias
  individuales**, no la precisión de la media. En un sensor diminuto casi toda
  historia deposita 0 y unas pocas depositan mucho, así que la distribución es
  muy dispersa y **`SD` >> `Mean`** (en el ejemplo, SD/Mean ≈ 1000).
- El número que importa para "¿qué tan buena es mi dosis?" es el **error estándar
  de la media**:
  ```
  SE = Standard_Deviation / sqrt(N)        (N = nº total de historias)
  error relativo = SE / Mean
  ```
- Prueba empírica que lo confirma (12 lotes del Caso B): la `SD` de cada lote es
  casi idéntica (~3.4–4.4e-11) pese a tener distinto nº de cuentas. Una cantidad
  que **no depende de N** solo puede ser propiedad de la distribución, no un
  error de media (que bajaría como 1/sqrt(N)).

### El error que cometimos
`sumar_lotes.py` trataba `SD` como si ya fuera el error de la media
(multiplicaba la varianza por N). Resultado: error relativo inflado por
~sqrt(N) ≈ factor 1000 → "30508 %". Corregido: `SD` es por historia; el error de
la media es `SD/sqrt(N)`. El error real del Caso B (500 M) es **4.73 %**.

---

## 3. Leer el error de UNA sola corrida

Para un CSV con `Sum, Mean, SD, Count`:
```
N              = Sum / Mean                 # historias efectivas
SE             = SD / sqrt(N)               # error estándar de la media (regla oficial)
error_relativo = SE / Mean  = SD / (Mean * sqrt(N))
```
Ejemplo (lote de 42 M): `SD/(Mean*sqrt(N)) = 4.427e-11/(4.266e-14*sqrt(41.7e6)) ≈ 16 %`.

---

## 4. Combinar varias corridas / lotes (lo que hace `sumar_lotes.py`)

Cuando se divide una corrida en K lotes (ver protocolo por lotes en el README),
cada lote i da `Sum_i, Mean_i, SD_i, N_i`. Para combinarlos como si fueran una
sola corrida de `N_tot = Σ N_i`:

**Dosis media por historia combinada** (promedio ponderado por historias):
```
Mean_comb = Σ Sum_i / Σ N_i
```

**Error de la media combinada.** `SD_i` es la desv. por historia, así que la
varianza por historia combinada (pooled, ponderada por N_i) es:
```
s_pool^2 = Σ (SD_i^2 * N_i) / Σ N_i
SE_comb  = s_pool / sqrt(N_tot) = sqrt( Σ (SD_i^2 * N_i) ) / N_tot
error_rel_comb = SE_comb / Mean_comb
```
Esto equivale a tratar todas las historias de todos los lotes como una sola
muestra, que es lo correcto cuando todos los lotes miden la misma cantidad.

**Lotes con 0 cuentas** (ninguna partícula alcanzó el sensor): su dosis es 0 y
**sí cuentan** en `N_tot` (bajan la media). No aportan a la varianza. `sumar_lotes.py`
recupera su N del Main de lote (`NumberOfHistoriesInRun`), porque con `Sum=Mean=0`
no se puede despejar `N = Sum/Mean`.

---

## 5. Resultado final del Caso B (500 M historias, 12 lotes)

| Magnitud | Valor |
|---|---|
| Dosis media/historia (DoseToMedium) | 3.820e-14 Gy |
| Dosis media/historia (DoseToWater)  | 3.874e-14 Gy |
| **Error estadístico relativo (1σ, tipo A)** | **4.73 %** |
| Cociente DoseToWater/DoseToMedium | 1.0143 |
| Eventos en el sensor (Count_In_Bin total) | 687 |
| Historias totales | 500 000 000 |

**Avisos de interpretación:**
- El 4.73 % es incertidumbre **estadística (tipo A)** únicamente. NO incluye
  sistemáticas (modelo de phase-space, materiales, posicionamiento, secciones
  eficaces). La incertidumbre total de una medida real es mayor.
- `Mean` es dosis **por historia**, no dosis absoluta clínica. Sirve para
  comparaciones relativas (output factors, cociente sensor/agua).
- Para el error de un **cociente** entre dos corridas (p. ej. output factor entre
  dos campos), los errores relativos se combinan en cuadratura:
  `err(A/B) ≈ sqrt(err_A^2 + err_B^2)` si A y B son independientes.

## 6. Resultado del Caso C y FACTOR DE PERTURBACIÓN (B + C)

Caso C (referencia en agua pura, sin detector, 500 M historias, 12 lotes):

| Magnitud | Valor |
|---|---|
| Dosis-agua media/historia (DoseToWater) | 4.037e-14 Gy |
| Error estadístico relativo (1σ) | 4.72 % |
| Eventos (Count_In_Bin total) | 710 |

### Factor de perturbación del detector

Combinando Caso B (detector) y Caso C (agua pura):

```
f_total = D_medio (B) / D_agua,pura (C) = 3.820e-14 / 4.037e-14 = 0.946 ± 6.7%
```
Error combinado en cuadratura (B y C independientes, ~4.7% cada uno).
El detector lee ~5.4% MENOS que la dosis en agua pura. Descomposición:

| Componente | Cociente | Qué es |
|---|---|---|
| Efecto material | D_medio/D_agua,sensor = 0.986 | BCF-10 vs agua (~1.4%) |
| Efecto geométrico | D_agua,sensor/D_agua,pura = 0.960 | el detector desplaza agua, perturba el campo (~4%) |
| **Total** | **0.946** | producto de los dos |

Hallazgo físico: la mayor parte de la perturbación es GEOMÉTRICA (el detector
"estorba" el campo), no del material del centelleador. Separar ambas
contribuciones es justo lo que permite tener los tres casos (B con sus dos dosis,
y C).

### AVISO estadístico CRÍTICO (honestidad para la presentación)

El error de f (±6.7%) es MAYOR que su desviación respecto a 1 (5.4%):
```
f = 0.946 ± 0.063   ->   (1 - f) / sigma = 0.85 sigma
```
Es decir, con la estadística actual **f NO es distinguible de 1.0 de forma
estadísticamente significativa** (está a <1σ). El valor central (0.946) es la
mejor estimación y sugiere ~5% de perturbación, pero es un INDICIO, no una prueba.

Para afirmarlo a 3σ haría falta un error de f ~1.9% → cada corrida (B y C) a
~1.3% → ~12× más historias (de 500 M a ~6000 M por corrida). Eso define un
objetivo claro de trabajo futuro: más estadística (o mejor VR) si se quiere
cuantificar el factor de perturbación con confianza.
