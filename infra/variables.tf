variable "prefix" {
  description = "Variant resource_prefix: the start of every resource name"
  type        = string
  default     = "dv-artur-sapashev-2135"
}

variable "region" {
  description = "AWS region for everything"
  type        = string
  default     = "eu-north-1"
}

variable "az" {
  description = "Availability zone for both subnets"
  type        = string
  default     = "eu-north-1a"
}

variable "vpc_cidr" {
  description = "Variant vpc_cidr"
  type        = string
  default     = "10.46.0.0/16"
}

variable "backup_retention_days" {
  description = "Variant backup_retention_days: S3 deletes older DB backups"
  type        = number
  default     = 30
}

variable "log_retention_days" {
  description = "How long CloudWatch keeps pod logs. 14 days covers the demo and any incident review, and stays in the 5 GB free tier"
  type        = number
  default     = 14
}

variable "server_instance_type" {
  description = "k3s server: also runs ingress, Prometheus and Grafana, so it needs the memory"
  type        = string
  default     = "m7i-flex.large"
}

variable "agent_instance_type" {
  description = "k3s agent"
  type        = string
  default     = "t3.small"
}

variable "db_instance_type" {
  description = "MySQL VM"
  type        = string
  default     = "t3.small"
}

variable "k3s_version" {
  description = "k3s release installed on both nodes"
  type        = string
  default     = "v1.37.3+k3s1"
}

variable "github_repo" {
  description = "OWNER/REPO of this repository. VMs clone it at first boot, GitHub Actions deploys from it"
  type        = string
}

variable "github_oidc_subject" {
  description = "Start of the OIDC 'sub' claim GitHub sends for this repository. Check: gh api repos/OWNER/REPO/actions/oidc/customization/sub"
  type        = string
}

variable "repo_ref" {
  description = "Branch or tag the VMs check out at first boot"
  type        = string
  default     = "main"
}

variable "budget_usd" {
  description = "Monthly budget; e-mails go out at 50, 80 and 100 %"
  type        = string
  default     = "20"
}

variable "budget_email" {
  description = "Where budget alerts go. Set it in terraform.tfvars, which is git-ignored"
  type        = string
  sensitive   = true
}
