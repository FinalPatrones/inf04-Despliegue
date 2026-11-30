# 2026-11-29 · S7-03 · Prueba de carga: 100 concurrentes ≤ 5 s y 100 registrados (AUD-185)

`make carga` (o `pruebas/carga/carga.sh` en la VPS) siembra 100 usuarios registrados en la base
existente (db01), corre k6 con 100 usuarios concurrentes contra la aplicación desplegada
(inf01 → ms#), mide p50/p95/p99, errores, throughput y los recursos de la VPS, y al final borra
lo sembrado y comprueba que no quedó nada.

> **Alcance acordado para esta historia:** 100 concurrentes con p95 y p99 ≤ 5 s y 100
> registrados. El cronograma (`Documentation/planeacion/cronograma.md`) la tenía como
> "1 500 concurrentes ≤ 2 s y 5 000 registrados"; esa meta queda fuera de esta medición y, con
> los resultados de abajo, la VPS actual (2 vCPU) no la alcanzaría.

## Configuración

| | |
|---|---|
| Herramienta | k6 v1.0.0 (`grafana/k6:1.0.0` en Docker, red del host), en la propia VPS |
| Destino | `https://accionesud.online` resuelto a `127.0.0.1`: TLS, Nginx (inf01), `auth_request` y los ms# reales |
| VPS | `acciones-ud-vps`: 2 vCPU, 7,7 GiB de RAM (≈ 3,5 GiB disponibles), 34 contenedores; sin límite de CPU por contenedor |
| Concurrencia | 100 VUs: rampa de 0 a 100 en 1 min, 5 min sostenidos, bajada de 15 s |
| Usuarios registrados | 100 (`s703_001…100@carga.accionesud.test`), un VU por usuario |
| IP de origen | cada VU sale de su propia IP de loopback (`--local-ips 127.0.1.1-127.0.1.100`): el límite por IP de inf01 (API 20 r/s ráfaga 40; login 30/min ráfaga 10) los trata como 100 personas distintas y no como un cliente. 0 respuestas 429 en todas las corridas |
| Recorrido por iteración | `POST /api/auth/login` (una vez por VU; se renueva a los 12 min o con un 401) y luego `GET /api/usuarios/me`, `/api/fondos/saldo`, `/api/portafolio`, `/api/cotizaciones?tickers=AAPL,MSFT,NVDA`, `/api/mercados/NASDAQ/estado`, `/api/watchlist`, `/api/ordenes`, `/api/ordenes/pendientes`, `/api/ordenes/capacidad?ticker=AAPL&tipo=MARKET` y `POST /api/ordenes/previsualizar` (compra MARKET de 1 AAPL) |
| Pausa entre iteraciones | `PENSAR_S` de media (uniforme entre 0,5× y 1,5×): 2 s en it1 y 10 s en it3 |
| Umbrales k6 | `http_req_duration` p95 y p99 ≤ 5 000 ms, `http_req_failed` < 1 %, checks > 99 %, y p95 ≤ 5 000 ms por endpoint |
| Fecha | 29-nov (domingo, 23:05–23:26 hora de Bogotá); NASDAQ cerrado |

**Datos sembrados** (`sembrar.sql`, sin outbox: no se publica ningún evento): en `bd_identidad`,
`usuario` con ACTIVO y el MFA exento (el login entrega el token sin código ni envío por ms08),
`usuario_rol` INVERSIONISTA y `perfil` premium un día (watchlist); en `bd_portafolio`,
`cuenta_saldo` con USD 10 000 y posiciones de 5 AAPL y 3 MSFT; en `bd_alertas`, 3 acciones en
`watchlist_accion`. Todo lleva la marca de la prueba: id `00005703-0000-4000-8000-<n>` y el
correo `s703_…@carga.accionesud.test` (`.test` nunca se entrega). La contraseña (variable
`CLAVE`) se hashea en la VPS con BCrypt costo 12, el mismo de ms01, para que el login cueste lo
mismo que uno real.

### Bróker y producción
- **No se usa el sandbox de Alpaca ni se toca ms05.** En la VPS ms05 tiene el bróker
  (`BROKER_EJECUCION_BACKEND`) global en Alpaca, así que un bróker simulado obligaría a
  cambiarlo para todos los usuarios. Se decidió no modificar producción y medir flujos que no
  llegan a ms05: ninguno de los endpoints de la carga lo llama. `GET /fondos/retiros/disponible`
  y el detalle de movimientos sí consultan al custodio (ms05 → Alpaca) y por eso quedan fuera.
- **Las órdenes se previsualizan, no se crean.** Una orden creada, aunque quede en cola por el
  mercado cerrado, publica `OrdenCreada`/`OrdenEstadoCambiado`, que el shovel `#` lleva a
  `/soporte` y ms09 encadena con hash en `auditoria-*` (db06). Esos eslabones no se pueden
  borrar sin romper `GET /auditoria/cadena/verificacion`, lo que contradice la limpieza
  obligatoria. `previsualizar` y `capacidad` recorren la misma validación síncrona de ms04
  (ms02 acción y mercado, ms03 precio, ms06 fondos, comisión) sin escribir ni publicar.
  **No se mide** la inserción de la orden, la reserva en ms06 ni la confirmación del bróker (esa
  la cubre la S4-12 con el bróker simulado: máximo 1,6 s).
- Otros cuidados: ms09 restringe y avisa al personal de cumplimiento con más de 10 órdenes en
  10 min por usuario (`RAFAGA_ORDENES`); sin órdenes creadas no aplica. ms08 no notifica nada del
  recorrido (no hay depósitos, retiros ni órdenes ejecutadas).

## Resultados por iteración

| Iteración | Perfil | Peticiones | RPS | Error | p50 | p95 | p99 | Prom. | Máx. | ≤ 5 s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---|
| **it1** | 100 VUs, pausa 2 s (estrés) | 83 730 | 222,4 | 0,00 % | 9 ms | 972 ms | 1 645 ms | 204 ms | 42 530 ms | **Total sí; login NO** |
| it2-login | 100 VUs, solo login (diagnóstico) | 100 | — | 0,00 % | 309 ms | 477 ms | 785 ms | 341 ms | 1 192 ms | Sí |
| it3-pausa10 | 100 VUs, pausa 10 s (ritmo humano) | 34 250 | 89,2 | 0,00 % | 3 ms | 27 ms | 80 ms | 9 ms | 823 ms | **Sí, todos** |

### it1 · 100 VUs, pausa media 2 s

Cada usuario hace ~2,2 peticiones/s sostenidas durante 5 min: un perfil mucho más intenso que el
de una persona y por eso es la medición de estrés de la historia.

| Endpoint | n | Error | Prom. ms | p50 ms | p95 ms | p99 ms | Máx. ms | p95 ≤ 5 s |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| login | 100 | 0,00 % | 20 286 | 24 005 | 39 480 | 41 088 | 42 530 | **NO** |
| usuarios_me | 8 363 | 0,00 % | 81 | 15 | 497 | 987 | 4 466 | sí |
| saldo | 8 363 | 0,00 % | 8 | 4 | 21 | 51 | 800 | sí |
| portafolio | 8 363 | 0,00 % | 10 | 6 | 28 | 67 | 739 | sí |
| cotizaciones | 8 363 | 0,00 % | 10 | 3 | 34 | 183 | 338 | sí |
| mercado | 8 363 | 0,00 % | 422 | 362 | 1 111 | 1 363 | 2 545 | sí |
| watchlist | 8 363 | 0,00 % | 5 | 3 | 12 | 29 | 606 | sí |
| ordenes | 8 363 | 0,00 % | 13 | 6 | 34 | 100 | 1 969 | sí |
| ordenes_pendientes | 8 363 | 0,00 % | 9 | 5 | 29 | 61 | 316 | sí |
| capacidad | 8 363 | 0,00 % | 451 | 392 | 1 090 | 1 545 | 3 467 | sí |
| previsualizar | 8 363 | 0,00 % | 789 | 712 | 1 854 | 2 768 | 3 803 | sí |
| **total** | 83 730 | 0,00 % | 204 | 9 | 972 | 1 645 | 42 530 | sí |

VPS: CPU 65 % usuario + 23 % sistema, **4 % ociosa**, load average máximo **33,4** en 2 vCPU,
sin espera de E/S ni CPU robada; memoria disponible mínima 3 GiB (sin presión) y 72
conexiones a db01. Contenedores con más CPU (promedio/máximo): ms02 38,6/70 %, ms04 23,7/50 %,
ms01 18,1/67 %, inf02 16,7/87 %, db01 15,3/29 %, ms06 14/34 %, db03 11/63 %, k6 8,5/18 %.
Resultado de k6: código 99 (umbral de login incumplido).

### it2-login · solo el login, sin el resto del tráfico

Los mismos 100 VUs y la misma rampa de 1 min, cada uno solo inicia sesión: p50 309 ms, p95
477 ms, p99 785 ms. La CPU quedó 57 % ociosa (ms01 28 % de promedio). El login **no** es lento
por sí mismo: en it1 llegó a 24–42 s porque la VPS estaba saturada (ver cuellos de botella).

### it3-pausa10 · 100 VUs, pausa media 10 s

| Endpoint | n | Error | Prom. ms | p50 ms | p95 ms | p99 ms | Máx. ms |
|---|---:|---:|---:|---:|---:|---:|---:|
| login | 100 | 0,00 % | 363 | 323 | 604 | 762 | 823 |
| usuarios_me | 3 415 | 0,00 % | 7 | 5 | 15 | 29 | 123 |
| saldo | 3 415 | 0,00 % | 2 | 2 | 5 | 10 | 72 |
| portafolio | 3 415 | 0,00 % | 3 | 2 | 6 | 13 | 88 |
| cotizaciones | 3 415 | 0,00 % | 8 | 2 | 11 | 183 | 473 |
| mercado | 3 415 | 0,00 % | 12 | 8 | 31 | 67 | 205 |
| watchlist | 3 415 | 0,00 % | 2 | 2 | 4 | 9 | 102 |
| ordenes | 3 415 | 0,00 % | 3 | 2 | 6 | 15 | 79 |
| ordenes_pendientes | 3 415 | 0,00 % | 3 | 2 | 6 | 11 | 41 |
| capacidad | 3 415 | 0,00 % | 17 | 13 | 38 | 75 | 243 |
| previsualizar | 3 415 | 0,00 % | 25 | 18 | 58 | 110 | 215 |
| **total** | 34 250 | 0,00 % | 9 | 3 | 27 | 80 | 823 |

VPS: 49 % ociosa, load average máximo 3,6. Con un ritmo de uso realista, 100 usuarios
concurrentes cumplen con amplio margen (p99 total 80 ms; el login p99 762 ms).

Los archivos de cada corrida están en `pruebas/carga/resultados/<iteración>/`: `resumen.md` y
`resumen.json` (k6), `recursos.md`, `contenedores.csv` (CPU/memoria por contenedor cada ~5 s),
`vps.csv` (load, memoria, swap, conexiones a db01) y `vmstat.txt`.

## Cuellos de botella

1. **CPU de la VPS (2 vCPU), el cuello principal.** Con 222 RPS la CPU llega al 96 % y el load
   average a 33: todo el sistema hace cola. No hay presión de memoria, de disco ni de red
   (espera de E/S 1 %, CPU robada 0 %). k6 corre en la misma VPS y le quita ~8 % de CPU, de modo
   que la medición es algo pesimista.
2. **Login de ms01 bajo saturación (no cumple en it1).** BCrypt costo 12 son ~300 ms de CPU
   continua por login. Solo, el p95 es 0,5 s (it2), pero compitiendo con el resto del tráfico
   cada hash recibe una fracción mínima de núcleo y el login sube a p50 24 s / p95 39 s. Es la
   operación más sensible a la falta de CPU y la primera que rompe el umbral.
3. **ms02 con 2 workers síncronos de gunicorn.** `GET /mercados/{codigo}/estado` calcula el
   horario en cada petición (consulta horarios y feriados, sin caché), y ms04 llama a ms02 en
   `capacidad` (acción) y en `previsualizar` (acción y estado del mercado). Son 4 llamadas a ms02
   por iteración (con `mercado` directo), ~89 por segundo en it1, contra 2 peticiones en
   paralelo. Esos dos endpoints de ms04 hacen además 5 llamadas a ms06 (comisión y validación de
   fondos), que explican su CPU (14 %). ms02 fue el
   contenedor con más CPU (39 % de promedio) y sus endpoints, los más lentos después del login:
   `mercado` p50 362 ms (8 ms en it3), `capacidad` 392 ms y `previsualizar` 712 ms (p99 2,8 s).
4. **Consumo de fondo de inf02 (RabbitMQ) y db03 (MongoDB).** Tienen picos de 80–94 % y 50–65 %
   de CPU incluso en it2, donde casi no hay tráfico de la prueba (ninguna petición publica
   eventos). Le quitan CPU a la aplicación en una máquina de 2 núcleos; vale revisar qué los
   ocupa (gestión de colas, shovel, índices).
5. **Base de datos y caché, sin problema.** db01 se mantuvo en 15–29 % de CPU con 72 conexiones;
   saldo, portafolio, órdenes y watchlist tienen p95 ≤ 34 ms incluso en it1. Las cotizaciones
   salen de la caché de 10 s de ms03 (db04): p50 3 ms, y el p99 ~180 ms corresponde a la
   consulta al proveedor cuando vence.
6. **Mensajería:** sin efecto en esta prueba (el recorrido no publica eventos).

### Acciones recomendadas (no aplicadas: la producción no se modificó en esta historia)

| # | Acción | Dónde | Efecto esperado |
|---|---|---|---|
| 1 | Subir ms02 a `--workers 3 --threads 4` (gthread) o más, y cachear el estado del mercado unos segundos (db04/db05 o en memoria; cambia como mucho en la apertura y el cierre) | ms02 (Dockerfile/compose) | Quitar la cola de `mercado`, `capacidad` y `previsualizar` |
| 2 | Cachear en ms04 la respuesta de ms02 (acción habilitada y estado) unos segundos | ms04 | ~2 llamadas HTTP menos por previsualización |
| 3 | Reservar CPU para ms01 frente al resto (`cpu_shares` más alto o `cpus` en los demás) y limitar los BCrypt en paralelo; evaluar bajar el costo a 11 (la mitad de CPU por login) con aval de seguridad | inf04 compose / ms01 | El login deja de ser el primero en degradarse |
| 4 | Pasar la VPS a 4 vCPU antes de apuntar a la meta del cronograma (1 500 concurrentes) | Azure (inf05) | Margen para estrés; con 2 vCPU it1 ya satura |
| 5 | Revisar el consumo de fondo de inf02 y db03 | inf02 / ms08 | Liberar CPU |
| 6 | Generar la carga desde otra máquina (con las IPs reales, configurando `limit_req` o una lista blanca para ellas) | prueba | Medición sin el ~8 % de CPU de k6 |

Para comparar después de cada ajuste: `make carga ETIQUETA=it4-<ajuste>` con el mismo perfil que
it1 (`PENSAR_S=2`).

## Limpieza

Cada corrida termina con `limpiar.sql` (borra solo lo marcado: `watchlist_accion`,
`suscripcion_usuario`, `reserva`, `movimiento`, `posicion`, `cuenta_saldo`, `outbox` de ms01 y
`usuario`, que arrastra en cascada roles, perfil, `refresh_token` de los logins y demás hijas)
y las claves de Redis (db04, db05) que tuvieran la marca. Luego `residuos.sql` recorre **todas**
las columnas uuid/json/jsonb/texto de **todas** las tablas de las 10 bases de db01, buscando el
prefijo del id y el correo de prueba, y también Redis. Además se compara el número de documentos
de `auditoria-*` (db06) antes y después.

| Corrida | Sembrado | Borrado | Residuos (10 bases + Redis) | `auditoria-*` antes → después |
|---|---|---|---|---|
| piloto (5 VUs, 20 s) | 100 usuarios, 100 cuentas, 200 posiciones, 300 watchlist | `DELETE` 300 watchlist, 200 posiciones, 100 cuentas, 100 usuarios (con sus hijas) | 0 | 619 → 619 |
| it1 | 100 usuarios, 100 cuentas, 300 watchlist (conteo del sembrado) | todo lo sembrado | 0 | 619 → 619 |
| it2-login | ídem | todo lo sembrado | 0 | 619 → 619 |
| it3-pausa10 | ídem | todo lo sembrado | 0 | 619 → 619 |

Antes de cada siembra se verificó también que hubiera 0 residuos (no quedaba nada de corridas
anteriores). No se borró ningún dato previo: todas las sentencias filtran por la marca. Quedan,
como en cualquier uso, las líneas de log de Nginx y de los ms# en db07/Loki (por ejemplo,
`accion=login-sin-mfa` de ms01), que son registros operativos con rotación propia.

