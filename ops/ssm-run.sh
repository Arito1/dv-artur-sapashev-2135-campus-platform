#!/usr/bin/env bash
# Run a command on one of our VMs through SSM: no SSH, no open port, logged in CloudTrail.
set -euo pipefail

usage() { echo "usage: $0 k3s-server|k3s-agent|db 'COMMAND'" >&2; exit 2; }
[ $# -eq 2 ] || usage
case "$1" in k3s-server | k3s-agent | db) ;; *) usage ;; esac

export AWS_PAGER="" MSYS_NO_PATHCONV=1 # the second one stops Git Bash from rewriting /paths
PREFIX=dv-artur-sapashev-2135

instance=$(aws ec2 describe-instances --query 'Reservations[].Instances[].InstanceId' --output text \
  --filters "Name=tag:Name,Values=$PREFIX-$1" Name=instance-state-name,Values=running)
[ -n "$instance" ] || { echo "$PREFIX-$1 is not running" >&2; exit 1; }

# base64 saves us from quoting the command for two shells and JSON
encoded=$(printf '%s' "$2" | base64 | tr -d '\n')
id=$(aws ssm send-command --instance-ids "$instance" --document-name AWS-RunShellScript \
  --parameters "commands=[\"echo $encoded | base64 -d | HOME=/root bash\"]" --query Command.CommandId --output text)

status=Pending
while [[ "$status" =~ ^(Pending|InProgress|Delayed)$ ]]; do
  sleep 2
  status=$(aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" --query Status --output text 2>/dev/null || echo Pending)
done
aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" --query StandardOutputContent --output text
[ "$status" = Success ] && exit 0
aws ssm get-command-invocation --command-id "$id" --instance-id "$instance" --query StandardErrorContent --output text >&2
echo "status: $status" >&2
exit 1
