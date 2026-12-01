DOCKERUSER ?= sonalkumar1
TAG        ?= latest
API_KEY    ?= my-demo-key-123

.PHONY: setup test lint push deploy status load teardown grafana

setup:      ## full local bootstrap on Minikube
	./scripts/setup.sh

test:
	cd services/api && pip install -q -r requirements.txt pytest && pytest -q

lint:
	helm lint charts/microservice -f deploy/values-api-prod.yaml
	helm lint charts/microservice -f deploy/values-web-prod.yaml

push:       ## build + push images to Docker Hub
	docker build -t $(DOCKERUSER)/k8s-platform-api:$(TAG) services/api
	docker build -t $(DOCKERUSER)/k8s-platform-web:$(TAG) services/web
	docker push $(DOCKERUSER)/k8s-platform-api:$(TAG)
	docker push $(DOCKERUSER)/k8s-platform-web:$(TAG)

deploy:     ## deploy from Docker Hub images
	helm upgrade --install api ./charts/microservice -f deploy/values-api-prod.yaml \
	  --set image.repository=$(DOCKERUSER)/k8s-platform-api --set image.tag=$(TAG) \
	  --set secret.data.API_KEY=$(API_KEY) -n production --create-namespace --atomic
	helm upgrade --install web ./charts/microservice -f deploy/values-web-prod.yaml \
	  --set image.repository=$(DOCKERUSER)/k8s-platform-web --set image.tag=$(TAG) \
	  -n production --atomic
	kubectl get hpa,ingress,pods -n production

status:
	kubectl get hpa,ingress,pods -n production

load:
	./scripts/load-test.sh

grafana:
	kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80

teardown:
	./scripts/teardown.sh
