#!/usr/bin/env bash
# Open Grafana or Prometheus on localhost through SSM. Needs the Session Manager plugin.
set -euo pipefail
export MSYS_NO_PATHCONV=1 AWS_PAGER=""
case "${1:-}" in
  grafana) remote=30300 local=13000 ;;
  prometheus) remote=30900 local=9090 ;;
  *) echo "usage: $0 grafana|prometheus" >&2; exit 2 ;;
esac
instance=$(aws ec2 describe-instances --query 'Reservations[].Instances[].InstanceId' --output text \
  --filters Name=tag:Name,Values=dv-artur-sapashev-2135-k3s-server Name=instance-state-name,Values=running)
echo "http://localhost:$local   (Ctrl+C closes the tunnel)"
exec aws ssm start-session --target "$instance" --document-name AWS-StartPortForwardingSessionToRemoteHost \
  --parameters "host=10.46.1.10,portNumber=$remote,localPortNumber=$local"
