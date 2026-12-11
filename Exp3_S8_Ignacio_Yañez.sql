-- USUARIO: ADMIN / SYSTEM
-- CASO 1: Estrategia de seguridad

-- Oracle Cloud: reemplazar USERS por DATA
CREATE USER PRY2205_USER1 IDENTIFIED BY "PRY2205.Semana_8"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA UNLIMITED ON USERS;

CREATE USER PRY2205_USER2 IDENTIFIED BY "PRY2205.Semana_8"
    DEFAULT TABLESPACE USERS
    TEMPORARY TABLESPACE TEMP
    QUOTA 10M ON USERS;

GRANT CREATE SESSION TO PRY2205_USER1;
GRANT CREATE SESSION TO PRY2205_USER2;

CREATE ROLE PRY2205_ROL_D;
GRANT CREATE TABLE,
      CREATE VIEW,
      CREATE SYNONYM,
      CREATE PUBLIC SYNONYM
   TO PRY2205_ROL_D;
GRANT PRY2205_ROL_D TO PRY2205_USER1;

CREATE ROLE PRY2205_ROL_P;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

GRANT CREATE SEQUENCE,
      CREATE PROCEDURE,
      CREATE ROLE
   TO PRY2205_USER2;


-- USUARIO: PRY2205_USER1
-- Ejecutar antes el script de creación y poblamiento de tablas


-- CASO 1: Sinónimos públicos (usados por PRY2205_USER2)
CREATE OR REPLACE PUBLIC SYNONYM SYN_PRESTAMO             FOR PRY2205_USER1.PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM SYN_EJEMPLAR             FOR PRY2205_USER1.EJEMPLAR;
CREATE OR REPLACE PUBLIC SYNONYM SYN_LIBRO                FOR PRY2205_USER1.LIBRO;
CREATE OR REPLACE PUBLIC SYNONYM SYN_ALUMNO               FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE PUBLIC SYNONYM SYN_CARRERA              FOR PRY2205_USER1.CARRERA;
CREATE OR REPLACE PUBLIC SYNONYM SYN_REBAJA_MULTA         FOR PRY2205_USER1.REBAJA_MULTA;
CREATE OR REPLACE PUBLIC SYNONYM SYN_VALOR_MULTA          FOR PRY2205_USER1.VALOR_MULTA_PRESTAMO;
CREATE OR REPLACE PUBLIC SYNONYM SYN_DET_PRESTAMO_MENSUAL FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;

-- CASO 1: Sinónimos privados (usados solo por PRY2205_USER1)
CREATE OR REPLACE SYNONYM DET_PREST_MENS FOR PRY2205_USER1.DETALLE_PRESTAMO_MENSUAL;
CREATE OR REPLACE SYNONYM ALUM           FOR PRY2205_USER1.ALUMNO;
CREATE OR REPLACE SYNONYM CARR           FOR PRY2205_USER1.CARRERA;

-- CASO 1: Privilegios sobre objetos
GRANT SELECT ON PRESTAMO             TO PRY2205_ROL_P;
GRANT SELECT ON EJEMPLAR             TO PRY2205_ROL_P;
GRANT SELECT ON LIBRO                TO PRY2205_ROL_P;
GRANT SELECT ON ALUMNO               TO PRY2205_ROL_P;
GRANT SELECT ON CARRERA              TO PRY2205_ROL_P;
GRANT SELECT ON REBAJA_MULTA         TO PRY2205_ROL_P;
GRANT SELECT ON VALOR_MULTA_PRESTAMO TO PRY2205_ROL_P;

GRANT SELECT, INSERT ON DETALLE_PRESTAMO_MENSUAL TO PRY2205_USER2;


-- USUARIO: PRY2205_USER2
-- CASO 2: Creación de Informe

CREATE SEQUENCE SEQ_DET_PRESTAMO_MENSUAL
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

INSERT INTO SYN_DET_PRESTAMO_MENSUAL
       (correlativo, fecha_proceso, prestamoid, libro, ejemplarid,
        alumno, carrera, dias_atraso_devolucion, valor_multa)
