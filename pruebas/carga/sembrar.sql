-- S7-03 · Sembrado de los usuarios registrados de la prueba de carga (carga.sh).
-- Sobre la base existente (db01), sin replicarla. Todo lo sembrado lleva la marca de la prueba:
--   id      00005703-0000-4000-8000-<n con 12 dígitos>   (prefijo :'prefijo')
--   correo  s703_<nnn>@carga.accionesud.test              (.test nunca se entrega)
-- Cada usuario: inversionista ACTIVO con el MFA exento (el login entrega el token sin código ni
-- envío por ms08), premium un día (watchlist), USD 10 000, 5 AAPL y 3 MSFT, y 3 acciones en
-- la watchlist. Es idempotente (ON CONFLICT DO NOTHING) y no publica eventos: los INSERT van
-- directo a las tablas, sin outbox, así que nada llega a inf02 ni a la cadena de auditoría.
-- Variables: usuarios (cantidad), hash (BCrypt de la contraseña, costo 12 como ms01), prefijo.
\set ON_ERROR_STOP 1

\connect bd_identidad
INSERT INTO usuario (id, correo, nombre, apellido, telefono, hash_contrasena, estado, creado_en,
                     actualizado_en, estado_cambiado_en, mfa_exento)
SELECT (:'prefijo' || lpad(i::text, 12, '0'))::uuid,
       format('s703_%s@carga.accionesud.test', lpad(i::text, 3, '0')),
       'S703', 'Carga ' || i, '+5730070' || lpad(i::text, 5, '0'), :'hash', 'ACTIVO',
       now(), now(), now(), true
FROM generate_series(1, :usuarios) AS i
ON CONFLICT DO NOTHING;

INSERT INTO usuario_rol (usuario_id, rol_codigo)
SELECT id, 'INVERSIONISTA' FROM usuario WHERE id::text LIKE :'prefijo' || '%'
ON CONFLICT DO NOTHING;

INSERT INTO perfil (usuario_id, nivel_codigo, premium_hasta, premium_actualizado_en, actualizado_en)
SELECT id, 'INTERMEDIO', now() + interval '1 day', now(), now()
FROM usuario WHERE id::text LIKE :'prefijo' || '%'
ON CONFLICT DO NOTHING;

SELECT 'bd_identidad usuarios s703: ' || count(*) FROM usuario WHERE id::text LIKE :'prefijo' || '%';

\connect bd_portafolio
INSERT INTO cuenta_saldo (usuario_id, disponible, actualizada_en)
SELECT (:'prefijo' || lpad(i::text, 12, '0'))::uuid, 10000, now()
FROM generate_series(1, :usuarios) AS i
ON CONFLICT DO NOTHING;

INSERT INTO posicion (usuario_id, ticker, mercado_codigo, cantidad, costo_promedio, actualizada_en)
SELECT c.usuario_id, p.ticker, 'NASDAQ', p.cantidad, p.costo, now()
FROM cuenta_saldo c
CROSS JOIN (VALUES ('AAPL', 5, 180.00), ('MSFT', 3, 400.00)) AS p (ticker, cantidad, costo)
WHERE c.usuario_id::text LIKE :'prefijo' || '%'
ON CONFLICT DO NOTHING;

SELECT 'bd_portafolio cuentas s703: ' || count(*) FROM cuenta_saldo WHERE usuario_id::text LIKE :'prefijo' || '%';

\connect bd_alertas
INSERT INTO watchlist_accion (usuario_id, ticker, agregada_en)
SELECT (:'prefijo' || lpad(i::text, 12, '0'))::uuid, t, now()
FROM generate_series(1, :usuarios) AS i
CROSS JOIN unnest(ARRAY['AAPL', 'MSFT', 'NVDA']) AS t
ON CONFLICT DO NOTHING;

SELECT 'bd_alertas watchlist s703: ' || count(*) FROM watchlist_accion WHERE usuario_id::text LIKE :'prefijo' || '%';
