#!/usr/bin/env bash
# k3s control plane + public ingress. Called by cloud-init at first boot.
source "$(dirname "$0")/common.sh"

install_ecr_credentials
mkdir -p /etc/rancher/k3s
token=$(secret k3s/token)
(
  umask 077
  cat > /etc/rancher/k3s/config.yaml <<YAML
token: "$token"
node-name: $PREFIX-server
node-ip: $SERVER_IP
secrets-encryption: true
write-kubeconfig-mode: "0600"
YAML
)
install_k3s server
retry k3s kubectl wait --for=condition=Ready "node/$PREFIX-server" --timeout=60s
retry bash /opt/campus-platform/ops/deploy.sh platform
echo "k3s server ready"
