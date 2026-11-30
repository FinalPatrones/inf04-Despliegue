// S7-03 · Prueba de carga k6: VUS usuarios concurrentes con p95 y p99 <= LIMITE_MS (AUD-185).
// La corre carga.sh (grafana/k6 en Docker, red del host) contra inf01 en la VPS. Cada VU es un
// inversionista sembrado (s703_<nnn>, MFA exento) que inicia sesión y repite el recorrido de la
// app: perfil, saldo, portafolio, cotizaciones, mercado, watchlist, órdenes, capacidad y la
// previsualización de una compra MARKET. Las órdenes NO se crean: nada llega a ms05 ni al bróker.
// Cada VU sale de su propia IP de loopback (--local-ips de carga.sh), así el límite por IP de
// inf01 trata a los VUS como personas distintas y no como un solo cliente.
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE = __ENV.BASE_URL || 'https://accionesud.online';
const IP_DESTINO = __ENV.IP_DESTINO || '127.0.0.1';
const VUS = Number(__ENV.VUS || 100);
const USUARIOS = Number(__ENV.USUARIOS || 100);
const RAMPA = __ENV.RAMPA || '1m';
const DURACION = __ENV.DURACION || '5m';
const PENSAR_S = Number(__ENV.PENSAR_S || 2);
const LIMITE_MS = Number(__ENV.LIMITE_MS || 5000);
const CLAVE = __ENV.CLAVE || 'S703-Carga-2026!';
const ETIQUETA = __ENV.ETIQUETA || 'it1';
// completo: login + recorrido. login: cada VU solo inicia sesión y queda en espera (aísla el
// costo del login de ms01 del resto del tráfico; diagnóstico de la iteración 2).
const MODO = __ENV.MODO || 'completo';
const SALIDA = __ENV.SALIDA || `/carga/resultados/${ETIQUETA}`;
const HOST = BASE.replace(/^https?:\/\//, '').replace(/[/:].*$/, '');
// El access token dura 900 s: se renueva antes con un login nuevo.
const RENOVAR_MS = 12 * 60 * 1000;

const ENDPOINTS = ['login', 'usuarios_me', 'saldo', 'portafolio', 'cotizaciones', 'mercado',
  'watchlist', 'ordenes', 'ordenes_pendientes', 'capacidad', 'previsualizar'];

const umbrales = {
  http_req_duration: [`p(95)<=${LIMITE_MS}`, `p(99)<=${LIMITE_MS}`],
  http_req_failed: ['rate<0.01'],
  checks: ['rate>0.99'],
};
// Submétricas por endpoint: el resumen sale con p50/p95/p99 y errores de cada uno.
for (const e of ENDPOINTS) {
  umbrales[`http_req_duration{endpoint:${e}}`] = [`p(95)<=${LIMITE_MS}`];
  umbrales[`http_req_failed{endpoint:${e}}`] = ['rate<0.01'];
}

export const options = {
  hosts: { [HOST]: IP_DESTINO },
  scenarios: {
    usuarios: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: [
        { duration: RAMPA, target: VUS },
        { duration: DURACION, target: VUS },
        { duration: '15s', target: 0 },
      ],
      gracefulRampDown: '30s',
    },
  },
  thresholds: umbrales,
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
  userAgent: 'acciones-ud-s703-carga/1.0',
};

let token = null;
let emitidoEn = 0;

function correo() {
  const n = ((__VU - 1) % USUARIOS) + 1;
  return `s703_${String(n).padStart(3, '0')}@carga.accionesud.test`;
}

function iniciarSesion() {
  const r = http.post(`${BASE}/api/auth/login`, JSON.stringify({ correo: correo(), contrasena: CLAVE }), {
    headers: { 'Content-Type': 'application/json' },
    tags: { endpoint: 'login' },
  });
  const ok = check(r, { 'login 200 con token': (x) => x.status === 200 && !!x.json('accessToken') });
  token = ok ? r.json('accessToken') : null;
  emitidoEn = Date.now();
  return ok;
}

