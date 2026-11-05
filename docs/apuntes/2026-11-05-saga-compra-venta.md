# 2026-11-05 · Despliegue de la saga de compra y venta (Sprint 4)

- **`ms05-trabajador`**: nuevo servicio con la imagen de ms05 y `python manage.py trabajador`
  (cuentas en Alpaca, envío y seguimiento de órdenes, transferencias y publicación del outbox).
  Antes no corría ningún proceso que creara cuentas o publicara el outbox de ms05.
- **URLs internas**: ms04 recibe `MS02_URL`, `MS03_URL` y `MS06_URL`; ms06 recibe `MS01_URL` y
  `MS03_URL` (todas por la red `backend`).
- **Documentación por IP**: `/ms04/docs/` y `/ms06/docs/` con su enlace en el índice `/docs/`.
- Las rutas públicas `/api/ordenes`, `/api/fondos`, `/api/portafolio` y `/api/pyg` ya existían.

**Orden de despliegue:** inf05 (bindings de `FondosDepositados`/`FondosRetirados`) → inf04 (este
cambio) → ms06 → ms04 → ms05 (su CD recrea `ms05`, `ms05-consumidor` y `ms05-trabajador`; el
servicio debe existir en el compose antes) → FrontEnd.

Verificado: `make calidad` (compose válido, `nginx -t`, shellcheck, yamllint).
