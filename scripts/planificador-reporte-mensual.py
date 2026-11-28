#!/usr/bin/env python3
"""Planificador del reporte mensual de ms10 (HU-57).

Docker Compose no tiene cron, así que este proceso de larga vida hace de temporizador:
duerme hasta el primer día de cada mes a las 09:00 (hora local del contenedor, TZ) y
entonces ejecuta `python manage.py generar_reportes_mensuales` de ms10, que arma el
reporte del mes ya cerrado y lo envía por correo (vía ms08) a quienes lo activaron.

Vive en inf04 y se monta en un contenedor con la imagen de ms10. Solo usa la biblioteca
estándar (la imagen de ms10 es python:3.13-slim, sin cron ni paquetes extra).

Robustez:
- Al arrancar calcula el próximo día 1 a las 09:00; si el contenedor se reinicia, se
  reagenda sin perder el siguiente disparo.
- El comando de ms10 es idempotente por mes (marca `ultimo_periodo`): si por un reinicio
  llegara a correr dos veces el mismo mes, no reenvía.
- Si una ejecución falla, se registra y se continúa con el siguiente mes; el proceso no
  muere (restart: unless-stopped lo reinicia igual si el intérprete cayera).

Configuración (variables de entorno):
- TZ: zona horaria que define qué es "las 09:00" (por defecto la del contenedor).
- REPORTE_MENSUAL_HORA: hora del disparo, 0–23 (por defecto 9).
- REPORTE_MENSUAL_AL_ARRANCAR=1: ejecuta una vez al iniciar (útil para probar el despliegue).
"""

import os
import subprocess
import sys
import time
from datetime import datetime, timedelta

HORA = int(os.environ.get("REPORTE_MENSUAL_HORA", "9"))
COMANDO = [sys.executable, "manage.py", "generar_reportes_mensuales"]


def log(mensaje):
    print(f"{datetime.now().isoformat(timespec='seconds')} planificador-reporte-mensual: {mensaje}",
          flush=True)


def primer_dia_siguiente_mes(ahora):
    """Primer día del mes siguiente a las HORA:00:00, en la hora local de `ahora`."""
    anio, mes = (ahora.year + 1, 1) if ahora.month == 12 else (ahora.year, ahora.month + 1)
    return ahora.replace(year=anio, month=mes, day=1, hour=HORA, minute=0, second=0, microsecond=0)


def proximo_disparo(ahora):
    """El próximo día 1 a las HORA:00. Si hoy es día 1 y aún no dan las HORA, es hoy."""
    hoy_objetivo = ahora.replace(day=1, hour=HORA, minute=0, second=0, microsecond=0)
    if ahora.day == 1 and ahora < hoy_objetivo:
        return hoy_objetivo
    return primer_dia_siguiente_mes(ahora)


def ejecutar():
    log("ejecutando generar_reportes_mensuales")
    try:
        completado = subprocess.run(COMANDO, check=False)  # noqa: S603 (comando fijo)
        log(f"generar_reportes_mensuales terminó con código {completado.returncode}")
    except OSError as exc:
        log(f"no se pudo ejecutar el comando: {exc}")


def main():
    if os.environ.get("REPORTE_MENSUAL_AL_ARRANCAR") == "1":
        ejecutar()
    while True:
        ahora = datetime.now().astimezone()
        objetivo = proximo_disparo(ahora)
        espera = (objetivo - ahora).total_seconds()
        log(f"próximo envío: {objetivo.isoformat()} (en {espera / 3600:.1f} h)")
        # Dormir en tramos para no depender de un único sleep muy largo (hasta ~31 días).
        while espera > 0:
            time.sleep(min(espera, 3600))
            espera = (objetivo - datetime.now().astimezone()).total_seconds()
        ejecutar()
        # Evita un doble disparo si el reloj aún marca el minuto del objetivo.
        time.sleep(61)


if __name__ == "__main__":
    main()
