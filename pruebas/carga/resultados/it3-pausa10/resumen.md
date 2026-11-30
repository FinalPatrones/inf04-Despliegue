## it3-pausa10 · 2026-11-30T04:26:12.847Z

Modo completo: 100 VUs (rampa 1m, sostenido 5m), 100 usuarios, pausa media 10 s, límite 5000 ms.

- Peticiones: 34250 · throughput 89.2 RPS · iteraciones 3415 · VUs máx. 100
- Tasa de error HTTP: 0.00 % · checks OK: 100.00 %

| Endpoint | n | Error | Prom. ms | p50 ms | p95 ms | p99 ms | Máx. ms | p95 ≤ límite |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| login | 100 | 0.00 % | 363 | 323 | 604 | 762 | 823 | cumple |
| usuarios_me | 3415 | 0.00 % | 7 | 5 | 15 | 29 | 123 | cumple |
| saldo | 3415 | 0.00 % | 2 | 2 | 5 | 10 | 72 | cumple |
| portafolio | 3415 | 0.00 % | 3 | 2 | 6 | 13 | 88 | cumple |
| cotizaciones | 3415 | 0.00 % | 8 | 2 | 11 | 183 | 473 | cumple |
| mercado | 3415 | 0.00 % | 12 | 8 | 31 | 67 | 205 | cumple |
| watchlist | 3415 | 0.00 % | 2 | 2 | 4 | 9 | 102 | cumple |
| ordenes | 3415 | 0.00 % | 3 | 2 | 6 | 15 | 79 | cumple |
| ordenes_pendientes | 3415 | 0.00 % | 3 | 2 | 6 | 11 | 41 | cumple |
| capacidad | 3415 | 0.00 % | 17 | 13 | 38 | 75 | 243 | cumple |
| previsualizar | 3415 | 0.00 % | 25 | 18 | 58 | 110 | 215 | cumple |
| **total** | 34250 | 0.00 % | 9 | 3 | 27 | 80 | 823 | cumple |

