# Simulación LINAC — Dosimetría en vivo con detector de centelleo

Simulación en **OpenTOPAS** (Geant4) de un procedimiento dosimétrico: un haz de
rayos X de 6 MV (Varian TrueBeam, modelado con espacios de fase) incide sobre un
fantoma de agua, y un detector de centelleo **BluePhysics Semiflex MC001** mide
dosis en puntos concretos para reconstruir **PDD**, **perfiles transversales** y,
a futuro, **output factors** (OF) en varios tamaños de campo.

Proyecto conjunto del Grupo de Física Médica de la Universidad Nacional de
Colombia y BluePhysics.

---

## 1. Cómo ejecutar (LÉEME ANTES DE CORRER NADA)

**TOPAS resuelve las rutas de `includeFile` relativas al directorio desde el que
se lanza `topas`, NO a la ubicación del archivo ejecutado.** Todos los archivos
de este proyecto usan rutas relativas a esta raíz `LINAC/` (p. ej.
`Includes/Geometries/WaterPhantomBox.txt`). Por tanto:

> ### Ejecuta SIEMPRE desde la raíz `LINAC/`, nombrando el archivo con su subruta:
> ```bash
> cd <...>/DosimetriaEnVivo/LINAC
> topas Main.txt                              # simulación principal
> topas Tests/Diagnostico_PosicionSensor.txt  # un test / diagnóstico
> topas Legacy/Main_Semiflex_Fase1.txt        # un archivo histórico
> ```
> **NO** hagas `cd Tests && topas Diagnostico_PosicionSensor.txt`: desde dentro de
> una subcarpeta, los `includeFile = Includes/...` no se encontrarán y TOPAS
> abortará. Si algún día necesitas ejecutar desde otra carpeta, usa rutas
> relativas con `../` o rutas absolutas en los `includeFile`.

El binario de TOPAS en esta máquina es un lanzador en
`~/shellScripts/topas` (fija las variables de entorno de OpenTOPAS/Geant4).

> **Fuente de verdad: la documentación oficial de TOPAS.** Ante dudas, errores o
> conflictos, consúltala PRIMERO (`OpenTOPAS-UNAL-BP/TOPAS Documentation.pdf`),
> citando sección y página; la prueba empírica confirma lo que dice la doc o
> cubre lo que no está. Cómo buscar en el PDF y citar páginas:
> `Docs/CONSULTAR_DOC_TOPAS.md`.

> ### Para las corridas de producción del CASO B usa el lanzador con tope de RAM:
> ```bash
> cd <...>/DosimetriaEnVivo/LINAC
> bash ejecutar_casoB.sh            # lanza Main.txt con MemoryMax=6G y swap prohibido
> bash ver_avance.sh                # (en otra terminal) revisa el progreso
> ```
> **Por qué.** Esto corre en WSL: los ~7.7 GB que ve Linux son un límite que WSL
> toma de la RAM de Windows, no memoria dedicada. Si TOPAS + las pistas clonadas
> de la reducción de varianza agotan esa RAM y el swap, la **VM de WSL entera**
> entra en thrashing y se vuelve irresponsiva (terminales colgadas, `wsl` nuevo
> que no arranca; hay que reiniciar). Pasó dos veces: con 8 hilos a ~4 M historias
> y con 4 hilos a ~17 M. `ejecutar_casoB.sh` corre TOPAS dentro de un *scope* de
> systemd con `MemoryMax` y `MemorySwapMax=0`: si TOPAS se pasa, el OOM-killer lo
> mata **solo a él** (código 137 / "Killed") y la VM sigue viva.
>
> Mitigaciones ya aplicadas en `Main.txt` / `SplittingBiasing.txt`:
> `NumberOfThreads = 3` y `SplitNumber = 20 20`. Ajustes del lanzador por variable:
> ```bash
> MEM_MAX=5G bash ejecutar_casoB.sh   # cambia el tope de RAM
> SEED=2     bash ejecutar_casoB.sh   # otra semilla (para lotes independientes)
> ```
> Si ves "[MEMORIA] TOPAS fue TERMINADO...", baja `NumberOfThreads` (p. ej. a 2)
> o el `SplitNumber`, y reintenta. No hace falta reiniciar WSL.
>
> **No subas el `SplitNumber`.** Se calibró empíricamente para el sensor (barrido
> en `Tests/calibrar_VR_sensor.sh`): `split 20 20` con ROI `R=3 cm` es la config
> más eficiente que *cabe* en la RAM de esta máquina. Subir el split desborda los
> ~7.7 GB de la VM (verificado: split 80 + ROI amplia llegó a 6.1 GB y murió por
> OOM). Para bajar el error del sensor, el único camino viable aquí es **subir el
> número de historias** (ver tabla ERROR vs HISTORIAS en `Main.txt`).

