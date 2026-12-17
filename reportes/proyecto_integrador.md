# Proyecto Integrador · DBA de una Tienda (PostgreSQL y MongoDB)

**Integrantes:** Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias  
**Materia:** Gestión de Seguridad y Fundamentos de Bases de Datos — Unidad IV  
**Fecha:** 16 de diciembre de 2026

---

## 1. Preparación de datos y entorno (Punto 41)
Se desplegó un entorno controlado de laboratorio con ambos motores ejecutando sobre Ubuntu 24.04 (WSL2 en Windows 11):
* **PostgreSQL:** `16.15 (Ubuntu 16.15-0ubuntu0.24.04.1)` — base `bdventas`, tabla `ventas` con restricciones `CHECK` en `estado` y `ciudad`, poblada con **50,000 registros** mediante `generate_series(1, 50000)`.
* **MongoDB:** `Community Server 7.0.48` (`mongosh 2.14.2`, motor WiredTiger) — base `bdventas`, colección `ventas` poblada con **50,000 documentos** equivalentes.
* Scripts reproducibles: [`scripts/01_setup_postgres.sql`](../scripts/01_setup_postgres.sql) y [`scripts/02_setup_mongo.js`](../scripts/02_setup_mongo.js).

## 2. Línea base de consultas representativas (Punto 42)
Sin índices secundarios, la búsqueda de ventas de un cliente específico (`idcliente = 101`) obligó a escanear los **50,000 registros completos** en ambos motores:
* **PostgreSQL:** `Seq Scan`, **6.692 ms**, 49,974 filas descartadas, 421 buffers leídos, BD de 12 MB.
* **MongoDB:** `COLLSCAN`, **13 ms**, 50,000 documentos examinados para devolver 23, `dataSize` de 5.57 MB.

## 3. Detección y optimización de consulta costosa (Punto 43)
Se detectó el antipatrón de aplicar funciones de formateo sobre columnas de fecha (`TO_CHAR(fecha_venta, 'YYYY-MM-DD')` en SQL y `$dateToString` en MongoDB) combinado con recuperación total de columnas (`SELECT *` / sin proyección):
* **PostgreSQL:** bajó de **13.692 ms** (`width=36`) a **2.206 ms** (`width=15`) al reescribir a rango nativo `fecha_venta >= '2026-01-10' AND fecha_venta < '2026-01-11'` y seleccionar solo 3 columnas (**6.2× más rápida**). Tras `ANALYZE ventas`, las estimaciones del planificador se ajustaron con precisión.
* **MongoDB:** bajó de **24 ms** a **15 ms** (**-37.5%**) con rango `ISODate` y proyección limitada. La paginación por clave (`id > 1000` / `_id > cursor`) operó en **0.393 ms** y **0 ms** respectivamente.

## 4. Estrategia de índices y costo de escritura (Punto 44)
Se evaluaron un índice simple (`idcliente`) y uno compuesto (`estado, fecha_venta`):
* **Ganancia en lectura:**
  * PostgreSQL: `idcliente = 101` bajó de `1.783 ms` a **`0.061 ms`** (**29.2×**); filtro compuesto `estado + fecha` bajó de `2.285 ms` a **`0.424 ms`** (**5.4×**).
  * MongoDB: `idcliente = 101` bajó de `13 ms` a **`3 ms`** (**4.3×**); `estado + fecha` bajó de `16 ms` a **`1 ms`** (**16×**).
* **Costo real en escritura (benchmark 5,000 inserciones):**
  * Con 4 índices secundarios, insertar 5,000 registros pasó de `13.98 ms` a **`32.33 ms` (+131%)** en PostgreSQL y de `31 ms` a **`53 ms` (+71%)** en MongoDB.
* **Decisión DBA:** Se mantiene únicamente el conjunto mínimo (`PK/_id`, `idx_ventas_cliente`, `idx_ventas_estado_fecha`) y se descartaron índices sobre `ciudad` (baja selectividad: 5 valores) e `importe` (1,624 kB en PG / 876 KB en Mongo con bajo uso aislado).

