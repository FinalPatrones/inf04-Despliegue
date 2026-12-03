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
# Planificador del reporte mensual de ms10 (HU-57): lo monta el servicio ms10-reporte-mensual.
install -m 644 "$ORIGEN/scripts/planificador-reporte-mensual.py" \
  "$BASE/despliegue/planificador-reporte-mensual.py"
docker compose -f "$BASE/despliegue/docker-compose.yml" config -q

# Los secretos de cada servicio (/srv/acciones-ud/config/msNN.env) los escribe
# inf05 (rol secretos_servicios) desde Infisical; este script ya no los genera.

# 3. Nginx del host (inf01): zonas, rutas e include en el server por defecto.
#    acciones-ud-docs.conf (documentación OpenAPI) solo lo incluye el server de la
#    IP pública que escribe inf05 (rol nginx), según DOCS_OCULTAR_EN_IP.
#    Si la configuración nueva no pasa nginx -t se restaura la anterior, para que
#    un reload posterior nunca cargue una configuración rota.
sudo install -d -m 700 -o www-data -g www-data /var/cache/nginx/acciones-auth
ZONAS=/etc/nginx/conf.d/acciones-ud-zonas.conf
RUTAS=/etc/nginx/snippets/acciones-ud.conf
DOCS=/etc/nginx/snippets/acciones-ud-docs.conf
for f in "$ZONAS" "$RUTAS" "$DOCS"; do
  if sudo test -f "$f"; then sudo cp "$f" "$f.anterior"; fi
done
sudo install -m 644 "$ORIGEN/nginx/acciones-ud-zonas.conf" "$ZONAS"
sudo install -m 644 "$ORIGEN/nginx/acciones-ud.conf" "$RUTAS"
sudo install -m 644 "$ORIGEN/nginx/acciones-ud-docs.conf" "$DOCS"
if ! sudo grep -q "include snippets/acciones-ud.conf;" "$NGINX_SITIO"; then
  sudo cp "$NGINX_SITIO" "$NGINX_SITIO.antes-acciones-ud"
  sudo sed -i '0,/server_name _;/s//server_name _;\n\n\tinclude snippets\/acciones-ud.conf;/' "$NGINX_SITIO"
  echo "Include agregado a $NGINX_SITIO (respaldo en $NGINX_SITIO.antes-acciones-ud)"
fi
if ! sudo nginx -t; then
  echo "nginx -t falló: se restaura la configuración anterior" >&2
  for f in "$ZONAS" "$RUTAS" "$DOCS"; do
    if sudo test -f "$f.anterior"; then sudo mv "$f.anterior" "$f"; fi
  done
  exit 1
fi
sudo rm -f "$ZONAS.anterior" "$RUTAS.anterior" "$DOCS.anterior"
sudo systemctl reload nginx

# 4. Aplica cambios del compose a los servicios que ya tienen imagen. Se mira la imagen
#    que declara cada servicio (no "acciones-ud/<servicio>"): los procesos que comparten la
#    imagen de su microservicio (consumidores, publicadores, ms10-reporte-mensual…) también
#    se crean aunque su nombre no coincida con el de la imagen.
COMPOSE_DESPLIEGUE="$BASE/despliegue/docker-compose.yml"
for ms in $(docker compose -f "$COMPOSE_DESPLIEGUE" config --services); do
  imagen=$(docker compose -f "$COMPOSE_DESPLIEGUE" config --images "$ms" | head -n 1)
  if [ -n "$imagen" ] && docker image inspect "$imagen" >/dev/null 2>&1; then
    docker compose -f "$COMPOSE_DESPLIEGUE" up -d --no-deps "$ms"
  else
    echo "Sin imagen todavía: $ms (${imagen:-sin imagen}; se crea en el primer CD de su repo)"
  fi
done
