// ============================================================================
// Unidad IV: Desempeño, Optimización y Monitoreo de Bases de Datos
// Script 02: Creación de colección ventas y carga de 50,000 documentos
// Motor: MongoDB Community Server 7.0.48 (mongosh)
// ============================================================================

print("=== Versión de MongoDB ===");
print(db.version());

// Seleccionar base de datos bdventas
const dbVentas = db.getSiblingDB("bdventas");

// Reiniciar colección ventas para entorno limpio
dbVentas.ventas.drop();

const estados = ["Pagada", "Pendiente"];
const ciudades = ["Culiacan", "Los Mochis", "Guasave", "Guamuchil", "Mazatlan"];
const inicioMs = new Date("2025-01-01T00:00:00Z").getTime();
const diaMs = 24 * 60 * 60 * 1000;

// Generador determinista simple (LCG) para reproducibilidad
let seed = 42;
function nextRand() {
  seed = (seed * 1664525 + 1013904223) % 4294967296;
  return seed / 4294967296;
}

const totalDocs = 50000;
const batchSize = 5000;
const t0 = Date.now();

for (let offset = 0; offset < totalDocs; offset += batchSize) {
  const lote = [];
  for (let i = 0; i < batchSize; i++) {
    const idcliente = Math.floor(nextRand() * 2000) + 1;
    const dias = Math.floor(nextRand() * 699);
    const fecha_venta = new Date(inicioMs + dias * diaMs);
    const importe = Math.round((nextRand() * 14950 + 50) * 100) / 100;
    const estado = estados[Math.floor(nextRand() * 2)];
    const ciudad = ciudades[Math.floor(nextRand() * 5)];
    lote.push({ idcliente, fecha_venta, importe, estado, ciudad });
  }
  dbVentas.ventas.insertMany(lote, { ordered: false });
}

const elapsedMs = Date.now() - t0;
print(`Insertados ${dbVentas.ventas.countDocuments()} documentos en ${elapsedMs} ms`);

print("\n=== Muestra de 5 documentos ===");
printjson(dbVentas.ventas.find().limit(5).toArray());

print("\n=== Distribución por ciudad ===");
printjson(
  dbVentas.ventas.aggregate([
    { $group: { _id: "$ciudad", total_ventas: { $sum: 1 } } },
    { $sort: { total_ventas: -1 } }
  ]).toArray()
);

print("\n=== Distribución por estado ===");
printjson(
  dbVentas.ventas.aggregate([
    { $group: { _id: "$estado", total_ventas: { $sum: 1 }, importe_promedio: { $avg: "$importe" } } }
  ]).toArray()
);
