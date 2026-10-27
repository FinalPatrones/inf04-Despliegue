# Backlog — inf04 Despliegue (e inf01)

Tareas propias de este repositorio. Las globales y de interoperabilidad están en `ProyectoFinal/backlog.md`.

Estados: `[ ]` pendiente · `[~]` en curso · `[x]` hecho (con fecha).

## Hecho

- [x] 26-oct · `auth_request` a ms01 con caché, cabeceras `X-Usuario-*` y límite `acciones_auth` (S3-01, PV-06).
- [x] 26-oct · `instalar.sh` restaura Nginx si `nginx -t` falla; ya no genera secretos.
- [x] 26-oct · `Makefile`, `calidad.yml` y colección Postman del gateway.

## Pendiente

- [ ] TLS con Let's Encrypt cuando se autorice el dominio (`DOMINIO_PUBLICO` en Infisical; el server_name lo pone inf05).
- [ ] Mapear 500 de `auth_request` (ms01 caído) a 503 con un cuerpo JSON.
- [ ] Autenticación del handshake de `/ws` en ms13.
- [ ] Logs en db15 cuando se defina el formato con ms14.