### Progreso de la corrida actual
`Main.txt` está fijado en **500 M historias totales** (6 × 83.333.333),
estimadas en **~7.8 h** con 3 hilos, para un error esperado del sensor **~4.7 %**.
Sigue el avance (progreso, %, ritmo y ETA) con:
```bash
bash ver_avance.sh
```
El error real se lee al terminar en la columna `Standard_Deviation` de
`Results/Semiflex_SemiflexDose.csv`. La corrida previa de 50 M dio ~15 % (64
cuentas); el error baja como 1/√N, así que 500 M (10×) lo llevan a ~4.7 %.

> **IMPORTANTE — el `Main.txt` monolítico se cuelga por RAM en esta máquina.**
> Correr las 6 fuentes en un solo proceso TOPAS acumula memoria (~76 MB por
> millón de historias **por fuente**) y agota la RAM de la VM de WSL: la corrida
> de 500 M murió a ~12 M con pico >6 GB. **Para 500 M usa el PROTOCOLO POR LOTES**
> (siguiente sección), no `ejecutar_casoB.sh` sobre el `Main.txt` monolítico.
> El `Main.txt` monolítico sigue sirviendo para corridas cortas (visualización,
> pruebas, ≲10 M historias).

### Protocolo por lotes (corrida larga, una fuente phsp por proceso)
Divide los 500 M en **12 lotes** (2 pasadas × 6 phsp) de ~42 M cada uno. Cada
lote corre en un proceso TOPAS independiente (una sola fuente activa → ~3.3 GB de
RAM pico, bajo el tope), escribe su propio CSV, y **libera toda la RAM al
terminar**. Al final se combinan los 12 CSV con propagación de incertidumbre.
```bash
bash ejecutar_casoB_porLotes.sh        # corre los 12 lotes y combina (camino A, 500 M)
```
Variables opcionales:
```bash
TOTAL_HIST=300000000 bash ejecutar_casoB_porLotes.sh   # otro total de historias
PASADAS=1            bash ejecutar_casoB_porLotes.sh    # 6 lotes (una pasada por phsp)
MEM_MAX=5G           bash ejecutar_casoB_porLotes.sh    # otro tope de RAM por lote
```
- **Reanudable:** si se interrumpe, al relanzarlo salta los lotes que ya tengan
  CSV y sigue con los que faltan.
- **Si un lote muere por RAM** (código 137), el protocolo sigue con el siguiente;
  baja `TOTAL_HIST` (lotes más pequeños) o `MEM_MAX` y vuelve a lanzar.
- **Salida:** cada lote en `Results/lotes/<tag>_SemiflexDose.csv`; el resultado
  combinado en `Results/lotes/COMBINADO_resultado.csv` (dosis media por historia,
  error relativo, N total, cociente DoseToWater/DoseToMedium).
- **Combinar a mano** (p. ej. tras añadir lotes): `python3 Tests/sumar_lotes.py Results/lotes`.

