## it2-login · 2026-11-30T04:19:03.234Z

Modo login: 100 VUs (rampa 1m, sostenido 30s), 100 usuarios, pausa media 2 s, límite 5000 ms.

- Peticiones: 100 · throughput 0.9 RPS · iteraciones 3398 · VUs máx. 100
- Tasa de error HTTP: 0.00 % · checks OK: 100.00 %

| Endpoint | n | Error | Prom. ms | p50 ms | p95 ms | p99 ms | Máx. ms | p95 ≤ límite |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| login | 100 | 0.00 % | 341 | 309 | 477 | 785 | 1 192 | cumple |
| usuarios_me | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| saldo | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| portafolio | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| cotizaciones | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| mercado | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| watchlist | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| ordenes | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| ordenes_pendientes | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| capacidad | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| previsualizar | 0 | 0.00 % | 0 | 0 | 0 | 0 | 0 | cumple |
| **total** | 100 | 0.00 % | 341 | 309 | 477 | 785 | 1 192 | cumple |

