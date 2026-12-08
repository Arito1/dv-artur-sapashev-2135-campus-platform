output "url" {
  description = "The job board (production). Staging is at /staging"
  value       = "http://${aws_eip.server.public_ip}"
}

output "network" {
  description = "VPC and subnets"
  value = {
    vpc     = "${aws_vpc.main.id} ${aws_vpc.main.cidr_block}"
    public  = aws_subnet.public.cidr_block
    private = aws_subnet.private.cidr_block
  }
}

output "instances" {
  description = "Instance IDs, for aws ssm start-session --target ..."
  value       = merge({ k3s-server = aws_instance.server.id }, { for name, vm in aws_instance.private : name => vm.id })
}

output "github_variables" {
  description = "Set these as GitHub Actions repository variables. None of them is a secret"
  value = {
    AWS_ROLE_ARN    = aws_iam_role.github.arn
    AWS_REGION      = var.region
    ECR_REPO        = aws_ecr_repository.app.repository_url
    SERVER_INSTANCE = aws_instance.server.id
    APP_URL         = "http://${aws_eip.server.public_ip}"
  }
}

output "backup_bucket" {
  description = "Database backups"
  value       = aws_s3_bucket.this["backups"].id
}
