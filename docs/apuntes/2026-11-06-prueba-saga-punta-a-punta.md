# 2026-11-06 · S4-12 · Prueba de punta a punta de la saga (AUD-154)

`make saga` (o `pruebas/saga/saga.sh`) levanta en contenedores locales PostgreSQL, Redis,
RabbitMQ (vhost `/critico`, exchange `acciones.eventos`, colas y bindings de la saga), ms04,
ms06 y ms05 (web, consumidor y trabajador con el **bróker simulado**). ms02 y ms03 se reemplazan
por un stub con el mercado abierto y precio fijo: no son parte de la saga y así la prueba no
depende del horario ni de Alpaca. Compila los repos hermanos (`REPOS`) y al final apaga todo.

## Qué verifica
1. Calentamiento (una orden sin medir: JVM y consumidores recién arrancados).
2. **RNF-02**: tres compras MARKET; la más lenta debe confirmar (EJECUTADA) en menos de 5 s.
3. Compra MARKET de 10 AAPL: PENDIENTE → ENVIADA → EN_EJECUCION → EJECUTADA.
4. Liquidación en ms06 por RabbitMQ: posición de 10 y saldo = 10 000 − valor − 2 %, reservado 0
   (se cobra el precio real del bróker y vuelve el margen de 5 %).
5. Venta MARKET de 4: quedan 6.
6. Compra sin fondos: 409 `FONDOS_INSUFICIENTES`.

## Resultados (6-nov, máquina con load average 10–21)
- Confirmación MARKET con el sistema caliente: 0,9 s – 1,6 s (máximo 1 560 ms < 5 000 ms).
  Tramos medidos: ms04 + reserva en ms06 ≈ 0,2 s; ENVIADA → EN_EJECUCION (outbox de ms04 cada
  500 ms + trabajador de ms05) ≈ 0,5–1,3 s; EN_EJECUCION → EJECUTADA < 0,1 s.
- La primera orden tras el arranque puede tardar 2–10 s según la carga (calentamiento): por eso
  no se mide; en producción los servicios ya están corriendo.
- `SAGA OK`.

## Problemas encontrados al armarla
- `docker build` sin DNS en esta red: el script construye ms05 con `--network host`.
- RabbitMQ se caía con `eacces` en `.erlang.cookie`: el healthcheck con `rabbitmq-diagnostics`
  corre como root y crea la cookie antes que el servidor. Se usa una prueba de puerto (`nc -z`).
  Montar archivos en `/etc/rabbitmq` también rompía el arranque: las definiciones se importan con
  `rabbitmqctl import_definitions`.

## Pendiente
Repetir contra la VPS con el mercado abierto y Alpaca sandbox (necesita la cuenta del bróker
creada por ms05 PR #4).

## SonarQube (PR #9)
"Using HTTP protocol is insecure" en `stub_mercado.py` (línea del servidor). Se marca con
`# NOSONAR` y su justificación: el stub solo corre en la red de Docker de la prueba local, imita a
ms02/ms03 que en la red backend también usan HTTP (el TLS termina en inf01) y servirlo por HTTPS
obligaría a ms04 y ms06 a confiar en un certificado de prueba.
