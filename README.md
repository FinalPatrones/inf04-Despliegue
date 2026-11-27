# inf04 — Despliegue de Acciones UD

Infraestructura de despliegue de **Acciones UD**: el Docker Compose de los 14 microservicios y del frontend (inf04) y el enrutamiento de Nginx (inf01) en la VPS.

| Campo | Valor |
|---|---|
| ID | inf04 (Docker Engine y Compose) · inf01 (Nginx, API Gateway) |
| Servidor | VPS Ubuntu 26.04, IP pública `51.161.102.40` |
| Runner | Self-hosted de la organización, etiqueta `acciones-ud` |
| Ruta en la VPS | `/srv/acciones-ud/` |

## Qué hace

- Define en [`docker-compose.yml`](docker-compose.yml) cómo corre cada microservicio en la VPS: imagen, puerto, límites de memoria, variables de entorno y red `acciones-ud-backend`.
- Define en [`nginx/acciones-ud.conf`](nginx/acciones-ud.conf) la tabla de enrutamiento pública del catálogo (sección 6.2.1), con límite de peticiones por IP.
- Instala ambos en la VPS con [`scripts/instalar.sh`](scripts/instalar.sh), de forma idempotente, en cada push a `main`.

## Para qué lo hace

Para que **cada push a `main` de cualquier repo `msNN-*` quede desplegado sin intervención manual** (despliegue automático exigido en el DoD), con un único punto de entrada público y la configuración del servidor versionada en un repo en lugar de editada a mano.

## Cómo lo hace

### Flujo de despliegue

```
push a main (msNN-*) ──► GitHub Actions ──► runner self-hosted en la VPS (etiqueta acciones-ud)
                                               │
                                               ├─ docker build -t acciones-ud/msNN:latest .
                                               ├─ docker compose -f /srv/acciones-ud/despliegue/docker-compose.yml up -d --no-deps msNN
                                               └─ curl a la salud del servicio (falla el job si no responde)

push a main (inf04-Despliegue) ──► runner ──► scripts/instalar.sh
                                               ├─ carpetas /srv/acciones-ud/{config,certs,logs,backups,despliegue}
                                               ├─ copia docker-compose.yml y lo valida
                                               ├─ instala la configuración de Nginx; si nginx -t falla, restaura la anterior
                                               ├─ reload de Nginx
                                               └─ recrea los servicios que ya tienen imagen
```

Las imágenes se construyen **en la VPS**: no hay registro de imágenes ni llaves SSH guardadas en GitHub.

### Puertos y salud

Cada servicio publica su puerto solo en `127.0.0.1`; la única entrada pública es Nginx (puerto 80).

| Servicio | Puerto local | Framework | Salud interna | Salud pública |
|---|---|---|---|---|
| ms01 | 8101 | Spring Boot | `/actuator/health` | `/salud/ms01` |
| ms02 | 8102 | Django | `/salud` | `/salud/ms02` |
| ms02-publicador | — | Django (worker) | — (no HTTP) | — |
| ms03 | 8103 | Gin | `/salud` | `/salud/ms03` |
| ms04 | 8104 | Spring Boot | `/actuator/health` | `/salud/ms04` |
| ms05 | 8105 | Django | `/salud` | `/salud/ms05` |
| ms05-consumidor | — | Django (worker) | — (no HTTP) | — |
| ms06 | 8106 | Spring Boot | `/actuator/health` | `/salud/ms06` |
| ms07 | 8107 | Gin | `/salud` | `/salud/ms07` |
| ms08 | 8108 | NestJS | `/salud` | `/salud/ms08` |
| ms09 | 8109 | Django | `/salud` | `/salud/ms09` |
| ms09-consumidor | — | Django (worker) | — (no HTTP) | — |
| ms09-publicador | — | Django (worker) | — (no HTTP) | — |
| ms10 | 8110 | Django | `/salud` | `/salud/ms10` |
| ms11 | 8111 | Rails | `/up` | `/salud/ms11` |
| ms12 | 8112 | Django | `/salud` | `/salud/ms12` |
| ms13 | 8113 | Gin | `/salud` | `/salud/ms13` |
| ms14 | 8114 | Mojolicious | `/salud` | `/salud/ms14` |
| frontend | 8100 | Angular + Nginx | `/salud` | `/salud/frontend` |

### Workers de eventos (outbox/inbox, S3-03)

