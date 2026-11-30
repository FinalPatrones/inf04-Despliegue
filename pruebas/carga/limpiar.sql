-- S7-03 · Limpieza de la prueba de carga (carga.sh). Borra SOLO lo que tiene la marca de la
-- prueba (id con el prefijo :'prefijo' o correo s703_…@carga.accionesud.test); los datos previos
-- no se tocan. El orden respeta las llaves foráneas. Después carga.sh corre residuos.sql en todas
-- las bases para comprobar que no quedó nada (también en tablas que la prueba no debería tocar).
\set ON_ERROR_STOP 1

\connect bd_alertas
DELETE FROM watchlist_accion WHERE usuario_id::text LIKE :'prefijo' || '%';
DELETE FROM suscripcion_usuario WHERE usuario_id::text LIKE :'prefijo' || '%';

\connect bd_portafolio
-- reserva y movimiento solo existirían si alguien creó órdenes o depósitos con estos usuarios.
DELETE FROM reserva WHERE usuario_id::text LIKE :'prefijo' || '%';
DELETE FROM movimiento WHERE usuario_id::text LIKE :'prefijo' || '%';
DELETE FROM posicion WHERE usuario_id::text LIKE :'prefijo' || '%';
DELETE FROM cuenta_saldo WHERE usuario_id::text LIKE :'prefijo' || '%';

\connect bd_identidad
-- usuario arrastra por ON DELETE CASCADE: usuario_rol, perfil, refresh_token (los logins),
-- preferencias, intereses y demás hijas.
DELETE FROM outbox WHERE agregado_id::text LIKE :'prefijo' || '%';
DELETE FROM usuario
WHERE id::text LIKE :'prefijo' || '%'
   OR lower(correo) LIKE 's703\_%@carga.accionesud.test';
