# Laboratorio 4.3 · Diseño y Evaluación de Índices

## 1. Objetivo
Comparar el rendimiento de consultas por cliente (`idcliente`) y por estado + rango de fechas (`estado`, `fecha_venta`) **sin índices** vs. **con índice simple y compuesto** en PostgreSQL y MongoDB, medir el **costo real en escritura (INSERT de 5,000 registros)** al agregar múltiples índices y definir un **conjunto mínimo recomendado**.

* Evidencias en texto: [`pg_indices.txt`](pg_indices.txt) | [`mongo_indices.txt`](mongo_indices.txt)

---

## 2. Índices creados

```sql
-- PostgreSQL
CREATE INDEX idx_ventas_cliente ON ventas(idcliente);
CREATE INDEX idx_ventas_estado_fecha ON ventas(estado, fecha_venta);
ANALYZE ventas;
```

```javascript
// MongoDB
db.ventas.createIndex({ idcliente: 1 }, { name: "idx_ventas_cliente" });
db.ventas.createIndex({ estado: 1, fecha_venta: -1 }, { name: "idx_ventas_estado_fecha" });
```

---

## 3. Comparativa de Lectura (Antes vs. Después)

| Motor | Consulta | Sin índice (Plan / Tiempo / Examinados) | Con índice (Plan / Tiempo / Examinados) | Mejora |
| :--- | :--- | :--- | :--- | :---: |
| **PostgreSQL** | `WHERE idcliente = 101` | `Seq Scan` · **1.783 ms** · 50,000 filas (463 buffers) | `Bitmap Index Scan (idx_ventas_cliente)` · **0.061 ms** · 26 filas (27 buffers) | **29.2× más rápida (-96.6%)** |
| **PostgreSQL** | `estado='Pagada'` + rango mes Ene 2026 | `Seq Scan` · **2.285 ms** · 50,000 filas (463 buffers) | `Bitmap Index Scan (idx_ventas_estado_fecha)` · **0.424 ms** · 1,068 filas | **5.4× más rápida (-81.4%)** |
| **MongoDB** | `{ idcliente: 101 }` | `COLLSCAN` · **13 ms** · 50,000 docs | `IXSCAN (idx_ventas_cliente)` · **3 ms** · 23 keys / 23 docs | **4.3× más rápida (-76.9%)** |
| **MongoDB** | `{ estado: "Pagada", fecha_venta: rango }` | `COLLSCAN` · **16 ms** · 50,000 docs | `IXSCAN (idx_ventas_estado_fecha)` · **1 ms** · 1,127 keys / 1,127 docs | **16.0× más rápida (-93.8%)** |

---

## 4. Evaluación del Costo de Escritura (5,000 inserciones) y Almacenamiento

Se midió la inserción de 5,000 registros sin índices secundarios frente a tener **4 índices secundarios** (`idcliente`, `(estado, fecha_venta)`, `ciudad` e `importe`):

| Motor | INSERT 5,000 sin índices secundarios | INSERT 5,000 con 4 índices secundarios | Sobrecosto de escritura | Espacio ocupado por índices |
| :--- | :---: | :---: | :---: | :--- |
| **PostgreSQL** | **13.98 ms** | **32.33 ms** | **+131.3% (2.31× más lento)** | 4,264 kB totales (`idx_test_importe`: 1,624 kB, `idx_ventas_cliente`: 456 kB, `idx_ventas_estado_fecha`: 456 kB, `idx_test_ciudad`: 400 kB, `ventas_pkey`: 1,328 kB) |
| **MongoDB** | **31 ms** | **53 ms** | **+71.0% (1.71× más lento)** | 2,028 KB totales (`idx_test_importe`: 876 KB, `idx_ventas_estado_fecha`: 576 KB, `idx_ventas_cliente`: 292 KB, `idx_test_ciudad`: 280 KB, `_id_`: 4 KB) |

---

## 5. Propuesta de Conjunto Mínimo de Índices y Justificación

### Índices que SÍ se mantienen:
1. **Clave primaria (`ventas_pkey` / `_id_`)**: obligatoria para unicidad, integridad y paginación por clave.
2. **`idx_ventas_cliente` (`idcliente`)**: alta selectividad (2,000 valores distintos sobre 50,000 registros -> ~25 resultados por consulta), acelera hasta 29× el historial por cliente.
3. **`idx_ventas_estado_fecha` (`estado, fecha_venta` / `{estado: 1, fecha_venta: -1}`)**: cubre consultas frecuentes de reportes por estado y rango temporal, y en MongoDB además elimina el ordenamiento en memoria (`SORT`).

### Índices que NO se crearían (y fueron eliminados tras la prueba):
* **`idx_test_ciudad` (`ciudad`)**: **baja selectividad** (solo 5 ciudades, cada una ~20% de la tabla). En PostgreSQL o MongoDB un escaneo de 20% de la tabla suele ser tan costoso como un `Seq Scan` / `COLLSCAN` y solo añade sobrecosto de escritura (+400 kB / +280 kB).
* **`idx_test_importe` (`importe`)**: es el índice más pesado (1,624 kB en PG / 876 KB en Mongo) por su alta cardinalidad en decimales y casi no se filtra de forma aislada; no justifica penalizar cada `INSERT`/`UPDATE`.
* **Índices redundantes sobre `estado` solo**: innecesarios porque `estado` ya es el prefijo izquierdo de `idx_ventas_estado_fecha`.

---

## 6. Capturas de evidencia

![Índices y costo de escritura PostgreSQL](01_pg_lab43_indices_y_costo.png)

![Índices y costo de escritura MongoDB](02_mongo_lab43_indices_y_costo.png)
