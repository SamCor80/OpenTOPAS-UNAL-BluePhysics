# Plan de desarrollo — Dosimetría con detector Semiflex MC001 en fantoma de agua

> **Propósito de este documento.** Es un archivo de **continuidad de sesión**. Si retomas
> este trabajo en otra sesión (con o sin asistente), este archivo contiene el estado
> actual del proyecto, las convenciones geométricas verificadas y el plan por fases con
> los parámetros TOPAS exactos, para no tener que reinvestigar la estructura desde cero.
>
> **Cómo usarlo al reabrir:** lee primero la sección "Estado actual" y "Convenciones
> geométricas verificadas", luego ve a "Dónde retomar" al final para saber la siguiente
> acción concreta. Marca las casillas `[ ]` → `[x]` a medida que completes pasos.

---

## 0. Contexto del proyecto

- **Objetivo global.** Simular un procedimiento dosimétrico real: un haz de rayos X 6 MV
  (modelado con espacios de fase, Varian TrueBeam/Clinac iX) incide sobre un fantoma de
  agua, y el detector **BluePhysics Semiflex MC001** (centellador BCF-10) "mide" dosis en
  puntos específicos para reconstruir **PDD** y **perfiles transversales**, y a futuro
  calcular **output factors** (OF) en campos 10×10 (referencia), 15×15, 5×5, 3×3, 2×2, 1×1.
- **Estrategia de medida asumida.** Un detector físico, **un punto por corrida**
  (reproduce el procedimiento real y evita perturbaciones mutuas). Si se decide usar una
  rejilla de varios detectores simultáneos, habría que rediseñar la Fase 3.
- **Software:** OpenTOPAS. Se ejecuta desde el directorio raíz `LINAC/` (los `includeFile`
  se resuelven desde ahí).

### Raíz del proyecto
`/home/samuel-cortes-salazar/Simulaciones/Proyectos/OpenTOPAS-UNAL-BP/DosimetriaEnVivo/LINAC`

---

## 1. Estado actual (verificado por inspección de los archivos)

### Estructura de carpetas (reorganizada)
```
LINAC/
├── Main.txt            ← ÚNICO ejecutable en la raíz (Main unificado, CASOS A–D)
├── Includes/           ← geometría, scoring, fuentes, VR (los includeFile)
├── Tests/              ← diagnósticos y validaciones (ver Tests/README.md)
├── Legacy/             ← ejecutables obsoletos (referencia histórica)
├── Docs/               ← este plan y CAMBIOS_RECIENTES.md
├── PhaseSpaces/        ← espacios de fase (datos)
└── Results/            ← salidas CSV (generadas)
```
> **Ejecución:** `topas` se corre SIEMPRE desde la raíz `LINAC/`. Los
> `includeFile` son relativos a `LINAC/`. Para un test: `topas Tests/<archivo>.txt`
> (NO `cd Tests && topas ...`, o no encontrará los includes).

### Archivos ejecutables
- `Main.txt` (raíz) — **Main UNIFICADO (Fase 2)**: punto de entrada único con PANEL DE
  CONTROL (CASOS A–D). ES EL ARCHIVO A USAR. Ver §1 y `CAMBIOS_RECIENTES.md` §6.
- `Legacy/Main_Semiflex_Fase1.txt` — versión previa (solo detector + PhSp). **Obsoleto**: su
  función está ahora dentro del CASO B del Main unificado. Referencia histórica.
- `Legacy/Simulación_Sin_Detector.txt` — versión standalone totalmente expandida (phantom +
  jaws + MLC + fuente + scorers voxelizados inline). Referencia del flujo voxelizado y del
  patrón original de reducción de varianza.
- `Tests/Validacion_Semiflex_HazSimple.txt` — prueba de integración con haz analítico simple
  (útil para depurar sin PhSp).
- `Tests/TestSemiflexGeometry.txt` — arnés de validación de geometría del detector
  (`CheckForOverlaps = True`, fuente dummy con 0 historias). Solo para validar overlaps.
- `Tests/Diagnostico_PosicionSensor.txt` — verifica con marcadores que el SensorCore cae en
  el punto deseado (eje central, profundidad correcta). Vista Qt.

