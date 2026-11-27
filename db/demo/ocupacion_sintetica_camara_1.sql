-- VisIAqp - DATOS SINTETICOS PARA DEMOSTRACION ACADEMICA.
-- Camara 1. Hora de Lima. Viernes 2026-11-13 00:00:00 inclusive
-- a miercoles 2026-11-18 00:00:00 exclusivo (cinco dias completos).
-- Genera 1440 ventanas de cinco minutos. No representa observaciones reales.
-- Importar con un cliente MySQL que admita DELIMITER y permisos de rutinas.
-- Primero obtener la firma actual desde la raiz del proyecto:
-- docker compose exec -T api python -c "from app.core.database import SessionLocal; from app.models import Camara; db=SessionLocal(); print(db.get(Camara,1).firma_captura); db.close()"
-- Pegar los 64 caracteres obtenidos en la siguiente linea antes de importar.
-- Mantener esa configuracion de captura durante la demostracion.
-- Luego entrenar desde la raiz del proyecto:
-- docker compose exec entrenamiento python -m scripts.pronostico entrenar --camara 1
-- Mantener el stream unos 20 minutos para reunir tres bloques recientes validos.
-- El generador de pronosticos debe estar activo.

USE visiaqp;
SET @demo_firma_captura = '1cc5647a2b94829925c1e89161c7541c2f25d32c926790f8210d19643adf1de6';

