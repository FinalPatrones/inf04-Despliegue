-- S7-03 · Busca la marca de la prueba en TODAS las tablas de la base conectada (carga.sh lo
-- corre en cada base de db01, antes de sembrar y después de limpiar). Revisa toda columna uuid,
-- json, jsonb, text o varchar: así también aparecería un residuo que llegara por eventos a otro
-- servicio (outbox, inbox, réplicas de ms09/ms10/ms12). Imprime "residuo <tabla>.<columna> <n>"
-- por cada coincidencia y al final "residuos <base> <total>".
\set ON_ERROR_STOP 1
SELECT set_config('s703.prefijo', :'prefijo', false) \gset

DO $$
DECLARE
    c record;
    n bigint;
    total bigint := 0;
    marca_id text := '%' || current_setting('s703.prefijo') || '%';
    marca_correo text := '%s703\_%@carga.accionesud.test%';
BEGIN
    FOR c IN
        SELECT col.table_schema AS esquema, col.table_name AS tabla, col.column_name AS columna
        FROM information_schema.columns col
        JOIN information_schema.tables t
          ON t.table_schema = col.table_schema AND t.table_name = col.table_name
        WHERE t.table_type = 'BASE TABLE'
          AND col.table_schema NOT IN ('pg_catalog', 'information_schema')
          AND col.data_type IN ('uuid', 'json', 'jsonb', 'text', 'character varying')
    LOOP
        EXECUTE format('SELECT count(*) FROM %I.%I WHERE %I::text LIKE $1 OR %I::text ILIKE $2',
                       c.esquema, c.tabla, c.columna, c.columna)
            INTO n USING marca_id, marca_correo;
        IF n > 0 THEN
            RAISE NOTICE 'residuo %.% %', c.tabla, c.columna, n;
            total := total + n;
        END IF;
    END LOOP;
    RAISE NOTICE 'residuos % %', current_database(), total;
END $$;
