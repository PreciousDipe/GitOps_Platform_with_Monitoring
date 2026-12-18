terraform {
  backend "s3" {
    bucket       = "gitops-platform-tfstate-970869661367"
    key          = "shared/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
