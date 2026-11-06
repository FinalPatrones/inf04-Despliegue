#!/usr/bin/env bash
# S4-12 · Prueba de punta a punta de la saga y confirmación Market < 5 s.
#
#   pruebas/saga/saga.sh            (o `make saga` desde inf04)
#
# Compila ms04 y ms06, construye la imagen de ms05, levanta docker-compose.yml de esta
# carpeta, siembra un inversionista con USD 10 000 y cuenta activa en el bróker simulado,
# y recorre: compra MARKET → EJECUTADA (midiendo el tiempo), venta parcial, compra sin
# fondos (409) y el estado final del saldo y del portafolio. Al final apaga todo.
#
# Variables: REPOS (carpeta con ms04-Ordenes, ms05-Ejecucion y ms06-PortafolioFondos),
# LIMITE_MS (5000), CONSERVAR=1 para no apagar los contenedores al terminar.
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
REPOS="${REPOS:-$(cd "$AQUI/../../.." && pwd)}"
LIMITE_MS="${LIMITE_MS:-5000}"
COMPOSE=(docker compose -f "$AQUI/docker-compose.yml")
MS04=http://127.0.0.1:58104
MS06=http://127.0.0.1:58106
USUARIO=0b6e9f1c-1111-4c2a-9d7e-5b8a0c3d2e1f
FALLAS=0

paso() { printf '\n== %s\n' "$*"; }
ok() { printf '   ok  %s\n' "$*"; }
falla() { printf '   FALLA %s\n' "$*"; FALLAS=$((FALLAS + 1)); }
json() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
cabeceras=(-H "X-Usuario-Id: $USUARIO" -H "X-Usuario-Roles: INVERSIONISTA" -H "X-Usuario-Estado: ACTIVO"
           -H "Content-Type: application/json")
sql() { "${COMPOSE[@]}" exec -T db psql -U postgres -d "$1" -qAtc "$2" >/dev/null; }

apagar() { [[ "${CONSERVAR:-0}" == 1 ]] || "${COMPOSE[@]}" down -v --remove-orphans >/dev/null 2>&1 || true; }
trap apagar EXIT