### Qué está activo HOY en `Main.txt`  (REESCRITO como Main UNIFICADO — Fase 2)
`Main.txt` ya no es el switchboard antiguo: ahora es un **Main unificado** con un
**PANEL DE CONTROL** al inicio donde se elige el caso comentando/descomentando includes.
Configuración por defecto que quedó guardada:
- **CASO A activo:** `Includes/Scoring/Scorer_PDD.txt` (perfiles y mapa comentados).
- Detector (CASO B), referencia puntual (CASO C) y build-up (CASO D): **comentados**.
- Geometría base siempre activa: `Jaws.txt` + `WaterPhantomBox.txt` (cubo de agua).
- Fuente: `PhaseSpaceSource_Individual.txt`, `NumberOfHistoriesInRun = 20000000`
  (el combinado `PhaseSpaceSource_Multiple.txt` queda comentado como opción de producción).
- Campo: **10×10 cm** vía `Ge/FieldX = 5 cm`, `Ge/FieldY = 5 cm`.
- Reducción de varianza: **activa** (`Vr/UseVarianceReduction = "True"` + include calibrado).

> Detalle completo de los cuatro casos y de la calibración de VR: ver
> `CAMBIOS_RECIENTES.md` §6–7 (es la referencia primaria de esta fase).

### Hecho / No hecho
- [x] Geometría del detector Semiflex MC001 modelada (sólidos analíticos, sin CAD).
- [x] Scorers voxelizados (PDD, perfiles X/Y, mapa de superficie) implementados y funcionando.
- [x] Fuente de espacio de fase (individual y múltiple) configurada.
- [x] **PhSp presentes:** 6 archivos en `PhaseSpaces/Varian_TrueBeam_6MV/` (~1.3 GB c/u).
- [x] **Scorer del volumen sensible del detector** (`Scorer_SemiflexMC001.txt`, DoseToMedium +
  DoseToWater). El bloqueador histórico "el detector no mide" está RESUELTO.
- [x] **Posicionamiento parametrizado** del detector por punto (bloque en el Main, plantilla
  en `DetectorPlacement.txt`).
- [x] **Scorer de referencia puntual en agua** (`Scorer_PointWater.txt`, CASO C) y **scorer de
  build-up fino** (`Scorer_BuildUp.txt`, CASO D).
- [x] **VRT reactivada y CALIBRADA** (splitting + ruleta rusa, ROI direccional; ×8 cuentas
  verificado). Ya NO apunta a la colimación.
- [ ] No hay barrido de puntos ni cálculo de output factors (Fases 3–5).
- [ ] Falta la primera corrida de validación comparando CASO A vs CASO B (siguiente acción).

---

## 2. Convenciones geométricas verificadas (CRÍTICO — no re-derivar)

### Cadena de coordenadas IEC 61217 (definida en `Main.txt`)
```
World → IEC_F (fijo) → IEC_G (gantry) → IEC_B (colimación haz)   [fuente, jaws, MLC]
World → IEC_F → IEC_S (soporte) → IEC_P (paciente)               [fantoma, scorers, detector]
```
- `IEC_P/TransZ = -15 cm`. El fantoma, los scorers y el detector cuelgan de `IEC_P`.
- El haz viaja hacia **−Z del paciente** (la fuente `PhSpComponent` tiene `RotX = 180°`,
  `TransZ = 100 cm`, parent `IEC_B`). `SSD = 100 cm`.

### Volumen sensible del detector — EL OFFSET CLAVE
- Volumen sensible = `Ge/SemiflexMC001/SensorCore` (material `BCF10_Core`, cilindro
  Ø0.94 mm × 1.0 mm de largo). Definido en
  `Includes/Geometries/Detectors/SemiflexMC001/Sensor.txt`.
- El grupo contenedor `Ge/SemiflexMC001` (parent `IEC_P`) está hoy en Trans=(0,0,0), Rot=0.
- **El centro del sensor está a Z_local = +9.5 mm respecto al origen del grupo**
  `SemiflexMC001` (origen Z=0 en la cara superior del cuerpo; +Z hacia la punta del cap;
  el sensor está en Z global local 9.50 mm). Cadena: `SensorCore` es hijo de `CouplerHigh`
  con `TransZ = 4.425 mm`, y la suma de la cadena lo lleva a +9.5 mm del origen del grupo.
