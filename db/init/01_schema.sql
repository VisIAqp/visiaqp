-- VisIAqp: esquema actualizado para MySQL 8.0.16 o superior
-- Incluye ocupacion, actividad multicamara, indices de metricas, clima, calendario, pronosticos y recalculo persistente de indicadores.
-- Revision Alembic: 76f43de1c0a8.
-- INSTALACION NUEVA: ejecutar solo en una base vacia.
-- No es un script de actualizacion de una base existente.
-- No elimina tablas ni datos; fallara si las tablas ya existen.
-- Para actualizar una instalacion existente, utilizar las migraciones Alembic.
-- Incluye solo los datos iniciales del archivo original, sin usuarios ni datos operativos.
-- Las fechas de captura/contexto se interpretan con la convencion de hora de Lima de la aplicacion.

CREATE DATABASE IF NOT EXISTS visiaqp CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE visiaqp;

-- rol
CREATE TABLE `rol` (
  `id_rol` int NOT NULL AUTO_INCREMENT,
  `nombre` varchar(50) NOT NULL,
  `descripcion` varchar(150) DEFAULT NULL,
  PRIMARY KEY (`id_rol`),
  UNIQUE KEY `uq_rol_nombre` (`nombre`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- usuario
CREATE TABLE `usuario` (
  `id_usuario` int NOT NULL AUTO_INCREMENT,
  `id_rol` int NOT NULL,
  `nombres` varchar(100) NOT NULL,
  `apellidos` varchar(100) NOT NULL,
  `username` varchar(50) NOT NULL,
  `email` varchar(120) NOT NULL,
  `password_hash` varchar(255) NOT NULL,
  `estado` enum('activo','inactivo') NOT NULL DEFAULT 'activo',
  `fecha_registro` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id_usuario`),
  UNIQUE KEY `uq_usuario_username` (`username`),
  UNIQUE KEY `uq_usuario_email` (`email`),
  KEY `fk_usuario_rol` (`id_rol`),
  CONSTRAINT `fk_usuario_rol` FOREIGN KEY (`id_rol`) REFERENCES `rol` (`id_rol`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- zona
CREATE TABLE `zona` (
  `id_zona` int NOT NULL AUTO_INCREMENT,
  `nombre` varchar(100) NOT NULL,
  `descripcion` varchar(255) DEFAULT NULL,
  `ubicacion` varchar(150) DEFAULT NULL,
  `pais` char(2) NOT NULL DEFAULT 'PE',
  `latitud` decimal(10,7) DEFAULT NULL,
  `longitud` decimal(10,7) DEFAULT NULL,
  `estado` enum('activa','inactiva') NOT NULL DEFAULT 'activa',
  `fecha_registro` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id_zona`),
  UNIQUE KEY `uq_zona_nombre` (`nombre`),
  CONSTRAINT `ck_zona_latitud` CHECK (((`latitud` is null) or (`latitud` between -(90) and 90))),
  CONSTRAINT `ck_zona_longitud` CHECK (((`longitud` is null) or (`longitud` between -(180) and 180))),
  CONSTRAINT `ck_zona_pais` CHECK (regexp_like(`pais`,_utf8mb4'^[A-Z]{2}$'))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- camara
CREATE TABLE `camara` (
  `id_camara` int NOT NULL AUTO_INCREMENT,
  `id_zona` int NOT NULL,
  `nombre` varchar(100) NOT NULL,
  `url_stream` varchar(255) NOT NULL,
  `ruta_video_en_vivo` varchar(255) DEFAULT NULL,
  `tipo` enum('fija','movil') NOT NULL DEFAULT 'fija',
  `estado` enum('activa','inactiva','mantenimiento') NOT NULL DEFAULT 'activa',
  `intervalo_muestreo_seg` int NOT NULL DEFAULT '60',
  `umbral_confianza` double DEFAULT NULL,
  `zone_polygon` json DEFAULT NULL,
  `ultima_conexion` datetime DEFAULT NULL,
  `fecha_registro` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id_camara`),
  UNIQUE KEY `uq_camara_id_zona` (`id_camara`,`id_zona`),
  KEY `idx_camara_zona` (`id_zona`),
  KEY `idx_camara_estado` (`estado`),
  CONSTRAINT `fk_camara_zona` FOREIGN KEY (`id_zona`) REFERENCES `zona` (`id_zona`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `ck_camara_intervalo` CHECK ((`intervalo_muestreo_seg` > 0)),
  CONSTRAINT `ck_camara_umbral_confianza` CHECK (`umbral_confianza` > 0 AND `umbral_confianza` <= 1)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- procesamiento
CREATE TABLE `procesamiento` (
  `id_procesamiento` int NOT NULL AUTO_INCREMENT,
  `id_zona` int NOT NULL,
  `id_camara` int DEFAULT NULL,
  `id_usuario` int DEFAULT NULL,
  `tipo_fuente` enum('imagen','video','stream') NOT NULL,
  `ruta_archivo` varchar(255) DEFAULT NULL,
  `fecha_captura_inicio` datetime NOT NULL,
  `fecha_inicio_proceso` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `fecha_fin_proceso` datetime DEFAULT NULL,
  `estado` enum('pendiente','procesando','completado','error') NOT NULL DEFAULT 'pendiente',
  `mensaje_error` text,
  `codigo_error` varchar(32) DEFAULT NULL,
  `fecha_registro` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `ultima_actividad` datetime DEFAULT NULL,
  `ultima_muestra` datetime DEFAULT NULL,
  `fps_procesamiento` decimal(10,3) DEFAULT NULL,
  `retraso_seg` decimal(12,3) DEFAULT NULL,
  `firma_captura` varchar(64) DEFAULT NULL,
  PRIMARY KEY (`id_procesamiento`),
  KEY `fk_proc_camara_zona` (`id_camara`,`id_zona`),
  KEY `fk_proc_usuario` (`id_usuario`),
  KEY `idx_proc_zona_captura` (`id_zona`,`fecha_captura_inicio`),
  KEY `idx_proc_estado` (`estado`),
  KEY `idx_proc_camara` (`id_camara`),
  KEY `ix_proc_camara_firma_fuente` (`id_camara`,`firma_captura`,`tipo_fuente`),
  CONSTRAINT `fk_proc_camara_zona` FOREIGN KEY (`id_camara`, `id_zona`) REFERENCES `camara` (`id_camara`, `id_zona`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_proc_usuario` FOREIGN KEY (`id_usuario`) REFERENCES `usuario` (`id_usuario`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_proc_zona` FOREIGN KEY (`id_zona`) REFERENCES `zona` (`id_zona`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `ck_proc_fechas` CHECK (((`fecha_fin_proceso` is null) or (`fecha_fin_proceso` >= `fecha_inicio_proceso`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- resultado_deteccion
CREATE TABLE `resultado_deteccion` (
  `id_resultado` int NOT NULL AUTO_INCREMENT,
  `id_procesamiento` int NOT NULL,
  `periodo_inicio` datetime(6) NOT NULL,
  `periodo_fin` datetime(6) NOT NULL,
  `cantidad_peatones` int NOT NULL,
  `confianza_promedio` decimal(5,2) DEFAULT NULL,
  `fecha_registro` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `promedio_presentes` decimal(12,4) DEFAULT NULL,
  `max_presentes` int DEFAULT NULL,
  `segundos_observados` decimal(14,4) DEFAULT NULL,
  `clave_ventana` varchar(36) DEFAULT NULL,
  `recibido_en` datetime(6) DEFAULT NULL,
  PRIMARY KEY (`id_resultado`),
  UNIQUE KEY `uq_resultado_ventana` (`id_procesamiento`,`clave_ventana`),
  KEY `idx_resultado_proc_periodo` (`id_procesamiento`,`periodo_inicio`),
  KEY `idx_resultado_periodo` (`periodo_inicio`),
  KEY `ix_resultado_periodo_proceso` (`periodo_inicio`,`id_procesamiento`),
  CONSTRAINT `fk_resultado_proc` FOREIGN KEY (`id_procesamiento`) REFERENCES `procesamiento` (`id_procesamiento`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `ck_resultado_cantidad` CHECK ((`cantidad_peatones` >= 0)),
  CONSTRAINT `ck_resultado_confianza` CHECK (((`confianza_promedio` is null) or (`confianza_promedio` between 0 and 100))),
  CONSTRAINT `ck_resultado_periodo` CHECK ((`periodo_fin` >= `periodo_inicio`))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- indicador
CREATE TABLE `indicador` (
  `id_indicador` int NOT NULL AUTO_INCREMENT,
  `id_zona` int NOT NULL,
  `periodo_tipo` enum('hora','dia') NOT NULL,
  `periodo_inicio` datetime NOT NULL,
  `periodo_fin` datetime NOT NULL,
  `total_peatones` int NOT NULL DEFAULT '0',
  `promedio_peatones` decimal(8,2) NOT NULL DEFAULT '0.00',
  `max_peatones` int NOT NULL DEFAULT '0',
  `nivel_concentracion` enum('bajo','medio','alto') NOT NULL,
  `fecha_calculo` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `promedio_presentes` decimal(12,4) DEFAULT NULL,
  `max_presentes` int DEFAULT NULL,
  `segundos_observados` decimal(14,4) DEFAULT NULL,
  `nivel_ocupacion` varchar(10) DEFAULT NULL,
  `estado_ocupacion` varchar(40) NOT NULL DEFAULT 'sin_datos',
  PRIMARY KEY (`id_indicador`),
  UNIQUE KEY `uq_indicador` (`id_zona`,`periodo_tipo`,`periodo_inicio`),
  KEY `idx_indicador_periodo` (`periodo_inicio`),
  KEY `idx_indicador_nivel` (`nivel_concentracion`),
  CONSTRAINT `fk_indicador_zona` FOREIGN KEY (`id_zona`) REFERENCES `zona` (`id_zona`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `ck_indicador_periodo` CHECK ((`periodo_fin` > `periodo_inicio`)),
  CONSTRAINT `ck_indicador_valores` CHECK (((`total_peatones` >= 0) and (`promedio_peatones` >= 0) and (`max_peatones` >= 0)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- umbral_concentracion
CREATE TABLE `umbral_concentracion` (
  `id_umbral` int NOT NULL AUTO_INCREMENT,
  `id_zona` int NOT NULL,
  `umbral_medio` int NOT NULL,
  `umbral_alto` int NOT NULL,
  PRIMARY KEY (`id_umbral`),
  UNIQUE KEY `uq_umbral_zona` (`id_zona`),
  CONSTRAINT `fk_umbral_zona` FOREIGN KEY (`id_zona`) REFERENCES `zona` (`id_zona`) ON DELETE CASCADE ON UPDATE CASCADE,
  CONSTRAINT `ck_umbral_valores` CHECK (((`umbral_medio` >= 0) and (`umbral_alto` > `umbral_medio`)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- video_disponible
CREATE TABLE `video_disponible` (
  `id_video` int NOT NULL AUTO_INCREMENT,
  `nombre_archivo` varchar(255) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL,
  `tamano_bytes` bigint NOT NULL,
  `fecha_modificacion` datetime NOT NULL,
  `disponible` tinyint(1) NOT NULL DEFAULT '1',
  `fecha_registro` datetime NOT NULL DEFAULT (now()),
  `fecha_ultima_sincronizacion` datetime NOT NULL DEFAULT (now()),
  PRIMARY KEY (`id_video`),
  UNIQUE KEY `uq_video_nombre` (`nombre_archivo`),
  KEY `idx_video_disponible` (`disponible`),
  CONSTRAINT `ck_video_tamano` CHECK ((`tamano_bytes` >= 0))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- clima_hora
CREATE TABLE `clima_hora` (
  `id_clima` int NOT NULL AUTO_INCREMENT,
  `id_zona` int NOT NULL,
  `hora` datetime NOT NULL,
  `latitud` decimal(10,7) NOT NULL,
  `longitud` decimal(10,7) NOT NULL,
  `latitud_modelo` decimal(10,7) DEFAULT NULL,
  `longitud_modelo` decimal(10,7) DEFAULT NULL,
  `temperatura_c` decimal(7,2) DEFAULT NULL,
  `precipitacion_mm` decimal(9,3) DEFAULT NULL,
  `humedad_porcentaje` decimal(6,2) DEFAULT NULL,
  `codigo_tiempo` int DEFAULT NULL,
  `tipo_dato` varchar(30) NOT NULL,
  `modelo` varchar(40) NOT NULL,
  `fuente` varchar(30) NOT NULL,
  `consultado_en` datetime NOT NULL,
  PRIMARY KEY (`id_clima`),
  UNIQUE KEY `uq_clima_zona_hora` (`id_zona`,`hora`,`latitud`,`longitud`,`tipo_dato`),
  CONSTRAINT `clima_hora_ibfk_1` FOREIGN KEY (`id_zona`) REFERENCES `zona` (`id_zona`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- evento_calendario
CREATE TABLE `evento_calendario` (
  `id_evento` int NOT NULL AUTO_INCREMENT,
  `clave_externa` varchar(64) DEFAULT NULL,
  `fecha` date NOT NULL,
  `nombre` varchar(150) NOT NULL,
  `tipo` varchar(20) NOT NULL,
  `alcance` varchar(20) NOT NULL,
  `id_zona` int DEFAULT NULL,
  `fuente` varchar(30) NOT NULL,
  `referencia` varchar(500) NOT NULL,
  `activo` tinyint(1) NOT NULL,
  `actualizado_en` datetime NOT NULL,
  PRIMARY KEY (`id_evento`),
  UNIQUE KEY `clave_externa` (`clave_externa`),
  KEY `id_zona` (`id_zona`),
  KEY `ix_evento_calendario_fecha` (`fecha`),
  CONSTRAINT `evento_calendario_ibfk_1` FOREIGN KEY (`id_zona`) REFERENCES `zona` (`id_zona`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- sincronizacion_contexto
CREATE TABLE `sincronizacion_contexto` (
  `clave` varchar(160) NOT NULL,
  `proveedor` varchar(30) NOT NULL,
  `ultimo_intento` datetime NOT NULL,
  `ultimo_exito` datetime DEFAULT NULL,
  `estado` varchar(20) NOT NULL,
  `detalle` varchar(250) DEFAULT NULL,
  PRIMARY KEY (`clave`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- modelo_ocupacion
CREATE TABLE `modelo_ocupacion` (
  `id_camara` int NOT NULL,
  `firma_captura` varchar(64) NOT NULL,
  `version` varchar(36) NOT NULL,
  `hasta_datos` datetime NOT NULL,
  `artefacto` json NOT NULL,
  PRIMARY KEY (`id_camara`),
  FOREIGN KEY (`id_camara`) REFERENCES `camara` (`id_camara`) ON DELETE CASCADE
) ENGINE=InnoDB;

-- pronostico_ocupacion
CREATE TABLE `pronostico_ocupacion` (
  `id_camara` int NOT NULL,
  `version_modelo` varchar(36) NOT NULL,
  `base_en` datetime NOT NULL,
  `emitido_en` datetime NOT NULL,
  `estimaciones` json NOT NULL,
  PRIMARY KEY (`id_camara`),
  FOREIGN KEY (`id_camara`) REFERENCES `camara` (`id_camara`) ON DELETE CASCADE
) ENGINE=InnoDB;

-- recalculo_indicador
CREATE TABLE `recalculo_indicador` (
  `id_resultado` int NOT NULL,
  `disponible_desde` datetime NOT NULL,
  `intentos` int NOT NULL DEFAULT '0',
  PRIMARY KEY (`id_resultado`),
  KEY `ix_recalculo_indicador_disponible` (`disponible_desde`, `id_resultado`),
  FOREIGN KEY (`id_resultado`) REFERENCES `resultado_deteccion` (`id_resultado`) ON DELETE CASCADE
) ENGINE=InnoDB;

-- alembic_version
CREATE TABLE `alembic_version` (
  `version_num` varchar(32) NOT NULL,
  PRIMARY KEY (`version_num`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- Datos iniciales del esquema original
INSERT INTO rol (nombre, descripcion) VALUES
  ('Administrador', 'Gestiona usuarios, zonas, camaras y la configuracion general'),
  ('Analista',      'Carga material, ejecuta analisis, consulta indicadores y reportes');

INSERT INTO zona (nombre, descripcion, ubicacion, pais, latitud, longitud) VALUES
  ('Plaza de Armas', 'Zona comercial y turistica de alta afluencia', 'Arequipa, Peru', 'PE', -16.3988, -71.5369),
  ('Plaza Espana', 'Zona recreativa de media y alta afluencia', 'Arequipa, Peru', 'PE', -16.3988, -71.5312);

INSERT INTO camara (id_zona, nombre, url_stream, ruta_video_en_vivo, tipo, zone_polygon) VALUES
  (1, 'Camara 1', 'rtsp://127.0.0.1:8554/camara1', 'camara1', 'fija',
   JSON_ARRAY(
     JSON_ARRAY(0.05, 0.10),
     JSON_ARRAY(0.95, 0.10),
     JSON_ARRAY(0.95, 0.95),
     JSON_ARRAY(0.05, 0.95)
   )),
  (2, 'Camara 2', 'rtsp://127.0.0.1:8554/camara2', 'camara2', 'fija',
   JSON_ARRAY(
     JSON_ARRAY(0.05, 0.10),
     JSON_ARRAY(0.95, 0.10),
     JSON_ARRAY(0.95, 0.95),
     JSON_ARRAY(0.05, 0.95)
   )),
  (2, 'Camara 3', 'rtsp://127.0.0.1:8554/camara3', 'camara3', 'fija',
   JSON_ARRAY(
     JSON_ARRAY(0.05, 0.10),
     JSON_ARRAY(0.95, 0.10),
     JSON_ARRAY(0.95, 0.95),
     JSON_ARRAY(0.05, 0.95)
   ));

INSERT INTO umbral_concentracion (id_zona, umbral_medio, umbral_alto) VALUES
  (1, 10, 30),
  (2, 10, 30);

-- Los usuarios se crean desde la API (el password_hash debe generarse con bcrypt).

-- Control de migraciones: la estructura anterior incorpora esta revision.
INSERT INTO alembic_version (version_num) VALUES ('2d4b6f809c31');
