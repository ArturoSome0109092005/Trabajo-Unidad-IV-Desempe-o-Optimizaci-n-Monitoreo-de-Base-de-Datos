#!/usr/bin/env bash
# ============================================================================
# Unidad IV - Laboratorio 4.7: Script de Respaldo Automatizado PostgreSQL
# Incluye: medición de duración, exit code, tamaño, ubicación y alerta de disco
# ============================================================================
set -uo pipefail

DB_NAME="${1:-bdventas}"
BACKUP_DIR="${2:-$(cd "$(dirname "$0")/.." && pwd)/backups_postgres}"
LOG_FILE="${3:-$(cd "$(dirname "$0")/.." && pwd)/evidencias/lab47/backup_postgres.log}"
UMBRAL_DISCO=85
FECHA=$(date +"%Y%m%d_%H%M%S")
ARCHIVO="$BACKUP_DIR/${DB_NAME}_${FECHA}.dump"

mkdir -p "$BACKUP_DIR" "$(dirname "$LOG_FILE")"

# Verificar espacio libre en disco
USO_DISCO=$(df -P "$BACKUP_DIR" | awk 'NR==2 {gsub("%",""); print $5}')
if [ "$USO_DISCO" -ge "$UMBRAL_DISCO" ]; then
  echo "[$FECHA] ALERTA_ESPACIO | SEVERIDAD=HIGH | Uso de disco en ${USO_DISCO}% (umbral ${UMBRAL_DISCO}%) en $BACKUP_DIR" | tee -a "$LOG_FILE"
fi

INICIO=$(date +%s.%N)
su - postgres -c "pg_dump -Fc -d '$DB_NAME'" > "$ARCHIVO" 2>>"$LOG_FILE"
EXIT_CODE=$?
FIN=$(date +%s.%N)
DURACION=$(awk "BEGIN {printf \"%.2f\", $FIN - $INICIO}")

if [ "$EXIT_CODE" -eq 0 ] && [ -s "$ARCHIVO" ]; then
  TAMANO_KB=$(du -k "$ARCHIVO" | awk '{print $1}')
  echo "[$FECHA] OK | Motor=PostgreSQL | BD=$DB_NAME | Duracion=${DURACION}s | Exit=$EXIT_CODE | Tamano=${TAMANO_KB}KB | UsoDisco=${USO_DISCO}% | Archivo=$ARCHIVO" | tee -a "$LOG_FILE"
else
  echo "[$FECHA] ALERTA_FALLO | SEVERIDAD=CRITICAL | Motor=PostgreSQL | BD=$DB_NAME | Exit=$EXIT_CODE | Accion=Revisar servicio postgresql y permisos" | tee -a "$LOG_FILE"
  exit 1
fi
