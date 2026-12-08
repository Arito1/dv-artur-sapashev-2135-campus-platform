terraform {
  required_version = ">= 1.11" # write-only arguments (value_wo)

  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 6.75" }
    random = { source = "hashicorp/random", version = "~> 3.9" }
  }

  # Remote state with locking. ops/tf-backend.sh creates the bucket and backend.hcl.
  backend "s3" {}
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = var.prefix, ManagedBy = "terraform" }
  }
}

data "aws_caller_identity" "me" {}

locals {
  account_id = data.aws_caller_identity.me.account_id
}
