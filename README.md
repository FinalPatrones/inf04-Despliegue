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
                                               ├─ genera secretos faltantes en /srv/acciones-ud/config/msNN.env
                                               ├─ instala la configuración de Nginx, nginx -t y reload
                                               └─ recrea los servicios que ya tienen imagen
```

Las imágenes se construyen **en la VPS**: no hay registro de imágenes ni llaves SSH guardadas en GitHub.

### Puertos y salud

Cada servicio publica su puerto solo en `127.0.0.1`; la única entrada pública es Nginx (puerto 80).

| Servicio | Puerto local | Framework | Salud interna | Salud pública |
|---|---|---|---|---|
| ms01 | 8101 | Spring Boot | `/actuator/health` | `/salud/ms01` |
| ms02 | 8102 | Django | `/salud` | `/salud/ms02` |
| ms03 | 8103 | Gin | `/salud` | `/salud/ms03` |
| ms04 | 8104 | Spring Boot | `/actuator/health` | `/salud/ms04` |
| ms05 | 8105 | Django | `/salud` | `/salud/ms05` |
| ms06 | 8106 | Spring Boot | `/actuator/health` | `/salud/ms06` |
| ms07 | 8107 | Gin | `/salud` | `/salud/ms07` |
| ms08 | 8108 | NestJS | `/salud` | `/salud/ms08` |
| ms09 | 8109 | Django | `/salud` | `/salud/ms09` |
| ms10 | 8110 | Django | `/salud` | `/salud/ms10` |
| ms11 | 8111 | Rails | `/up` | `/salud/ms11` |
| ms12 | 8112 | Django | `/salud` | `/salud/ms12` |
| ms13 | 8113 | Gin | `/salud` | `/salud/ms13` |
| ms14 | 8114 | Mojolicious | `/salud` | `/salud/ms14` |
| frontend | 8100 | Angular + Nginx | `/salud` | `/salud/frontend` |

### Enrutamiento público (inf01)

`/api/<ruta>` llega al servicio como `/<ruta>`. Las rutas `/api/admin/<recurso>` se reparten por recurso (por ejemplo `/api/admin/usuarios` → ms01, `/api/admin/tuberia` → ms14). `/interno/*` responde 404. `/ws` va a ms13 con upgrade a WebSocket. Todo lo demás (`location /`, definido por inf05-Ansible) va al `frontend` en `127.0.0.1:8100`. Ver la tabla completa en [`nginx/acciones-ud.conf`](nginx/acciones-ud.conf).

### Secretos

Viven en `/srv/acciones-ud/config/msNN.env` (permisos 600), **nunca en el repo**. `instalar.sh` genera una sola vez `DJANGO_SECRET_KEY` (ms02, ms05, ms09, ms10, ms12) y `SECRET_KEY_BASE` (ms11). Para agregar una variable, editar el archivo en la VPS y relanzar el CD del servicio.

La conexión a las bases llega en un segundo archivo, `/srv/acciones-ud/config/msNN.datos.env`, que genera y mantiene el rol `bases_datos` de **inf05-Ansible** (no editarlo a mano). Trae, según lo que use cada servicio, `DATABASE_URL`, `JDBC_DATABASE_URL`, `POSTGRES_*`, `MONGO_URL`, `REDIS_CACHE_URL`, `REDIS_STATE_URL`, `RABBITMQ_*` y `RABBITMQ_URL_CRITICO` / `RABBITMQ_URL_SOPORTE`, con host `db01`, `db03`, `db04`, `db05` o `inf02` en la red `acciones-ud-datos`. El `frontend` no entra a esa red.

## Diferencias con el catálogo (temporales)

| Catálogo | Estado actual | Motivo |
|---|---|---|
| inf01 Nginx en un contenedor (red `edge`) | Nginx del host | El Nginx del host ya ocupa el puerto 80 y atiende a HolaMundo. |
| Redes `edge` / `backend` / `datos` | `acciones-ud-backend` y `acciones-ud-datos` (externa) | Sin `edge` porque Nginx corre en el host. Las bases (db01, db03, db04, db05) y RabbitMQ (inf02) las administra inf05-Ansible en su propio proyecto de Compose. |
| TLS con certificados en `/srv/acciones-ud/certs` | Solo HTTP | No hay dominio todavía; Let's Encrypt requiere uno. |
| Validación del JWT en el gateway | Sin validación en Nginx | PV-06 pendiente; ms01 aún no expone `/auth/verificar`. |
| Logs diarios en db15 | Logs de Docker (json-file, 10 MB × 3) | Se monta `/srv/acciones-ud/logs/{servicio}` al definir el formato de logs con ms14. |

## Operación

```bash
# Estado de los servicios en la VPS
docker compose -f /srv/acciones-ud/despliegue/docker-compose.yml ps

# Logs de un servicio
docker compose -f /srv/acciones-ud/despliegue/docker-compose.yml logs -f ms04

# Redesplegar un servicio sin push: Actions ▸ CD ▸ Run workflow en su repo
```
