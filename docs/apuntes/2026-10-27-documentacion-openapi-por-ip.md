# 27-oct-2026 · Documentación OpenAPI de los ms# por la IP pública

Rama: `feat/inf04/inf01/documentacion-por-ip` (desde `main`, `a572fc5`). Convención nueva en `repositorios/CLAUDE.md` §10. Va junto con `inf05-Ansible` (`feat/inf05/nginx/documentacion-por-ip`) y `ms01-IdentidadPerfil` (`feat/ms01/registro/datos-broker-y-verificacion`).

## Decisiones

1. **Snippet propio, `nginx/acciones-ud-docs.conf`**, instalado en `/etc/nginx/snippets/`. No va en `acciones-ud.conf` porque ese lo incluye el server del dominio, y la documentación **no debe salir por el dominio**. Lo incluye solo el server de la IP pública que escribe inf05 y, si `DOCS_OCULTAR_EN_IP=true` (Infisical `/compartidos`), nadie.
2. **Ruta pública `/msNN/docs/` → `127.0.0.1:81NN/docs/`** con `X-Forwarded-Prefix: /msNN`.
   - Solo se reenvía el prefijo `/docs/` del servicio, así que `/interno/*` no es alcanzable por aquí (probado también con `../`).
   - Se descartó `/docs/msNN/`: Spring antepone el prefijo a la ruta original y habría quedado `/docs/ms01/docs/…`.
3. **Todas las cabeceras van en la `location`** (`Host`, `X-Real-IP`, `X-Forwarded-*`). Con un `proxy_set_header` propio, Nginx no hereda los del server, y en modo TLS el server de la IP ni siquiera incluye `acciones-ud.conf`. `X-Forwarded-Port` hace falta para que las redirecciones conserven el puerto.
4. **`/docs/`** es un índice HTML mínimo con los servicios publicados (hoy, ms01).
5. **Límite `acciones_api`** también en la documentación.

## Qué más cambió

- `scripts/instalar.sh` instala el snippet y lo restaura si `nginx -t` falla, igual que las rutas.
- `Makefile` y `pruebas/servidor.conf`: el gateway local incluye la documentación para probarla (en la VPS solo la incluye el server de la IP).
- Colección Postman del gateway:
  - **registro actualizado al contrato nuevo de ms01:** cuerpo con los datos del bróker y paso `POST /api/auth/registro/verificar` antes del login. Con Twilio real se pasa `CODIGO_VERIFICACION=` además de `CODIGO=`;
  - 4 peticiones nuevas de documentación: índice, spec, UI con prefijo y "/ms01/ solo publica /docs/".

## Verificación

- `make calidad`: `docker compose config`, `nginx -t`, shellcheck y yamllint, sin errores. yamllint corrió desde un venv temporal porque no está instalado en este equipo.
- `make gateway` + `make integracion` contra ms01 (jar de la rama, PostgreSQL 17 y Redis 7 temporales) y ms08 simulado: 21 peticiones, 22 aserciones, **1 fallo: "Frontend en la raíz" (502)**, porque no se levantó el contenedor del frontend en 8100. No depende de este cambio.
- Con la plantilla de inf05 renderizada y estos snippets (`nginx -t` correcto en TLS, HTTP y oculto) se probó el enrutamiento por `Host` con curl:
  - por la IP, `/ms01/docs/openapi.json` responde 200 (por IPv4 y por IPv6);
  - por el dominio, nunca;
  - `/ms01/interno/…` no llega a ms01.

## Pendiente

- Agregar cada ms# a `acciones-ud-docs.conf` y al índice cuando publique su documentación (§10).
- "Try it out" desde la IP con TLS activo: el server de la IP redirige `/api` al dominio, así que la UI sirve para leer y no para ejecutar. Ejecutar desde la UI funciona en local o si el certificado aún no existe.