> **Cómo leer el error de los CSV.** La columna `Standard_Deviation` de TOPAS es
> la desv. estándar de la **distribución** (por historia), NO el error de la
> media (confirmado en la doc. oficial TOPAS 4.0, §13.15.5, pág. 182). El error
> de la media = `SD / sqrt(N)`. La interpretación completa, la cita textual y las
> fórmulas de combinación están en `Docs/INTERPRETACION_ESTADISTICA_TOPAS.md`.

Por qué por fuente y no más reducción de varianza: ver
`Tests/vrcal/README_calibracion.md`. Perfil de RAM y decisión del protocolo:
medido en ~76 MB/millón de historias por fuente.

---

## 2. Estructura de carpetas

```
LINAC/
├── Main.txt         ← ÚNICO ejecutable en la raíz. Main unificado (CASOS A–D).
├── README.md        ← este archivo.
├── Includes/        ← piezas reutilizables que entran por includeFile:
│   ├── Config/            posicionamiento del detector (plantilla)
│   ├── Geometries/        fantomas, mandíbulas, MLC, materiales y DETECTORES
│   │   └── Detectors/SemiflexMC001/   modelo del detector (sólidos analíticos)
│   ├── Scoring/           scorers (PDD, perfiles, mapa, detector, referencia, build-up)
│   ├── Source/            fuentes de espacio de fase (individual / múltiple)
│   └── VarianceReductionTechniques/   splitting + ruleta rusa (calibrado)
├── Tests/           ← diagnósticos y validaciones (ver Tests/README.md)
├── Legacy/          ← ejecutables obsoletos, referencia histórica (ver Legacy/README.md)
├── Docs/            ← documentación de continuidad (ver §6)
├── PhaseSpaces/     ← datos de espacio de fase (Varian TrueBeam 6 MV, ~1.3 GB c/u)
└── Results/         ← salidas CSV (generadas por las corridas)
```

---

## 3. El Main unificado y sus cuatro casos

`Main.txt` tiene un **PANEL DE CONTROL** al inicio. TOPAS 4.0 no tiene
condicionales: un caso se elige **comentando / descomentando** los `includeFile`
correspondientes (convención idiomática, igual que la ejemplo LINAC de TOPAS).

| Caso | Qué hace | Scorer(s) a descomentar | Notas |
|------|----------|-------------------------|-------|
| **A** | Fantoma voxelizado (sin detector): PDD + perfiles + mapa de superficie | `Scorer_PDD`, `Scorer_TransversalProfiles`, `Scorer_SurfaceMap` | referencia "del paciente"; mundos paralelos, no perturban |
| **B** | Detector Semiflex físico dentro del agua, mide dosis en su sensor | `SemiflexMC001.txt` + `Scorer_SemiflexMC001` + bloque POSICIONAMIENTO | cuerpo real: perturba el campo → correr separado de A |
| **C** | Referencia puntual en agua: volumen = sensor, sin detector | `Scorer_PointWater` | denominador del factor de perturbación f = D_sensor / D_agua |
| **D** | Build-up fino cerca de la superficie (sin detector) | `Scorer_BuildUp` | bins de 0.2 mm; el detector físico no sirve como sonda aquí |

Geometría base común a todos: mandíbulas (`Jaws.txt`) + fantoma
(`WaterPhantomBox.txt`), fuente de espacio de fase, y reducción de varianza.

### Parámetros que se tocan en el panel
- **Tamaño de campo:** `Ge/FieldX`, `Ge/FieldY` (apertura simétrica; 10×10 = ±5 cm).
- **Número de historias:** `So/PhSp/NumberOfHistoriesInRun`.
- **Reducción de varianza:** `Vr/UseVarianceReduction` + el includeFile.
- **Modo gráfico vs producción:** `Gr/Enable` + `Ts/UseQt` + `Ts/NumberOfThreads`.

---

## 4. Convenciones geométricas clave (no re-derivar)

