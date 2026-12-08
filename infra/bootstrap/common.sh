# shellcheck shell=bash
# Sourced by the role scripts in this folder.
set -euo pipefail
# shellcheck disable=SC1091
source /etc/campus.env
export DEBIAN_FRONTEND=noninteractive PATH="$PATH:/snap/bin"

retry() { for _ in $(seq 30); do "$@" && return 0; sleep 10; done; echo "gave up: $*" >&2; return 1; }

retry apt-get update -qq
retry snap install aws-cli --classic
# cron and SSM commands have a short PATH without /snap/bin
ln -sf /snap/bin/aws /usr/local/bin/aws
# on private VMs the SSM agent started before NAT was ready
snap restart amazon-ssm-agent || snap install amazon-ssm-agent --classic

secret() { aws ssm get-parameter --with-decryption --name "/$PREFIX/$1" --query Parameter.Value --output text; }

# Lets kubelet pull from ECR with the instance role instead of a stored password.
install_ecr_credentials() {
  local dir=/var/lib/rancher/credentialprovider
  mkdir -p "$dir/bin"
  retry curl -sfL -o "$dir/bin/ecr-credential-provider" \
    https://artifacts.k8s.io/binaries/cloud-provider-aws/v1.31.0/linux/amd64/ecr-credential-provider-linux-amd64
  chmod 755 "$dir/bin/ecr-credential-provider"
  cat > "$dir/config.yaml" <<'YAML'
apiVersion: kubelet.config.k8s.io/v1
kind: CredentialProviderConfig
providers:
  - name: ecr-credential-provider
    apiVersion: credentialprovider.kubelet.k8s.io/v1
    matchImages: ["*.dkr.ecr.*.amazonaws.com"]
    defaultCacheDuration: 6h
YAML
}

# install_k3s server|agent   (settings come from /etc/rancher/k3s/config.yaml)
install_k3s() {
  retry curl -sfL -o /tmp/k3s-install.sh https://get.k3s.io
  retry env INSTALL_K3S_VERSION="$K3S_VERSION" sh /tmp/k3s-install.sh "$1"
}
