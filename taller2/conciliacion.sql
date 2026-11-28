-- =====================================================================
-- Taller 2 · Conciliación entre capas · enero de 2024 · entorno dev
-- Corrida limpia de pipeline_taxi: computo = glue_small, limite = todos,
-- mes = 2024-01, reprocesar = false (tras resetear dev).
-- Secciones A y B: Athena (us-east-2, workgroup bigdata-wg, base bigdata_lake).
-- Secciones C y D: Snowsight (USE ROLE BIGDATA_DEV; USE WAREHOUSE BIGDATA_WH; USE DATABASE BIGDATA;).
-- =====================================================================

-- A. Cruce 1 y 2: bronze -> silver -> gold. Filas por capa (solo COUNT(*) y SUM: son baratas).
SELECT 'bronze' AS capa, count(*) AS filas
FROM bigdata_lake.dev_bronze_fhvhv WHERE mes = '2024-01'
UNION ALL
SELECT 'silver', count(*)
FROM bigdata_lake.dev_silver_fhvhv WHERE mes = '2024-01'
UNION ALL
SELECT 'gold_casa (suma de viajes)', sum(viajes)
FROM bigdata_lake.dev_gold_tarifa_por_milla_barrio WHERE mes = '2024-01'
UNION ALL
SELECT 'gold_equipo (suma de viajes)', sum(viajes)
FROM bigdata_lake.dev_gold_grupo1_rango_distancia WHERE mes = '2024-01';
-- Resultado: bronze 19 663 930 | silver 19 650 023 | gold_casa 19 650 023 | gold_equipo 19 650 023.
-- Interpretación: silver y las dos tablas gold coinciden exactamente, así que gold no infla los
-- viajes (relación = 1). La única baja es bronze -> silver: 13 907 filas (0,07 %), explicadas en B.

-- B. Descartes de bronze a silver, por tipo. Cada fila descartada se cuenta una sola vez, bajo la
--    primera regla de limpiar_viajes que incumple (el orden del CASE es el del filtro).
SELECT
  CASE
    WHEN pickup_datetime IS NULL OR pulocationid IS NULL
      THEN '1_pickup_o_zona_nula'
    WHEN pickup_datetime <  TIMESTAMP '2024-01-01 00:00:00'
      OR pickup_datetime >= TIMESTAMP '2024-02-01 00:00:00'
      THEN '2_pickup_fuera_de_enero'
    WHEN trip_miles IS NULL OR trip_miles <= 0 OR trip_miles >= 100
      THEN '3_distancia_invalida'
    WHEN base_passenger_fare IS NULL OR base_passenger_fare <= 0
      THEN '4_tarifa_base_invalida'
    WHEN trip_time IS NULL OR trip_time / 60.0 < 1 OR trip_time / 60.0 > 180
      THEN '5_duracion_invalida'
    ELSE 'conservada'
  END AS motivo,
  count(*) AS filas
FROM bigdata_lake.dev_bronze_fhvhv
WHERE mes = '2024-01'
GROUP BY 1
ORDER BY 1;
-- Resultado: distancia inválida 4 946 | tarifa base inválida 7 331 | duración inválida 1 630 |
--            conservada 19 650 023. Sin descartes por pickup/zona nulos ni fuera de enero.
-- Interpretación: 4 946 + 7 331 + 1 630 = 13 907 = 19 663 930 - 19 650 023. La diferencia
-- bronze -> silver queda explicada fila por fila y las conservadas igualan a silver.

-- C. Cruce 3: gold -> Snowflake (Snowsight).
SELECT
  (SELECT SUM(VIAJES) FROM BIGDATA.DEV.GRUPO1_RANGO_DISTANCIA)  AS viajes_equipo,
  (SELECT SUM(VIAJES) FROM BIGDATA.DEV.TARIFA_POR_MILLA_BARRIO) AS viajes_casa;
-- Resultado: 19 650 023 y 19 650 023.
-- Interpretación: lo cargado en Snowflake suma lo mismo que silver y que gold en Athena.

SELECT RANGO_DISTANCIA, COUNT(*) AS filas, COUNT(DISTINCT FECHA) AS dias, SUM(VIAJES) AS viajes
FROM BIGDATA.DEV.GRUPO1_RANGO_DISTANCIA
GROUP BY RANGO_DISTANCIA ORDER BY RANGO_DISTANCIA;
-- Resultado: corto 10 240 693 | medio 5 969 446 | largo 3 439 884, con 31 días cada uno
--            (31 días x 3 rangos = 93 filas; no hay rango 'desconocido' porque silver descarta
--            los viajes sin distancia válida).

-- D. Tabla de control (Snowsight): lo que cada paso dijo haber escrito. Las horas están en UTC.
SELECT TABLA, CAPA, MES, FILAS, LEIDAS, COMPUTO, INICIO
FROM BIGDATA.CONTROL_DEV.WATERMARK
QUALIFY ROW_NUMBER() OVER (PARTITION BY TABLA, CAPA, MES ORDER BY INICIO DESC) = 1
ORDER BY CAPA, TABLA, MES;
-- Resultado: bronze fhvhv escribió 19 663 930; silver fhvhv leyó 19 663 930 y escribió 19 650 023;
--            gold grupo1_rango_distancia leyó 19 650 023 y escribió 93 filas; snowflake cargó 93.
--            clima 31 y taxi_zones 265, sin crecer.
-- Interpretación: el registro del pipeline coincide con las consultas A a C en cada capa.
