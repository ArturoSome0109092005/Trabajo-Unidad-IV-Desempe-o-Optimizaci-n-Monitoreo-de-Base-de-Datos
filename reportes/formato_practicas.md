# Registro de Prácticas — Unidad IV (Formato Oficial)

**Equipo:** Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias  
**Fecha de ejecución:** 16 de diciembre de 2026  
**Entorno:** Ubuntu 24.04 (WSL2 sobre Windows 11) · PostgreSQL 16.15 · MongoDB Community Server 7.0.48 (`mongosh` 2.14.2)

---

## Prueba 1 · Laboratorio 4.1: Diagnóstico Inicial (Línea Base)

| Elemento | Registro del estudiante |
| :--- | :--- |
| **Motor y versión** | PostgreSQL 16.15 / MongoDB 7.0.48 |
| **Fecha / equipo** | 16/12/2026 — Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias |
| **Objetivo de la prueba** | Establecer línea base de latencia, plan de ejecución, sesiones y almacenamiento con 50,000 registros sin índices secundarios. |
| **Comando o consulta ejecutada** | PG: `EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM ventas WHERE idcliente = 101;` \| Mongo: `db.ventas.find({idcliente:101}).explain("executionStats")` |
| **Resultado antes** | PG: `Seq Scan`, 6.692 ms, 50,000 filas revisadas (26 devueltas), 421 buffers leídos, BD 12 MB. Mongo: `COLLSCAN`, 13 ms, 50,000 docs examinados (23 devueltos), BD 5.57 MB. |
| **Cambio aplicado** | Ninguno (medición de línea base y formulación de 2 hipótesis de cuello de botella). |
| **Resultado después** | Línea base documentada para ambos motores. |
| **Interpretación y conclusión** | La consulta por `idcliente` tiene altísima selectividad (~0.05%), pero sin índice obliga a escanear toda la tabla/colección. |
| **Evidencia (nombre de captura/archivo)** | `evidencias/lab41/01_pg_setup_50k.png`, `02_pg_lab41_diagnostico.png`, `03_mongo_lab41_diagnostico.png` |

---

## Prueba 2 · Laboratorio 4.2: Optimización Comparativa de Consultas

| Elemento | Registro del estudiante |
| :--- | :--- |
| **Motor y versión** | PostgreSQL 16.15 / MongoDB 7.0.48 |
| **Fecha / equipo** | 16/12/2026 — Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias |
| **Objetivo de la prueba** | Medir mejora al reescribir filtro de fecha con función a rango sargable, limitar proyección, actualizar estadísticas (`ANALYZE`) y paginar por clave. |
| **Comando o consulta ejecutada** | PG: `TO_CHAR(fecha_venta,...)` + `SELECT *` vs rango `DATE` + 3 columnas + `ANALYZE ventas;` + keyset `WHERE id > 1000`. Mongo: `$dateToString` vs rango `ISODate` + proyección `{idcliente:1, importe:1, _id:0}`. |
| **Resultado antes** | PG: 13.692 ms (`width=36`, 72 filas). Mongo: 24 ms (`COLLSCAN`, doc completo, 85 docs). |
| **Cambio aplicado** | Reescritura a rango de fechas nativo, proyección mínima de campos y `ANALYZE ventas;`. |
| **Resultado después** | PG: **2.206 ms** (-83.9%, `width=15`), keyset pagination **0.393 ms**. Mongo: **15 ms** (-37.5%, `PROJECTION_SIMPLE`), paginación `_id` **0 ms**. |
| **Interpretación y conclusión** | Eliminar funciones sobre columnas filtradas reduce drásticamente el trabajo de CPU y deja las consultas listas para aprovechar índices B-Tree. |
| **Evidencia (nombre de captura/archivo)** | `evidencias/lab42/01_pg_lab42_optimizacion.png`, `02_mongo_lab42_optimizacion.png` |

---

## Prueba 3 · Laboratorio 4.3: Diseño y Evaluación de Índices

