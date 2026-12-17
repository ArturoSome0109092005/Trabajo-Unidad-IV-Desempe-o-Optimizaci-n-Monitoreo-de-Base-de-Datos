# Unidad IV: Desempeño, Optimización y Monitoreo de Bases de Datos

Repositorio completo de evidencias, scripts ejecutables, capturas de resultados reales y reportes técnicos para **PostgreSQL** y **MongoDB**.

## Integrantes del equipo
* **Integrante 1:** Carlos Alberto Amarillas Oropeza
* **Integrante 2:** Arturo Torres Aurias

**Materia:** Gestión de Seguridad y Fundamentos de Bases de Datos  
**Fecha de entrega:** 17 de diciembre de 2026

---

## Entorno y versiones utilizadas
* **Sistema Operativo:** Windows 11 + WSL2 Ubuntu 24.04 LTS (`x86_64`)
* **PostgreSQL:** `PostgreSQL 16.15 (Ubuntu 16.15-0ubuntu0.24.04.1) on x86_64-pc-linux-gnu, compiled by gcc 13.3.0, 64-bit` (`pg_dump` 16.15)
* **MongoDB:** `MongoDB Community Server 7.0.48` · `mongosh 2.14.2` · `mongodb-database-tools 100.20.1` (`mongodump` / `mongorestore`)
* **Base de datos de práctica:** `bdventas` — **50,000 registros** en `ventas` (PostgreSQL y MongoDB)

---

## Índice de evidencias y respuestas

| Sección | Contenido principal | Enlace |
| :--- | :--- | :--- |
| **Preparación y Lab 4.1** | Creación de `bdventas` (50,000 registros), línea base `EXPLAIN`/`executionStats`, sesiones, almacenamiento y 2 hipótesis de cuello de botella | [Laboratorio 4.1 - Diagnóstico inicial](evidencias/lab41/README.md) |
| **Laboratorio 4.2** | Reescritura de consultas (rango de fechas + proyección), `ANALYZE`, `stats()`, paginación por clave y comparativa antes/después | [Laboratorio 4.2 - Optimización comparativa](evidencias/lab42/README.md) |
| **Laboratorio 4.3** | Índices simple y compuesto, mejora de 4× a 29× en lectura, benchmark de costo de escritura (5,000 INSERTs) y conjunto mínimo recomendado | [Laboratorio 4.3 - Diseño y evaluación de índices](evidencias/lab43/README.md) |
| **Laboratorio 4.4** | Índice compuesto + `sort` sin memoria, pipeline Top 10 clientes y comparativa Referenciado vs. Desnormalizado | [Laboratorio 4.4 - Diseño documental y agregaciones](evidencias/lab44/README.md) |
| **Laboratorio 4.5** | Bloqueo de fila en vivo (`pg_stat_activity`), deadlock controlado en PostgreSQL y actualización atómica `$inc` en MongoDB | [Laboratorio 4.5 - Concurrencia controlada](evidencias/lab45/README.md) |
| **Laboratorio 4.6** | Métricas de ambos motores, tablero visual (8 indicadores), 4 alertas operativas, `VACUUM`/`validate` y reporte de incidente | [Laboratorio 4.6 - Tablero y diagnóstico](evidencias/lab46/README.md) |
| **Laboratorio 4.7** | Scripts automatizados de respaldo (`pg_dump`/`mongodump`), logs, alertas de espacio/fallo y restauración verificada en `bdventas_restore_test` | [Laboratorio 4.7 - Automatización segura](evidencias/lab47/README.md) |
| **Formato de Prácticas** | Tabla de registro oficial completa para todas las pruebas (4.1 a 4.7) | [reportes/formato_practicas.md](reportes/formato_practicas.md) |
| **Proyecto Integrador** | Informe ejecutivo DBA de una tienda (puntos 41 a 49) | [reportes/proyecto_integrador.md](reportes/proyecto_integrador.md) |

---

## Scripts reproducibles
* [`scripts/01_setup_postgres.sql`](scripts/01_setup_postgres.sql) — Creación de tabla `ventas` con restricciones `CHECK` e inserción de 50,000 registros en PostgreSQL.
* [`scripts/02_setup_mongo.js`](scripts/02_setup_mongo.js) — Creación de colección `ventas` con 50,000 documentos equivalentes en MongoDB.
* [`scripts/backup_postgres.sh`](scripts/backup_postgres.sh) — Respaldo automatizado con `pg_dump -Fc`, bitácora y alerta de espacio/fallo.
* [`scripts/backup_mongo.sh`](scripts/backup_mongo.sh) — Respaldo automatizado con `mongodump --gzip`, bitácora y alerta de espacio/fallo.
* [`scripts/restore_test.sh`](scripts/restore_test.sh) — Prueba automatizada de restauración en `bdventas_restore_test` para ambos motores.

---

## Resumen de resultados clave (Proyecto Integrador)

| Prueba / Área | PostgreSQL 16.15 | MongoDB 7.0.48 |
| :--- | :--- | :--- |
| **Reescritura sin función en fecha (Lab 4.2)** | `13.692 ms` → **`2.206 ms`** (-83.9%) | `24 ms` → **`15 ms`** (-37.5%) |
| **Índice simple `idcliente` (Lab 4.3)** | `1.783 ms` → **`0.061 ms`** (29.2×) | `13 ms` → **`3 ms`** (4.3×) |
| **Índice compuesto `estado + fecha` (Lab 4.3)** | `2.285 ms` → **`0.424 ms`** (5.4×) | `16 ms` → **`1 ms`** (16.0×) |
| **Costo de escritura con 4 índices (5,000 INSERTs)** | `13.98 ms` → `32.33 ms` (**+131%**) | `31 ms` → `53 ms` (**+71%**) |
| **Concurrencia (Lab 4.5)** | Bloqueo capturado + Deadlock detectado y resuelto | 100 `$inc` concurrentes → `stock = 0` exacto |
| **Respaldo + Restauración (Lab 4.7)** | `640 KB` (0.28 s) → **50,000 filas restauradas** | `972 KB` (1.45 s) → **50,003 docs + 2 índices** |

Para el análisis completo y conclusiones del proyecto integrador, consultar [`reportes/proyecto_integrador.md`](reportes/proyecto_integrador.md).
