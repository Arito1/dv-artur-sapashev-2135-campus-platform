# Initial secret values are generated during apply and written straight to SSM
# Parameter Store. "ephemeral" and "value_wo" (write-only) keep them out of the
# Terraform state and plan. Later changes: ops/rotate-secret.sh.

locals {
  secrets = toset([
    "app/secret_key", "app/secret_key_staging",
    "db/admin", "db/app_rw", "db/app_rw_staging", "db/app_ro", "db/exporter",
    "grafana/admin", "k3s/token",
  ])
}

ephemeral "random_password" "initial" {
  for_each         = local.secrets
  length           = 40
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
  min_special      = 2      # variant: symbol required
  override_special = "-_.=" # safe in SQL, YAML and shell
}

resource "aws_ssm_parameter" "secret" {
  for_each         = local.secrets
  name             = "/${var.prefix}/${each.key}"
  type             = "SecureString"
  value_wo         = ephemeral.random_password.initial[each.key].result
  value_wo_version = 1 # unchanged, so a later apply never overwrites a rotated password
}
