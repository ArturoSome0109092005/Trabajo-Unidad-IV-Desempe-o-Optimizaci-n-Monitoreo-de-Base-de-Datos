# Laboratorio 4.7 · Automatización Segura (Respaldos y Restauración)

## 1. Scripts de respaldo automatizado
Se desarrollaron scripts reutilizables, sin contraseñas en texto plano, con medición de duración, código de salida, tamaño, ubicación y alerta automática ante fallo o espacio en disco crítico (`>= 85%`):

* **PostgreSQL:** [`scripts/backup_postgres.sh`](../../scripts/backup_postgres.sh) — utiliza `pg_dump -Fc` (formato personalizado comprimido).
* **MongoDB:** [`scripts/backup_mongo.sh`](../../scripts/backup_mongo.sh) — utiliza `mongodump --archive --gzip`.
* **Prueba de restauración:** [`scripts/restore_test.sh`](../../scripts/restore_test.sh) — restaura el respaldo más reciente de ambos motores en bases aisladas `bdventas_restore_test` y valida el conteo exacto de registros e índices.

---

## 2. Programación sugerida (cron)
En un servidor Linux de producción o laboratorio con servicio `cron` habilitado, los respaldos se programan en ventana de baja carga (02:00 y 02:15 diario):

```cron
# Respaldo diario PostgreSQL a las 02:00
0 2 * * * /ruta/unidad4-dba-postgres-mongo/scripts/backup_postgres.sh bdventas >> /var/log/dba_backup_pg.log 2>&1

# Respaldo diario MongoDB a las 02:15
15 2 * * * /ruta/unidad4-dba-postgres-mongo/scripts/backup_mongo.sh bdventas 27018 >> /var/log/dba_backup_mongo.log 2>&1
```

*(En el entorno de laboratorio se ejecutaron manualmente los scripts y se verificó su registro automático en bitácora).*

---

## 3. Registro de ejecuciones de respaldo

| Motor | Fecha y Hora | Duración | Exit Code | Tamaño | Uso de Disco | Ubicación del Respaldo |
| :--- | :---: | :---: | :---: | :---: | :---: | :--- |
| **PostgreSQL 16.15** | `20261216_214419` | **0.28 s** | `0` (OK) | **640 KB** | 79% (< 85%) | `backups_postgres/bdventas_20261216_214419.dump` |
| **MongoDB 7.0.48** | `20261216_214419` | **1.45 s** | `0` (OK) | **972 KB** | 79% (< 85%) | `backups_mongo/bdventas_20261216_214419.archive.gz` |

* Logs originales: [`backup_postgres.log`](backup_postgres.log) | [`backup_mongo.log`](backup_mongo.log)

![Ejecución de respaldos automatizados](01_respaldos_pg_mongo.png)

---

## 4. Prueba de restauración en base de prueba (`bdventas_restore_test`)

Un respaldo no verificado no garantiza recuperación. Se ejecutó `scripts/restore_test.sh` sobre una base limpia `bdventas_restore_test` en ambos motores:

* **PostgreSQL (`pg_restore`):**
  * Se restauró `bdventas_20261216_214419.dump` sin errores.
  * Verificación: **`50,000` filas restauradas** (distribución exacta: Culiacan `9,953`, Guamuchil `10,076`, Guasave `9,968`, Los Mochis `10,000`, Mazatlan `10,003`).
* **MongoDB (`mongorestore --gzip --nsFrom="bdventas.*" --nsTo="bdventas_restore_test.*"`):**
  * Se restauraron **`50,003` documentos** (`50,000` en `ventas` + colecciones de diseño del Lab 4.4) con **`0` fallos**.
  * Se recrearon automáticamente los 2 índices secundarios (`idx_ventas_cliente` e `idx_ventas_estado_fecha`).

* Log completo de restauración: [`restore_test.log`](restore_test.log)

![Prueba de restauración en bases de prueba](02_restauracion_prueba.png)

---

## 5. Alerta ante fallo de respaldo o espacio libre bajo
Ambos scripts integran dos verificaciones automáticas:
1. **Alerta de espacio en disco (`SEVERIDAD=HIGH`):** consulta `df -P "$BACKUP_DIR"` antes de respaldar; si el uso es `>= 85%` registra `ALERTA_ESPACIO` en la bitácora (en producción se enlaza con webhook/correo institucional).
2. **Alerta de fallo de respaldo (`SEVERIDAD=CRITICAL`):** valida que `$EXIT_CODE -eq 0` y que el archivo generado exista y no esté vacío (`-s "$ARCHIVO"`). En caso contrario registra `ALERTA_FALLO` con acción sugerida y termina con `exit 1` para que el orquestador/monitor dispare la notificación.