Algunos servicios corren, además del servidor web, un **proceso aparte que consume
eventos de RabbitMQ** (inf02). Es un contenedor extra que reutiliza la misma imagen del
servicio pero sobrescribe el `command`; no publica puerto porque no atiende HTTP, y se
reinicia con `unless-stopped`.

El primero es **`ms05-consumidor`**: misma imagen `acciones-ud/ms05:latest`, con
`command: ["python","manage.py","consumir_eventos"]`. Consume la cola `ms05.eventos`
(vhost `/critico`) y procesa `UsuarioRegistrado` de forma idempotente (tabla `inbox`).
Las migraciones (tablas `inbox`/`outbox` en db01) las aplica el servicio web `ms05` al
arrancar (`MS05_MIGRAR=1`), no el worker, para no correrlas en paralelo.

El CD de ms05 recrea ambos servicios en cada despliegue:

```bash
docker compose -f "$COMPOSE" up -d --no-deps ms05 ms05-consumidor
```

Operación:

```bash
# Logs del consumidor de eventos
docker compose -f /srv/acciones-ud/despliegue/docker-compose.yml logs -f ms05-consumidor
```

**`ms09-consumidor`** (S5-03) sigue el mismo patrón con la imagen `acciones-ud/ms09:latest`:
consume `ms09.eventos` (vhost `/soporte`, todos los eventos) y los registra en la cadena de
auditoría de db06 Elasticsearch. Debe correr **un solo** contenedor: es el único escritor de
la cadena de hashes.

**`ms02-publicador`** (S6-04, AUD-170) publica el outbox de ms02 (`HorarioMercadoCambiado`,
en db01 `bd_mercados`) en `/critico`, donde lo consume ms04 (pasa a En Revisión las órdenes en
cola); el Shovel lo copia a `/soporte` para ms08 y ms09. Usa el usuario `ms02` de inf02, que
ya publica en `/critico`. Corre **sin el entrypoint** de ms02 (`entrypoint: []`) para no
ejecutar `migrate` a la vez que el web; si la tabla `outbox` aún no existe, reintenta cada 5 s.

**`ms09-publicador`** (S5-16) publica el outbox de ms09 (`UsuarioRestringido` y
`RestriccionLevantada`, en db01 `bd_cumplimiento`) directo en `/critico`, con el usuario
`ms09` de inf02, que ya tiene permiso de escritura en `acciones.eventos` de ese vhost. El web
`ms09` aplica las migraciones al arrancar (`MS09_MIGRAR=1`). El CD de ms09 recrea `ms09`,
`ms09-consumidor` y `ms09-publicador`, así que este compose debe estar en la VPS antes del
primer despliegue de ms09 con el publicador.

Si RabbitMQ (inf02) está caído, el consumidor reintenta la conexión sin caerse y el
publicador del lado que emite deja los eventos esperando en su tabla `outbox`; se
publican al volver inf02. La guía completa del patrón está en el README de cada servicio
(por ejemplo, `ms05-Ejecucion/README.md`).

### Enrutamiento público (inf01)

`/api/<ruta>` llega al servicio como `/<ruta>`.

**Validación del JWT (PV-06):** toda ruta `/api/*` salvo las de autenticación hace `auth_request` a `GET /auth/verificar` de ms01 (respuesta 204 cacheada 30 s por token). Con token válido el servicio recibe `X-Usuario-Id`, `X-Usuario-Roles`, `X-Usuario-Estado` y `X-Usuario-Premium` (`true`/`false`, claim del JWT; desde el 13-nov, para la política premium de ms07); sin token, vencido o alterado, Nginx responde **401** sin llegar al servicio. Esas cabeceras siempre las escribe Nginx: lo que envíe el cliente se descarta (también en rutas públicas y en `/ws`). Son públicas solo `POST /api/auth/registro`, `/api/auth/login`, `/api/auth/mfa/verificar` (límite `acciones_auth`: 30/min por IP, ráfaga 10), el resto de `/api/auth/*` (ms01 valida su propio token), `/.well-known/jwks.json`, `/salud/*` y `/webhooks/*`. `/api/auth/verificar` responde 404 desde fuera. Un servicio puede confiar en `X-Usuario-*` porque solo es alcanzable por Nginx o por la red `backend`.

Las rutas `/api/admin/<recurso>` se reparten por recurso (por ejemplo `/api/admin/usuarios` → ms01, `/api/admin/tuberia` → ms14). `/interno/*` responde 404. `/ws` va a ms13 con upgrade a WebSocket. Todo lo demás (`location /`, definido por inf05-Ansible) va al `frontend` en `127.0.0.1:8100`. Ver la tabla completa en [`nginx/acciones-ud.conf`](nginx/acciones-ud.conf).

