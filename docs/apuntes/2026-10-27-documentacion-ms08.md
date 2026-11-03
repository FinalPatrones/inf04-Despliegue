# 27-oct-2026 · Documentación de ms08 en inf01

Rama: `feat/inf04/inf01/documentacion-ms08` (desde `main`).

- Se agregó `location ^~ /ms08/docs/` → `127.0.0.1:8108/docs/`, con todas las cabeceras y `X-Forwarded-Prefix: /ms08`, igual que ms01.
- El índice `/docs/` ahora enlaza ms01 y ms08.

## Verificación

- `docker compose config`, `nginx -t` y shellcheck correctos. yamllint `--strict` correcto, corrido en contenedor (`cytopia/yamllint`) porque no está instalado en local.
- `make gateway` con ms08 local en 8108 (rama `feat/ms08/notificaciones/envio-correo-y-whatsapp`):
  - `/docs/`, `/ms08/docs/`, `/ms08/docs/openapi.json` y `/ms08/docs/swagger-ui-init.js` responden 200;
  - `/ms08/interno/envios/simulados` y `/ms08/docs/../interno/…` no llegan a ms08: caen en la ruta del frontend (502 porque no estaba levantado).
