# Laboratorio 4.4 · Diseño Documental y Agregaciones en MongoDB

## 1. Índice compuesto y consulta filtrada + ordenada
Se aprovechó el índice compuesto `idx_ventas_estado_fecha` con clave `{ estado: 1, fecha_venta: -1 }` para ejecutar la consulta de las 20 ventas pagadas más recientes:

```javascript
db.ventas.find({ estado: "Pagada" })
  .sort({ fecha_venta: -1 })
  .limit(20)
  .explain("executionStats");
```

### Resultado del plan de ejecución
* **Etapas:** `LIMIT` -> `FETCH` -> `IXSCAN (idx_ventas_estado_fecha)`
* **Ordenamiento en memoria (`SORT`):** **No (`inMemorySort: false`)** — el índice ya entrega los documentos ordenados por `fecha_venta` descendente para `estado = "Pagada"`.
* **Tiempo de ejecución:** **0 ms**
* **Claves examinadas / Documentos examinados / Devueltos:** `20` / `20` / `20` (eficiencia 1:1 óptima).

---

## 2. Pipeline de agregación: Top 10 clientes por ventas pagadas
Se diseñó un pipeline aplicando el filtro `$match` como primera etapa (reduciendo a la mitad los documentos antes de agrupar):

```javascript
db.ventas.aggregate([
  { $match: { estado: "Pagada" } },
  {
    $group: {
      _id: "$idcliente",
      totalVentas: { $sum: "$importe" },
      operaciones: { $sum: 1 },
      ticketPromedio: { $avg: "$importe" }
    }
  },
  { $sort: { totalVentas: -1 } },
  { $limit: 10 },
  {
    $project: {
      _id: 0,
      idcliente: "$_id",
      totalVentas: { $round: ["$totalVentas", 2] },
      operaciones: 1,
      ticketPromedio: { $round: ["$ticketPromedio", 2] }
    }
  }
]);
```

* **Tiempo total sobre 50,000 documentos:** **44 ms**.
* **Top 3 resultados reales:**
  1. Cliente `839` — `$217,403.83` (22 operaciones, ticket promedio `$9,881.99`)
  2. Cliente `296` — `$206,200.86` (22 operaciones, ticket promedio `$9,372.77`)
  3. Cliente `1284` — `$202,307.95` (22 operaciones, ticket promedio `$9,195.82`)

---

## 3. Diseño documental: Referenciado vs. Desnormalizado

### Versión A — Modelo Referenciado (`clientes_ref` + `ventas_ref`)
```json
// Colección clientes_ref
{ "_id": 101, "nombre": "Maria Lopez", "correo": "maria.lopez@tienda.mx", "ciudad": "Culiacan", "segmento": "VIP" }

// Colección ventas_ref
{ "_id": "V-1001", "idcliente": 101, "fecha_venta": "2026-01-10T10:00:00Z", "estado": "Pagada", "importe": 1850.50,
  "items": [{ "sku": "LAP-01", "cantidad": 1, "precio": 1500 }, { "sku": "MOU-02", "cantidad": 1, "precio": 350.50 }] }
```

### Versión B — Modelo Desnormalizado (`ventas_desnorm`)
```json
{ "_id": "V-1001", "fecha_venta": "2026-01-10T10:00:00Z", "estado": "Pagada", "importe": 1850.50,
  "cliente": { "idcliente": 101, "nombre": "Maria Lopez", "ciudad": "Culiacan", "segmento": "VIP" },
  "items": [{ "sku": "LAP-01", "cantidad": 1, "precio": 1500 }, { "sku": "MOU-02", "cantidad": 1, "precio": 350.50 }] }
```

### Comparativa de operaciones y riesgos

| Criterio | Modelo Referenciado | Modelo Desnormalizado (Incrustado) |
| :--- | :--- | :--- |
| **Operaciones de lectura** | Requiere `$lookup` (join) o 2 consultas separadas | **1 sola lectura directa** (`findOne`) |
| **Consistencia al actualizar cliente** | Alta: se actualiza 1 solo documento en `clientes_ref` | Riesgo de datos obsoletos si el cliente cambia nombre/correo (requiere actualización masiva o aceptar snapshot histórico) |
| **Tamaño del documento** | Menor y sin duplicación de perfil | Mayor por duplicación controlada (respetando límite 16 MB) |
| **Mejor caso de uso** | Datos maestros que cambian con frecuencia | Facturas/tickets históricos que se leen juntos y no deben cambiar |

### Decisión de diseño recomendada para la tienda
**Enfoque híbrido (patrón *Extended Reference*):**
* Mantener la colección maestra `clientes` con todos los datos completos (correo, dirección, teléfono, RFC).
* Incrustar en cada documento de `ventas` los **ítems comprados** (relación 1-a-pocos acotada) y un **subdocumento resumen del cliente** (`idcliente`, `nombre`, `ciudad`). Así las pantallas de recibos y reportes leen todo en una sola operación sin `$lookup`, conservando el snapshot histórico de la venta sin duplicar datos volátiles.

---

## 4. Evidencia completa
* Salida completa: [`mongo_agregaciones.txt`](mongo_agregaciones.txt)

![Agregaciones y diseño documental en MongoDB](01_mongo_lab44_agregaciones_y_diseno.png)
