# 0005. Logging: Fluent Bit to CloudWatch Logs, 14 days

**Status:** accepted

**Context.** The variant asks for `cloud-logging-fluentbit`.

**Decision.** Fluent Bit runs on every node and ships all pod logs to one log group. JSON lines become searchable fields. Terraform owns the group and sets 14 days of retention.

**Alternatives.** Loki in the cluster: free, but logs would disappear together with the server they should explain.

**Consequences.** Logs survive the cluster. 14 days covers an incident review and keeps us inside the 5 GB free tier.