DELIMITER $$
DROP PROCEDURE IF EXISTS demo_ocupacion_camara_1_20261113$$
-- Las columnas de procesamiento usan utf8mb4_0900_ai_ci, aunque la base
-- tenga utf8mb4_unicode_ci como valor predeterminado para las rutinas.
CREATE PROCEDURE demo_ocupacion_camara_1_20261113(
    IN p_firma VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci
)
principal: BEGIN
    DECLARE v_zona INT;
    DECLARE v_proceso INT;
    DECLARE v_existentes INT DEFAULT 0;
    DECLARE v_firma VARCHAR(64) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
    DECLARE v_cantidad INT;
    DECLARE v_indice INT DEFAULT 0;
    DECLARE v_promedio DECIMAL(12,4);
    DECLARE v_maximo INT;
    DECLARE v_inicio DATETIME;
    DECLARE v_fin DATETIME;
    DECLARE v_desde DATETIME DEFAULT '2026-11-13 00:00:00';
    DECLARE v_hasta DATETIME DEFAULT '2026-11-18 00:00:00';
    DECLARE v_marca VARCHAR(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci
        DEFAULT 'demo-sintetico://camara/1/2026-11-13_2026-11-18/v1';
    DECLARE v_lock INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        IF v_lock = 1 THEN
            DO RELEASE_LOCK('visiaqp_demo_camara_1_20261113');
        END IF;
        RESIGNAL;
    END;

    IF p_firma IS NULL OR NOT REGEXP_LIKE(p_firma, '^[0-9a-f]{64}$', 'c') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Pega la firma SHA-256 actual de la camara 1 en @demo_firma_captura.';
    END IF;
    SELECT GET_LOCK('visiaqp_demo_camara_1_20261113', 10) INTO v_lock;
    IF COALESCE(v_lock, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Otra importacion de esta demostracion esta en curso.';
    END IF;

    START TRANSACTION;
    SELECT id_zona INTO v_zona FROM camara
    WHERE id_camara = 1 AND estado = 'activa' AND tipo = 'fija'
      AND zone_polygon IS NOT NULL AND JSON_LENGTH(zone_polygon) >= 3
    FOR UPDATE;
    IF v_zona IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'La camara 1 debe existir, estar activa, ser fija y tener poligono configurado.';
    END IF;

    SELECT COUNT(*) INTO v_existentes FROM procesamiento
    WHERE id_camara = 1 AND ruta_archivo = v_marca;
    IF v_existentes > 0 THEN
        IF v_existentes <> 1 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La marca de demostracion esta duplicada. Revisar los procesos.';
        END IF;
        SELECT id_procesamiento, firma_captura INTO v_proceso, v_firma
        FROM procesamiento WHERE id_camara = 1 AND ruta_archivo = v_marca;
        SELECT COUNT(*) INTO v_cantidad FROM resultado_deteccion
        WHERE id_procesamiento = v_proceso;
        IF NOT (v_firma <=> p_firma) OR v_cantidad <> 1440 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Existe una demostracion con otra firma o con datos alterados. Revisarla antes de importar.';
        END IF;
        COMMIT;
        DO RELEASE_LOCK('visiaqp_demo_camara_1_20261113');
        SET v_lock = 0;
        SELECT 'La demostracion ya estaba importada' AS estado,
               v_proceso AS id_procesamiento, v_cantidad AS ventanas;
        LEAVE principal;
    END IF;

    -- El agregador descarta bloques solapados. Evitar contaminar historial existente.
    IF EXISTS (
        SELECT 1 FROM resultado_deteccion r
        JOIN procesamiento p ON p.id_procesamiento = r.id_procesamiento
        WHERE p.id_camara = 1 AND p.tipo_fuente = 'stream' AND p.firma_captura = p_firma
          AND r.periodo_inicio < v_hasta AND r.periodo_fin > v_desde
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Hay mediciones de esta captura en el intervalo. Usar una base demo sin solapamientos.';
    END IF;

    INSERT INTO procesamiento (
        id_zona, id_camara, tipo_fuente, ruta_archivo,
        fecha_captura_inicio, fecha_inicio_proceso, fecha_fin_proceso,
        estado, fecha_registro, ultima_actividad, ultima_muestra, firma_captura
    ) VALUES (
        v_zona, 1, 'stream', v_marca,
        v_desde, v_desde, DATE_ADD(v_hasta, INTERVAL 10 SECOND),
        'completado', v_desde, DATE_ADD(v_hasta, INTERVAL 10 SECOND), v_hasta, p_firma
    );
    SET v_proceso = LAST_INSERT_ID();

    WHILE v_indice < 1440 DO
        SET v_inicio = TIMESTAMPADD(MINUTE, v_indice * 5, v_desde);
        SET v_fin = TIMESTAMPADD(MINUTE, 5, v_inicio);
        -- Ciclo diario y semanal suave, variacion intradiaria y ruido determinista.
        -- Los valores elegidos son ilustrativos. El metodo lo decide la validacion real.
        SET v_promedio = ROUND(GREATEST(0,
            12 + 8 * COS(2 * PI() * (MOD(v_indice, 288) / 288.0 - 0.625))
               + 2 * SIN(2 * PI() * v_indice / (288.0 * 7))
               + 1.5 * SIN(2 * PI() * v_indice / 48.0)
               + (MOD(v_indice * 73 + 19, 101) - 50) / 100.0
        ), 4);
        SET v_maximo = CEIL(v_promedio + 2 + MOD(v_indice, 3));
        INSERT INTO resultado_deteccion (
            id_procesamiento, periodo_inicio, periodo_fin, cantidad_peatones,
            confianza_promedio, fecha_registro, promedio_presentes,
            max_presentes, segundos_observados, clave_ventana, recibido_en
        ) VALUES (
            v_proceso, v_inicio, v_fin, v_maximo + 5 + MOD(v_indice, 7),
            NULL, DATE_ADD(v_fin, INTERVAL 10 SECOND), v_promedio,
            v_maximo, 300.0000,
            CONCAT('d3011113-0001-4000-8000-', LPAD(v_indice, 12, '0')),
            DATE_ADD(v_fin, INTERVAL 10 SECOND)
        );
        SET v_indice = v_indice + 1;
    END WHILE;

    -- Utilizar la misma cola persistente que las altas normales de resultados.
    INSERT INTO recalculo_indicador (id_resultado, disponible_desde, intentos)
    SELECT id_resultado, UTC_TIMESTAMP() - INTERVAL 5 HOUR, 0
    FROM resultado_deteccion WHERE id_procesamiento = v_proceso;

    COMMIT;
    DO RELEASE_LOCK('visiaqp_demo_camara_1_20261113');
    SET v_lock = 0;
    SELECT 'Datos sinteticos importados' AS estado, v_proceso AS id_procesamiento,
           1 AS id_camara, 1440 AS ventanas, v_desde AS desde_lima,
           v_hasta AS hasta_exclusivo_lima;
END$$
CALL demo_ocupacion_camara_1_20261113(@demo_firma_captura)$$
DROP PROCEDURE demo_ocupacion_camara_1_20261113$$
DELIMITER ;
