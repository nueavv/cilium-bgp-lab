#!/bin/bash
set -euo pipefail

ARCH=$(uname -m | sed 's/aarch64/arm64/;s/x86_64/amd64/')
USER_NAME=${SUDO_USER:-$USER}

log() { echo -e "\033[1;32m[INFO]\033[0m $*"; }

install_base() {
    log "Updating apt and installing base packages..."
    sudo apt-get update -y
    sudo apt-get install -y docker.io make apt-transport-https gpg curl tar
    sudo usermod -aG docker "$USER_NAME"

    log "Enabling and starting Docker service..."
    sudo systemctl enable --now docker
    sudo systemctl status docker --no-pager
}

install_kubectl() {
    if ! command -v kubectl &>/dev/null; then
        log "Installing kubectl..."
        VERSION=$(curl -L -s https://dl.k8s.io/release/stable.txt)
        curl -LO "https://dl.k8s.io/release/${VERSION}/bin/linux/${ARCH}/kubectl"
        chmod +x kubectl && sudo mv kubectl /usr/local/bin/
    else
        log "kubectl already installed, skipping."
    fi
}

install_helm() {
    if ! command -v helm &>/dev/null; then
        log "Installing helm..."
        curl https://baltocdn.com/helm/signing.asc | gpg --dearmor | \
            sudo tee /usr/share/keyrings/helm.gpg > /dev/null
        echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/helm.gpg] \
            https://baltocdn.com/helm/stable/debian/ all main" | \
            sudo tee /etc/apt/sources.list.d/helm-stable-debian.list
        sudo apt-get update -y
        sudo apt-get install -y helm
        helm repo add cilium https://helm.cilium.io/
        helm repo update
    else
        log "helm already installed, skipping."
    fi
}

install_kind() {
    if ! command -v kind &>/dev/null; then
        log "Installing kind..."
        KIND_VERSION=$(curl -s https://api.github.com/repos/kubernetes-sigs/kind/releases/latest | \
                       grep -Po '"tag_name": "\K.*?(?=")')
        curl -Lo kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-${ARCH}"
        chmod +x kind && sudo mv kind /usr/local/bin/
    else
        log "kind already installed, skipping."
    fi
}

install_cilium_cli() {
    if ! command -v cilium &>/dev/null; then
        log "Installing Cilium CLI..."
        VERSION=$(curl -s https://raw.githubusercontent.com/cilium/cilium-cli/main/stable.txt)
        curl -L --fail --remote-name-all \
            "https://github.com/cilium/cilium-cli/releases/download/${VERSION}/cilium-linux-${ARCH}.tar.gz"{,.sha256sum}
        sha256sum --check "cilium-linux-${ARCH}.tar.gz.sha256sum"
        sudo tar xzvf "cilium-linux-${ARCH}.tar.gz" -C /usr/local/bin
        rm cilium-linux-${ARCH}.tar.gz*
    else
        log "Cilium CLI already installed, skipping."
    fi
}

install_containerlab() {
    if ! command -v containerlab &>/dev/null; then
        log "Installing containerlab..."
        curl -sL https://containerlab.dev/setup | sudo -E bash -s all
    else
        log "containerlab already installed, skipping."
    fi
}

main() {
    install_base
    install_kubectl
    install_helm
    install_kind
    install_cilium_cli
    install_containerlab

    log "Installation completed successfully!"
    log "⚠️  You may need to re-login or run 'newgrp docker' for docker group membership to apply."
}

main "$@"

