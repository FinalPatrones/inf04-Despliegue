## it1 · 2026-11-30T04:14:21.097Z

100 VUs (rampa 1m, sostenido 5m), 100 usuarios, pausa media 2 s, límite 5000 ms.

- Peticiones: 83730 · throughput 222.4 RPS · iteraciones 8363 · VUs máx. 100
- Tasa de error HTTP: 0.00 % · checks OK: 100.00 %

| Endpoint | n | Error | Prom. ms | p50 ms | p95 ms | p99 ms | Máx. ms | p95 ≤ límite |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| login | 100 | 0.00 % | 20 286 | 24 005 | 39 480 | 41 088 | 42 530 | NO cumple |
| usuarios_me | 8363 | 0.00 % | 81 | 15 | 497 | 987 | 4 466 | cumple |
| saldo | 8363 | 0.00 % | 8 | 4 | 21 | 51 | 800 | cumple |
| portafolio | 8363 | 0.00 % | 10 | 6 | 28 | 67 | 739 | cumple |
| cotizaciones | 8363 | 0.00 % | 10 | 3 | 34 | 183 | 338 | cumple |
| mercado | 8363 | 0.00 % | 422 | 362 | 1 111 | 1 363 | 2 545 | cumple |
| watchlist | 8363 | 0.00 % | 5 | 3 | 12 | 29 | 606 | cumple |
| ordenes | 8363 | 0.00 % | 13 | 6 | 34 | 100 | 1 969 | cumple |
| ordenes_pendientes | 8363 | 0.00 % | 9 | 5 | 29 | 61 | 316 | cumple |
| capacidad | 8363 | 0.00 % | 451 | 392 | 1 090 | 1 545 | 3 467 | cumple |
| previsualizar | 8363 | 0.00 % | 789 | 712 | 1 854 | 2 768 | 3 803 | cumple |
| **total** | 83730 | 0.00 % | 204 | 9 | 972 | 1 645 | 42 530 | cumple |

