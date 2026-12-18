#!/usr/bin/env bash

set -euo pipefail

region=us-east-1
bucket="gitops-platform-tfstate-$(aws sts get-caller-identity --query Account --output text)"
old_state=s3://security-gates-cicd-tfstate/gitops-platform/terraform.tfstate

if ! aws s3api head-bucket --bucket "$bucket" 2>/dev/null; then
  echo "Creating state bucket $bucket"
  aws s3api create-bucket --bucket "$bucket" --region "$region" >/dev/null
  aws s3api put-bucket-versioning --bucket "$bucket" \
    --versioning-configuration Status=Enabled
  aws s3api put-bucket-encryption --bucket "$bucket" \
    --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
  aws s3api put-public-access-block --bucket "$bucket" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
fi

if ! aws s3api head-object --bucket "$bucket" --key shared/terraform.tfstate >/dev/null 2>&1 \
   && aws s3 ls "$old_state" >/dev/null 2>&1; then
  echo "Copying the existing state into s3://$bucket/shared/terraform.tfstate"
  aws s3 cp "$old_state" "s3://$bucket/shared/terraform.tfstate"
fi

echo "State bucket $bucket is ready"
