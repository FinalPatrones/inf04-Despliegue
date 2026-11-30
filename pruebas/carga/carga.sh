#!/usr/bin/env bash
# S7-03 · Prueba de carga: VUS usuarios concurrentes con p95/p99 <= 5 s y USUARIOS registrados
# (AUD-185). Corre EN LA VPS contra la aplicación desplegada (inf01 → ms#) y la base existente.
#
#   make carga                       (desde inf04 en tu máquina: copia esta carpeta, la corre
#                                     en la VPS por SSH y trae resultados/)
#   pruebas/carga/carga.sh           (ya en la VPS)
#
# 1. Comprueba que no haya restos de una corrida anterior (residuos.sql en cada base, Redis).
# 2. Siembra USUARIOS inversionistas s703 en db01 (sembrar.sql; contraseña CLAVE, BCrypt 12).
# 3. Humo: 1 VU, una iteración; si algo no responde 200 se detiene antes de cargar.
# 4. Carga con k6 (grafana/k6 en Docker, red del host): VUS VUs, cada uno desde su propia IP de
#    loopback (127.0.1.<n>) para que el límite por IP de inf01 los trate como personas
#    distintas. Cada 5 s guarda CPU/memoria de los contenedores, load average y conexiones a db01.
# 5. Limpia (limpiar.sql y las claves de Redis) y vuelve a buscar residuos: todo debe dar 0. La
#    limpieza corre también si la prueba falla (trap), salvo con CONSERVAR=1.
#
# Sin bróker: los flujos no llegan a ms05 (ni a Alpaca sandbox) y la producción no se modifica.
# Las órdenes se previsualizan y no se crean: una orden creada, aunque quede en cola, deja
# eslabones en la cadena de auditoría con hash de ms09 que no se pueden borrar sin romper
# /auditoria/cadena/verificacion. El conteo de auditoria-* antes y después debe ser igual.
#
# Variables: VUS (100), USUARIOS (100), RAMPA (1m), DURACION (5m), PENSAR_S (2), LIMITE_MS (5000),
# ETIQUETA (it1; carpeta de resultados), MODO (completo; login = solo inicio de sesión), CLAVE (contraseña de los usuarios de prueba),
# CONSERVAR=1 (no limpia, para encadenar iteraciones), SOLO_LIMPIAR=1 (limpia y verifica),
# K6_IMAGEN (grafana/k6:1.0.0), BASE_URL (https://accionesud.online, resuelto a 127.0.0.1).
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
VUS="${VUS:-100}"
USUARIOS="${USUARIOS:-100}"
RAMPA="${RAMPA:-1m}"
DURACION="${DURACION:-5m}"
PENSAR_S="${PENSAR_S:-2}"
LIMITE_MS="${LIMITE_MS:-5000}"
ETIQUETA="${ETIQUETA:-it1}"
CLAVE="${CLAVE:-S703-Carga-2026!}"
K6_IMAGEN="${K6_IMAGEN:-grafana/k6:1.0.0}"
BASE_URL="${BASE_URL:-https://accionesud.online}"
MODO="${MODO:-completo}"
PREFIJO=00005703-0000-4000-8000-
RES="$AQUI/resultados/$ETIQUETA"
BASES=(bd_identidad bd_mercados bd_ordenes bd_ejecucion bd_portafolio bd_alertas bd_cumplimiento
       bd_reportes bd_suscripciones bd_asesoria)
DOCKER=(sudo docker)
PSQL=("${DOCKER[@]}" exec -i acciones-ud-db01 psql -U postgres -X -v ON_ERROR_STOP=1 -v "prefijo=$PREFIJO")
FALLAS=0

paso() { printf '\n== %s\n' "$*"; }
ok() { printf '   ok  %s\n' "$*"; }
falla() { printf '   FALLA %s\n' "$*"; FALLAS=$((FALLAS + 1)); }

(( VUS >= 1 && VUS <= 250 )) || { echo "VUS debe estar entre 1 y 250 (una IP 127.0.1.<n> por VU)"; exit 2; }

# Total de filas con la marca de la prueba en todas las bases de db01 y claves en Redis (db04, db05).
residuos() {
  local total=0 db salida n r claves
  for db in "${BASES[@]}"; do
    salida=$("${PSQL[@]}" -d "$db" -f - < "$AQUI/residuos.sql" 2>&1)
    grep -o 'residuo .*' <<<"$salida" | grep -v '^residuos ' | sed 's/^/      /' || true
    n=$(grep -o 'residuos [a-z_0-9]* [0-9]*' <<<"$salida" | awk '{print $3}')
    [[ -n "$n" ]] || { echo "      $db: $salida"; n=1; }
    total=$((total + n))
  done
  for r in db04 db05; do
    claves=$("${DOCKER[@]}" exec acciones-ud-$r sh -c \
      "redis-cli --no-auth-warning --scan --pattern '*${PREFIJO}*'; redis-cli --no-auth-warning --scan --pattern '*s703_*'" | wc -l)
    (( claves == 0 )) || echo "      redis $r: $claves claves"
    total=$((total + claves))
  done
  echo "$total"
}

