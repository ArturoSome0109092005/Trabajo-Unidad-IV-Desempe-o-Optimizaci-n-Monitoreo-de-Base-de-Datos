# Laboratorio 4.2 · Optimización Comparativa de Consultas

## 1. Objetivo
Evaluar sobre 50,000 registros el impacto de **reescribir consultas** evitando funciones aplicadas sobre columnas filtradas (`TO_CHAR` / `$dateToString`), aplicando rangos de fechas sargables, limitando la proyección de columnas/campos, actualizando estadísticas del optimizador (`ANALYZE`) y empleando paginación por clave (*keyset pagination*).

* Evidencias en texto: [`pg_optimizacion.txt`](pg_optimizacion.txt) | [`mongo_optimizacion.txt`](mongo_optimizacion.txt)

---

## 2. Comandos comparados (Antes vs. Después)

### PostgreSQL 16.15
```sql
-- ANTES: función sobre columna + SELECT *
EXPLAIN (ANALYZE, BUFFERS)
SELECT * FROM ventas
WHERE TO_CHAR(fecha_venta, 'YYYY-MM-DD') = '2026-01-10';

-- DESPUES: filtro por rango + proyección mínima
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, idcliente, importe
FROM ventas
WHERE fecha_venta >= DATE '2026-01-10'
  AND fecha_venta <  DATE '2026-01-11';

-- Actualización de estadísticas
ANALYZE ventas;
SELECT relname, n_live_tup, n_dead_tup, last_analyze, last_autoanalyze
FROM pg_stat_user_tables WHERE relname = 'ventas';

-- Paginación por clave (keyset)
EXPLAIN (ANALYZE, BUFFERS)
SELECT id, fecha_venta, importe FROM ventas WHERE id > 1000 ORDER BY id LIMIT 100;
```

### MongoDB 7.0.48
```javascript
// ANTES: expresión $dateToString por documento y sin proyección
db.ventas.find({
  $expr: { $eq: [{ $dateToString: { format: "%Y-%m-%d", date: "$fecha_venta" } }, "2026-01-10"] }
}).explain("executionStats");

// DESPUES: rango de fechas ISODate y proyección limitada
db.ventas.find(
  { fecha_venta: { $gte: ISODate("2026-01-10T00:00:00Z"), $lt: ISODate("2026-01-11T00:00:00Z") } },
  { idcliente: 1, importe: 1, _id: 0 }
).explain("executionStats");

// Estadísticas y paginación por clave (_id)
db.ventas.stats();
db.ventas.find({ _id: { $gt: cursorId } }, { fecha_venta: 1, importe: 1 }).sort({ _id: 1 }).limit(100).explain("executionStats");
```

---

## 3. Resultados Antes vs. Después

| Motor | Consulta | Plan | Tiempo (ms) | Examinados | Devueltos | Ancho / Proyección | Mejora |
| :--- | :--- | :--- | :---: | :---: | :---: | :---: | :---: |
| **PostgreSQL** | Antes (`TO_CHAR` + `SELECT *`) | `Seq Scan` | **13.692 ms** | 50,000 | 72 | `width=36` (6 cols) | Línea base |
| **PostgreSQL** | Después (Rango + 3 cols) | `Seq Scan` | **2.206 ms** | 50,000 | 72 | `width=15` (3 cols) | **-83.9% (6.2× más rápida)** |
| **PostgreSQL** | Tras `ANALYZE ventas` | `Seq Scan` | **2.219 ms** | 50,000 | 72 | Estimación ajustada (`rows=52`) | Plan más preciso |
| **PostgreSQL** | Paginación por clave (`id > 1000`) | `Index Scan (ventas_pkey)` | **0.393 ms** | 100 | 100 | `width=15` | Evita `OFFSET` costoso |
| **MongoDB** | Antes (`$dateToString` sin proy.) | `COLLSCAN` | **24 ms** | 50,000 | 85 | Doc completo (116 B) | Línea base |
| **MongoDB** | Después (Rango + proyección) | `PROJECTION_SIMPLE` + `COLLSCAN` | **15 ms** | 50,000 | 85 | Solo `idcliente`, `importe` | **-37.5% más rápida** |
| **MongoDB** | Paginación por clave (`_id > cursor`) | `LIMIT` + `IXSCAN (_id_)` | **0 ms** | 100 | 100 | Solo `fecha_venta`, `importe` | Escalable O(limit) |

---

## 4. Explicación técnica
1. **Eliminación de funciones sobre columnas:** Evaluar `TO_CHAR()` o `$dateToString` obliga al motor a transformar el valor en CPU para cada una de las 50,000 filas/documentos, además de impedir el uso de futuros índices B-Tree sobre `fecha_venta`. Al reescribir a un rango (`>=` y `<`), la comparación es nativa y **sargable** (*Search ARGument ABLE*).
2. **Proyección limitada:** En PostgreSQL el tamaño de fila proyectada bajó de `width=36` a `width=15` bytes (-58% de tráfico de memoria/red); en MongoDB se activó `PROJECTION_SIMPLE` evitando serializar campos innecesarios.
3. **Estadísticas (`ANALYZE`):** Actualizar `pg_stat_user_tables` (`n_live_tup = 50000`) corrigió la estimación de cardinalidad de 250 filas (con `TO_CHAR`) a 52–70 filas (mucho más cercana a las 72 reales).
4. **Paginación por clave:** Tanto `WHERE id > 1000 ORDER BY id LIMIT 100` (0.393 ms) como `_id: { $gt: cursor }` (0 ms) aprovechan el índice primario sin recorrer páginas previas.

---

## 5. Capturas de evidencia

![Optimización comparativa PostgreSQL](01_pg_lab42_optimizacion.png)

![Optimización comparativa MongoDB](02_mongo_lab42_optimizacion.png)
