# 26-oct-2026 · Validación del JWT en inf01 y límites de autenticación

Rama: `feat/inf04/inf01/auth-request-y-limites` · S3-01 (HU-03 · RF-03) · PV-06.

## Decisiones

1. **`auth_request` contra `GET /auth/verificar` de ms01** (de las tres opciones de PV-06). Nginx open source no valida JWT; OpenResty cambiaría el servidor y validar en cada servicio repite el trabajo en 14 lenguajes/frameworks. Los servicios pueden además validar con el JWKS si lo necesitan.
2. **Caché de 30 s por token** (`proxy_cache` con clave `Authorization`, solo respuestas 204). Se ignoran `Cache-Control`/`Expires` de Spring Security, que pide no cachear. Riesgo aceptado: un token revocado puede valer hasta 30 s más (los tokens duran 15 min y aún no hay logout).
3. **Cabeceras `X-Usuario-*` siempre escritas por Nginx:** variables vacías por defecto a nivel de server y `auth_request_set` en las protegidas. Verificado con un servidor de eco: un `X-Usuario-Roles: ADMINISTRADOR` enviado por el cliente se reemplaza por el rol real del token.
4. **Límite `acciones_auth`** (30/min por IP, ráfaga 10) para registro, login y MFA; el general (20/s) dejaba probar miles de contraseñas. 30/min permite que un salón entero detrás del mismo NAT inicie sesión.
5. **`/api/auth/verificar` → 404 desde fuera**: solo lo usa la subpetición. `location /api/auth` sin barra cambió a `/api/auth/` (antes capturaba `/api/authxyz`).
6. **`instalar.sh` restaura la configuración anterior si `nginx -t` falla.** Antes, con `set -e`, el script se detenía antes del reload pero dejaba los archivos rotos instalados: el siguiente reload de cualquier origen habría tumbado Nginx.
7. **`instalar.sh` ya no genera secretos:** los escribe el rol `secretos_servicios` de inf05 desde Infisical.
8. **Calidad:** `docker compose config` y `nginx -t` (chequeos de los lenguajes) + shellcheck + yamllint, en `Makefile` y `calidad.yml`.

## Verificación

- `make calidad`: compose OK, `nginx -t` OK (nginx 1.28), shellcheck y yamllint sin hallazgos.
- Entorno local equivalente a la VPS (Nginx 1.28 en Docker con red del host, ms01 en 8101, ms08 simulado en 8108, PostgreSQL 17, Redis 7 y la imagen de producción del frontend en 8100): colección `postman/inf01-gateway` 15/15. Prueba de navegador del frontend (`make e2e` en FrontEnd) por este gateway: completa.

## Riesgos

- El Nginx de Ubuntu debe traer `ngx_http_auth_request_module` (los paquetes de Ubuntu lo incluyen). Si no, `nginx -t` falla en el CD y se restaura la configuración anterior sin cortar el servicio.
- Si ms01 está caído, toda ruta protegida responde 500.
