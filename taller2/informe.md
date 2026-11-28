# Informe del Taller 2

Equipo: grupo1 (nombre provisional) · Anfitrión: Nicolas Hidalgo · Integrantes: Luis Armenta, Maiyan Yarce, Santiago Giraldo.
Alcance: enero de 2024, entorno dev, pipeline `pipeline_taxi`. Las capturas están en `taller2/evidencia/`.

## 1. Respuesta a la pregunta

**¿Los viajes largos caen más que los cortos con lluvia fuerte?** Entre semana, sí; en fin de semana no hay diferencia clara. Y la evidencia es corta.

Llamamos lluvia fuerte a un día con 10 mm o más (5 días de enero: 6, 9, 10, 13 y 28) y día seco a uno con menos de 1 mm (17 días). Comparamos cada rango de distancia con sus propios días secos del mismo tipo:

| Tipo de día | Días de lluvia fuerte / secos | Corto (<3 mi) | Medio (3 a 8 mi) | Largo (>8 mi) |
|---|---|---|---|---|
| Entre semana | 2 / 13 | +7,3 % | -1,9 % | **-10,8 %** |
| Fin de semana | 3 / 4 | -0,3 % | -3,3 % | -1,9 % |

(Variación de los viajes por día con lluvia fuerte frente a días secos.) Entre semana los viajes largos cayeron 10,8 % mientras los cortos subieron 7,3 %. En fin de semana la diferencia es pequeña. Sin separar por tipo de día, el resultado se ve al revés (cortos +10,3 %, largos +0,4 %), porque tres de los cinco días de lluvia fuerte fueron fin de semana, que tiene más viajes. Por eso la comparación se hace dentro de cada tipo de día. **Límites:** un solo mes y solo 2 días de lluvia fuerte entre semana: es una señal en el sentido de la hipótesis, no una prueba. Consulta y cifras: `taller2/respuesta.sql`; captura `respuesta_resultado.png`.

## 2. Conciliación entre capas

| Cruce | Cifras | Resultado |
|---|---|---|
| bronze -> silver | 19 663 930 -> 19 650 023 | Diferencia de 13 907 filas (0,07 %), explicada por tipo |
| silver -> gold | 19 650 023 = suma de `viajes` de las dos gold | Cuadra |
| gold -> Snowflake | 19 650 023 = `SUM(VIAJES)` de las dos tablas cargadas | Cuadra |

Los 13 907 descartes son: 4 946 por distancia inválida (<= 0 o >= 100 mi), 7 331 por tarifa base <= 0 y 1 630 por duración fuera de 1 a 180 min. No hubo descartes por pickup o zona nulos ni fuera de enero. La tabla de control (`WATERMARK`) dice lo mismo en cada capa (silver leyó 19 663 930 y escribió 19 650 023; gold escribió 93 filas = 31 días x 3 rangos; Snowflake cargó 93). Detalle en `taller2/conciliacion.sql`.

## 3. Costo

| Concepto | Medido |
|---|---|
| Snowflake (`BIGDATA_WH`, 26 y 28 de nov.) | 0,0229 + 0,7089 = **0,7318 créditos** |
| Glue `glue_small` (2 x G.1X), mes completo | 624 s (bronze 237, silver 275, gold 112) · 1 249 DPU-s = 0,347 DPU-h |
| Glue `glue_medium` (4 x G.1X), mes completo | 419 s (bronze 152, silver 165, gold 102) · 1 680 DPU-s = 0,467 DPU-h |

