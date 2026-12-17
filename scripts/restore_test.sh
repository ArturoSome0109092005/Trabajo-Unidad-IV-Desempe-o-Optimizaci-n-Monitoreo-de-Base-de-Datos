#!/usr/bin/env bash
# ============================================================================
# Unidad IV - Laboratorio 4.7: Prueba de Restauración en BD de Prueba
# Restaura el respaldo más reciente de PostgreSQL y MongoDB en instancias de prueba
# ============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
MONGO_PORT="${1:-27018}"

LATEST_PG=$(ls -1t "$REPO_DIR/backups_postgres"/bdventas_*.dump | head -n 1)
LATEST_MONGO=$(ls -1t "$REPO_DIR/backups_mongo"/bdventas_*.archive.gz | head -n 1)

echo "==================================================================="
echo "1. RESTAURACION DE PRUEBA - POSTGRESQL (bdventas_restore_test)"
echo "==================================================================="
echo "Archivo origen: $LATEST_PG"
su - postgres -c "psql -c 'DROP DATABASE IF EXISTS bdventas_restore_test;'"
su - postgres -c "psql -c 'CREATE DATABASE bdventas_restore_test;'"
su - postgres -c "pg_restore -d bdventas_restore_test '$LATEST_PG'"
su - postgres -c "psql -d bdventas_restore_test -c 'SELECT COUNT(*) AS filas_restauradas FROM ventas;'"
su - postgres -c "psql -d bdventas_restore_test -c 'SELECT ciudad, COUNT(*) FROM ventas GROUP BY ciudad ORDER BY ciudad;'"

echo ""
echo "==================================================================="
echo "2. RESTAURACION DE PRUEBA - MONGODB (bdventas_restore_test)"
echo "==================================================================="
echo "Archivo origen: $LATEST_MONGO"
mongosh --port "$MONGO_PORT" --quiet bdventas_restore_test --eval "db.dropDatabase();"
mongorestore --port "$MONGO_PORT" --archive="$LATEST_MONGO" --gzip --nsFrom="bdventas.*" --nsTo="bdventas_restore_test.*"
mongosh --port "$MONGO_PORT" --quiet bdventas_restore_test --eval '
  print("Documentos restaurados en ventas:", db.ventas.countDocuments());
  printjson(db.ventas.aggregate([{ $group: { _id: "$ciudad", total: { $sum: 1 } } }, { $sort: { _id: 1 } }]).toArray());
'
echo ""
echo "=== PRUEBA DE RESTAURACION EXITOSA EN AMBOS MOTORES ==="
