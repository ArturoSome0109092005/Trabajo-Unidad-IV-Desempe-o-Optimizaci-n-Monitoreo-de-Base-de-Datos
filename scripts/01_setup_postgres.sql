-- ============================================================================
-- Unidad IV: Desempeño, Optimización y Monitoreo de Bases de Datos
-- Script 01: Creación de base de datos, tabla Ventas y carga de 50,000 registros
-- Motor: PostgreSQL 16.15 (Ubuntu 24.04)
-- ============================================================================

-- 1. Verificar versión del motor
SELECT version();

-- 2. Crear base de datos (ejecutar conectado a postgres)
-- DROP DATABASE IF EXISTS bdventas;
-- CREATE DATABASE bdventas;
-- \c bdventas

-- 3. Crear tabla Ventas conforme al documento de práctica
DROP TABLE IF EXISTS ventas;

CREATE TABLE ventas (
    id SERIAL PRIMARY KEY,
    idcliente INT NOT NULL,
    fecha_venta DATE NOT NULL,
    importe NUMERIC(10, 2) NOT NULL,
    estado VARCHAR(15) NOT NULL CHECK (estado IN ('Pagada', 'Pendiente')),
    ciudad VARCHAR(30) NOT NULL CHECK (ciudad IN ('Culiacan', 'Los Mochis', 'Guasave', 'Guamuchil', 'Mazatlan'))
);

-- 4. Insertar 50,000 registros sintéticos reproducibles
SELECT setseed(0.42);

INSERT INTO ventas (idcliente, fecha_venta, importe, estado, ciudad)
SELECT
    floor(random() * 2000 + 1)::INT,
    DATE '2025-01-01' + floor(random() * 699)::INT,
    round((random() * 14950 + 50)::NUMERIC, 2),
    (ARRAY['Pagada', 'Pendiente'])[floor(random() * 2 + 1)::INT],
    (ARRAY['Culiacan', 'Los Mochis', 'Guasave', 'Guamuchil', 'Mazatlan'])[floor(random() * 5 + 1)::INT]
FROM generate_series(1, 50000);

-- 5. Verificar registros generados
SELECT COUNT(*) AS total_registros FROM ventas;

SELECT * FROM ventas LIMIT 10;

SELECT ciudad, COUNT(*) AS total_ventas
FROM ventas
GROUP BY ciudad
ORDER BY total_ventas DESC;

SELECT estado, COUNT(*) AS total_ventas, ROUND(AVG(importe), 2) AS importe_promedio
FROM ventas
GROUP BY estado;