- **Regla de posicionamiento:**
  `Z_centro_sensor (en IEC_P) = Ge/SemiflexMC001/TransZ + 9.5 mm` (si el eje del detector
  queda alineado con +Z; si se rota el detector, recalcular la proyección del offset).
  **Siempre compensar los 9.5 mm** para que la profundidad `d` sea la del centro del
  volumen sensible, no la del origen del grupo.

### Fantomas disponibles
- `Includes/Geometries/WaterPhantomPTW_T41023.txt` — tanque PTW T41023 realista:
  paredes PMMA (`TsBox` HL 15×15×15 cm, `RotX=90°`, `TransZ=-0.5 cm`), ventana de entrada
  de aire (HL 8.5×8.5×0.35 cm en `TransZ=-14.65 cm`), agua `G4_WATER`
  (HL 14×14.5×14 cm, `TransY=-0.5 cm`). **Usar este para referencia dosimétrica.**
  Requiere `Includes/Geometries/Materials.txt` (define PMMA).
  NOTA: en `Main.txt` el nombre comentado es `WaterPhantomPTW_41023.txt` (sin la "T") →
  el archivo real en disco es `WaterPhantomPTW_T41023.txt`. **Corregir ese nombre** al
  reactivar el include.
- `Includes/Geometries/WaterPhantomBox.txt` — cubo de agua simple 30×30×30 cm. Para
  pruebas rápidas y validación contra la PDD voxelizada.

### Scorers voxelizados (referencia de "verdad" del propio modelo)
- `Includes/Scoring/Scorer_PDD.txt` — `Ge/PDD` TsBox en mundo paralelo, HL 2.5×2.5 mm ×
  15.5 cm, `RotX=180°`, `ZBins=310` (voxels de 1 mm), `DoseToMedium`.
- `Includes/Scoring/Scorer_TransversalProfiles.txt` — `PerfilX` (XBins=200) y `PerfilY`
  (YBins=200), líneas de 20 cm, 1 mm/voxel, `DoseToMedium`.
- `Includes/Scoring/Scorer_SurfaceMap.txt` — mapa 2D 100×100 en la superficie.
- `Includes/Scoring/PhaseSpaceScoring.txt` — agrega los tres y fija profundidad de perfiles
  a `TransZ = 13.6 cm` (≈ d_max).
- Todos: `IsParallel=True`, `IsVolumetricallyDivided=True`, `PreCalculateStoppingPowerRatios=True`,
  salida CSV, `Report = "Sum" "Mean" "Standard_Deviation" "Count_In_Bin"`.
  **ACTUALIZADO (Fase 2):** los tres scorers voxelizados ahora definen su **prefijo de salida
  internamente** (`Sc/PDD/Prefix = "Results/Voxel_"`, etc.), porque leer `Ge/OutputDir` del
  Main falla en esta build (ver notas TOPAS). El prefijo pasó de `PhSp_` a `Voxel_`.
- **Importante:** los scorers voxelizados están en **mundos paralelos** (no perturban el
  transporte). El detector Semiflex es un **cuerpo físico real** (desplaza agua, perturba el
  campo). Por eso las corridas "con detector" se hacen **separadas** de las voxelizadas.

### Fuente
- `PhaseSpaceSource_Multiple.txt`: 6 fuentes `So/PhSp01..06`, `PhaseSpaceMultipleUse=0`,
  `NumberOfHistoriesInRun ≈ 2.52e8` c/u (TrueBeam 6MV, ~1.5e9 total).
- `PhaseSpaceSource_Individual.txt`: una sola fuente, `PhaseSpaceMultipleUse` configurable.
- `PhaseSpacePreCheck = "False"` (bien; evita lectura completa extra).

### Tamaño de campo (en `Main.txt`, bloques conmutables)
- Controlado por `Ge/JawsX/Y NegativeFieldSetting`/`PositiveFieldSetting` (+ vectores MLC).
- Bloques comentados para 20×20, 10×10, 5×5, 1×1. Activo: **10×10** (±5 cm).
- Pendiente de añadir: 15×15, 3×3, 2×2.

### Física y ejecución
- `sv:Ph/Default/Modules = 1 "g4em-standard_opt4"` (adecuado para dosimetría; mantener).
- `Ts/NumberOfThreads = 0` (todos los núcleos).
- GUI: `Gr/Enable=True`, `Ts/UseQt=True` (hay variantes comentadas para apagarlas en producción).

