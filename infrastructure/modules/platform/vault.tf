resource "random_password" "postgres" {
  for_each = toset(var.environments)

  length  = 32
  special = false
}

resource "aws_kms_key" "vault" {
  description             = "Auto-unseal key of the ${var.name} Vault"
  deletion_window_in_days = 7
  enable_key_rotation     = true
}

resource "aws_kms_alias" "vault" {
  name          = "alias/${var.name}-vault"
  target_key_id = aws_kms_key.vault.key_id
}

data "aws_iam_policy_document" "vault" {
  statement {
    actions   = ["kms:Encrypt", "kms:Decrypt", "kms:DescribeKey"]
    resources = [aws_kms_key.vault.arn]
  }
}

resource "aws_iam_role" "vault" {
  name               = "${var.name}-vault"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

resource "aws_iam_role_policy" "vault" {
  name   = "kms-auto-unseal"
  role   = aws_iam_role.vault.id
  policy = data.aws_iam_policy_document.vault.json
}

resource "aws_eks_pod_identity_association" "vault" {
  cluster_name    = var.cluster_name
  namespace       = "vault"
  service_account = "vault"
  role_arn        = aws_iam_role.vault.arn
}

resource "kubernetes_namespace_v1" "vault" {
  metadata {
    name   = "vault"
    labels = { "gateway-access" = "true" }
  }

  depends_on = [helm_release.aws_load_balancer_controller]
}

resource "helm_release" "vault" {
  name       = "vault"
  repository = "https://helm.releases.hashicorp.com"
  chart      = "vault"
  version    = var.vault_chart_version
  namespace  = kubernetes_namespace_v1.vault.metadata[0].name
  wait       = false

  disable_openapi_validation = true

  values = [yamlencode({
    injector = { enabled = false }
    server = {
      image       = { tag = var.vault_version }
      dataStorage = { size = "2Gi" }
      resources = {
        requests = { cpu = "100m", memory = "256Mi" }
        limits   = { cpu = "500m", memory = "512Mi" }
      }
      standalone = {
        enabled = true
        config  = <<-EOT
          ui            = true
          disable_mlock = true

          listener "tcp" {
            address         = "[::]:8200"
            cluster_address = "[::]:8201"
            tls_disable     = 1
          }

          storage "file" {
            path = "/vault/data"
          }

          seal "awskms" {
            region     = "${var.region}"
            kms_key_id = "${aws_kms_key.vault.key_id}"
          }
        EOT
      }
    }
  })]

  depends_on = [aws_eks_pod_identity_association.vault, kubernetes_storage_class_v1.gp3]
}

locals {
  vault_bootstrap = <<-EOT
    set -eu
    export VAULT_ADDR=http://vault.vault.svc:8200

    echo "Waiting for Vault to answer"
    until vault status >/dev/null 2>&1; [ $? -ne 1 ]; do sleep 3; done

    if vault status -format=json | grep -q '"initialized": false'; then
      echo "First run: initialising Vault (AWS KMS unseals it)"
      VAULT_TOKEN=$(vault operator init -recovery-shares=1 -recovery-threshold=1 -format=json |
        sed -n 's/.*"root_token": *"\([^"]*\)".*/\1/p')
      export VAULT_TOKEN
      until vault status >/dev/null 2>&1; do sleep 2; done

      vault secrets enable -path=secret kv-v2
      vault auth enable kubernetes
      vault write auth/kubernetes/config kubernetes_host=https://kubernetes.default.svc
      vault auth enable userpass
      printf 'path "*" {\n  capabilities = ["create", "read", "update", "patch", "delete", "list", "sudo"]\n}\n' |
        vault policy write admin -
      vault write auth/kubernetes/role/bootstrap \
        bound_service_account_names=vault-bootstrap bound_service_account_namespaces=vault \
        token_policies=admin token_ttl=15m

      echo "Revoking the root token"
      vault token revoke -self
    fi

    VAULT_TOKEN=$(vault write -field=token auth/kubernetes/login role=bootstrap \
      jwt=@/var/run/secrets/kubernetes.io/serviceaccount/token)
    export VAULT_TOKEN

    vault write auth/userpass/users/admin password="$VAULT_ADMIN_PASSWORD" token_policies=admin

    printf 'path "secret/data/*" {\n  capabilities = ["read"]\n}\n' | vault policy write external-secrets -
    vault write auth/kubernetes/role/external-secrets \
      bound_service_account_names=external-secrets bound_service_account_namespaces=external-secrets \
      token_policies=external-secrets token_ttl=1h

    vault kv put secret/observability \
      grafana_admin_password="$GRAFANA_ADMIN_PASSWORD" \
      smtp_username="$SMTP_USERNAME" \
      smtp_password="$SMTP_PASSWORD" \
      alert_email="$ALERT_EMAIL"

    for env in $ENVIRONMENTS; do
      vault kv put "secret/postgres/$env" password="$(printenv "POSTGRES_PASSWORD_$(echo "$env" | tr a-z A-Z)")"
    done

    vault token revoke -self
    echo "Vault is configured"
  EOT
}

resource "kubernetes_service_account_v1" "vault_bootstrap" {
  metadata {
    name      = "vault-bootstrap"
    namespace = kubernetes_namespace_v1.vault.metadata[0].name
  }
}

resource "kubernetes_secret_v1" "vault_bootstrap" {
  metadata {
    name      = "vault-bootstrap"
    namespace = kubernetes_namespace_v1.vault.metadata[0].name
  }

  data = merge(
    {
      VAULT_ADMIN_PASSWORD   = var.vault_admin_password
      GRAFANA_ADMIN_PASSWORD = var.grafana_admin_password
      SMTP_USERNAME          = var.smtp_username
      SMTP_PASSWORD          = var.smtp_password
      ALERT_EMAIL            = var.alert_email
    },
    { for env in var.environments : "POSTGRES_PASSWORD_${upper(env)}" => random_password.postgres[env].result },
  )
}

resource "kubernetes_job_v1" "vault_bootstrap" {
  metadata {
    name      = "vault-bootstrap"
    namespace = kubernetes_namespace_v1.vault.metadata[0].name
  }

  spec {
    backoff_limit = 4

    template {
      metadata {}

      spec {
        service_account_name = kubernetes_service_account_v1.vault_bootstrap.metadata[0].name
        restart_policy       = "Never"

        security_context {
          run_as_non_root = true
          run_as_user     = 100
          run_as_group    = 1000
        }

        container {
          name    = "bootstrap"
          image   = "hashicorp/vault:${var.vault_version}"
          command = ["/bin/sh", "-c", local.vault_bootstrap]

          env {
            name  = "ENVIRONMENTS"
            value = join(" ", var.environments)
          }

          env {
            name  = "HOME"
            value = "/tmp"
          }

          env_from {
            secret_ref {
              name = kubernetes_secret_v1.vault_bootstrap.metadata[0].name
            }
          }

          resources {
            requests = { cpu = "20m", memory = "32Mi" }
            limits   = { cpu = "200m", memory = "128Mi" }
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            capabilities {
              drop = ["ALL"]
            }
          }
        }
      }
    }
  }

  wait_for_completion = true

  timeouts {
    create = "10m"
    update = "10m"
  }

  lifecycle {
    replace_triggered_by = [kubernetes_secret_v1.vault_bootstrap]
  }

  depends_on = [helm_release.vault]
}

resource "kubectl_manifest" "vault_route" {
  yaml_body = yamlencode({
    apiVersion = "gateway.networking.k8s.io/v1"
    kind       = "HTTPRoute"
    metadata   = { name = "vault", namespace = kubernetes_namespace_v1.vault.metadata[0].name }
    spec = {
      parentRefs = [{ name = "gateway", namespace = "gateway", sectionName = "https" }]
      hostnames  = ["vault.${var.domain}"]
      rules      = [{ backendRefs = [{ name = "vault", port = 8200 }] }]
    }
  })

  depends_on = [helm_release.vault, kubectl_manifest.gateway]
}