auditoria() {
  # La variable se expande dentro del contenedor de db06, no aquí.
  # shellcheck disable=SC2016
  "${DOCKER[@]}" exec acciones-ud-db06 sh -c \
    'curl -s -u "elastic:$ELASTIC_PASSWORD" "localhost:9200/auditoria-*/_count"' \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["count"])' 2>/dev/null || echo "n/d"
}

limpiar() {
  paso "Limpieza: solo lo marcado s703 (id ${PREFIJO}… o correo s703_…@carga.accionesud.test)"
  "${PSQL[@]}" -d postgres -f - < "$AQUI/limpiar.sql" | sed 's/^/   /'
  local r
  for r in db04 db05; do
    "${DOCKER[@]}" exec acciones-ud-$r sh -c \
      "{ redis-cli --no-auth-warning --scan --pattern '*${PREFIJO}*'; redis-cli --no-auth-warning --scan --pattern '*s703_*'; } | xargs -r redis-cli --no-auth-warning del" >/dev/null
  done
  paso "Verificación de la limpieza (todas las bases de db01, Redis db04/db05)"
  local quedan
  quedan=$(residuos | tee /dev/stderr | tail -1)
  if [[ "$quedan" == 0 ]]; then ok "0 registros de la prueba en las 10 bases y en Redis"; else falla "quedan $quedan"; fi
  if [[ -n "${AUDITORIA_ANTES:-}" ]]; then
    local despues; despues=$(auditoria)
    if [[ "$despues" == "$AUDITORIA_ANTES" ]]; then ok "cadena de auditoría sin eslabones nuevos ($despues documentos)"
    else echo "   aviso auditoria-* pasó de $AUDITORIA_ANTES a $despues (revisar si son de la prueba o de usuarios reales)"; fi
  fi
  (( FALLAS == 0 )) || exit 1
}

if [[ "${SOLO_LIMPIAR:-0}" == 1 ]]; then limpiar; exit $(( FALLAS > 0 )); fi

paso "Antes de empezar (carga de la VPS: $(cut -d' ' -f1-3 /proc/loadavg), $(nproc) vCPU, $(free -m | awk '/Mem/{print $7}') MiB disponibles)"
previos=$(residuos | tail -1)
if [[ "$previos" == 0 ]]; then ok "sin restos de corridas anteriores"
else echo "   Hay $previos registros s703 de una corrida anterior: SOLO_LIMPIAR=1 $0"; exit 1; fi
AUDITORIA_ANTES=$(auditoria)
ok "auditoria-*: $AUDITORIA_ANTES documentos"
"${DOCKER[@]}" image inspect "$K6_IMAGEN" >/dev/null 2>&1 || "${DOCKER[@]}" pull -q "$K6_IMAGEN" >/dev/null
mkdir -p "$RES"

[[ "${CONSERVAR:-0}" == 1 ]] || trap limpiar EXIT

paso "Sembrando $USUARIOS usuarios registrados s703 en db01 (bd_identidad, bd_portafolio, bd_alertas)"
HASH=$(CLAVE="$CLAVE" python3 -c 'import bcrypt,os; print(bcrypt.hashpw(os.environ["CLAVE"].encode(), bcrypt.gensalt(12)).decode())')
"${PSQL[@]}" -d postgres -qAt -v "usuarios=$USUARIOS" -v "hash=$HASH" -f - < "$AQUI/sembrar.sql" | sed 's/^/   ok  /'

k6() {
  "${DOCKER[@]}" run --rm --name "s703-k6-$ETIQUETA-$$" --network host -u "$(id -u):$(id -g)" -v "$AQUI:/carga" \
    -e BASE_URL="$BASE_URL" -e USUARIOS="$USUARIOS" -e PENSAR_S="$PENSAR_S" -e LIMITE_MS="$LIMITE_MS" \
    -e CLAVE="$CLAVE" -e K6_NO_USAGE_REPORT=true "$@"
}

paso "Humo: 1 VU, 1 iteración"
mkdir -p "$AQUI/resultados/humo"
rm -f "$AQUI/resultados/humo/resumen.md"
k6 -e ETIQUETA=humo -e VUS=1 "$K6_IMAGEN" run -q --iterations 1 --vus 1 /carga/carga.js >/dev/null 2>&1 || true
if grep -q '| \*\*total\*\* | [0-9]* | 0.00 %' "$AQUI/resultados/humo/resumen.md"; then
  ok "todos los endpoints responden 200"
else
  cat "$AQUI/resultados/humo/resumen.md" 2>/dev/null || true
  falla "el humo no pasó: no se corre la carga"; exit 1
fi