A la tarifa de lista de Glue (0,44 USD por DPU-hora; el precio es un dato externo, los DPU-s sí son medidos) la corrida cuesta unos 0,15 USD con `glue_small` y 0,21 USD con `glue_medium`. Las pruebas con 1000 filas no están en esa tabla de Glue; el total de Snowflake sí las incluye. Duplicar los workers **no redujo el tiempo a la mitad**: lo dejó en el 67 % y subió el consumo un 35 %, porque pasos cortos como gold casi no mejoran (112 s a 102 s): una parte del tiempo es el arranque de Glue. **Elegiríamos `glue_small` para correrlo cada mes:** es una carga mensual que nadie espera en vivo, y ahorrar unos 3 minutos no compensa un 35 % más de costo. Cada configuración se midió una sola vez. Capturas: `dag_glue_small.png`, `dag_glue_medium.png`, `glue_job_runs.png`, `creditos_snowflake.png`.

## 4. Calidad de datos: cómo evitamos que lleguen duplicados de silver a gold

**1. Qué hace `deduplicar` y por qué en ese orden.** Deja una sola fila por `_hash_fila` (`dropDuplicates(["_hash_fila"])`). La huella se calcula en bronze con las columnas originales, antes de agregar los metadatos, así que dos filas con la misma huella son idénticas y no importa cuál se conserva (difieren solo en `_id_lote` y `_fecha_ingesta`, que no entran en la huella). Se aplica en silver después de limpiar, antes del cruce de `enriquecer` en gold: si hubiera duplicados al cruzar con zonas y clima, se multiplicarían de nuevo.

**2. Evidencia antes y después (Athena, mes 2024-01, `limite = 1000`).**

| Momento | Lotes en bronze | Silver: filas / huellas distintas | Huellas repetidas | Silver (filas) / gold (suma de `viajes`) |
|---|---|---|---|---|
| Antes (`deduplicar` pendiente) | 2 | 2 000 / 1 000 | 20 con `veces = 2` | 2 000 / 8 000 (x4) |
| Después | 3 | 1 000 / 1 000 | 0 | 1 000 / 1 000 |
| Segundo reproceso | 4 | 1 000 / 1 000 | 0 | 1 000 / 1 000 |

Capturas `antes_*`, `despues_*` y `reproceso_*`. Con el mes completo (un solo lote, `limite = todos`): silver 19 650 023 filas = suma de `viajes` de gold = suma en Snowflake.

**3. Qué pasó al reprocesar.** Bronze crea un lote nuevo cada vez (de 2 a 4 lotes) y silver no lo hereda: mismos conteos y misma suma de `viajes` en cada reproceso. La prueba de que `deduplicar` funciona es que silver no crece cuando bronze sí.

**4. Advertencia.** Gold agrupa, así que su número de filas no cambia con los duplicados; lo que se infla es la columna `viajes`. Por eso se compara la **suma** de `viajes`, no las filas de gold.

**5. Otras reglas de calidad y qué detectaron.** Las del pipeline (`limpiar_viajes` y la validación de silver: distancia entre 0 y 100 mi, tarifa base > 0, duración de 1 a 180 min, pickup y zona no nulos, pickup dentro del mes) descartaron 13 907 filas: 4 946 por distancia, 7 331 por tarifa y 1 630 por duración. Las reglas de pickup/zona nulos y de pickup fuera de enero no detectaron nada: el dato venía bien en esos puntos. Clima (31 filas) y zonas (265) no crecieron en ninguna capa. En la tabla del equipo no hay rango `desconocido`, porque silver no deja pasar viajes sin distancia válida; la lluvia se guarda una vez por día y los promedios son de viajes por día, no promedios de promedios.

## 5. Código y revisión

Cambios en `src/pipeline/`: `bronze.py` (`agregar_metadatos`, PR #1), `silver.py` (`deduplicar` y `rango_distancia`: corto <3 mi, medio de 3 a 8 incluido, largo >8, desconocido si es nulo), `gold.py` (`grupo1_rango_distancia`, una fila por fecha y rango) y `carga.py` (su `CREATE TABLE`) (PR #2). Las pruebas existentes se ajustaron a dos tablas gold y se agregó una prueba del DDL del equipo. `make test`: 415 pruebas pasan y 1 se omite a propósito ("deduplicar ya está hecho"), más 89 de `airflow/tests`.
