# VMs get short-lived credentials from their instance role. No keys on disk.

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

# What the SSM agent needs. The AWS-managed AmazonSSMManagedInstanceCore policy also
# allows reading EVERY parameter in the account, so each VM could read all secrets.
data "aws_iam_policy_document" "ssm_agent" {
  statement {
    actions = [
      "ssm:UpdateInstanceInformation", "ssm:ListInstanceAssociations", "ssm:ListAssociations",
      "ssm:UpdateInstanceAssociationStatus", "ssm:UpdateAssociationStatus", "ssm:PutInventory",
      "ssm:GetDocument", "ssm:DescribeDocument", "ssm:GetDeployablePatchSnapshotForInstance",
      "ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel",
      "ec2messages:AcknowledgeMessage", "ec2messages:DeleteMessage", "ec2messages:FailMessage",
      "ec2messages:GetEndpoint", "ec2messages:GetMessages", "ec2messages:SendReply",
    ]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "node" {
  source_policy_documents = [data.aws_iam_policy_document.ssm_agent.json]

  statement {
    sid     = "ReadSecretsForPods"
    actions = ["ssm:GetParameter", "ssm:GetParameters"]
    resources = [for name in ["app/secret_key", "app/secret_key_staging", "db/app_rw", "db/app_rw_staging", "db/app_ro", "db/exporter", "grafana/admin", "k3s/token"] :
    "arn:aws:ssm:${var.region}:${local.account_id}:parameter/${var.prefix}/${name}"]
  }
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    sid       = "PullAppImage"
    actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
    resources = [aws_ecr_repository.app.arn]
  }
  statement {
    sid       = "AttachmentsBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.this["uploads"].arn]
  }
  statement {
    sid       = "AttachmentsObjects"
    actions   = ["s3:GetObject", "s3:PutObject"]
    resources = ["${aws_s3_bucket.this["uploads"].arn}/items/*"]
  }
  statement {
    sid       = "ShipPodLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${aws_cloudwatch_log_group.pods.arn}:*"]
  }
}

data "aws_iam_policy_document" "db" {
  source_policy_documents = [data.aws_iam_policy_document.ssm_agent.json]

  statement {
    sid       = "ReadAndRotateDbPasswords"
    actions   = ["ssm:GetParameter", "ssm:PutParameter"]
    resources = ["arn:aws:ssm:${var.region}:${local.account_id}:parameter/${var.prefix}/db/*"]
  }
  statement {
    sid       = "ListBackups"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.this["backups"].arn]
  }
  statement {
    # no s3:DeleteObject: a compromised DB VM cannot delete the backups
    sid       = "WriteAndReadBackups"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["${aws_s3_bucket.this["backups"].arn}/mysql/*"]
  }
}

locals {
  vm_policies = {
    node = data.aws_iam_policy_document.node.json
    db   = data.aws_iam_policy_document.db.json
  }
}

resource "aws_iam_role" "vm" {
  for_each           = local.vm_policies
  name               = "${var.prefix}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy" "vm" {
  for_each = local.vm_policies
  name     = "${var.prefix}-${each.key}"
  role     = aws_iam_role.vm[each.key].id
  policy   = each.value
}

resource "aws_iam_instance_profile" "vm" {
  for_each = local.vm_policies
  name     = "${var.prefix}-${each.key}"
  role     = aws_iam_role.vm[each.key].name
}
