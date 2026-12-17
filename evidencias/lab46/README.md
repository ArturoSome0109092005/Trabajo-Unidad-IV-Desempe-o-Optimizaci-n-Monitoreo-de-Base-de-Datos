# Laboratorio 4.6 · Tablero de Monitoreo y Diagnóstico de Incidentes

## 1. Métricas básicas recolectadas de ambos motores

| Indicador | Unidad | PostgreSQL 16.15 | MongoDB 7.0.48 | Fuente / Comando |
| :--- | :---: | :---: | :---: | :--- |
| **Tamaño total de BD** | MB | **14 MB** (`ventas`: 6,312 kB) | **5.57 MB** data / **0.88 MB** índices | `pg_database_size()` / `db.stats()` |
| **Conexiones activas / límite** | conexiones | **1** / 100 | **4** actuales / 4,092 disponibles (1 activa) | `pg_stat_database` / `serverStatus().connections` |
| **Throughput / Operaciones** | ops | 14 commits, 1 rollback, 5 updates | 60,003 inserts, 6 queries, 95 commands | `pg_stat_database` / `serverStatus().opcounters` |
| **Cache Hit Ratio** | % | **95.76 %** | WiredTiger cache activa (`mem.resident: 169 MB`) | `blks_hit / (blks_hit + blks_read)` / `serverStatus().mem` |
| **Latencia p95 (consultas indexadas)** | ms | **0.42 ms** | **3 ms** | `EXPLAIN ANALYZE` / `explain("executionStats")` |
| **Integridad lógica (equivalente DBCC)** | estado | `VACUUM (VERBOSE, ANALYZE)`: **50,000 filas vivas, 0 muertas** | `validate("ventas")`: **`valid: true`**, 0 errores, 0 warnings | `VACUUM ANALYZE` / `db.runCommand({validate})` |
| **Uso de disco del volumen** | % | **79 %** | **79 %** | `df -P` |
| **Bloqueos / Deadlocks activos** | conteo | **0 activos** | **0 activos** | `pg_stat_activity` / `db.currentOp()` |

* Salida completa de métricas: [`metricas_monitoreo.txt`](metricas_monitoreo.txt)

![Métricas básicas y validación en PostgreSQL y MongoDB](01_metricas_pg_mongo.png)

---

## 2. Diseño del Tablero de Monitoreo (8 indicadores con unidades)
El tablero integra **8 indicadores clave** (superando el mínimo de 6 solicitados):
1. **Latencia p95 de consultas indexadas** (`ms`)
2. **Cache Hit Ratio PostgreSQL** (`%`)
3. **Conexiones activas vs. disponibles** (`conexiones`)
4. **Almacenamiento de BD `bdventas`** (`MB`)
5. **Throughput / Operaciones acumuladas** (`operaciones`)
6. **Bloqueos y deadlocks activos** (`conteo`)
7. **Uso de disco del volumen de datos/respaldos** (`%`)
8. **Estado del último respaldo PG + MongoDB** (`código de salida / KB`)

![Tablero de Monitoreo DBA Tienda](02_tablero_monitoreo.png)

---

## 3. Definición de Alertas Operativas (4 reglas)

| Alerta | Condición y Umbral | Duración | Severidad | Acción Sugerida |
| :--- | :--- | :---: | :---: | :--- |
| **1. Consulta lenta / Latencia p95 alta** | Latencia p95 `> 500 ms` o consulta activa `> 2 s` | 5 minutos | **ALTA** | Revisar `pg_stat_activity` / `system.profile`, ejecutar `EXPLAIN`, validar índices o cancelar query anómala (`pg_cancel_backend`). |
| **2. Saturación de conexiones** | Uso `>= 85%` de `max_connections` / `connections.available` | 2 minutos | **CRÍTICA** | Inspeccionar sesiones `idle in transaction`, revisar configuración del pool de la aplicación (PgBouncer/driver) y descartar fugas de conexiones. |
| **3. Espacio en disco crítico o fallo de respaldo** | Disco `>= 85%` ocupado **o** `Exit Code != 0` en script de backup | Inmediata | **CRÍTICA** | Revisar crecimiento de WAL/journal y respaldos antiguos, liberar espacio y re-ejecutar respaldo con prueba de integridad. |
| **4. Contención de bloqueos / Deadlocks** | `> 3` sesiones en `wait_event_type = 'Lock'` o `>= 1` deadlock cada 5 min | 3 minutos | **MEDIA** | Identificar el PID bloqueador, acortar transacciones largas y estandarizar el orden de acceso a filas. |

---

## 4. Reporte de Incidente — Simulación de Consulta Lenta

* **ID de incidente:** `INC-U4-001`
* **Fecha y hora:** 16 de diciembre de 2026, 21:44 CST
* **Impacto y alcance:** Degradación simulada en consultas analíticas por `ciudad` y ordenamiento por `importe DESC` sobre la tabla/colección `ventas` (50,000 registros).
* **Detección (Paso 1 y 2):**
  * En PostgreSQL, `pg_stat_activity` identificó en vivo al proceso **`PID 618`** en estado `active` con duración acumulada de `0.696 s` (`SELECT ciudad, COUNT(*), SUM(importe), pg_sleep(2.5) FROM ventas WHERE ciudad = 'Culiacan' GROUP BY ciudad`).
  * En MongoDB, el *Database Profiler* (`db.setProfilingLevel(1, { slowms: 1 })`) registró en `system.profile` una consulta `COLLSCAN` que examinó **50,000 documentos** para devolver solo **20** (`millis: 15`, `keysExamined: 0`).
* **Causa raíz (Paso 3):**
  * En ambos motores, la consulta `WHERE ciudad = 'Culiacan' ORDER BY importe DESC LIMIT 20` no cuenta con un índice compuesto `(ciudad, importe DESC)`, provocando un escaneo secuencial completo (`Seq Scan` con `Rows Removed by Filter: 40,047` + `top-N heapsort` en PostgreSQL; `COLLSCAN` + ordenamiento en memoria en MongoDB).
* **Mitigación segura y recomendaciones (Paso 4):**
  * Si este reporte se ejecuta con alta frecuencia en producción, evaluar la creación de un índice compuesto `(ciudad, importe DESC)` tras medir su impacto en escrituras; si es un reporte eventual, ejecutarlo en una réplica de lectura o fuera de horario pico.
  * Evitar funciones bloqueantes o transacciones abiertas mientras el cliente procesa resultados.

* Salida completa de la simulación: [`incidente_consulta_lenta.txt`](incidente_consulta_lenta.txt)

![Simulación y diagnóstico de consulta lenta](03_incidente_consulta_lenta.png)
