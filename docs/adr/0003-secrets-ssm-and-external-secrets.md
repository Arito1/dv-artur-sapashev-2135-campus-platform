# 0003. Secrets: SSM Parameter Store and External Secrets Operator

**Status:** accepted

**Context.** Secrets must live in a cloud secret manager, reach the pods, be rotatable, and never appear in git or Terraform state.

**Decision.** Terraform generates the first values as `ephemeral` and writes them with the write-only argument `value_wo`, so they are in neither the state nor the plan. External Secrets Operator copies them into Kubernetes Secrets every minute, using the EC2 instance role. The app reads them as files. `ops/rotate-secret.sh` uses MySQL dual passwords, so the old one works until all pods have the new one.

**Alternatives.** AWS Secrets Manager: $0.40 per secret a month for features we do not use. Sealed Secrets: encrypted values would live in git, not in a secret manager.

**Consequences.** No cloud keys in the cluster. All pods on a node can use the node's role, because k3s has no per-pod IAM roles out of the box, so that role is kept small.