SELECT SEQ_DET_PRESTAMO_MENSUAL.NEXTVAL,
       inf.fecha_proceso,
       inf.prestamoid,
       inf.libro,
       inf.ejemplarid,
       inf.alumno,
       inf.carrera,
       inf.dias_atraso_devolucion,
       inf.valor_multa
  FROM (
        SELECT det.fecha_proceso,
               det.prestamoid,
               det.libro,
               det.ejemplarid,
               det.alumno,
               det.carrera,
               det.dias_atraso_devolucion,
               ROUND(
                     NVL((SELECT MAX(vm.valor_multa)
                            FROM SYN_VALOR_MULTA vm
                           WHERE det.dias_atraso_devolucion
                                 BETWEEN vm.cant_dias_ini AND vm.cant_dias_ter), 0)
                     * (1 - det.porc_rebaja / 100)
               ) AS valor_multa
          FROM (
                SELECT TO_CHAR(SYSDATE, 'MM/YYYY')                         AS fecha_proceso,
                       p.prestamoid                                        AS prestamoid,
                       TRIM(l.nombre_libro)                                AS libro,
                       e.ejemplarid                                        AS ejemplarid,
                       INITCAP(a.nombre || ' ' || a.apaterno || ' ' || a.amaterno) AS alumno,
                       c.descripcion                                       AS carrera,
                       CASE
                         WHEN p.fecha_entrega IS NULL THEN 0
                         WHEN TRUNC(p.fecha_entrega) > TRUNC(p.fecha_termino)
                              THEN TRUNC(p.fecha_entrega) - TRUNC(p.fecha_termino)
                         ELSE 0
                       END                                                 AS dias_atraso_devolucion,
                       NVL(rm.porc_rebaja_multa, 0)                        AS porc_rebaja,
                       p.fecha_inicio                                      AS fecha_inicio
                  FROM SYN_PRESTAMO p
                  JOIN SYN_EJEMPLAR e
                    ON e.libroid = p.libroid
                   AND e.ejemplarid = p.ejemplarid
                  JOIN SYN_LIBRO l
                    ON l.libroid = e.libroid
                  JOIN SYN_ALUMNO a
                    ON a.alumnoid = p.alumnoid
                  JOIN SYN_CARRERA c
                    ON c.carreraid = a.carreraid
                  LEFT JOIN SYN_REBAJA_MULTA rm
                    ON rm.carreraid = c.carreraid
                 WHERE p.fecha_inicio >= TRUNC(ADD_MONTHS(SYSDATE, -12), 'MM')
                   AND p.fecha_inicio <  TRUNC(ADD_MONTHS(SYSDATE, -11), 'MM')
               ) det
         ORDER BY det.fecha_inicio, det.prestamoid
       ) inf;

COMMIT;

SELECT correlativo,
       fecha_proceso,
       prestamoid,
       libro,
       ejemplarid,
       alumno,
       carrera,
       dias_atraso_devolucion,
       valor_multa
  FROM SYN_DET_PRESTAMO_MENSUAL
 WHERE fecha_proceso = TO_CHAR(SYSDATE, 'MM/YYYY')
 ORDER BY correlativo;


-- USUARIO: PRY2205_USER1
-- CASO 3.1: Creación de Vista

CREATE OR REPLACE VIEW VW_RESUMEN_PRESTAMO_MENSUAL AS
SELECT ROWNUM                           AS correlativo,
       res.fecha_proceso                AS fecha_proceso,
       res.carrera                      AS carrera,
       res.total_alumnos_carrera        AS total_alumnos_carrera,
       res.total_alumnos_solicita_libro AS total_alumnos_solicita_libro,
       res.total_devol_en_plazo         AS total_devol_en_plazo,
       res.total_devol_fuera_plazo      AS total_devol_fuera_plazo,
       res.valor_total_multa            AS valor_total_multa
  FROM (
        SELECT d.fecha_proceso,
               c.descripcion                                       AS carrera,
               (SELECT COUNT(a.alumnoid)
                  FROM ALUM a
                 WHERE a.carreraid = c.carreraid)          AS total_alumnos_carrera,
               COUNT(DISTINCT d.alumno)                            AS total_alumnos_solicita_libro,
               SUM(CASE WHEN NVL(d.dias_atraso_devolucion, 0) = 0
                        THEN 1 ELSE 0 END)                         AS total_devol_en_plazo,
               SUM(CASE WHEN NVL(d.dias_atraso_devolucion, 0) > 0
                        THEN 1 ELSE 0 END)                         AS total_devol_fuera_plazo,
               ROUND(SUM(NVL(d.valor_multa, 0)))                   AS valor_total_multa
          FROM DET_PREST_MENS d
          JOIN CARR c
            ON c.descripcion = d.carrera
         WHERE TO_DATE(d.fecha_proceso, 'MM/YYYY') =
               (SELECT MAX(TO_DATE(dm.fecha_proceso, 'MM/YYYY'))
                  FROM DET_PREST_MENS dm)
         GROUP BY d.fecha_proceso, c.carreraid, c.descripcion
         ORDER BY c.descripcion ASC
       ) res
WITH READ ONLY;

SELECT *
  FROM VW_RESUMEN_PRESTAMO_MENSUAL
 ORDER BY correlativo;


-- CASO 3.2: Creación de Índices

-- Plan de ejecución: ANTES
EXPLAIN PLAN FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

CREATE INDEX IDX_ALUMNO_CARRERA
    ON ALUMNO (carreraid);

CREATE INDEX IDX_CARRERA_DESCRIPCION
    ON CARRERA (descripcion, carreraid);

CREATE INDEX IDX_DET_PREST_PROC_CARR
    ON DETALLE_PRESTAMO_MENSUAL (fecha_proceso, carrera, alumno,
                                 dias_atraso_devolucion, valor_multa);

BEGIN
    DBMS_STATS.GATHER_SCHEMA_STATS(ownname => USER);
END;
/

-- Plan de ejecución: DESPUÉS
EXPLAIN PLAN FOR
SELECT * FROM VW_RESUMEN_PRESTAMO_MENSUAL;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);