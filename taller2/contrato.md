# Contrato del equipo · Taller 2

Equipo: grupo1 (nombre provisional) · Anfitrión: Nicolas Hidalgo · Repositorio: github.com/nicolas-hidalgo123/bigdata-udem-2026

## 1. Integrantes y roles

| Integrante | Rol en el Taller 1 | Rol en el Taller 2 |
|---|---|---|
| Santiago Giraldo | = | Ingeniero de datos: pipeline, Airflow, Glue y Snowflake |
| Maiyan Yarce| =| Calidad y costos: revisa PRs, conciliación y costos |
| Luis Armenta | =| Modelador: tabla gold y consultas con ventanas |
| Nicolas Hidalgo | =| Analista: pregunta, definiciones e informe |

## 2. Pregunta del equipo

¿Los viajes largos caen más que los cortos con lluvia fuerte? Rango por distancia: corto < 3 mi, medio de 3 a 8 mi (incluido), largo > 8 mi, desconocido si no hay distancia. Lluvia fuerte: día con 10 mm o más. Día seco: menos de 1 mm.

## 3. Hipótesis

Con lluvia fuerte, los viajes largos bajan más que los cortos, porque la gente evita los trayectos largos y mantiene los cortos que no puede reemplazar a pie.

## 4. Cambio que hacemos

- `bronze.py`: `agregar_metadatos` (huella `_hash_fila` de las columnas originales).
- `silver.py`: `deduplicar` (una fila por `_hash_fila`) y la columna `rango_distancia`.
- `gold.py`: tabla `grupo1_rango_distancia` (una fila por fecha y rango, con viajes y lluvia).
- `carga.py`: su `CREATE TABLE` y carga a Snowflake.

## 5. Cómo lo verificamos

- `make test` (ruff, formato y pruebas) en verde y los 5 checks de CI de cada PR.
- Sin duplicados: silver tiene tantas filas como huellas distintas; al reprocesar, silver y la suma de `viajes` de gold no crecen.
- Conciliación bronze -> silver -> gold -> Snowflake con los descartes explicados por tipo (`taller2/conciliacion.sql`).
- Cada PR lo revisa otro integrante antes de integrarse.

## 6. Cifra que esperamos

Entre semana, los viajes largos con lluvia fuerte caen más que los de días secos y los cortos no caen. Cifra medida: largo -10,8 % y corto +7,3 % (fin de semana: diferencias pequeñas). Silver, gold y Snowflake con 19 650 023 viajes en enero.

## 7. Riesgos

| Riesgo | Qué hacemos |
|---|---|
| Solo un mes y pocos días de lluvia fuerte (2 entre semana) | Lo decimos como señal, no como prueba |
| Los fines de semana distorsionan la comparación | Comparamos dentro de cada tipo de día |
| Airflow local se apaga por inactividad | `make airflow-local` y revisar `make estado` |
| Athena limita los bytes escaneados | Usamos `count(*)` y `sum(viajes)`, no `COUNT(DISTINCT)` a escala completa |
| Costo de Glue y Snowflake | Elegimos `glue_small`; apagamos recursos al terminar |
| Pocos tiempos para revisar PRs | Revisión asignada antes de abrir cada PR |

## 8. Acuerdos de trabajo

- Reunión del equipo: viernes 27 y sabado 28 por presencial y virtual
- Ningún PR se integra sin la aprobación de otro integrante y los 5 checks en verde.
- No se publican claves, contraseñas ni tokens en el repositorio, el chat ni las capturas.
- Quien lanza una corrida en Glue o Snowflake la apaga al terminar (responsable: Nicolas).
- Los aportes se registran con commits y PRs a nombre de cada persona.
- Cada integrante entrega su coevaluación antes del 29 de noviembre, 23:59.

## 9. Cambios al contrato

- 28 de noviembre: contrato completado y entregado con el informe, después de la fecha inicial (18 de noviembre). Se añadió el control por tipo de día (entre semana / fin de semana) a la pregunta.