paso "Compilando ms04 y ms06, imagen de ms05"
(cd "$REPOS/ms04-Ordenes" && ./mvnw -q -B -DskipTests package)
(cd "$REPOS/ms06-PortafolioFondos" && ./mvnw -q -B -DskipTests package)
export MS04_JAR MS06_JAR
jar() { local j; for j in "$1"/target/*.jar; do [[ "$j" == *plain* ]] || { echo "$j"; return; }; done; }
MS04_JAR="$(jar "$REPOS/ms04-Ordenes")"
MS06_JAR="$(jar "$REPOS/ms06-PortafolioFondos")"
docker build -q --network host -t acciones-ud/ms05:saga "$REPOS/ms05-Ejecucion" >/dev/null

paso "Levantando la saga (db, redis, rabbit, stub de ms02/ms03, ms04, ms05, ms06)"
"${COMPOSE[@]}" down -v --remove-orphans >/dev/null 2>&1 || true
"${COMPOSE[@]}" up -d --wait --wait-timeout 120 db redis rabbit stub >/dev/null
"${COMPOSE[@]}" cp "$AQUI/definiciones.json" rabbit:/tmp/definiciones.json >/dev/null
"${COMPOSE[@]}" exec -T rabbit rabbitmqctl -q import_definitions /tmp/definiciones.json >/dev/null
ok "inf02 con /critico, exchange acciones.eventos y colas de ms04, ms05 y ms06"
"${COMPOSE[@]}" up -d --wait --wait-timeout 300 >/dev/null
ok "servicios sanos"

paso "Sembrando: USD 10 000 en ms06 y cuenta ACTIVE en el bróker simulado (ms05)"
sql bd_portafolio "INSERT INTO cuenta_saldo (usuario_id, disponible, actualizada_en) VALUES ('$USUARIO', 10000, now())"
sql bd_ejecucion "INSERT INTO cuenta_broker (usuario_id, alpaca_account_id, estado, estado_alpaca, intentos,
  proximo_intento_en, ultimo_error, creado_en, actualizado_en)
  VALUES ('$USUARIO', gen_random_uuid(), 'ACTIVA', 'ACTIVE', 0, now(), '', now(), now())"
ok "sembrado"

# Crea una orden y espera un estado final. Imprime "estado milisegundos".
orden() {
  local cuerpo="$1" inicio fin id estado
  inicio=$(date +%s%3N)
  id=$(curl -sf "${cabeceras[@]}" -d "$cuerpo" "$MS04/ordenes" | json "d['id']")
  for _ in $(seq 1 100); do
    estado=$(curl -sf "${cabeceras[@]}" "$MS04/ordenes/$id" | json "d['estado']")
    case "$estado" in EJECUTADA|RECHAZADA|FALLIDA|CANCELADA) break ;; esac
    sleep 0.1
  done
  fin=$(date +%s%3N)
  echo "$estado $((fin - inicio)) $id"
}

paso "Calentamiento: una orden sin medir (JVM, conexiones y consumidores recién arrancados)"
read -r estado ms id <<<"$(orden '{"ticker":"MSFT","lado":"COMPRA","tipo":"MARKET","cantidad":1}')"
if [[ "$estado" == EJECUTADA ]]; then ok "EJECUTADA en ${ms} ms (arranque en frío, no cuenta)"; else falla "calentamiento: $estado"; fi
sql bd_portafolio "UPDATE cuenta_saldo SET disponible = 10000, reservado = 0 WHERE usuario_id = '$USUARIO'"

paso "Confirmación MARKET (RNF-02): tres órdenes de 1 MSFT, la más lenta < ${LIMITE_MS} ms"
maximo=0
for n in 1 2 3; do
  read -r estado ms id <<<"$(orden '{"ticker":"MSFT","lado":"COMPRA","tipo":"MARKET","cantidad":1}')"
  if [[ "$estado" == EJECUTADA ]]; then ok "orden $n EJECUTADA en ${ms} ms"; else falla "orden $n: $estado"; fi
  (( ms > maximo )) && maximo=$ms
done
if (( maximo < LIMITE_MS )); then ok "máximo ${maximo} ms (< ${LIMITE_MS} ms)"; else falla "máximo ${maximo} ms"; fi
sql bd_portafolio "UPDATE cuenta_saldo SET disponible = 10000, reservado = 0 WHERE usuario_id = '$USUARIO'"

paso "Compra MARKET de 10 AAPL (precio de referencia USD 200)"
read -r estado ms id <<<"$(orden '{"ticker":"AAPL","lado":"COMPRA","tipo":"MARKET","cantidad":10}')"
if [[ "$estado" == EJECUTADA ]]; then ok "EJECUTADA en ${ms} ms"; else falla "terminó en $estado"; fi
trans=$(curl -sf "${cabeceras[@]}" "$MS04/ordenes/$id/estados" | json "' → '.join(t['estadoNuevo'] for t in d['estados'])")
ok "historial: $trans"

paso "Liquidación en ms06 (eventos OrdenEjecutada por RabbitMQ)"
precio=$(curl -sf "${cabeceras[@]}" "$MS04/ordenes/$id" | json "d['precioPromedio']")
for _ in $(seq 1 50); do
  cantidad=$(curl -sf "${cabeceras[@]}" "$MS06/portafolio" | json "int(sum(p['cantidad'] for p in d['posiciones'] if p['ticker'] == 'AAPL'))")
  [[ "$cantidad" == 10 ]] && break; sleep 0.1
done
if [[ "$cantidad" == 10 ]]; then ok "posición de 10 AAPL a USD $precio"; else falla "posición: $cantidad"; fi
# Cobro real: 10 x precio de ejecución + 2 % de comisión; el resto de la reserva (con margen de 5 %) vuelve.
esperado=$(python3 -c "from decimal import Decimal as D, ROUND_HALF_UP as R; v=(D('10')*D('$precio')).quantize(D('0.01'),R); print(D('10000')-v-(v*D('0.02')).quantize(D('0.01'),R))")
saldo=$(curl -sf "${cabeceras[@]}" "$MS06/fondos/saldo" | json "f\"{d['disponible']:.2f} {d['reservado']:.2f}\"")
if [[ "$saldo" == "$esperado 0.00" ]]; then ok "saldo disponible $esperado (10000 − valor − 2 %), reservado 0"
else falla "saldo (disponible reservado): $saldo; se esperaba $esperado 0.00"; fi

paso "Venta MARKET de 4 AAPL"
read -r estado ms id <<<"$(orden '{"ticker":"AAPL","lado":"VENTA","tipo":"MARKET","cantidad":4}')"
if [[ "$estado" == EJECUTADA ]]; then ok "EJECUTADA en ${ms} ms"; else falla "venta terminó en $estado"; fi
for _ in $(seq 1 50); do
  cantidad=$(curl -sf "${cabeceras[@]}" "$MS06/portafolio" | json "int(sum(p['cantidad'] for p in d['posiciones'] if p['ticker'] == 'AAPL'))")
  [[ "$cantidad" == 6 ]] && break; sleep 0.1
done
if [[ "$cantidad" == 6 ]]; then ok "quedan 6 AAPL"; else falla "posición tras vender: $cantidad"; fi

paso "Compra sin fondos suficientes"
codigo=$(curl -s -o /dev/null -w '%{http_code}' "${cabeceras[@]}" \
  -d '{"ticker":"AAPL","lado":"COMPRA","tipo":"MARKET","cantidad":1000}' "$MS04/ordenes")
if [[ "$codigo" == 409 ]]; then ok "409 FONDOS_INSUFICIENTES"; else falla "respondió $codigo"; fi

paso "Resultado (carga de la máquina: $(cut -d' ' -f1-3 /proc/loadavg 2>/dev/null || echo n/d))"
if (( FALLAS == 0 )); then echo "   SAGA OK"; else echo "   $FALLAS falla(s)"; exit 1; fi