### VRT existente  (REACTIVADA Y CALIBRADA en la Fase 2)
- `Includes/VarianceReductionTechniques/SplittingBiasing.txt`: splitting geométrico de
  fotones (`GeometricalParticleSplit`) + ruleta rusa hacia una ROI. Se activa con
  `Vr/UseVarianceReduction = "True"` + el includeFile (así está por defecto en el Main).
- **Hallazgo clave (verificado en el fuente y con pruebas):** la ROI de la ruleta rusa NO es
  una esfera de posición; es una prueba **DIRECCIONAL** medida desde el origen del mundo a lo
  largo del eje de la slab `Biasing`. La config vieja (`ROITrans = -15 cm`) SUPRIMÍA la señal.
  Config calibrada adoptada: `SplitNumber = 8 8`, `ROITrans = +115 cm`, `ROIRadius = 10 cm`
  → ×8 cuentas en el punto de medida (tabla de calibración en el propio archivo y en
  `CAMBIOS_RECIENTES.md` §6.4).
- **Si cambias la posición del fantoma o de la slab, RECALIBRA `ROITrans`.**

---

## 3. Plan por fases

### Fase 0 — Preparación y convenciones
- [ ] Documentar la fórmula única de profundidad `Ge/SemiflexMC001/TransZ = f(d, superficie)`
  compensando el offset de +9.5 mm del sensor.
- [ ] Elegir fantoma: PTW T41023 para referencia, cubo para validación rápida.
- [ ] Parametrizar tamaño de campo en archivos `Includes/Config/FieldSize_XxX.txt` (uno por campo)
  en vez de editar `Main.txt` a mano. Añadir 15×15, 3×3, 2×2.

### Fase 1 — Scorer del volumen sensible (PRIMER ENTREGABLE)  [COMPLETADA]
- [x] Creado `Includes/Scoring/Scorer_SemiflexMC001.txt` (scorer sobre `SemiflexMC001/SensorCore`,
  `DoseToMedium` + `DoseToWater`). Prefijo de salida definido DENTRO del archivo
  (ver nota TOPAS abajo).
- [x] Creado `Includes/Config/DetectorPlacement.txt` (plantilla de posicionamiento perpendicular).
- [x] Creado `Main_Semiflex_Fase1.txt` (caso con espacio de fase, listo para cuando
  existan los PhSp) y `Validacion_Semiflex_HazSimple.txt` (prueba de integracion con
  haz analitico, sin depender de datos externos).
- [x] Validacion ejecutada con exito: dosis NO nula en el sensor
  (`DoseToMedium ≈ 4.34e-7 Gy`, `DoseToWater ≈ 4.41e-7 Gy`), sin solapes geometricos.

### NOTAS TOPAS 4.0 descubiertas durante la Fase 1 (IMPORTANTE)
- Un archivo **incluido** NO puede leer en el lado derecho un parametro definido en el
  archivo **padre** (p. ej. `Ge/OutputDir`). Por eso el scorer define su propio prefijo.
- Las transformaciones (`TransX/Y/Z`, `RotX/Y/Z`) de un componente definido en un include
  **solo pueden fijarse desde el archivo top-level**, no desde otro include hermano.
  → El bloque de posicionamiento del detector va en el Main (la plantilla queda en
  `DetectorPlacement.txt`).
- Una expresion aritmetica entre parametros dimensionados **debe** llevar unidad al final
  (`... cm`) y los operandos deben estar en la **misma** unidad.
- El detector debe ser **hijo del agua** (`Parent = "Phantom"`) para no solapar la caja.
- Los **archivos de espacio de fase no estan presentes** en la maquina
  (`PhaseSpaces/` vacio) → la validacion fisica completa requiere restaurarlos.


### Fase 2 — Posicionamiento parametrizado del detector  [COMPLETADA]
- [x] Creado `Includes/Config/DetectorPlacement.txt` con `TransX/Y/Z` y `RotX/Y/Z` en
  función del punto de medida, compensando el offset de 9.5 mm. Orientación PERPENDICULAR
  al haz (`RotY = 90 deg`). El bloque real se fija en el top-level (ahora incorporado en el
  `Main.txt` unificado, en el PANEL DE CONTROL → bloque POSICIONAMIENTO DEL DETECTOR).
