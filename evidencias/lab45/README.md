# Laboratorio 4.5 · Concurrencia Controlada

## 1. Objetivo
Demostrar y documentar en entorno controlado:
1. Bloqueo de fila entre dos sesiones concurrentes en PostgreSQL y observación en vivo mediante `pg_stat_activity`.
2. Resolución al confirmar (`COMMIT`) la primera transacción.
3. Generación controlada de un **deadlock** en PostgreSQL accediendo a dos filas en orden inverso y verificación de la detección automática del motor.
4. Actualización atómica `$inc` en MongoDB bajo concurrencia de dos clientes simultáneos.

* Salidas completas: [`pg_concurrencia.txt`](pg_concurrencia.txt) | [`mongo_concurrencia.txt`](mongo_concurrencia.txt)

---

## 2. PostgreSQL — Bloqueo de fila entre 2 sesiones

* **Estado inicial de `ventas.id = 1`:** `importe = 14052.24`.
* **Sesión 1 (PID 567):** inicia transacción (`BEGIN`), ejecuta `UPDATE ventas SET importe = importe + 100 WHERE id = 1;` y retiene el bloqueo 3 segundos antes de confirmar.
* **Sesión 2 (PID 576):** 0.5 s después intenta `UPDATE ventas SET importe = importe + 50 WHERE id = 1;` y queda bloqueada esperando la liberación de la transacción 1.
* **Evidencia en `pg_stat_activity`:**
  * `pid = 576 | state = active | wait_event_type = Lock | wait_event = transactionid | query = UPDATE ventas SET importe = importe + 50 WHERE id = 1;`
* **Resultado tras `COMMIT` de Sesión 1:** Sesión 2 se desbloquea automáticamente, aplica su incremento de `+50` sobre la versión confirmada y hace `COMMIT`. El importe final queda exactamente en **`14202.24`** (`14052.24 + 100 + 50`), sin pérdida de actualizaciones.

---

## 3. PostgreSQL — Deadlock controlado (orden inverso)

* **Sesión A (PID 612):** bloquea `id = 10` y 1.5 s después intenta actualizar `id = 20`.
* **Sesión B (PID 613):** bloquea `id = 20` y 1.5 s después intenta actualizar `id = 10`.
* **Resultado real detectado por PostgreSQL:**
  ```text
  ERROR:  deadlock detected
  DETAIL:  Process 612 waits for ShareLock on transaction 932; blocked by process 613.
  Process 613 waits for ShareLock on transaction 933; blocked by process 612.
  CONTEXT:  while updating tuple (0,20) in relation "ventas"
  ROLLBACK
  ```
* **Resolución del motor:** PostgreSQL detecta el ciclo de espera (~1 segundo por `deadlock_timeout`), aborta automáticamente la Sesión A (`ROLLBACK`) para romper el ciclo y permite que la Sesión B complete exitosamente con `COMMIT`.
* **Estrategia de prevención:** Acceder siempre a los recursos/filas en un **orden determinista** (por ejemplo, `ORDER BY id ASC`), mantener transacciones cortas y aplicar reintentos limitados en la aplicación ante el código SQLSTATE `40P01`.

---

## 4. MongoDB — Actualización atómica `$inc` con 2 clientes concurrentes

* **Documento inicial (`bdventas.inventario`):** `{ _id: "PROD-001", producto: "Laptop Pro 15", stock: 100 }`.
* **Prueba:** Se lanzaron 2 clientes `mongosh` en paralelo; cada cliente ejecutó 50 operaciones `db.inventario.updateOne({ _id: "PROD-001" }, { $inc: { stock: -1 } })` (100 decrementos concurrentes en total).
* **Resultado:**
  * Cliente 1 completó 50 ops en **42 ms**.
  * Cliente 2 completó 50 ops en **42 ms**.
  * **Stock final exacto:** **`0`** (cero actualizaciones perdidas gracias a la atomicidad a nivel de documento de MongoDB con el operador `$inc`, evitando el patrón inseguro de leer-modificar-escribir en la aplicación).

---

## 5. Capturas de evidencia

![Bloqueo de fila y deadlock en PostgreSQL](01_pg_lab45_bloqueo_y_deadlock.png)

![Actualización atómica $inc en MongoDB](02_mongo_lab45_inc_atomico.png)
