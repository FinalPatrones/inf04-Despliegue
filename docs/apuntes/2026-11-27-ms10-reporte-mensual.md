# 2026-11-27 · ms10-reporte-mensual (HU-57)

Rama: `feat/inf04/despliegue/ms10-reporte-mensual`.

## Qué es

ms10 implementó el reporte mensual automático (HU-57): el comando `generar_reportes_mensuales`
arma el reporte del mes cerrado y lo envía por correo (vía ms08) a quienes lo activaron. Faltaba
quién lo dispare. Este contenedor nuevo, `ms10-reporte-mensual`, lo corre **el primer día de cada
mes a las 09:00 (hora de America/Bogota)**.

## Por qué un proceso y no un cron

Docker Compose no tiene cron, y la imagen de ms10 es `python:3.13-slim` (sin `cron` ni
`supercronic`). En lugar de tocar el Dockerfile de ms10, el temporizador vive en inf04 como un
script de la biblioteca estándar: `scripts/planificador-reporte-mensual.py`. Duerme hasta el
próximo día 1 a las 09:00, ejecuta el comando y repite. Es el mismo patrón que el resto de
procesos de larga vida del compose (publicadores, `ms02-planificador`): misma imagen que ms10,
`entrypoint: []` para no migrar, `command` propio.

- **Montaje:** el script se instala en `/srv/acciones-ud/despliegue/` (paso 2 de `instalar.sh`) y
  se monta de solo lectura en el contenedor. No va dentro de la imagen de ms10, así que ajustar el
  horario o la lógica no obliga a reconstruir ms10.
- **Robustez:** al arrancar recalcula el próximo día 1 (sobrevive a reinicios). El comando es
  idempotente por mes (`ultimo_periodo`), así que un doble disparo no reenvía.
- **Zona horaria:** `TZ=America/Bogota` hace que «las 09:00» sean hora de Colombia. Se cambia con
  `TZ` y `REPORTE_MENSUAL_HORA` (0–23) sin tocar código.

## Variables

- `MS01_URL=http://ms01:8080` — ms10 pide el contacto del usuario (`GET /interno/usuarios/{id}/contacto`).
- `MS08_URL=http://ms08:3000` — ms10 manda el correo (`POST /interno/envios`).
- `MS10_MIGRAR=0` — no migra (lo hace el web de ms10).
- El resto (base de datos, RabbitMQ) llega en `ms10.env` y `ms10.datos.env`.

## Despliegue

El CD de ms10 (o `scripts/instalar.sh` tras este PR) recrea `ms10-reporte-mensual` con la imagen
`acciones-ud/ms10:latest` ya existente. El script nuevo lo copia `instalar.sh`, que corre en cada
push a main de inf04.

Para probar sin esperar al día 1: `REPORTE_MENSUAL_AL_ARRANCAR=1` ejecuta una vez al iniciar, o
`docker exec acciones-ud-ms10 python manage.py generar_reportes_mensuales` directamente.

## Verificación

- `make calidad`: `docker compose config -q` válido (el servicio `ms10-reporte-mensual` aparece en
  `config --services`), `yamllint --strict` sin hallazgos (con finales de línea LF), `shellcheck`
  de `instalar.sh` sin hallazgos. El script Python compila con `py_compile`.
