# GitHub Actions logs in with a short-lived OIDC token. No AWS keys in GitHub.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "github_assume" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # Only jobs in these GitHub Environments. Pull requests cannot get this role.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${var.github_oidc_subject}:environment:staging", "${var.github_oidc_subject}:environment:prod"]
    }
  }
}

data "aws_iam_policy_document" "github" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    sid = "PushAppImage"
    actions = [
      "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:DescribeImages",
      "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage",
    ]
    resources = [aws_ecr_repository.app.arn]
  }
  statement {
    sid     = "RunOnlyTheDeployDocument"
    actions = ["ssm:SendCommand"]
    resources = [
      aws_ssm_document.deploy.arn,
      "arn:aws:ec2:${var.region}:${local.account_id}:instance/${aws_instance.server.id}",
    ]
  }
  statement {
    sid       = "ReadDeployResult"
    actions   = ["ssm:GetCommandInvocation"]
    resources = ["*"]
  }
}

resource "aws_iam_role" "github" {
  name               = "${var.prefix}-github-cd"
  assume_role_policy = data.aws_iam_policy_document.github_assume.json
}

resource "aws_iam_role_policy" "github" {
  name   = "${var.prefix}-github-cd"
  role   = aws_iam_role.github.id
  policy = data.aws_iam_policy_document.github.json
}

# The only thing CI may do on the server: deploy a commit that is already on main.
resource "aws_ssm_document" "deploy" {
  name            = "${var.prefix}-deploy"
  document_type   = "Command"
  document_format = "YAML"
  content = yamlencode({
    schemaVersion = "2.2"
    description   = "Deploy the campus job board"
    parameters = {
      Environment = { type = "String", allowedValues = ["staging", "prod"] }
      ImageTag    = { type = "String", allowedPattern = "^[A-Za-z0-9._-]{1,64}$" }
      GitSha      = { type = "String", allowedPattern = "^[0-9a-f]{40}$" }
    }
    mainSteps = [{
      action = "aws:runShellScript"
      name   = "deploy"
      inputs = {
        timeoutSeconds = "1200"
        runCommand = [
          "#!/bin/bash",
          "set -euo pipefail",
          "export HOME=/root",
          "cd /opt/campus-platform",
          "git fetch --quiet --tags origin main",
          "git merge-base --is-ancestor {{ GitSha }} origin/main || { echo 'commit is not on main' >&2; exit 1; }",
          "git checkout --quiet --force --detach {{ GitSha }}",
          "if [ {{ Environment }} = staging ]; then bash ops/deploy.sh platform; fi",
          "bash ops/deploy.sh {{ Environment }} {{ ImageTag }}",
        ]
      }
    }]
  })
}
