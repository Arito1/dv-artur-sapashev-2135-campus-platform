# 0001. k3s on two VMs

**Status:** accepted

**Context.** The variant asks for `k3s-2-nodes`. The cluster must survive losing a node and fit into AWS credits.

**Decision.** One k3s server (m7i-flex.large, public subnet) and one agent (t3.small, private subnet). The server also runs the ingress, Prometheus and Grafana, and does NAT for the private subnet.

**Alternatives.** EKS: $0.10 an hour for the control plane alone. Two servers with HA: etcd needs three nodes.

**Consequences.** The agent can fail or be drained and the app keeps answering. The server is a single point of failure: if it stops, the site is down until it boots again. That is acceptable for a course project, not for a paid product.
