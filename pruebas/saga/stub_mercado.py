"""ms02 y ms03 simulados para la prueba de la saga: mercado abierto y precio fijo.

- GET /acciones/{ticker}            (ms02) acción habilitada en NASDAQ
- GET /mercados/{codigo}/estado     (ms02) abierto
- GET /cotizaciones/{ticker}        (ms03) último precio
- GET /cotizaciones?tickers=A,B     (ms03) lote
"""
import json
from datetime import UTC, datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

PRECIO = '200.00'


def cotizacion(ticker):
    return {'ticker': ticker, 'ultimoPrecio': PRECIO, 'fuente': 'stub', 'desactualizado': False,
            'obtenidoEn': datetime.now(UTC).isoformat()}


class Manejador(BaseHTTPRequestHandler):
    def do_GET(self):  # noqa: N802 (nombre de BaseHTTPRequestHandler)
        url = urlparse(self.path)
        partes = [p for p in url.path.split('/') if p]
        if len(partes) == 2 and partes[0] == 'acciones':
            cuerpo = {'ticker': partes[1].upper(), 'empresa': 'Empresa de prueba', 'codigoMercado': 'NASDAQ',
                      'habilitada': True}
        elif len(partes) == 3 and partes[0] == 'mercados' and partes[2] == 'estado':
            cuerpo = {'codigo': partes[1], 'abierto': True, 'proximaApertura': None}
        elif len(partes) == 2 and partes[0] == 'cotizaciones':
            cuerpo = cotizacion(partes[1].upper())
        elif partes == ['cotizaciones']:
            tickers = parse_qs(url.query).get('tickers', [''])[0].split(',')
            cuerpo = {'cotizaciones': [cotizacion(t) for t in tickers if t], 'noEncontrados': []}
        else:
            self.send_response(404)
            self.end_headers()
            return
        datos = json.dumps(cuerpo).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(datos)))
        self.end_headers()
        self.wfile.write(datos)

    def log_message(self, *args):
        pass


# HTTP sin TLS a propósito: el stub solo existe en la red de Docker de la prueba local (nunca se
# despliega) e imita a ms02 y ms03, que en la red backend también hablan HTTP; el TLS termina en
# inf01. Servirlo por HTTPS obligaría a ms04 y ms06 a confiar en un certificado de prueba.
ThreadingHTTPServer(('0.0.0.0', 8000), Manejador).serve_forever()  # NOSONAR
