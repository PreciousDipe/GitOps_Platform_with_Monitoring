module "networking" {
  source = "../../modules/networking"

  name     = var.name
  vpc_cidr = var.vpc_cidr
}

module "eks" {
  source = "../../modules/eks"

  name               = var.name
  kubernetes_version = var.kubernetes_version
  subnet_ids         = module.networking.private_subnet_ids
  instance_type      = var.instance_type
  node_count         = var.node_count
}

module "delivery" {
  source = "../../modules/delivery"

  name                 = var.name
  cluster_name         = module.eks.cluster_name
  services             = var.services
  ecr_namespace        = var.ecr_namespace
  github_owner_id      = var.github_owner_id
  config_repository    = var.config_repository
  config_repository_id = var.config_repository_id
}

module "platform" {
  source = "../../modules/platform"

  name             = var.name
  region           = var.region
  cluster_name     = module.eks.cluster_name
  vpc_id           = module.networking.vpc_id
  parent_zone_name = var.parent_zone_name
  domain           = var.domain
  acme_email       = var.acme_email

  aws_load_balancer_controller_version = var.aws_load_balancer_controller_version
  cert_manager_version                 = var.cert_manager_version
  nginx_gateway_fabric_version         = var.nginx_gateway_fabric_version
  gateway_api_version                  = var.gateway_api_version
  argocd_chart_version                 = var.argocd_chart_version
  vault_chart_version                  = var.vault_chart_version
  vault_version                        = var.vault_version
  external_secrets_version             = var.external_secrets_version
  kube_prometheus_stack_version        = var.kube_prometheus_stack_version
  loki_version                         = var.loki_version
  alloy_version                        = var.alloy_version

  config_repository          = var.config_repository
  github_admin               = split("/", var.config_repository)[0]
  github_oauth_client_id     = var.github_oauth_client_id
  github_oauth_client_secret = var.github_oauth_client_secret
  github_app_id              = var.github_app_id
  github_app_installation_id = var.github_app_installation_id
  github_app_private_key     = var.github_app_private_key
  argocd_webhook_secret      = var.argocd_webhook_secret

  vault_admin_password   = var.vault_admin_password
  grafana_admin_password = var.grafana_admin_password
  alert_email            = var.alert_email
  smtp_username          = var.smtp_username
  smtp_password          = var.smtp_password
}