function pedir(metodo, ruta, endpoint, cuerpo) {
  const params = {
    headers: { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
    tags: { endpoint },
  };
  let r = http.request(metodo, `${BASE}${ruta}`, cuerpo ? JSON.stringify(cuerpo) : null, params);
  if (r.status === 401 && iniciarSesion()) {
    params.headers.Authorization = `Bearer ${token}`;
    r = http.request(metodo, `${BASE}${ruta}`, cuerpo ? JSON.stringify(cuerpo) : null, params);
  }
  check(r, { [`${endpoint} 200`]: (x) => x.status === 200 });
  return r;
}

export default function () {
  if (!token || Date.now() - emitidoEn > RENOVAR_MS) {
    if (!iniciarSesion()) {
      sleep(PENSAR_S);
      return;
    }
  }
  if (MODO === 'login') {
    sleep(PENSAR_S);
    return;
  }
  pedir('GET', '/api/usuarios/me', 'usuarios_me');
  pedir('GET', '/api/fondos/saldo', 'saldo');
  pedir('GET', '/api/portafolio', 'portafolio');
  pedir('GET', '/api/cotizaciones?tickers=AAPL,MSFT,NVDA', 'cotizaciones');
  pedir('GET', '/api/mercados/NASDAQ/estado', 'mercado');
  pedir('GET', '/api/watchlist', 'watchlist');
  pedir('GET', '/api/ordenes', 'ordenes');
  pedir('GET', '/api/ordenes/pendientes', 'ordenes_pendientes');
  pedir('GET', '/api/ordenes/capacidad?ticker=AAPL&tipo=MARKET', 'capacidad');
  pedir('POST', '/api/ordenes/previsualizar', 'previsualizar',
    { ticker: 'AAPL', lado: 'COMPRA', tipo: 'MARKET', cantidad: 1 });
  // Pausa del usuario entre pantallas: media PENSAR_S, entre 0,5 y 1,5 veces.
  sleep(PENSAR_S * (0.5 + Math.random()));
}

function ms(v) {
  // goja (el motor de k6) no tiene toLocaleString con configuración regional.
  return v === undefined ? 'n/d' : String(Math.round(v)).replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
}

function fila(nombre, d, f, umbral) {
  const v = d ? d.values : {};
  const err = f ? (f.values.rate * 100).toFixed(2) : 'n/d';
  return `| ${nombre} | ${d ? v.count ?? '' : ''} | ${err} % | ${ms(v.avg)} | ${ms(v.med)} | ${ms(v['p(95)'])} | `
    + `${ms(v['p(99)'])} | ${ms(v.max)} | ${umbral} |`;
}

export function handleSummary(data) {
  const m = data.metrics;
  const cumple = (k) => {
    const t = m[k] && m[k].thresholds;
    return t ? (Object.values(t).every((x) => x.ok) ? 'cumple' : 'NO cumple') : '';
  };
  const reqs = m.http_reqs.values;
  const lineas = [
    `## ${ETIQUETA} · ${new Date().toISOString()}`,
    '',
    `Modo ${MODO}: ${VUS} VUs (rampa ${RAMPA}, sostenido ${DURACION}), ${USUARIOS} usuarios, pausa media ${PENSAR_S} s, `
      + `límite ${LIMITE_MS} ms.`,
    '',
    `- Peticiones: ${reqs.count} · throughput ${reqs.rate.toFixed(1)} RPS · iteraciones `
      + `${m.iterations ? m.iterations.values.count : 0} · VUs máx. ${m.vus_max ? m.vus_max.values.max : VUS}`,
    `- Tasa de error HTTP: ${(m.http_req_failed.values.rate * 100).toFixed(2)} % · checks OK: `
      + `${(m.checks.values.rate * 100).toFixed(2)} %`,
    '',
    '| Endpoint | n | Error | Prom. ms | p50 ms | p95 ms | p99 ms | Máx. ms | p95 ≤ límite |',
    '|---|---:|---:|---:|---:|---:|---:|---:|---|',
  ];
  // http_req_duration no tiene count: se toma de http_reqs por endpoint si existe.
  for (const e of ENDPOINTS) {
    const d = m[`http_req_duration{endpoint:${e}}`];
    const f = m[`http_req_failed{endpoint:${e}}`];
    if (d && f) d.values.count = f.values.passes + f.values.fails;
    if (!d || !d.values.count) continue; // endpoint sin peticiones (MODO=login)
    lineas.push(fila(e, d, f, cumple(`http_req_duration{endpoint:${e}}`)));
  }
  const g = m.http_req_duration;
  g.values.count = reqs.count;
  lineas.push(fila('**total**', g, m.http_req_failed, cumple('http_req_duration')));
  lineas.push('');
  const md = lineas.join('\n') + '\n';
  return {
    stdout: md,
    [`${SALIDA}/resumen.md`]: md,
    [`${SALIDA}/resumen.json`]: JSON.stringify(data, null, 1),
  };
}