- [x] `Main.txt` unificado creado con los CASOS A–D (ver §1 y `CAMBIOS_RECIENTES.md` §6.1).
- [x] Scorer de referencia puntual en agua (`Scorer_PointWater.txt`) y scorer de build-up
  fino (`Scorer_BuildUp.txt`) creados y verificados.
- [ ] (Opcional) Añadir el modo alternativo "eje paralelo al haz" si alguna vez se necesita.
- [ ] Documentar el punto efectivo de medida (relevante en gradientes: build-up, penumbras).
- [ ] Ajustar `Ge/WaterEntranceZ` y la referencia cuando se pase al fantoma PTW T41023
  (el agua allí no está centrada en su propio origen como en el cubo).

### PENDIENTE — Post-procesado del KERMA de colisión (CASO D)
El `Scorer_BuildUp.txt` ya mide `EnergyFluence` de fotones (Ψ) por bin de profundidad
(salida `Results/BuildUp_EnergyFluencePhotons.csv`). Falta el post-procesado para obtener
el kerma de colisión:
- [ ] Multiplicar Ψ(z) por el coeficiente másico de absorción de energía `(μ_en/ρ)` del
  material de cada bin (**aire** en los bins que sobresalen sobre la superficie, **agua**
  en el resto), evaluado para el espectro del haz 6 MV. `K_col(z) = Ψ(z) · (μ_en/ρ)`.
- [ ] Decidir rigor: (a) `(μ_en/ρ)` **efectivo** promediado sobre el espectro del TrueBeam
  6 MV (rápido, aproximado), o (b) añadir un **scorer espectral** (binned en energía, vía
  `OutputType` Root/Xml con `HistogramMin/Max/Bins`) y pesar `(μ_en/ρ)(E)` bin a bin (riguroso).
- [ ] Tablas `(μ_en/ρ)`: NIST (XCOM / tablas de coef. de absorción) para aire y agua.
- [ ] Graficar **dosis vs kerma** en la columna: su divergencia en el build-up y convergencia
  hacia d_max visualiza la falta de equilibrio electrónico (CPE). Razón por la que el
  detector físico no es buena sonda en esta región.
- Por qué TOPAS no da kerma directo: el único scorer tipo kerma (`TrackLengthEstimator`)
  es para braquiterapia de baja energía (requiere `InputFile`), no apto para 6 MV.

### Fase 3 — Reconstrucción de PDD y perfiles con puntos discretos
- [ ] PDD: muestreo denso en build-up (0,2,5,10,15,20,25 mm), d_max, y cola con pasos
  mayores (50,75,100,150,200,250,300 mm).
- [ ] Perfiles: profundidad fija (d_max o 100 mm); pocos puntos en plateau, muchos en
  penumbra, algunos fuera de campo.
- [ ] Script de orquestación (bash/python) que, por punto: fija la posición, lanza TOPAS,
  y guarda salida con nombre único (`..._dXX_pos.csv`). Cada punto = corrida independiente.
- [ ] Reconstruir curvas desde los CSV y comparar con las voxelizadas (misma verdad de modelo).

### Fase 4 — Caso de referencia 10×10 y verificación
- [ ] Cadena completa en 10×10 con detector: PDD por puntos + perfil por puntos.
- [ ] Comparar contra PDD/perfil voxelizados; documentar el sesgo sistemático (factor
  detector↔agua).
- [ ] Fijar criterios de aceptación (p. ej. incertidumbre < 0.5–1 % en plateau).

### Fase 5 — Barrido de campos y output factors
- [ ] Repetir Fases 3–4 para 15×15, 5×5, 3×3, 2×2, 1×1.
- [ ] `OF(campo) = D_det(campo, d_ref) / D_det(10×10, d_ref)` en el mismo punto; registrar
  también la versión en agua para separar la respuesta del detector en campos pequeños.
- [ ] En 1×1 y 2×2 verificar el promediado por volumen del sensor (Ø~1 mm).

---

## 4. Optimización de estadística y tiempos (investigación aplicada)

Ordenado por impacto/esfuerzo para este caso (dosis en un volumen pequeño con fuente PhSp):