## Cómo reproducirla

Requisitos: la llave SSH de la VPS. En la VPS se necesitan Docker, `python3-bcrypt` y acceso
sudo (ya están). No se instala nada más: k6 corre en un contenedor.

```bash
# Desde inf04 en tu máquina (copia pruebas/carga a /tmp/s703-carga, corre y trae resultados/)
make carga LLAVE=~/.ssh/acciones-ud ETIQUETA=it1                         # estrés: 100 VUs, pausa 2 s
make carga LLAVE=~/.ssh/acciones-ud ETIQUETA=it3-pausa10 PENSAR_S=10     # ritmo humano
make carga LLAVE=~/.ssh/acciones-ud ETIQUETA=prueba VUS=5 RAMPA=5s DURACION=20s   # piloto
make carga-limpiar LLAVE=~/.ssh/acciones-ud     # solo limpieza y verificación (corrida cortada)

# Directamente en la VPS
scp -r pruebas/carga ubuntu@172.195.105.49:/tmp/s703-carga
ssh ubuntu@172.195.105.49
ETIQUETA=it1 bash /tmp/s703-carga/carga.sh
MODO=login DURACION=30s ETIQUETA=it2-login bash /tmp/s703-carga/carga.sh   # diagnóstico del login
SOLO_LIMPIAR=1 bash /tmp/s703-carga/carga.sh
```

Variables de `carga.sh`: `VUS` (100), `USUARIOS` (100), `RAMPA` (1m), `DURACION` (5m),
`PENSAR_S` (2), `LIMITE_MS` (5000), `ETIQUETA`, `MODO` (`completo` o `login`), `CLAVE`,
`CONSERVAR=1` (no limpia, para encadenar corridas; después se corre `SOLO_LIMPIAR=1`),
`SOLO_LIMPIAR=1`, `K6_IMAGEN` y `BASE_URL`. La limpieza corre aunque la prueba falle (`trap`), y
el script se niega a sembrar si encuentra restos de una corrida anterior.

Archivos (`pruebas/carga/`): `carga.sh` (orquestador), `carga.js` (k6), `sembrar.sql`,
`limpiar.sql` y `residuos.sql`.

## Problemas encontrados al armarla
- goja (el motor de k6) no tiene `toLocaleString` con configuración regional: el separador de
  miles del resumen se arma a mano.
- Desde una sola IP, el límite por IP de inf01 habría convertido la prueba en una de
  `limit_req` (429). Se resolvió con `--local-ips` sobre 127.0.1.0/24, que en Linux sale por la
  interfaz de loopback sin configuración adicional.
