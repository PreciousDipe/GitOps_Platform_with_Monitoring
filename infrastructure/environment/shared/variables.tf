variable "region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Name used for the cluster, VPC and other resources"
  type        = string
  default     = "gitops-platform"
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC"
  type        = string
  default     = "10.40.0.0/16"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.37"
}

variable "instance_type" {
  description = "Worker node instance type"
  type        = string
  default     = "t3.large"
}

variable "node_count" {
  description = "Number of worker nodes"
  type        = number
  default     = 3
}

variable "services" {
  description = "Music store services that get an ECR repository each"
  type        = list(string)
  default = [
    "frontend", "api-gateway", "catalog-service", "inventory-service", "cart-service",
    "order-service", "payment-service", "shipping-service", "load-generator",
  ]
}

variable "ecr_namespace" {
  description = "Prefix of the ECR repository names (music-store/frontend, ...)"
  type        = string
  default     = "music-store"
}

variable "github_owner_id" {
  description = "Numeric ID of the GitHub owner, used in GitHub's immutable-ID OIDC subject"
  type        = number
  default     = 45766007
}

variable "config_repository" {
  description = "This repository (owner/name): the services, the Terraform and the manifests Argo CD deploys"
  type        = string
  default     = "PreciousDipe/GitOps_Platform_with_Monitoring"
}

variable "config_repository_id" {
  description = "Numeric ID of config_repository (gh api repos/<owner>/<name> --jq .id)"
  type        = number
  default     = 0
}

variable "parent_zone_name" {
  description = "Existing public Route 53 hosted zone of the root domain"
  type        = string
  default     = "preciousdipe.name.ng"
}

variable "domain" {
  description = "Subdomain every hostname of the platform lives under (argocd., grafana., dev., staging., production.)"
  type        = string
  default     = "platform.preciousdipe.name.ng"
}

variable "acme_email" {
  description = "Email registered with Let's Encrypt"
  type        = string
  default     = ""
}

variable "aws_load_balancer_controller_version" {
  description = "AWS Load Balancer Controller version, used for both its IAM policy and its Helm chart"
  type        = string
  default     = "v3.5.0"
}

variable "cert_manager_version" {
  description = "cert-manager Helm chart version"
  type        = string
  default     = "v1.21.2"
}

variable "nginx_gateway_fabric_version" {
  description = "NGINX Gateway Fabric Helm chart version"
  type        = string
  default     = "2.7.2"
}

variable "gateway_api_version" {
  description = "Gateway API CRD release (must match what NGINX Gateway Fabric supports)"
  type        = string
  default     = "v1.6.1"
}

variable "argocd_chart_version" {
  description = "Argo CD Helm chart version"
  type        = string
  default     = "10.20.12"
}

variable "github_oauth_client_id" {
  description = "Client ID of the GitHub OAuth App used for Argo CD sign-in"
  type        = string
  default     = ""
}

variable "github_oauth_client_secret" {
  description = "Client secret of the GitHub OAuth App used for Argo CD sign-in"
  type        = string
  sensitive   = true
  default     = ""
}

variable "github_app_id" {
  description = "App ID of the GitHub App Argo CD reads the config repo with"
  type        = string
  default     = ""
}

variable "github_app_installation_id" {
  description = "Installation ID of that GitHub App"
  type        = string
  default     = ""
}

variable "github_app_private_key" {
  description = "Private key (PEM) of that GitHub App"
  type        = string
  sensitive   = true
  default     = ""
}

variable "argocd_webhook_secret" {
  description = "Shared secret of the GitHub webhook that tells Argo CD about new commits"
  type        = string
  sensitive   = true
  default     = ""
}

variable "vault_chart_version" {
  description = "HashiCorp Vault Helm chart version"
  type        = string
  default     = "0.35.0"
}

variable "vault_version" {
  description = "Vault server and CLI version"
  type        = string
  default     = "2.2.2"
}

variable "external_secrets_version" {
  description = "External Secrets Operator Helm chart version"
  type        = string
  default     = "2.15.0"
}

variable "kube_prometheus_stack_version" {
  description = "kube-prometheus-stack Helm chart version"
  type        = string
  default     = "96.2.2"
}

variable "loki_version" {
  description = "Loki Helm chart version"
  type        = string
  default     = "7.7.0"
}

variable "alloy_version" {
  description = "Grafana Alloy Helm chart version"
  type        = string
  default     = "1.17.0"
}

variable "vault_admin_password" {
  description = "Password of the Vault admin user (userpass), used to sign in to the Vault UI"
  type        = string
  sensitive   = true
  default     = ""
}

variable "grafana_admin_password" {
  description = "Grafana admin password, stored in Vault"
  type        = string
  sensitive   = true
  default     = ""
}

variable "alert_email" {
  description = "Address Alertmanager sends alert emails to"
  type        = string
  default     = ""
}

variable "smtp_username" {
  description = "Gmail address Alertmanager sends alert emails from"
  type        = string
  default     = ""
}

variable "smtp_password" {
  description = "Gmail app password of smtp_username"
  type        = string
  sensitive   = true
  default     = ""
}
