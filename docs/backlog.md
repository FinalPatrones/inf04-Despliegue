# Backlog — inf04 Despliegue (e inf01)

Tareas propias de este repositorio. Las globales y de interoperabilidad están en `ProyectoFinal/backlog.md`.

Estados: `[ ]` pendiente · `[~]` en curso · `[x]` hecho (con fecha).

## Hecho

- [x] 29-nov · **S7-03 · Prueba de carga (AUD-185):** `make carga` / `pruebas/carga/carga.sh` (k6 en la VPS, 100 VUs con una IP de loopback cada uno, 100 usuarios `s703` sembrados en db01, limpieza y verificación en las 10 bases, Redis y `auditoria-*`). Estrés (pausa 2 s): 0 % de errores, p95 972 ms y p99 1,6 s en total, pero el login no cumple (p95 39 s) por la CPU saturada; con pausa de 10 s cumple todo (p99 80 ms). Rama `test/inf04/carga/s703`. Apunte `2026-11-29-prueba-carga-s703.md`.
- [x] 27-nov · **Reporte mensual de ms10 (HU-57):** contenedor `ms10-reporte-mensual` que corre el primer día de cada mes a las 09:00 (`TZ=America/Bogota`) `generar_reportes_mensuales`. Compose no tiene cron, así que el temporizador es `scripts/planificador-reporte-mensual.py` (stdlib, montado desde `/srv/acciones-ud/despliegue`). `MS01_URL` (contacto) y `MS08_URL` (envío), `MS10_MIGRAR=0`. Rama `feat/inf04/despliegue/ms10-reporte-mensual`. Apunte `2026-11-27-ms10-reporte-mensual.md`.
- [x] 15-nov · `ms02-planificador-1` y `-2` (S5-07, AUD-162): `python manage.py planificador` con líder único por `lock:scheduler-mercados` en db05; sin entrypoint de migraciones, 128 MB, `stop_grace_period: 15s`. Probado con 2 réplicas reales (ver ms02 `docs/apuntes/2026-11-15-planificador-dos-replicas.md`). Rama `feat/inf04/mercados/ms02-planificador`.
- [x] 15-nov · ms14: volumen db22 (`acciones-ud-ms14-estado`) y `MS14_ESTADO` para el estado y el outbox de `AlarmaTecnica` (AUD-207). Rama `feat/inf04/despliegue/ms14-estado-db22`.
- [x] 15-nov · ms12 (escenario 6): `MS01_URL`, `MS04_URL` y `MS12_MIGRAR=1` en el web y el servicio `ms12-publicador` (outbox de `OrdenFirmada`). Rama `feat/inf04/despliegue/ms12-asesoria`.
- [x] 13-nov · **AUD-170/AUD-168:** contenedor `ms02-publicador` (outbox de ms02 a `/critico`: `HorarioMercadoCambiado`) y reenvío de `X-Usuario-Premium` desde `/auth/verificar` de ms01 a los servicios (política premium de ms07). Rama `feat/inf04/despliegue/ms02-publicador-y-premium`. Apunte `2026-11-13-ms02-publicador-y-premium.md`.
- [x] 13-nov · **AUD-167:** `ms11-publicador` (outbox de ms11 a `/critico`), `RAILS_DB_PREPARE=true` en ms11 (bd_suscripciones ya existe) y `/ms11/docs/` en la documentación por IP. Rama `feat/inf04/despliegue/ms11-stripe`.
- [x] 12-nov · **AUD-174:** contenedor `ms10-consumidor` (proyecta `ms10.eventos` en `bd_reportes`, `MS10_MIGRAR=0`) y `/ms10/docs/` en la documentación por IP. Rama `feat/inf04/despliegue/ms10-consumidor`.
- [x] 12-nov · ms14 monta db15 (`/srv/acciones-ud/logs`) en solo lectura; los archivos diarios los escribe el timer `acciones-ud-logs-diarios` de inf05 (AUD-176). Rama `feat/inf04/despliegue/ms14-lee-db15`.
- [x] 12-nov · `ms09-publicador` (outbox de ms09 a `/critico`: `UsuarioRestringido` y `RestriccionLevantada`, S5-16) y `MS09_MIGRAR=1` en el web de ms09.
- [x] 05-nov · `MS01_URL` en ms08, para que el bot de Telegram complete la vinculación con ms01.
- [x] 05-nov · El servicio `frontend` carga `frontend.env` (solo valores públicos, como `TELEGRAM_ACTIVO`). Apunte `2026-11-05-frontend-env.md`.
- [x] 27-oct · Documentación OpenAPI por la IP pública: `nginx/acciones-ud-docs.conf` (`/ms01/docs/`, índice `/docs/`), instalada por `instalar.sh`; colección del gateway con el registro nuevo de ms01 (verificación del teléfono).
- [x] 26-oct · `auth_request` a ms01 con caché, cabeceras `X-Usuario-*` y límite `acciones_auth` (S3-01, PV-06).
- [x] 26-oct · `instalar.sh` restaura Nginx si `nginx -t` falla; ya no genera secretos.
- [x] 26-oct · `Makefile`, `calidad.yml` y colección Postman del gateway.
- [x] 02-nov · Documentación de ms03 publicada en `/ms03/docs/` y enlazada en el índice (rama `feat/inf04/inf01/documentacion-ms03`). Apunte `2026-11-02-documentacion-ms03.md`.

## Pendiente

- [ ] S7-03: ms02 con más workers (gthread) y caché del estado del mercado; caché de ms02 en ms04; prioridad de CPU para ms01 (login); VPS de 4 vCPU antes de la meta de 1 500 concurrentes. Repetir `make carga ETIQUETA=it4-<ajuste>` (ver apunte `2026-11-29-prueba-carga-s703.md`).
- [x] 27-oct · `/ms08/docs/` en `acciones-ud-docs.conf` y enlace en el índice `/docs/`.
- [ ] Sumar a `acciones-ud-docs.conf` cada ms# que publique su documentación (convención §10); van ms01 y ms08.
- [ ] TLS con Let's Encrypt cuando se autorice el dominio (`DOMINIO_PUBLICO` en Infisical; el server_name lo pone inf05).
- [ ] Mapear 500 de `auth_request` (ms01 caído) a 503 con un cuerpo JSON.
- [ ] Autenticación del handshake de `/ws` en ms13.
- [x] 12-nov · Logs en db15: los genera inf05 (timer horario desde la salida de Docker) y ms14 los monta en solo lectura.