1. **VRT / splitting + ruleta rusa (mayor impacto).**  [HECHO Y CALIBRADO en Fase 2]
   Ya está `Vr/UseVarianceReduction="True"` con la ROI **reorientada hacia el punto de
   medida** (`ROITrans=+115 cm`, `ROIRadius=10 cm`, `SplitNumber=8 8`) → ×8 cuentas medido.
   La config vieja apuntaba a la colimación y suprimía la señal; corregido. Pendiente: si se
   mueve la geometría, recalibrar `ROITrans`; opcionalmente combinar con *directional Russian
   roulette* sobre fotones dispersados si se necesita más ganancia en campos pequeños.
2. **Uso eficiente del PhSp.** `PhaseSpaceMultipleUse` moderado (2–4) como compromiso
   entre estadística e I/O; documentar la "latent variance". Aprovechar la simetría del
   campo cuadrado (rotación/espejado) para reutilizar partículas.
3. **Production/range cuts por región.** Cortes finos (~0.05 mm) en el sensor y el agua
   vecina; cortes gruesos (mm) en jaws, MLC, paredes, aire. Ajustar `MaxStepSize` solo
   donde haga falta. Mantener `g4em-standard_opt4`.
4. **Paralelización.** `NumberOfThreads=0` ya usa todos los núcleos; verificar escalado
   (el I/O del PhSp puede limitar). Paralelizar a nivel de **barrido** (cada punto/campo es
   independiente) y por **semilla** (`Ts/Seed`), luego promediar.
5. **Geometría/scoring.** En producción: `Gr/Enable="False"`, `Ts/UseQt="False"`,
   `CheckForOverlaps` solo en validación. Cargar solo los scorers necesarios por corrida.
   `OutputType="binary"` si el CSV se vuelve cuello de botella al escalar.
6. **Estrategia estadística.** Fijar objetivo de incertidumbre por punto usando
   `Standard_Deviation`/`Count_In_Bin`; más historias donde el gradiente/baja dosis lo
   exijan (cola de PDD, fuera de campo, campos pequeños, donde la fluencia en el sensor cae).

---

## 5. Dónde retomar (ESTADO ACTUAL — fin de la sesión de Fase 2)

### Qué quedó COMPLETADO en esta sesión (Fase 2)
- **`Main.txt` unificado** con PANEL DE CONTROL (CASOS A–D). Corre todos los casos desde un
  solo archivo comentando/descomentando includes.
- **Scorers nuevos:** `Scorer_PointWater.txt` (referencia puntual en agua, CASO C) y
  `Scorer_BuildUp.txt` (build-up fino, CASO D).
- **Reducción de varianza reactivada y calibrada** (`SplittingBiasing.txt`): ×8 cuentas
  verificado en el punto de medida.
- **Scorers voxelizados corregidos** (prefijo interno `Sc/.../Prefix`).
- Las tres configuraciones se **verificaron corriendo de principio a fin** con dosis no nula
  y sin solapes (CASO A: 2898 cuentas/1M; CASO D: build-up creciente; CASO B: DoseToWater/
  DoseToMedium = 1.015). Detalle en `CAMBIOS_RECIENTES.md` §6.6.
- **Ya NO hay bloqueador de PhSp:** los 6 archivos están en `PhaseSpaces/Varian_TrueBeam_6MV/`.

### SIGUIENTE ACCIÓN CONCRETA al retomar — VALIDACIÓN CASO A vs CASO B
El objetivo es la primera validación dosimétrica real: comparar la dosis del detector contra
la dosis "del paciente" en el MISMO punto (5 cm de profundidad, eje central, campo 10×10).

**Paso 0 — contexto (5 min):** leer `CAMBIOS_RECIENTES.md` §6–7, luego esta sección y §2 de
este plan. Confirmar binario: `/home/samuel-cortes-salazar/shellScripts/topas`, ejecutar
desde `LINAC/`.

**Paso 1 — CASO A (referencia voxelizada / "paciente"):**
- En `Main.txt`, dejar activo `Scorer_PDD.txt` (es el estado por defecto). VR activa.
- Subir `NumberOfHistoriesInRun` a un valor alto (p. ej. 1e8) o cambiar a
  `PhaseSpaceSource_Multiple.txt` para producción.
