# 2026-11-13 · ms02-publicador y X-Usuario-Premium (AUD-170, AUD-168)

Rama: `feat/inf04/despliegue/ms02-publicador-y-premium`.

## ms02-publicador

- **Qué es:** ms02 (PR #3, AUD-170) escribe `HorarioMercadoCambiado` en su tabla `outbox`, y alguien tiene que llevarlo a RabbitMQ. Este contenedor nuevo, `ms02-publicador`, corre `python manage.py publicar_outbox` con la misma imagen que el web, igual que `ms09-publicador`.
- **Sin el entrypoint de ms02:** `entrypoint: []`, porque ese entrypoint corre `migrate` antes de cualquier comando. Dos `migrate` en paralelo sobre `bd_mercados` pueden chocar en el primer despliegue de la migración `0003`. Si el publicador arranca antes de que el web migre, el comando atrapa el error de base de datos y reintenta cada 5 s.
- **Credenciales:** usa `ms02.env` y `ms02.datos.env`. `RABBITMQ_URL_CRITICO` ya existe, porque inf05 tiene a ms02 entre los publicadores de `/critico`.
- **CD de ms02:** debe recrear `ms02` y `ms02-publicador` (PR aparte en ms02). Este compose tiene que estar en la VPS antes.

## X-Usuario-Premium

- **El cambio:** ms01 ya devolvía `X-Usuario-Premium` en `/auth/verificar`, pero inf01 no la reenviaba. Ahora sigue el mismo patrón que las otras tres:
  - `set $usuario_premium ""` por defecto;
  - `auth_request_set` desde la respuesta de ms01;
  - `proxy_set_header` hacia el servicio.

  Una cabecera que envíe el cliente nunca llega al servicio, y `/ws` la vacía.
- **Para qué sirve:** ms07 aplica `SoloPremium` a la watchlist y a las alertas cuando `ALERTAS_SOLO_PREMIUM=true` (Infisical `/ms07`). Sin la cabecera, esa política niega a todos (falla cerrado), así que este reenvío es requisito para activarla.

## Verificación

- `make calidad`: `docker compose config` válido, `nginx -t` correcto, shellcheck y `yamllint --strict` sin hallazgos.
- El servicio renderizado tiene `entrypoint: []`, el comando `publicar_outbox` y `mem_limit` de 128 MB.