- **Coordenadas IEC 61217.** El fantoma, los scorers y el detector cuelgan de
  `IEC_P` (`TransZ = −15 cm`). El haz viaja hacia −Z del paciente; `SSD = 100 cm`.
- **Fantoma cubo:** `G4_WATER` 30×30×30 cm centrado en `IEC_P`; **cara de entrada
  del agua en Z = +15 cm**. Profundidad `d` → `TransZ = 15 − d`.
- **Volumen sensible del detector:** `SemiflexMC001/SensorCore` (cilindro BCF-10
  Ø0.94 mm × 1 mm). Es un **único bin** (no voxelizado).
- **Offset del sensor y su compensación (IMPORTANTE).** El sensor está +9.5 mm
  adelantado en el eje Z local del detector. Con `RotY = 90°` (detector
  perpendicular al haz), Geant4 proyecta ese offset hacia **−X** del fantoma. Para
  dejar el sensor en la posición lateral deseada se **SUMA** el offset en TransX:
  ```
  TransX_grupo = MeasLateralX + SensorOffset   (SensorOffset = 0.95 cm)
  ```
  Verificado visualmente con `Tests/Diagnostico_PosicionSensor.txt`. El signo
  contrario deja el sensor a X ≈ −1.9 cm (bug ya corregido).
- **Scorer de mundo paralelo:** colgar de `IEC_P` (no de `Phantom`) y sin material
  propio (toma la masa del mundo real).

---

## 5. Particularidades de esta build de TOPAS 4.0 (verificadas)

1. Un `includeFile` **no** puede leer en el lado derecho un parámetro definido en
   el archivo padre → cada scorer define su propio prefijo de salida.
2. Las transformaciones (`TransX/Y/Z`, `RotX/Y/Z`) de un componente de un include
   **solo** se fijan desde el archivo top-level → el bloque de posicionamiento del
   detector vive en `Main.txt`.
3. Una expresión aritmética con unidades lleva la unidad al final y los operandos
   en la **misma** unidad.
4. No hay negación unaria `-Param` ni mezclar literal-con-unidad y parámetro en una
   resta; usar `-1. * Param` o `ParamA - ParamB`.
5. Un scorer de mundo paralelo con `Material` propio exige registrarlo en
   `Ph/Default/LayeredMassGeometryWorlds`; para medir dosis en agua, mejor no asignar
   material.
6. Las rotaciones se pasan a `G4RotationMatrix()->rotateX/Y/Z` (rotación del frame,
   convención pasiva): ojo con el signo al proyectar offsets (ver §4).

---

## 6. Documentación y continuidad

- **`Docs/PLAN_DosimetriaSemiflex.md`** — plan por fases, estado actual, convenciones
  verificadas y la siguiente acción concreta. Es el archivo de continuidad de sesión.
- **`Docs/CAMBIOS_RECIENTES.md`** — bitácora detallada de lo construido y decidido,
  incluida la calibración de la reducción de varianza y la realidad estadística del
  sensor.
- **`Tests/README.md`** y **`Legacy/README.md`** — qué hay en esas carpetas y cómo correrlo.
- Referencia del lenguaje de parámetros: `../../TOPAS Documentation.pdf` (extraído a
  texto en `../../TOPAS_Documentation.txt`, con índice en `../../TOPAS_Documentation_INDEX.md`).

---

## 7. Estado actual (resumen)

Hecho: modelo del detector, scorers (voxelizados + detector + referencia + build-up),
fuente de espacio de fase, reducción de varianza calibrada, posicionamiento del
detector corregido y verificado. Los 6 espacios de fase están presentes.

Pendiente: primera validación dosimétrica CASO A vs CASO B/C al mismo punto, y luego
el barrido de puntos para PDD/perfiles y los output factors (Fases 3–5 del plan).
Ver `Docs/PLAN_DosimetriaSemiflex.md` §5 para la siguiente acción.
