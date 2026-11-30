# Calidad de inf04/inf01 en local. Lo mismo corre en GitHub Actions en los PR
# hacia main (.github/workflows/calidad.yml). Requiere Docker.
#   make calidad      compose válido + nginx -t + shellcheck + yamllint
#   make gateway      levanta inf01 en local (puerto 8099) contra ms01/ms08 en 8101/8108
#   make integracion  colección Postman del gateway (BASE_URL, MS08_URL)

NGINX_IMAGEN ?= nginx:1.28-alpine
BASE_URL ?= http://localhost:8099
MS08_URL ?= http://localhost:8108
# Con Twilio real no hay buzón: los códigos que llegaron al teléfono, el de la verificación
# del registro y el del MFA (make integracion CODIGO_VERIFICACION=654321 CODIGO=123456).
CODIGO ?=
CODIGO_VERIFICACION ?=
MONTAJES = -v "$(CURDIR)/nginx/acciones-ud-zonas.conf:/etc/nginx/conf.d/acciones-ud-zonas.conf:ro,z" \
           -v "$(CURDIR)/nginx/acciones-ud.conf:/etc/nginx/snippets/acciones-ud.conf:ro,z" \
           -v "$(CURDIR)/nginx/acciones-ud-docs.conf:/etc/nginx/snippets/acciones-ud-docs.conf:ro,z" \
           -v "$(CURDIR)/pruebas/servidor.conf:/etc/nginx/conf.d/default.conf:ro,z"

.PHONY: calidad compose nginx-t shellcheck yamllint gateway gateway-parar integracion saga carga carga-limpiar

calidad: compose nginx-t shellcheck yamllint

compose:
	docker compose -f docker-compose.yml config -q

nginx-t:
	docker run --rm $(MONTAJES) $(NGINX_IMAGEN) nginx -t

shellcheck:
	docker run --rm -v "$(CURDIR):/mnt:ro,z" koalaman/shellcheck:stable scripts/instalar.sh

yamllint:
	yamllint --strict .

gateway:
	docker run -d --rm --name inf01-local --network host $(MONTAJES) $(NGINX_IMAGEN)

gateway-parar:
	docker stop inf01-local

integracion:
	npx -y newman run postman/inf01-gateway.postman_collection.json -e postman/local.postman_environment.json \
		--env-var baseUrl=$(BASE_URL) --env-var ms08Url=$(MS08_URL) --env-var codigoManual=$(CODIGO) \
		--env-var codigoVerificacionManual=$(CODIGO_VERIFICACION)

# S4-12 · Prueba de punta a punta de la saga de compra y venta con confirmación < 5 s.
# Necesita los repos ms04-Ordenes, ms05-Ejecucion y ms06-PortafolioFondos al lado de este.
saga:
	pruebas/saga/saga.sh

# S7-03 · Prueba de carga contra la VPS: VUS concurrentes con p95/p99 <= 5 s y USUARIOS
# registrados sembrados en db01 (siembra, k6, limpieza y verificación; ver pruebas/carga/carga.sh).
# Copia pruebas/carga a la VPS, la corre por SSH y trae pruebas/carga/resultados/.
#   make carga LLAVE=~/.ssh/acciones-ud ETIQUETA=it1
#   make carga-limpiar LLAVE=...      (solo limpieza y verificación, por si una corrida se cortó)
VPS ?= ubuntu@172.195.105.49
LLAVE ?= ~/.ssh/acciones-ud
VUS ?= 100
USUARIOS ?= 100
RAMPA ?= 1m
DURACION ?= 5m
PENSAR_S ?= 2
ETIQUETA ?= it1
REMOTO = /tmp/s703-carga
SSH = ssh -i $(LLAVE) $(VPS)

carga:
	$(SSH) "rm -rf $(REMOTO)"
	scp -q -i $(LLAVE) -r pruebas/carga $(VPS):$(REMOTO)
	$(SSH) "VUS=$(VUS) USUARIOS=$(USUARIOS) RAMPA=$(RAMPA) DURACION=$(DURACION) PENSAR_S=$(PENSAR_S) 		ETIQUETA=$(ETIQUETA) bash $(REMOTO)/carga.sh"; status=$$?; 	scp -q -i $(LLAVE) -r $(VPS):$(REMOTO)/resultados pruebas/carga/; exit $$status

carga-limpiar:
	$(SSH) "rm -rf $(REMOTO)"
	scp -q -i $(LLAVE) -r pruebas/carga $(VPS):$(REMOTO)
	$(SSH) "SOLO_LIMPIAR=1 bash $(REMOTO)/carga.sh"
