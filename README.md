# Medición Diferencial de Fotopletismografía (Dual-PPG) y Estimación No Invasiva de Presión Arterial

**Autor:** Juan Giovani Landa Cervantes (JGLC) · ID de registro: P2_JGLC
**Curso:** Instrumentación Biomédica (NRC 16527) · Universidad Veracruzana

Sistema de adquisición simultánea de ECG (AD8232, 1000 Hz) y fotopletismografía diferencial con dos MAX30102 (oreja y dedo índice, 400 Hz por interrupción, buses I²C independientes) sobre un ESP32. Se evaluó a N = 6 voluntarios (3 H / 3 M) en reposo, elevación pasiva de piernas y prensión manual isométrica, y se compararon ΔPTT_dual y PAT_dedo como predictores de SBP y DBP.

## Contenido

| Archivo | Descripción |
|---|---|
| `Articulo_IEEE_DualPPG_JGLC.pdf` | Reporte técnico en formato IEEE (4 páginas) |
| `articulo.tex` | Fuente LaTeX del artículo |
| `Bitacora_P2_Sujetos.csv` | Antropometría y lecturas del baumanómetro (3 etapas) |
| `P2_JGLC_SUJ01.csv` … `P2_JGLC_SUJ06.csv` | Registros crudos del ESP32 (`Tiempo_us, Etapa, ECG, PPG_OREJA_IR, PPG_DEDO_IR`), 500 s cada uno |
| `Firmware_DualPPG_P2.ino` | Firmware del ESP32 |
| `Guardar_ProyectoFinal.m` | Captura por puerto serie, control de etapas y auditoría de integridad |
| `BITACORA_SUJETOS.m` | Registro incremental de voluntarios en la bitácora |
| `procesar_ProyectoFinal_v2.m` | Procesamiento completo: interpolación, SNR, filtrado, PAT/ΔPTT/PWV, regresiones y figuras |
| `Resultados_Etapas_JGLC_v2.csv` | Intervalos, PWV, calidad por ventana y referencia de PA por sujeto y etapa |
| `Regresiones_Individuales_JGLC_v2.csv` | Ajustes individuales (M = 3) |
| `Fig1_Intervalos_y_Regresion_v2.png`, `Fig2_Residuales_v2.png`, `Fig3_Polaridad.png` | Figuras del artículo |

## Hardware

- ESP32 Dev Module, 460 800 baudios, laptop alimentada solo por batería.
- AD8232 (3.3 V) → GPIO 34 (ADC 12 bits), muestreo a 1000 Hz con `hw_timer_t`.
- MAX30102 oreja: bus `Wire` (SDA 18, SCL 19, INT 26). MAX30102 dedo: bus `Wire1` (SDA 21, SCL 22, INT 27).
- Modo SpO₂, 400 Hz, ancho de pulso 411 µs (18 bits), sin promediado, lectura por interrupción física.

## Protocolo (500 s por voluntario)

| Etapa | Intervalo | Referencia de PA |
|---|---|---|
| 0. Reposo inicial | 0–60 s | — |
| 1. Línea base | 60–180 s | t = 140 s |
| 2. Elevación de piernas | 180–320 s | t = 280 s |
| Recuperación | 320–380 s | — |
| 3. Handgrip (75 s) | 380–500 s | t = 455 s (al soltar) |

Referencia: esfigmomanómetro digital en el brazo izquierdo.

## Cómo reproducir

1. Descarga todos los archivos en una misma carpeta (el script busca los CSV en el directorio actual).
2. Abre MATLAB (requiere Signal Processing Toolbox) y ejecuta `procesar_ProyectoFinal_v2.m`.
3. Se regeneran `Resultados_Etapas_JGLC_v2.csv`, `Regresiones_Individuales_JGLC_v2.csv` y las figuras `Fig1` y `Fig2`.

## Procesamiento

1. Se eliminan las retenciones de orden cero y se interpola con spline cúbico a 1000 Hz.
2. SNR con Welch (Hanning 4 s, 50 %): PPG [0.5–12] vs [15–35] Hz; ECG [0.5–35] vs [40–100] Hz. Criterio PPG ≥ 12 dB, además de un control de calidad por ventana (SNR y periodicidad).
3. Filtros Butterworth de 4.º orden con fase cero (PPG 0.5–15 Hz, ECG 0.5–35 Hz).
4. Corrección de polaridad: el MAX30102 en reflexión entrega cuentas que bajan con el pulso, por lo que el PPG se invierte antes de buscar el máximo de la primera derivada.
5. Análisis latido a latido en los últimos 40 s de cada etapa: PAT_dedo, ΔPTT_dual y PWV_dual.
6. Regresión lineal y logarítmica (grupal M = 18 e individual M = 3), con R² y RMSE.

## Resultados principales

- SNR global ≥ 12 dB en ambos PPG de los 6 registros (20.39–40.04 dB); 14 de 18 ventanas de análisis aceptadas por el control de calidad.
- Reposo: PAT_dedo = 221.1 ± 17.3 ms, ΔPTT = 66.9 ± 14.2 ms, PWV = 10.23 ± 2.47 m/s.
- Elevación de piernas: PAT_dedo −6.1 ms (p = 0.45) y ΔPTT −1.0 ms (p = 0.87); intervalos estables.
- Handgrip: SBP +4.8 mmHg respecto a reposo (p < 0.001).
- Regresión grupal (M = 18): SBP R² = 0.21–0.26 (RMSE ≈ 7.6–7.8 mmHg); DBP R² ≤ 0.01.
- Ajustes individuales (M = 3): reportados de forma descriptiva (1 grado de libertad).

## Adaptador anatómico impreso en 3D (sensor de oreja)

Para fijar el MAX30102 proximal en el lóbulo de la oreja derecha se diseñó e imprimió en 3D un adaptador anatómico. La pieza sigue el contorno del pabellón auricular y aloja el módulo en la zona del lóbulo, lo que mantiene el sensor en una posición repetible entre voluntarios. Cuenta con ojales en la parte posterior para su sujeción.

- **Dimensiones:** 50 × 65.5 × 11 mm
- **Archivo de impresión:** (adaptador_anatomico.stl)
- **Diseño / impresión:** tinkercad · PLA
- **Sujeción:** sujeción anatómica tipo pendiente

[Adaptador anatómico con el MAX30102 colocado en la oreja](Adaptador_Oreja.png)


## Alcances y trabajo futuro

Estudio exploratorio (N = 6, 3 lecturas de referencia por sujeto). Como mejoras: ampliar la muestra, registrar más lecturas de PA por etapa, analizar la Etapa 3 durante el
