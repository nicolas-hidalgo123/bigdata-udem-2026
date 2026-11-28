-- =====================================================================
-- Taller 2 · Respuesta · ¿Los viajes largos caen más que los cortos con lluvia fuerte?
-- Tabla: BIGDATA.DEV.GRUPO1_RANGO_DISTANCIA (una fila por fecha y rango_distancia; la lluvia
-- del día se guarda una sola vez por fila de rango, nunca se suma).
-- Snowsight: USE ROLE BIGDATA_DEV; USE WAREHOUSE BIGDATA_WH; USE DATABASE BIGDATA;
--
-- Definiciones: rango_distancia = corto (< 3 mi), medio (3 a 8 mi, el 8 incluido), largo (> 8 mi).
--   Lluvia fuerte = día con lluvia_mm >= 10 (5 días de enero: 6, 9, 10, 13 y 28).
--   Día seco = lluvia_mm < 1 (17 días). El corte de 10 mm cae en el salto de los datos:
--   el siguiente día más lluvioso fue de 9,2 mm.
-- =====================================================================

-- 1. Los días más lluviosos de enero (de aquí sale el umbral de 10 mm).
SELECT FECHA, MAX(LLUVIA_MM) AS lluvia_mm, SUM(VIAJES) AS viajes_dia
FROM BIGDATA.DEV.GRUPO1_RANGO_DISTANCIA
GROUP BY FECHA
ORDER BY lluvia_mm DESC
LIMIT 12;

-- 2. Comparación global contra los días secos (SIN controlar el día de la semana).
WITH dia_rango AS (
  SELECT FECHA, RANGO_DISTANCIA, VIAJES, LLUVIA_MM,
         CASE WHEN LLUVIA_MM >= 10 THEN 'fuerte'
              WHEN LLUVIA_MM <  1  THEN 'seca'
              ELSE 'intermedia' END AS clima,
         100.0 * VIAJES / SUM(VIAJES) OVER (PARTITION BY FECHA) AS participacion_pct
  FROM BIGDATA.DEV.GRUPO1_RANGO_DISTANCIA
),
con_base AS (
  SELECT *,
         AVG(CASE WHEN clima = 'seca' THEN VIAJES END)
           OVER (PARTITION BY RANGO_DISTANCIA)            AS viajes_dia_seco,
         AVG(CASE WHEN clima = 'seca' THEN participacion_pct END)
           OVER (PARTITION BY RANGO_DISTANCIA)            AS participacion_seca,
         COUNT(CASE WHEN clima = 'seca' THEN 1 END)
           OVER (PARTITION BY RANGO_DISTANCIA)            AS dias_secos
  FROM dia_rango
)
SELECT RANGO_DISTANCIA,
       COUNT(*)                                                     AS dias_lluvia_fuerte,
       MAX(dias_secos)                                              AS dias_secos,
       ROUND(AVG(VIAJES))                                           AS viajes_dia_fuerte,
       ROUND(MAX(viajes_dia_seco))                                  AS viajes_dia_seco,
       ROUND(100.0 * (AVG(VIAJES) / MAX(viajes_dia_seco) - 1), 1)   AS variacion_pct,
       ROUND(AVG(participacion_pct), 2)                             AS participacion_fuerte_pct,
       ROUND(MAX(participacion_seca), 2)                            AS participacion_seca_pct
FROM con_base
WHERE clima = 'fuerte'
GROUP BY RANGO_DISTANCIA
ORDER BY RANGO_DISTANCIA;
-- Resultado: corto +10,3 % | medio +8,1 % | largo +0,4 % (viajes por día con lluvia fuerte frente
-- a días secos). La participación del largo baja de 17,91 % a 16,56 %.
-- Cuidado: este resultado engaña. 3 de los 5 días de lluvia fuerte son fin de semana (6, 13 y 28
-- de enero) y los fines de semana tienen más viajes, así que parte del aumento no es la lluvia.

-- 3. RESPUESTA: igual comparación, pero cada día de lluvia fuerte contra los días secos del
--    MISMO tipo (entre semana contra entre semana, fin de semana contra fin de semana).
WITH dia_rango AS (
  SELECT FECHA, RANGO_DISTANCIA, VIAJES, LLUVIA_MM,
         CASE WHEN DAYOFWEEKISO(FECHA) >= 6 THEN 'fin_de_semana'
              ELSE 'entre_semana' END AS tipo_dia,
         CASE WHEN LLUVIA_MM >= 10 THEN 'fuerte'
              WHEN LLUVIA_MM <  1  THEN 'seca'
              ELSE 'intermedia' END AS clima
  FROM BIGDATA.DEV.GRUPO1_RANGO_DISTANCIA
),
con_base AS (
  SELECT *,
         AVG(CASE WHEN clima = 'seca' THEN VIAJES END)
           OVER (PARTITION BY RANGO_DISTANCIA, tipo_dia)   AS viajes_seco_mismo_tipo,
         COUNT(CASE WHEN clima = 'seca' THEN 1 END)
           OVER (PARTITION BY RANGO_DISTANCIA, tipo_dia)   AS dias_secos_mismo_tipo
  FROM dia_rango
)
SELECT tipo_dia, RANGO_DISTANCIA,
       COUNT(*)                                                           AS dias_lluvia_fuerte,
       MAX(dias_secos_mismo_tipo)                                         AS dias_secos,
       ROUND(AVG(VIAJES))                                                 AS viajes_dia_fuerte,
       ROUND(MAX(viajes_seco_mismo_tipo))                                 AS viajes_dia_seco,
       ROUND(100.0 * (AVG(VIAJES) / MAX(viajes_seco_mismo_tipo) - 1), 1)  AS variacion_pct
FROM con_base
WHERE clima = 'fuerte'
GROUP BY tipo_dia, RANGO_DISTANCIA
ORDER BY tipo_dia, RANGO_DISTANCIA;
-- CIFRA FINAL (variación de viajes por día con lluvia fuerte frente a días secos del mismo tipo):
--   entre semana (2 días de lluvia fuerte, 13 secos): corto +7,3 % | medio -1,9 % | largo -10,8 %
--   fin de semana (3 días de lluvia fuerte, 4 secos): corto -0,3 % | medio -3,3 % | largo -1,9 %
-- EN UNA FRASE: entre semana los viajes largos cayeron 10,8 % con lluvia fuerte mientras los
-- cortos subieron 7,3 %; en fin de semana la diferencia es pequeña (largos -1,9 % y cortos -0,3 %).
-- LÍMITES: un solo mes (enero de 2024), solo 5 días de lluvia fuerte y 2 de ellos entre semana.
-- Es una señal en el sentido de la pregunta, no una prueba.
