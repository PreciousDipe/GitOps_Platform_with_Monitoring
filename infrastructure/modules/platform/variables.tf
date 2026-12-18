variable "name" {
  description = "Name prefix of the IAM roles and secrets"
  type        = string
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "vpc_id" {
  description = "VPC the load balancer controller works in"
  type        = string
}

variable "parent_zone_name" {
  description = "Existing public Route 53 hosted zone"
  type        = string
}

variable "domain" {
  description = "Subdomain every hostname lives under"
  type        = string
}

variable "acme_email" {
  description = "Email registered with Let's Encrypt"
  type        = string
}

variable "aws_load_balancer_controller_version" {
  type = string
}

variable "cert_manager_version" {
  type = string
}

variable "nginx_gateway_fabric_version" {
  type = string
}

variable "gateway_api_version" {
  type = string
}

variable "argocd_chart_version" {
  type = string
}

variable "config_repository" {
  description = "owner/name of the repo Argo CD syncs from"
  type        = string
}

variable "github_admin" {
  description = "GitHub user that gets the Argo CD admin role"
  type        = string
}

variable "github_oauth_client_id" {
  type = string
}

variable "github_oauth_client_secret" {
  type      = string
  sensitive = true
}

variable "github_app_id" {
  type = string
}

variable "github_app_installation_id" {
  type = string
}

variable "github_app_private_key" {
  type      = string
  sensitive = true
}

variable "argocd_webhook_secret" {
  type      = string
  sensitive = true
}

variable "vault_chart_version" {
  type = string
}

variable "vault_version" {
  type = string
}

variable "vault_admin_password" {
  type      = string
  sensitive = true
}

variable "grafana_admin_password" {
  type      = string
  sensitive = true
}

variable "alert_email" {
  type = string
}

variable "smtp_username" {
  type = string
}

variable "smtp_password" {
  type      = string
  sensitive = true
}

variable "external_secrets_version" {
  type = string
}

variable "kube_prometheus_stack_version" {
  type = string
}

variable "loki_version" {
  type = string
}

variable "alloy_version" {
  type = string
}