## 5. Agregación MongoDB y justificación documental (Punto 45)
* Con `{ estado: 1, fecha_venta: -1 }`, las consultas filtradas y ordenadas ejecutaron en **0 ms** mediante `IXSCAN` sin ordenamiento en memoria (`inMemorySort: false`).
* El pipeline de Top 10 clientes por monto pagado (`$match` temprano -> `$group` -> `$sort` -> `$limit` -> `$project`) procesó los 50,000 documentos en **44 ms**.
* **Decisión de esquema:** Se recomienda el patrón híbrido (*Extended Reference*): mantener `clientes` normalizado como fuente de verdad e incrustar en `ventas` tanto los `items` del ticket como un resumen inmutable del cliente (`idcliente`, `nombre`, `ciudad`), evitando `$lookup` en consultas frecuentes sin duplicar datos que cambian seguido.

## 6. Concurrencia controlada y resolución (Punto 46)
* **PostgreSQL (bloqueo y deadlock):** Se capturó en `pg_stat_activity` la sesión bloqueada (`wait_event_type = 'Lock'`, `wait_event = 'transactionid'`) que completó limpiamente tras el `COMMIT` de la primera (`importe` final exacto `+150`). Al acceder a filas en orden inverso (`10 -> 20` vs `20 -> 10`), PostgreSQL detectó el deadlock (`ERROR: deadlock detected`), revirtió la Sesión A y permitió confirmar la Sesión B. **Mitigación:** orden determinista de acceso a registros, transacciones breves y reintentos controlados.
* **MongoDB (`$inc` atómico):** 2 clientes concurrentes ejecutando 50 decrementos cada uno redujeron `stock` de `100` a **`0`** exactamente en `42 ms` sin pérdida de actualizaciones.

## 7. Monitoreo, alertas y tablero (Punto 47)
* Se recolectaron métricas reales de ambos motores (`Cache Hit Ratio` PG: **95.76%**, `VACUUM ANALYZE` limpio con 0 filas muertas, `validate("ventas")`: **`valid: true`**).
* Se diseñó un tablero visual con **8 indicadores y unidades** ([`evidencias/lab46/02_tablero_monitoreo.png`](../evidencias/lab46/02_tablero_monitoreo.png)), **4 alertas operativas** (latencia p95, saturación de conexiones, espacio en disco/fallo de backup y bloqueos/deadlocks) y se documentó un reporte completo de incidente por consulta lenta (`INC-U4-001`).

## 8. Automatización de respaldos y restauración verificada (Punto 48)
* Se implementaron scripts con registro de fecha, duración, código de salida, tamaño, ubicación y alerta de disco/fallo:
  * **PostgreSQL (`pg_dump -Fc`):** `640 KB` en `0.28 s`, `Exit = 0`.
  * **MongoDB (`mongodump --gzip`):** `972 KB` en `1.45 s`, `Exit = 0`.
* Se comprobó la restauración en `bdventas_restore_test`: **50,000 filas** intactas en PostgreSQL y **50,003 documentos + 2 índices** restaurados con 0 errores en MongoDB.

## 9. Conclusiones generales (Punto 49)
1. **Medir antes de cambiar:** Sin planes de ejecución reales (`EXPLAIN (ANALYZE, BUFFERS)` y `explain("executionStats")`) es imposible justificar cambios ni distinguir entre una consulta mal escrita y la falta de un índice.
2. **Equilibrio lectura/escritura:** La indexación selectiva ofrece ganancias de hasta **29×**, pero crear índices sin criterio duplica el costo de inserción y consumo de disco.
3. **Concurrencia por diseño:** Las pruebas demostraron que la prevención de deadlocks depende de la disciplina de acceso ordenado y transacciones cortas en SQL, y de operaciones atómicas (`$inc`) en NoSQL.
4. **Resiliencia operativa:** Un sistema de bases de datos solo es confiable cuando cuenta con monitoreo continuo, alertas sin ruido y **respaldos automatizados cuya restauración ha sido probada**.
