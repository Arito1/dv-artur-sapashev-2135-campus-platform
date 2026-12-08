# 0002. MySQL on its own VM, not in a StatefulSet

**Status:** accepted

**Context.** MySQL must be self-hosted and private. The k3s default storage (`local-path`) ties a volume to one node.

**Decision.** MySQL runs on a separate VM in the private subnet. Only the k3s nodes may connect to port 3306.

**Alternatives.** A StatefulSet with `local-path`: draining its node would stop the database, so the node drill would take the app down. A StatefulSet with the EBS CSI driver: the volume could move, but with about a minute of downtime and wide EC2 permissions for the nodes.

**Consequences.** Cluster work never touches the data, and the DB VM has its own narrow IAM role. The price is one more VM to patch, and the database has no replica: recovery means restoring last night's backup.
