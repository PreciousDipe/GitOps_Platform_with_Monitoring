#!/usr/bin/env bash

set -euo pipefail

: "${ACME_EMAIL:?Set ACME_EMAIL (GitHub variable, or export it locally)}"
: "${CONFIG_REPOSITORY_ID:?Set CONFIG_REPOSITORY_ID (GitHub variable, or export it locally)}"
: "${ARGOCD_GITHUB_CLIENT_ID:?Set ARGOCD_GITHUB_CLIENT_ID (GitHub variable, or export it locally)}"
: "${ARGOCD_GITHUB_CLIENT_SECRET:?Set ARGOCD_GITHUB_CLIENT_SECRET (GitHub secret, or export it locally)}"
: "${ARGOCD_GITHUB_APP_ID:?Set ARGOCD_GITHUB_APP_ID (GitHub variable, or export it locally)}"
: "${ARGOCD_GITHUB_APP_INSTALLATION_ID:?Set ARGOCD_GITHUB_APP_INSTALLATION_ID (GitHub variable, or export it locally)}"
: "${ARGOCD_GITHUB_APP_PRIVATE_KEY:?Set ARGOCD_GITHUB_APP_PRIVATE_KEY (GitHub secret, or export it locally)}"
: "${ARGOCD_WEBHOOK_SECRET:?Set ARGOCD_WEBHOOK_SECRET (GitHub secret, or export it locally)}"
: "${VAULT_ADMIN_PASSWORD:?Set VAULT_ADMIN_PASSWORD (GitHub secret, or export it locally)}"
: "${GRAFANA_ADMIN_PASSWORD:?Set GRAFANA_ADMIN_PASSWORD (GitHub secret, or export it locally)}"
: "${ALERT_EMAIL:?Set ALERT_EMAIL (GitHub variable, or export it locally)}"
: "${SMTP_USERNAME:?Set SMTP_USERNAME (GitHub variable, or export it locally)}"
: "${SMTP_PASSWORD:?Set SMTP_PASSWORD (GitHub secret, or export it locally)}"

cd "$(dirname "$0")/../environment/shared"

cat > terraform.tfvars <<EOF
# ── General ───────────────────────────────────────────────────────────────────
region = "us-east-1"
name   = "gitops-platform"

# ── Network and EKS ───────────────────────────────────────────────────────────
vpc_cidr           = "10.40.0.0/16"
kubernetes_version = "1.37"
instance_type      = "t3.large"
node_count         = 3

# ── Music store, ECR and GitHub OIDC ──────────────────────────────────────────
services = [
  "frontend", "api-gateway", "catalog-service", "inventory-service", "cart-service",
  "order-service", "payment-service", "shipping-service", "load-generator",
]
ecr_namespace        = "music-store"
github_owner_id      = 45766007
config_repository    = "PreciousDipe/GitOps_Platform_with_Monitoring"
config_repository_id = ${CONFIG_REPOSITORY_ID}

# ── DNS and TLS ───────────────────────────────────────────────────────────────
parent_zone_name = "preciousdipe.name.ng"
domain           = "platform.preciousdipe.name.ng"
acme_email       = "${ACME_EMAIL}"

# ── Argo CD sign-in with GitHub ───────────────────────────────────────────────
github_oauth_client_id     = "${ARGOCD_GITHUB_CLIENT_ID}"
github_oauth_client_secret = "${ARGOCD_GITHUB_CLIENT_SECRET}"

# ── Argo CD repo access (GitHub App) and webhook ──────────────────────────────
github_app_id              = "${ARGOCD_GITHUB_APP_ID}"
github_app_installation_id = "${ARGOCD_GITHUB_APP_INSTALLATION_ID}"
github_app_private_key     = <<KEY
${ARGOCD_GITHUB_APP_PRIVATE_KEY}
KEY
argocd_webhook_secret = "${ARGOCD_WEBHOOK_SECRET}"

# ── Secrets (stored in Vault) ─────────────────────────────────────────────────
vault_admin_password   = "${VAULT_ADMIN_PASSWORD}"
grafana_admin_password = "${GRAFANA_ADMIN_PASSWORD}"
alert_email            = "${ALERT_EMAIL}"
smtp_username          = "${SMTP_USERNAME}"
smtp_password          = "${SMTP_PASSWORD}"

# ── Cluster add-on versions ───────────────────────────────────────────────────
aws_load_balancer_controller_version = "v3.5.0"
cert_manager_version                 = "v1.21.2"
nginx_gateway_fabric_version         = "2.7.2"
gateway_api_version                  = "v1.6.1"
argocd_chart_version                 = "10.20.12"
vault_chart_version                  = "0.35.0"
vault_version                        = "2.2.2"
external_secrets_version             = "2.15.0"
kube_prometheus_stack_version        = "96.2.2"
loki_version                         = "7.7.0"
alloy_version                        = "1.17.0"
EOF

chmod 600 terraform.tfvars

echo "Generated infrastructure/environment/shared/terraform.tfvars (secrets hidden):"
awk '/^github_app_private_key/ { print "github_app_private_key     = \"***\""; skip = 1; next }
     skip && /^KEY$/ { skip = 0; next }
     !skip' terraform.tfvars |
  sed -E 's/^((github_oauth_client_secret|argocd_webhook_secret|vault_admin_password|grafana_admin_password|smtp_password) *= *).*/\1"***"/'
