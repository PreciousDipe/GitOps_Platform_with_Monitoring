terraform {
  backend "s3" {
    bucket       = "security-gates-cicd-tfstate"
    key          = "gitops-platform/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
