terraform {
  required_providers {
    aws        = { source = "hashicorp/aws" }
    kubernetes = { source = "hashicorp/kubernetes" }
    helm       = { source = "hashicorp/helm" }
    http       = { source = "hashicorp/http" }
    kubectl    = { source = "alekc/kubectl" }
    random     = { source = "hashicorp/random" }
  }
}
