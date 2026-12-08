#!/usr/bin/env bash
# One-time: create the encrypted, versioned, private S3 bucket for Terraform state
# and write infra/backend.hcl (git-ignored). Safe to re-run.
set -euo pipefail
export AWS_PAGER="" MSYS_NO_PATHCONV=1
REGION=eu-north-1
bucket="dv-artur-sapashev-2135-tfstate-$(aws sts get-caller-identity --query Account --output text)"

if ! aws s3api head-bucket --bucket "$bucket" > /dev/null 2>&1; then
  aws s3api create-bucket --bucket "$bucket" --region "$REGION" --create-bucket-configuration "LocationConstraint=$REGION" > /dev/null
fi
aws s3api put-bucket-versioning --bucket "$bucket" --versioning-configuration Status=Enabled
aws s3api put-public-access-block --bucket "$bucket" --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
printf 'bucket = "%s"\nkey = "platform.tfstate"\nregion = "%s"\nuse_lockfile = true\nencrypt = true\n' "$bucket" "$REGION" \
  > "$(dirname "$0")/../infra/backend.hcl"
echo "state bucket ready: $bucket"
echo "next: terraform -chdir=infra init -backend-config=backend.hcl"