- Correr: `topas Main.txt`
- Salida: `Results/Voxel_PDD.csv`. Leer el bin a 5 cm de profundidad (con `TransZ=0.5 cm`,
  `RotX=180`, 310 bins de 1 mm: localizar el bin cuyo centro cae a 5 cm bajo la superficie).

**Paso 2 — CASO B (detector) al MISMO punto:**
- En el PANEL DE CONTROL: comentar `Scorer_PDD.txt`; descomentar
  `Scorer_SemiflexMC001.txt` **y** `SemiflexMC001.txt` (geometría del detector); descomentar
  el **bloque POSICIONAMIENTO DEL DETECTOR** (las ~13 líneas) con `Ge/MeasDepth = 5.0 cm`,
  `MeasLateralX = 0`, `MeasLateralY = 0`.
- Correr: `topas Main.txt`  (misma cantidad de historias que el Paso 1).
- Salida: `Results/Semiflex_SemiflexDose.csv` (DoseToMedium) y `..._SemiflexDoseToWater.csv`.

**Paso 3 — (recomendado) CASO C al mismo punto**, para el cociente limpio:
- Comentar el detector y su scorer; descomentar `Scorer_PointWater.txt` con `Ge/PtDepth = 5 cm`.
- Correr. Salida: `Results/Ref_PointWaterDose.csv`.

**Paso 4 — comparar:**
- `f = D_sensor (DoseToWater, CASO B) / D_agua (CASO C, mismo volumen)`. Debe ser ≈ 1; la
  desviación respecto a 1 es el **efecto de perturbación del detector** (dato físico a
  documentar, NO un error).
- Comprobar también que el detector reproduce la FORMA de la PDD (repetir a 1.5, 5 y 10 cm).
- **Vigilar `Standard_Deviation`/`Count_In_Bin`**: el sensor es ~0.7 mm³ → estadística pobre.
  Si la incertidumbre es alta, subir historias (la VR ya está ayudando ×8). Ver §6.7 de
  `CAMBIOS_RECIENTES.md`: considerar comparar DoseToWater del detector contra PointWater
  (mismo volumen) en vez del voxel PDD, para que ambos lados del cociente tengan igual ruido.

### Después de la validación → Fase 3
Barrido de profundidades (PDD por puntos: 1.5, 5, 10 cm y build-up) y posiciones laterales
(perfil). Un punto = una corrida. Script de orquestación con nombres de salida únicos.

### Decisiones ya tomadas (no volver a preguntar)
- Orientación del detector: PERPENDICULAR al haz (`RotY = 90 deg`).
- Estrategia de barrido: UN detector, UN punto, UNA corrida.
- Objetivo 2 (build-up): se mide con scorer voxelizado fino SIN detector (el detector físico
  no sirve como sonda en la zona sin CPE). Decidido y justificado esta sesión.
- Fantoma para validación: cubo `WaterPhantomBox.txt`. Para referencia realista: PTW T41023.
- VR activa por defecto, con ROI calibrada (recalibrar si se mueve la geometría).

### Recordatorios técnicos críticos
- El detector es un CUERPO FÍSICO REAL → correr separado de los scorers voxelizados.
- Scorer de mundo paralelo: colgar de `IEC_P` (no de `Phantom`) y SIN material propio.
- Offset del sensor: +9.5 mm (0.95 cm); con `RotY=90` cae sobre X y se compensa en `TransX`.
- Sintaxis TOPAS 4.0: includes no leen parámetros del padre; transformaciones solo desde el
  top-level; no hay negación unaria `-Param` (usar `-1. * Param`); scorer paralelo con
  material exige `Ph/Default/LayeredMassGeometryWorlds`. (Todo verificado; ver CAMBIOS §6.5.)

### Checklist de reapertura de sesión
- [ ] Leer `CAMBIOS_RECIENTES.md` §6–7, luego esta §5 y §2 de este plan.
- [ ] Confirmar el estado del PANEL DE CONTROL en `Main.txt` (por defecto: CASO A / PDD).
- [ ] Ejecutar la validación CASO A vs CASO B (Pasos 1–4 de arriba).
- [ ] Binario de TOPAS: `/home/samuel-cortes-salazar/shellScripts/topas` (ejecutar desde `LINAC/`).
```
