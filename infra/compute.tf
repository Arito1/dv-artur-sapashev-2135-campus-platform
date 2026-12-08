data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/26.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

locals {
  # Fixed private addresses: the nodes and manifests refer to each other by them.
  server_ip = cidrhost(aws_subnet.public.cidr_block, 10)  # 10.46.1.10
  db_ip     = cidrhost(aws_subnet.private.cidr_block, 10) # 10.46.11.10
  agent_ip  = cidrhost(aws_subnet.private.cidr_block, 20) # 10.46.11.20

  # First boot: write settings (no secrets), clone this repo, run the role's script.
  user_data = { for role in ["k3s-server", "k3s-agent", "db"] : role => templatefile("${path.module}/bootstrap/user-data.sh.tftpl", {
    role           = role
    prefix         = var.prefix
    region         = var.region
    server_ip      = local.server_ip
    private_cidr   = aws_subnet.private.cidr_block
    vpc_cidr       = var.vpc_cidr
    k3s_version    = var.k3s_version
    ecr_repo       = aws_ecr_repository.app.repository_url
    uploads_bucket = aws_s3_bucket.this["uploads"].id
    backup_bucket  = aws_s3_bucket.this["backups"].id
    github_repo    = var.github_repo
    repo_ref       = var.repo_ref
  }) }
}

resource "aws_instance" "server" {
  ami                    = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type          = var.server_instance_type
  subnet_id              = aws_subnet.public.id
  private_ip             = local.server_ip
  vpc_security_group_ids = [aws_security_group.ingress.id, aws_security_group.nodes.id]
  iam_instance_profile   = aws_iam_instance_profile.vm["node"].name
  source_dest_check      = false # it forwards packets of the private subnet (NAT)
  user_data              = local.user_data["k3s-server"]
  # Needed for internet access during first boot, before the Elastic IP is attached.
  associate_public_ip_address = true

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # pods are one network hop further away
  }
  root_block_device {
    volume_size = 30
    volume_type = "gp3"
    encrypted   = true
  }
  tags = { Name = "${var.prefix}-k3s-server" }

  # A newer Ubuntu image must not silently rebuild a running node.
  # The public IP attribute changes when the Elastic IP is attached.
  lifecycle {
    ignore_changes = [ami, user_data, associate_public_ip_address]
  }
  depends_on = [aws_iam_role_policy.vm, aws_ssm_parameter.secret, aws_route_table_association.public]
}

resource "aws_eip" "server" {
  domain   = "vpc"
  instance = aws_instance.server.id
  tags     = { Name = "${var.prefix}-ingress" }
}

resource "aws_instance" "private" {
  for_each = {
    k3s-agent = { type = var.agent_instance_type, ip = local.agent_ip, sg = aws_security_group.nodes.id, profile = "node", hops = 2 }
    db        = { type = var.db_instance_type, ip = local.db_ip, sg = aws_security_group.db.id, profile = "db", hops = 1 }
  }
  ami                    = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type          = each.value.type
  subnet_id              = aws_subnet.private.id
  private_ip             = each.value.ip
  vpc_security_group_ids = [each.value.sg]
  iam_instance_profile   = aws_iam_instance_profile.vm[each.value.profile].name
  user_data              = local.user_data[each.key]

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = each.value.hops
  }
  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }
  tags = { Name = "${var.prefix}-${each.key}" }

  lifecycle {
    ignore_changes = [ami, user_data]
  }
  depends_on = [aws_iam_role_policy.vm, aws_ssm_parameter.secret, aws_route_table_association.private, aws_eip.server]
}
