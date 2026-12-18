output "AWS_ROLE_ARN" {
  description = "Repo variable: role the CI workflow assumes with OIDC to push images to ECR"
  value       = module.delivery.ci_role_arn
}

output "ECR_REGISTRY" {
  description = "Repo variable: registry the CI workflow pushes to"
  value       = module.delivery.ecr_registry
}

output "TERRAFORM_ROLE_ARN" {
  description = "Repo variable: role the Terraform workflow assumes with OIDC"
  value       = module.delivery.terraform_role_arn
}

output "kubeconfig_command" {
  description = "Connect kubectl to the cluster"
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "urls" {
  description = "Hostnames served through the Gateway"
  value = {
    argocd     = "https://argocd.${var.domain}"
    grafana    = "https://grafana.${var.domain}"
    vault      = "https://vault.${var.domain}"
    dev        = "https://dev.${var.domain}"
    staging    = "https://staging.${var.domain}"
    production = "https://production.${var.domain}"
  }
}

output "load_balancer_hostname" {
  description = "NLB every hostname points to"
  value       = module.platform.load_balancer_hostname
}

output "cluster_name" {
  description = "Read by the dev, staging and production states to connect to the cluster"
  value       = module.eks.cluster_name
}
