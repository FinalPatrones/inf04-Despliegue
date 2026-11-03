# 02-nov-2026 · Documentación de ms03 en inf01

Rama: `feat/inf04/inf01/documentacion-ms03` (desde `main`).

- Se agregó `location ^~ /ms03/docs/` → `127.0.0.1:8103/docs/` con todas las cabeceras y `X-Forwarded-Prefix: /ms03`, igual que ms01 y ms08.
- El índice `/docs/` ahora enlaza ms01, ms03 y ms08.
- ms03 genera su especificación con `swaggest/openapi-go` y sirve Swagger UI embebido (`swgui/v5emb`). Arma sus enlaces con `X-Forwarded-Prefix`, que valida como una ruta simple. Ver `ms03-DatosMercado/docs/apuntes/2026-11-02-oauth2-alpaca-y-openapi.md`.

## Por qué hacía falta

En la VPS, `http://51.161.102.40/ms03/docs/` respondía 301 a `https://accionesud.online/ms03/docs/`. El *server* de la IP (rol `nginx` de inf05, ya en `main`) solo atiende lo que define este archivo; sin la entrada de ms03, la petición caía en su `location /`, que redirige al dominio. ms01 y ms08 sí respondían 200.

## Verificación

- `docker compose config`, `nginx -t` (nginx 1.28) y shellcheck correctos. `yamllint --strict` correcto, en contenedor (`cytopia/yamllint`).
- `make gateway` con ms03 local en 8103 (imagen del `Dockerfile` de ms03, `PROVEEDOR_COTIZACIONES=falso`):
  - `/docs/`, `/ms03/docs/`, `/ms03/docs/openapi.json` y `/ms03/docs/swagger-ui-bundle.js` responden 200;
  - la página de Swagger UI enlaza `/ms03/docs/openapi.json`, y el índice muestra "ms03 · Datos de Mercado";
  - `/ms03/cotizaciones/AAPL` y `/ms03/docs/../cotizaciones/AAPL` (con `--path-as-is`) no llegan a ms03: caen en la ruta del frontend (502 porque no estaba levantado).