| Elemento | Registro del estudiante |
| :--- | :--- |
| **Motor y versión** | PostgreSQL 16.15 / MongoDB 7.0.48 |
| **Fecha / equipo** | 16/12/2026 — Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias |
| **Objetivo de la prueba** | Evaluar ganancia en lectura con índice simple y compuesto, y cuantificar el costo en escritura al insertar 5,000 registros con múltiples índices. |
| **Comando o consulta ejecutada** | `CREATE INDEX idx_ventas_cliente`, `idx_ventas_estado_fecha` / `createIndex({idcliente:1})`, `createIndex({estado:1, fecha_venta:-1})` + benchmark `INSERT 5,000`. |
| **Resultado antes** | PG: cliente 1.783 ms (`Seq Scan`), estado+fecha 2.285 ms (`Seq Scan`), INSERT 5k: 13.98 ms. Mongo: cliente 13 ms, estado+fecha 16 ms (`COLLSCAN`), INSERT 5k: 31 ms. |
| **Cambio aplicado** | Creación de índice simple y compuesto (+ 2 índices extra temporales en `ciudad` e `importe` para medir costo de escritura). |
| **Resultado después** | PG: cliente **0.061 ms** (29×), estado+fecha **0.424 ms** (5.4×), INSERT 5k con 4 índices: **32.33 ms** (+131%). Mongo: cliente **3 ms**, estado+fecha **1 ms** (16×), INSERT 5k con 4 índices: **53 ms** (+71%). |
| **Interpretación y conclusión** | Los índices selectivos aceleran lecturas entre 4× y 29×, pero indexar columnas poco selectivas (`ciudad`) o poco filtradas (`importe`) duplica el costo de escritura y consume espacio innecesario. |
| **Evidencia (nombre de captura/archivo)** | `evidencias/lab43/01_pg_lab43_indices_y_costo.png`, `02_mongo_lab43_indices_y_costo.png` |

---

## Prueba 4 · Laboratorio 4.4: Diseño Documental y Agregaciones

| Elemento | Registro del estudiante |
| :--- | :--- |
| **Motor y versión** | MongoDB 7.0.48 |
| **Fecha / equipo** | 16/12/2026 — Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias |
| **Objetivo de la prueba** | Verificar consulta filtrada+ordenada sin sort en memoria, construir pipeline de agregación Top 10 clientes y comparar diseño referenciado vs. desnormalizado. |
| **Comando o consulta ejecutada** | `find({estado:"Pagada"}).sort({fecha_venta:-1}).limit(20)` + `aggregate([$match, $group, $sort, $limit, $project])` + `$lookup` vs `findOne`. |
| **Resultado antes** | Sin índice compuesto se requeriría `COLLSCAN` + ordenamiento en memoria (`SORT`). En modelo referenciado se requieren 2 colecciones + `$lookup`. |
| **Cambio aplicado** | Uso de `idx_ventas_estado_fecha` (`{estado:1, fecha_venta:-1}`), `$match` temprano en pipeline y diseño híbrido *Extended Reference*. |
| **Resultado después** | Consulta filtrada/ordenada: **0 ms**, `IXSCAN`, 20/20 keys/docs, `inMemorySort: false`. Pipeline Top 10: **44 ms**. Lectura desnormalizada en 1 operación. |
| **Interpretación y conclusión** | Alinear el orden del índice compuesto con el filtro y `sort` elimina el ordenamiento en memoria; el modelo híbrido equilibra velocidad de lectura e integridad de datos maestros. |
| **Evidencia (nombre de captura/archivo)** | `evidencias/lab44/01_mongo_lab44_agregaciones_y_diseno.png`, `evidencias/lab44/mongo_agregaciones.txt` |

---

## Prueba 5 · Laboratorio 4.5: Concurrencia Controlada

