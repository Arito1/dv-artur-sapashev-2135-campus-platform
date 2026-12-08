#!/usr/bin/env bash
# Second cluster node, in the private subnet. Called by cloud-init at first boot.
source "$(dirname "$0")/common.sh"

install_ecr_credentials
mkdir -p /etc/rancher/k3s
token=$(secret k3s/token)
(
  umask 077
  cat > /etc/rancher/k3s/config.yaml <<YAML
server: https://$SERVER_IP:6443
token: "$token"
node-name: $PREFIX-agent
YAML
)
until curl -sk -m 5 -o /dev/null "https://$SERVER_IP:6443/ping"; do echo "waiting for k3s server"; sleep 5; done
install_k3s agent
echo "k3s agent ready"
