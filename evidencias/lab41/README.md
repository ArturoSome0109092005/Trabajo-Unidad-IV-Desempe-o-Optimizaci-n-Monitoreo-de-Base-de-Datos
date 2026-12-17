# Laboratorio 4.1 · Diagnóstico Inicial (Línea Base)

## 1. Preparación de datos (Anexo 1 — 50,000 registros)
Se creó la base de datos `bdventas` en ambos motores y se poblaron **50,000 registros** en la tabla/colección `ventas` con distribución aleatoria reproducible sobre `idcliente` (1–2000), `fecha_venta` (2025–2026), `importe` (50–15,000), `estado` (`Pagada`, `Pendiente`) y `ciudad` (`Culiacan`, `Los Mochis`, `Guasave`, `Guamuchil`, `Mazatlan`).

* Script PostgreSQL: [`scripts/01_setup_postgres.sql`](../../scripts/01_setup_postgres.sql)
* Script MongoDB: [`scripts/02_setup_mongo.js`](../../scripts/02_setup_mongo.js)
* Salidas completas: [`setup_postgres.txt`](setup_postgres.txt) | [`setup_mongo.txt`](setup_mongo.txt)

![Carga de 50,000 registros en PostgreSQL](01_pg_setup_50k.png)

---

## 2. Comandos ejecutados

### PostgreSQL 16.15
```sql
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM ventas WHERE idcliente = 101;

SELECT datname, xact_commit, xact_rollback, tup_inserted, tup_updated, tup_deleted, blks_read, blks_hit
FROM pg_stat_database WHERE datname = current_database();

SELECT pid, usename, state, wait_event_type, wait_event, left(query, 80) AS query_resumen
FROM pg_stat_activity WHERE datname = current_database();

SELECT pg_size_pretty(pg_database_size(current_database())) AS tamano_bd,
       pg_size_pretty(pg_relation_size('ventas')) AS tamano_tabla,
       pg_size_pretty(pg_total_relation_size('ventas')) AS tamano_total_con_indices;
```

### MongoDB 7.0.48
```javascript
db.ventas.find({ idcliente: 101 }).explain("executionStats");
db.serverStatus().opcounters;
db.serverStatus().connections;
db.serverStatus().mem;
db.serverStatus().wiredTiger.cache;
db.stats();
db.ventas.stats();
```

---

## 3. Tabla comparativa de línea base (sin índices secundarios)

| Métrica | PostgreSQL 16.15 | MongoDB 7.0.48 |
| :--- | :---: | :---: |
| **Tipo de acceso (Plan)** | `Seq Scan on ventas` | `COLLSCAN` |
| **Tiempo de ejecución** | **6.692 ms** (Planning: 3.730 ms) | **13 ms** |
| **Filas / Documentos examinados** | 50,000 (49,974 descartados) | 50,000 (`totalKeysExamined: 0`) |
| **Filas / Documentos devueltos** | 26 | 23 |
| **Lecturas de bloques / caché** | `shared read=421` | `bytesInCache: 17.6 MB` (WiredTiger) |
| **Sesiones / Conexiones activas** | 1 activa (`postgres`) | 4 actuales / 4,092 disponibles (1 activa) |
| **Memoria residente del motor** | Compartida SO + `shared_buffers` | 159 MB resident / 595 MB virtual |
| **Tamaño de BD / tabla-colección** | BD: 12 MB · Tabla: 3,368 kB (Total: 4,512 kB) | BD dataSize: 5.57 MB · Avg doc: 116 B |
| **Actividad acumulada** | `tup_inserted: 50,052`, `xact_commit: 25` | `insert: 50,000`, `query: 1`, `command: 29` |

---

## 4. Dos hipótesis de cuello de botella y evidencia que las confirmaría

1. **Hipótesis 1 — Escaneo completo por ausencia de índices en columnas de filtro frecuente (`idcliente`, `estado`, `fecha_venta`):**
   * **Impacto esperado:** Al crecer la tabla de 50,000 a millones de filas, los `Seq Scan` / `COLLSCAN` incrementarán linealmente la latencia p95/p99, el consumo de CPU y las lecturas físicas de disco.
   * **Evidencia que la confirma:** `EXPLAIN (ANALYZE, BUFFERS)` mostrando `Seq Scan` con >99% de `Rows Removed by Filter` (49,974 de 50,000) y `explain("executionStats")` mostrando `COLLSCAN` con `totalDocsExamined = 50000` y `totalKeysExamined = 0` para devolver apenas ~25 registros.

2. **Hipótesis 2 — Presión de I/O y caché (expulsión de páginas de memoria) bajo concurrencia alta:**
   * **Impacto esperado:** Si el conjunto de trabajo (*working set*) supera `shared_buffers` (PostgreSQL) o la caché de WiredTiger (MongoDB), las consultas pasarán de lecturas en caché (`shared hit`) a lecturas físicas de disco (`shared read` / `pages read into cache`), disparando la latencia.
   * **Evidencia que la confirma:** Caída del *Cache Hit Ratio* por debajo de 95% en `pg_stat_database` (`blks_hit / (blks_hit + blks_read)`), aumento de `shared read` en `EXPLAIN (BUFFERS)`, aumento de `pages read into cache` en `wiredTiger.cache` y alta espera de I/O (`iowait` / `wait_event_type = 'IO'`).

---

## 5. Capturas de evidencia

![Diagnóstico inicial PostgreSQL](02_pg_lab41_diagnostico.png)

![Diagnóstico inicial MongoDB](03_mongo_lab41_diagnostico.png)

## 6. Conclusión
En ambos motores la consulta por `idcliente = 101` es altamente selectiva (~0.05% de los datos), pero al no existir índice secundario el motor examina los **50,000 registros completos**. Esta línea base cuantificada permite medir objetivamente las mejoras de reescritura (Lab 4.2) e indexación (Lab 4.3).
