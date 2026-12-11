.PHONY: help kind-up kind-down addons deploy-dev deploy-prod delete-dev delete-prod validate lint check

help:
	@echo "kind-up      Create local kind cluster"
	@echo "kind-down    Delete local kind cluster"
	@echo "addons       Install metrics-server and Gateway API controller (local)"
	@echo "deploy-dev   Deploy web app, dev overlay"
	@echo "deploy-prod  Deploy web app, prod overlay"
	@echo "delete-dev   Remove dev deployment"
	@echo "delete-prod  Remove prod deployment"
	@echo "validate     Validate all manifests with kubeconform"
	@echo "lint         shellcheck every script"
	@echo "check        validate + lint (same as CI)"

kind-up:
	./clusters/local/kind/cluster.sh up

kind-down:
	./clusters/local/kind/cluster.sh down

addons:
	LOCAL=true ./clusters/addons/install.sh all

deploy-dev:
	kubectl apply -k apps/web/overlays/dev

deploy-prod:
	kubectl apply -k apps/web/overlays/prod

delete-dev:
	kubectl delete -k apps/web/overlays/dev

delete-prod:
	kubectl delete -k apps/web/overlays/prod

validate:
	kubeconform -strict -summary -ignore-missing-schemas manifests/ objects/
	kubectl kustomize apps/web/overlays/dev | kubeconform -strict -summary -ignore-missing-schemas -
	kubectl kustomize apps/web/overlays/prod | kubeconform -strict -summary -ignore-missing-schemas -

lint:
	shellcheck clusters/*/*.sh clusters/*/*/*.sh tools/*.sh

check: validate lint
