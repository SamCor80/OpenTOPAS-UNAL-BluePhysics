# Tests/ — Archivos de diagnóstico y validación

Archivos de parámetros TOPAS para **comprobar** la simulación (geometría,
posicionamiento, tubería de cálculo), no para producir resultados dosimétricos.

## Regla de ejecución (IMPORTANTE)

TOPAS resuelve los `includeFile` relativos al **directorio desde el que se
ejecuta** `topas`. Todos estos archivos usan rutas relativas a la raíz
`LINAC/` (p. ej. `Includes/Geometries/...`). Por eso:

> **Ejecuta SIEMPRE desde la raíz `LINAC/`**, nombrando el test con su subruta:
> ```
> cd <.../LINAC>
> topas Tests/Diagnostico_PosicionSensor.txt
> ```
> NO hagas `cd Tests && topas Diagnostico_PosicionSensor.txt`: desde dentro de
> `Tests/` los `includeFile = Includes/...` no se encuentran.

## Contenido

| Archivo | Qué comprueba |
|---------|---------------|
| `Diagnostico_PosicionSensor.txt` | Posición del volumen sensible (SensorCore) con marcadores de referencia (verde=objetivo, magenta=origen del grupo, rojo=superficie, azul=centro). Vista Qt. |
| `TestSemiflexGeometry.txt` | Construcción del detector sin solapes (CheckForOverlaps), fuente dummy de 0 historias. |
| `Validacion_Semiflex_HazSimple.txt` | Tubería de la Fase 1 con un haz analítico simple (sin espacio de fase). Comprueba que el scorer del sensor da dosis no nula. |
