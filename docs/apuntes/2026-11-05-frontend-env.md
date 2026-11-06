# 2026-11-05 · frontend.env: valores públicos para el frontend

El frontend necesita `TELEGRAM_ACTIVO` y no estaba entre los servicios con secretos. No se agrega a `secretos_servicios`, porque recibiría `/compartidos` completo, con `SECRET_APP`. El rol escribe `frontend.env` solo con lo listado en `secretos_publicos_frontend` (inf05), e inf04 lo carga con `env_file`, `required: false`: sin el archivo, el frontend queda apagado por defecto.

Efecto del despliegue: agregar variables a `/compartidos` cambia el `.env` de todos los servicios y el rol los recrea.
