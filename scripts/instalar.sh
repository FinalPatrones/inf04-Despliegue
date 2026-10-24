#!/usr/bin/env bash
# Instala en la VPS la configuración de inf04 (compose) e inf01 (Nginx).
# Es idempotente: lo ejecuta el workflow CD en cada push a main.
set -euo pipefail

ORIGEN="$(cd "$(dirname "$0")/.." && pwd)"
BASE=/srv/acciones-ud
NGINX_SITIO=/etc/nginx/sites-available/default

# 1. Carpetas del host (db15 logs, db16 backups, config y certs).
sudo mkdir -p "$BASE"/{config,certs,logs,backups,despliegue}
sudo chown "$USER":"$USER" "$BASE" "$BASE"/{config,certs,logs,backups,despliegue}
chmod 700 "$BASE/config"

# 2. Compose de inf04. La red de las bases es externa (también la crea inf05).
docker network inspect acciones-ud-datos >/dev/null 2>&1 || docker network create acciones-ud-datos
install -m 644 "$ORIGEN/docker-compose.yml" "$BASE/despliegue/docker-compose.yml"
docker compose -f "$BASE/despliegue/docker-compose.yml" config -q

# 3. Secretos que se generan una sola vez en la VPS (nunca en el repo).
generar() { head -c 48 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 50; }
for ms in ms02 ms05 ms09 ms10 ms12; do
  f="$BASE/config/$ms.env"
  [ -f "$f" ] || { echo "DJANGO_SECRET_KEY=$(generar)" > "$f"; chmod 600 "$f"; echo "Creado $f"; }
done
f="$BASE/config/ms11.env"
[ -f "$f" ] || { echo "SECRET_KEY_BASE=$(generar)$(generar)" > "$f"; chmod 600 "$f"; echo "Creado $f"; }

# 4. Nginx del host (inf01): zonas, rutas e include en el server por defecto.
sudo install -m 644 "$ORIGEN/nginx/acciones-ud-zonas.conf" /etc/nginx/conf.d/acciones-ud-zonas.conf
sudo install -m 644 "$ORIGEN/nginx/acciones-ud.conf" /etc/nginx/snippets/acciones-ud.conf
if ! sudo grep -q "include snippets/acciones-ud.conf;" "$NGINX_SITIO"; then
  sudo cp "$NGINX_SITIO" "$NGINX_SITIO.antes-acciones-ud"
  sudo sed -i '0,/server_name _;/s//server_name _;\n\n\tinclude snippets\/acciones-ud.conf;/' "$NGINX_SITIO"
  echo "Include agregado a $NGINX_SITIO (respaldo en $NGINX_SITIO.antes-acciones-ud)"
fi
sudo nginx -t
sudo systemctl reload nginx

# 5. Aplica cambios del compose a los servicios que ya tienen imagen.
for ms in $(docker compose -f "$BASE/despliegue/docker-compose.yml" config --services); do
  if docker image inspect "acciones-ud/$ms:latest" >/dev/null 2>&1; then
    docker compose -f "$BASE/despliegue/docker-compose.yml" up -d --no-deps "$ms"
  else
    echo "Sin imagen todavía: $ms (se crea en el primer CD de su repo)"
  fi
done