### Secretos

Viven en `/srv/acciones-ud/config/msNN.env` (permisos 600), **nunca en el repo**. Los escribe el rol `secretos_servicios` de **inf05-Ansible** desde Infisical (*DesarrolloAccionesUd*, Production): `SECRET_APP` y `DOMINIO_PUBLICO` de `/compartidos` para todos, con alias por framework (`DJANGO_SECRET_KEY`, `SECRET_KEY_BASE`, `MS01_MFA_PIMIENTA`), más lo de `/msNN`. Para agregar una variable se agrega en Infisical y se corre el workflow de Ansible; editar el archivo en la VPS no sirve porque se regenera. (Hasta el 26-oct `instalar.sh` generaba claves aleatorias; ya no.)

La conexión a las bases llega en un segundo archivo, `/srv/acciones-ud/config/msNN.datos.env`, que genera y mantiene el rol `bases_datos` de **inf05-Ansible** (no editarlo a mano). Trae, según lo que use cada servicio, `DATABASE_URL`, `JDBC_DATABASE_URL`, `POSTGRES_*`, `MONGO_URL`, `REDIS_CACHE_URL`, `REDIS_STATE_URL`, `RABBITMQ_*` y `RABBITMQ_URL_CRITICO` / `RABBITMQ_URL_SOPORTE`, con host `db01`, `db03`, `db04`, `db05` o `inf02` en la red `acciones-ud-datos`. El `frontend` no entra a esa red.

## Diferencias con el catálogo (temporales)

| Catálogo | Estado actual | Motivo |
|---|---|---|
| inf01 Nginx en un contenedor (red `edge`) | Nginx del host | El Nginx del host ya ocupa el puerto 80 y atiende a HolaMundo. |
| Redes `edge` / `backend` / `datos` | `acciones-ud-backend` y `acciones-ud-datos` (externa) | Sin `edge` porque Nginx corre en el host. Las bases (db01, db03, db04, db05) y RabbitMQ (inf02) las administra inf05-Ansible en su propio proyecto de Compose. |
| TLS con certificados en `/srv/acciones-ud/certs` | Solo HTTP | No hay dominio todavía; Let's Encrypt requiere uno. |
| Logs diarios en db15 | Logs de Docker (json-file, 10 MB × 3) | Se monta `/srv/acciones-ud/logs/{servicio}` al definir el formato de logs con ms14. |

## Calidad y pruebas

```bash
make calidad       # docker compose config + nginx -t (nginx:1.28 en Docker) + shellcheck + yamllint
make gateway       # inf01 local en :8099 con pruebas/servidor.conf, contra ms01 :8101, ms08 :8108 y frontend :8100
make integracion   # colección Postman del gateway (postman/inf01-gateway.postman_collection.json)
make gateway-parar
```

`make calidad` corre también en `.github/workflows/calidad.yml` en cada PR hacia `main`. Contra la VPS: `make integracion BASE_URL=http://51.161.102.40 CODIGO=NNNNNN` (con Twilio real no hay buzón: el código es el que llega por WhatsApp; el `telefono` del entorno debe ser un número unido al sandbox).

## Operación

```bash
# Estado de los servicios en la VPS
docker compose -f /srv/acciones-ud/despliegue/docker-compose.yml ps

# Logs de un servicio
docker compose -f /srv/acciones-ud/despliegue/docker-compose.yml logs -f ms04

# Redesplegar un servicio sin push: Actions ▸ CD ▸ Run workflow en su repo
```


## Prueba de punta a punta de la saga (S4-12)

`make saga` compila ms04 y ms06, construye ms05 y levanta la saga en contenedores locales con el
bróker simulado; verifica compra, liquidación, venta, rechazo y que la confirmación MARKET tarde
menos de 5 s (RNF-02). Ver `docs/apuntes/2026-11-06-prueba-saga-punta-a-punta.md`.

## Licencia

Software propietario. © 2026 Daniel Mateo Ballesteros Molina, Carlos Alberto Barriga Gamez, Laura Culma y Alejandro Nuñez. Todos los derechos reservados.

No se permite usar, copiar, modificar, distribuir ni desplegar este código sin autorización escrita de los titulares. El docente y los evaluadores de la Universidad Distrital pueden consultarlo y ejecutarlo para revisarlo y calificarlo. Las dependencias de terceros conservan sus propias licencias. Las condiciones completas están en [`LICENSE`](LICENSE).
