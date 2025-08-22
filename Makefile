VERSION ?= $(shell curl -s https://raw.githubusercontent.com/cilium/cilium/main/stable.txt)
ROOT_DIR := $(shell git rev-parse --show-toplevel)
KIND_CLUSTER_NAME ?= bgp-dev

.PHONY: help deploy destroy reload apply-bgp apply-service apply-lb

## Show available targets
help:
	@echo "Usage: make <target>"
	@echo
	@echo "Available targets:"
	@grep -E '^[a-zA-Z0-9_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

## Deploy kind cluster + containerlab + cilium
deploy: ## Create kind cluster and deploy cilium with BGP setup
	@echo "[INFO] Creating kind cluster: $(KIND_CLUSTER_NAME)"
	kind create cluster --config cluster.yaml --name $(KIND_CLUSTER_NAME)
	@echo "[INFO] Deploying containerlab topology..."
	sudo containerlab -t topo.yaml deploy
	@echo "[INFO] Removing taints from control-plane node..."
	kubectl taint nodes $(KIND_CLUSTER_NAME)-control-plane node-role.kubernetes.io/control-plane:NoSchedule- || true
	@echo "[INFO] Creating BGP auth secret..."
	kubectl -n kube-system create secret generic --type=string bgp-auth-secret --from-literal=password=cilium123 --dry-run=client -o yaml | kubectl apply -f -
	@echo "[INFO] Installing cilium (version=$(VERSION))..."
	if [ "$(VERSION)" = "local" ]; then \
		$(MAKE) -C $(ROOT_DIR) kind-image KIND_CLUSTER_NAME=$(KIND_CLUSTER_NAME); \
		helm install cilium -n kube-system $(ROOT_DIR)/install/kubernetes/cilium/ -f values.yaml \
			--set image.override="localhost:5000/cilium/cilium-dev:local"  \
			--set image.pullPolicy=Never \
			--set operator.image.override="localhost:5000/cilium/operator-generic:local" \
			--set operator.image.pullPolicy=Never; \
	else \
		helm install cilium -n kube-system cilium/cilium --version $(VERSION) -f values.yaml; \
	fi
	cilium status --wait --namespace kube-system

## Destroy kind cluster + containerlab
destroy: ## Tear down kind cluster and containerlab
	@echo "[INFO] Destroying containerlab..."
	sudo containerlab -t topo.yaml destroy -c || true
	@echo "[INFO] Deleting kind cluster: $(KIND_CLUSTER_NAME)"
	kind delete cluster --name $(KIND_CLUSTER_NAME)
	@rm -f .topo.yaml.bak

## Reload cluster (destroy + deploy)
reload: ## Reload environment (destroy + deploy)
	$(MAKE) destroy
	$(MAKE) deploy

## Apply BGP config
apply-bgp: ## Apply BGP configuration
	kubectl apply -f bgp.yaml

## Apply Service config
apply-service: ## Apply service configuration
	kubectl apply -f service.yaml

## Apply LoadBalancer config
apply-lb: ## Apply LoadBalancer configuration
	kubectl apply -f lb-ip.yaml