muestrear() {
  echo "epoch,contenedor,cpu_pct,memoria" > "$RES/contenedores.csv"
  echo "epoch,load1,load5,load15,mem_usada_mib,mem_disponible_mib,swap_usada_mib,conexiones_db01" > "$RES/vps.csv"
  while :; do
    local t; t=$(date +%s)
    "${DOCKER[@]}" stats --no-stream --format "$t,{{.Name}},{{.CPUPerc}},{{.MemUsage}}" >> "$RES/contenedores.csv" 2>/dev/null || true
    echo "$t,$(cut -d' ' -f1-3 /proc/loadavg | tr ' ' ','),$(free -m | awk '/Mem/{m=$3","$7} /Swap/{s=$3} END{print m","s}'),$("${PSQL[@]}" -d postgres -qAtc 'select count(*) from pg_stat_activity' 2>/dev/null || echo)" >> "$RES/vps.csv"
    sleep 5
  done
}

paso "Carga $ETIQUETA: $VUS VUs (rampa $RAMPA, sostenido $DURACION), pausa media ${PENSAR_S} s, límite ${LIMITE_MS} ms"
INICIO=$(date -u +%FT%TZ)
LINEAS_NGINX=$(sudo cat /var/log/nginx/access.log 2>/dev/null | wc -l)
muestrear & MUESTREO=$!
vmstat -t 5 > "$RES/vmstat.txt" & VMSTAT=$!
set +e
k6 -e ETIQUETA="$ETIQUETA" -e VUS="$VUS" -e RAMPA="$RAMPA" -e DURACION="$DURACION" -e MODO="$MODO" "$K6_IMAGEN" run -q \
   --local-ips "127.0.1.1-127.0.1.$VUS" /carga/carga.js 2> "$RES/k6.log"
CODIGO_K6=$?
set -e
kill "$MUESTREO" "$VMSTAT" 2>/dev/null || true
wait 2>/dev/null || true
FIN=$(date -u +%FT%TZ)

paso "Recursos de la VPS en la ventana ($INICIO → $FIN)"
python3 - "$RES" <<'PY' | tee "$RES/recursos.md"
import csv, sys, collections, re
res = sys.argv[1]
cpu = collections.defaultdict(list); mem = collections.defaultdict(list)
for f in csv.DictReader(open(f"{res}/contenedores.csv")):
    try: cpu[f["contenedor"]].append(float(f["cpu_pct"].rstrip("%")))
    except ValueError: continue
    m = re.match(r"([\d.]+)(\w+)", f["memoria"])
    if m: mem[f["contenedor"]].append(float(m[1]) * {"KiB": 1/1024, "MiB": 1, "GiB": 1024}.get(m[2], 1))
v = list(csv.DictReader(open(f"{res}/vps.csv")))
num = lambda k: [float(x[k]) for x in v if x.get(k)]
print(f"- Muestras: {len(v)} (cada ~5 s) · load1 máx. {max(num('load1'), default=0):.2f} · "
      f"memoria disponible mín. {min(num('mem_disponible_mib'), default=0):.0f} MiB · "
      f"swap usada máx. {max(num('swap_usada_mib'), default=0):.0f} MiB · conexiones db01 máx. "
      f"{max(num('conexiones_db01'), default=0):.0f}")
print("\n| Contenedor | CPU prom. % | CPU máx. % | Memoria máx. MiB |\n|---|---:|---:|---:|")
for c in sorted(cpu, key=lambda c: -sum(cpu[c]) / len(cpu[c]))[:12]:
    print(f"| {c} | {sum(cpu[c]) / len(cpu[c]):.1f} | {max(cpu[c]):.1f} | {max(mem[c], default=0):.0f} |")
PY
awk 'NR>2 {us+=$13; sy+=$14; id+=$15; wa+=$16; st+=$17; n++} END {if (n) printf "- CPU de la VPS (vmstat, promedio): usuario %.0f %%, sistema %.0f %%, ociosa %.0f %%, espera E/S %.0f %%, robada %.0f %%\n", us/n, sy/n, id/n, wa/n, st/n}' \
  "$RES/vmstat.txt" | tee -a "$RES/recursos.md"
# Respuestas de inf01 a los VUs (127.0.1.x) en la ventana: 429 = límite por IP, 5xx = ms# o upstream.
sudo tail -n "+$((LINEAS_NGINX + 1))" /var/log/nginx/access.log 2>/dev/null | awk '$1 ~ /^127\.0\.1\./ {print $9}' \
  | sort | uniq -c | sort -rn | awk 'BEGIN{printf "- Códigos de inf01 para 127.0.1.x:"} {printf " %s×%s", $2, $1} END{print ""}' \
  | tee -a "$RES/recursos.md" || true

paso "Resultado"
cat "$RES/resumen.md"
if (( CODIGO_K6 == 0 )); then ok "umbrales de k6 cumplidos (p95 y p99 <= ${LIMITE_MS} ms, errores < 1 %)"
else falla "k6 terminó con código $CODIGO_K6 (umbral incumplido o error; ver $RES/k6.log)"; fi
(( FALLAS == 0 )) || exit 1