| Elemento | Registro del estudiante |
| :--- | :--- |
| **Motor y versión** | PostgreSQL 16.15 / MongoDB 7.0.48 |
| **Fecha / equipo** | 16/12/2026 — Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias |
| **Objetivo de la prueba** | Observar bloqueo de fila en vivo (`pg_stat_activity`), provocar y analizar un deadlock controlado en PostgreSQL, y verificar atomicidad `$inc` en MongoDB. |
| **Comando o consulta ejecutada** | PG: 2 sesiones sobre `id=1`, luego orden inverso `id=10/20` vs `id=20/10`. Mongo: 2 clientes concurrentes con 50 `$inc: {stock: -1}` cada uno. |
| **Resultado antes** | PG `id=1`: importe `14052.24`. Mongo `PROD-001`: `stock = 100`. |
| **Cambio aplicado** | Transacciones concurrentes en PostgreSQL y 100 decrementos atómicos simultáneos en MongoDB. |
| **Resultado después** | PG bloqueo: `pid 576` en `Lock/transactionid`, tras `COMMIT` importe final `14202.24` (+150). Deadlock: `ERROR: deadlock detected` (Sesión A `ROLLBACK`, Sesión B `COMMIT`). Mongo: `stock = 0` exacto en 42 ms. |
| **Interpretación y conclusión** | El orden consistente de acceso a filas previene deadlocks en SQL, y los operadores atómicos (`$inc`) evitan *lost updates* en NoSQL sin transacciones pesadas. |
| **Evidencia (nombre de captura/archivo)** | `evidencias/lab45/01_pg_lab45_bloqueo_y_deadlock.png`, `02_mongo_lab45_inc_atomico.png` |

---

## Prueba 6 · Laboratorio 4.6: Tablero de Monitoreo y Diagnóstico

| Elemento | Registro del estudiante |
| :--- | :--- |
| **Motor y versión** | PostgreSQL 16.15 / MongoDB 7.0.48 |
| **Fecha / equipo** | 16/12/2026 — Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias |
| **Objetivo de la prueba** | Recolectar métricas clave, diseñar tablero (≥6 indicadores), definir alertas operativas y diagnosticar una consulta lenta simulada. |
| **Comando o consulta ejecutada** | `pg_stat_database`, `pg_stat_activity`, `VACUUM (VERBOSE, ANALYZE) ventas`, `db.serverStatus()`, `db.runCommand({validate:"ventas"})`, `system.profile`. |
| **Resultado antes** | Sin observabilidad estructurada ni umbrales definidos. |
| **Cambio aplicado** | Recolección de 8 indicadores, tablero visual, 4 reglas de alertas y simulación controlada de consulta lenta. |
| **Resultado después** | Cache Hit Ratio PG: 95.76%, `validate`: `true` (0 errores). Incidente detectado en vivo (`PID 618` en PG; `COLLSCAN 50,000 docs` en `system.profile` MongoDB). |
| **Interpretación y conclusión** | Contar con línea base, alertas accionables y vistas de diagnóstico permite identificar causa raíz en segundos antes de afectar usuarios. |
| **Evidencia (nombre de captura/archivo)** | `evidencias/lab46/01_metricas_pg_mongo.png`, `02_tablero_monitoreo.png`, `03_incidente_consulta_lenta.png` |

---

## Prueba 7 · Laboratorio 4.7: Automatización Segura (Respaldos y Restauración)

| Elemento | Registro del estudiante |
| :--- | :--- |
| **Motor y versión** | PostgreSQL 16.15 / MongoDB 7.0.48 |
| **Fecha / equipo** | 16/12/2026 — Carlos Alberto Amarillas Oropeza & Arturo Torres Aurias |
| **Objetivo de la prueba** | Automatizar respaldos con bitácora y alertas de fallo/espacio, y validar recuperación real en base de prueba `bdventas_restore_test`. |
| **Comando o consulta ejecutada** | `scripts/backup_postgres.sh`, `scripts/backup_mongo.sh` y `scripts/restore_test.sh`. |
| **Resultado antes** | Respaldos manuales sin verificación de restauración ni alertas de disco. |
| **Cambio aplicado** | Scripts con `pg_dump -Fc`, `mongodump --gzip`, validación de disco (`>=85%`), exit code y `pg_restore` / `mongorestore` de prueba. |
| **Resultado después** | PG: 640 KB en 0.28 s (`Exit=0`), **50,000 filas restauradas**. Mongo: 972 KB en 1.45 s (`Exit=0`), **50,003 docs y 2 índices restaurados** con 0 errores. |
| **Interpretación y conclusión** | La automatización con verificación periódica de restauración y alertas garantiza continuidad operativa y recuperación confiable. |
| **Evidencia (nombre de captura/archivo)** | `evidencias/lab47/01_respaldos_pg_mongo.png`, `02_restauracion_prueba.png`, `restore_test.log` |
