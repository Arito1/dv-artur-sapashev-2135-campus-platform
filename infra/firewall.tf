# There is no rule for SSH anywhere: shell access goes through SSM Session Manager.

# Attached only to the k3s server.
resource "aws_security_group" "ingress" {
  name        = "${var.prefix}-ingress"
  description = "HTTP and HTTPS from the internet to the Traefik ingress"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-ingress" }
}

resource "aws_vpc_security_group_ingress_rule" "web" {
  for_each          = toset(["80", "443"])
  security_group_id = aws_security_group.ingress.id
  description       = "Public web traffic, and outbound web traffic of the private subnet on its way to NAT"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = tonumber(each.value)
  to_port           = tonumber(each.value)
}

# Attached to both k3s nodes.
resource "aws_security_group" "nodes" {
  name        = "${var.prefix}-nodes"
  description = "Traffic between k3s nodes"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-nodes" }
}

resource "aws_vpc_security_group_ingress_rule" "nodes_self" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "k3s API 6443, flannel VXLAN 8472, kubelet 10250, node-exporter 9100"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "-1"
}

# Attached to the MySQL VM.
resource "aws_security_group" "db" {
  name        = "${var.prefix}-db"
  description = "MySQL, reachable only from the k3s nodes"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.prefix}-db" }
}

resource "aws_vpc_security_group_ingress_rule" "db" {
  for_each                     = { mysql = 3306, node-exporter = 9100 }
  security_group_id            = aws_security_group.db.id
  description                  = "${each.key} from k3s nodes"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "tcp"
  from_port                    = each.value
  to_port                      = each.value
}

# Outbound is open: package repositories, image registries and AWS APIs have no fixed IPs.
resource "aws_vpc_security_group_egress_rule" "all" {
  for_each          = { nodes = aws_security_group.nodes.id, db = aws_security_group.db.id }
  security_group_id = each.value
  description       = "Updates, images, AWS APIs"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
