terraform {
  required_providers {
    kubernetes = { source = "hashicorp/kubernetes" }
    kubectl    = { source = "alekc/kubectl" }
  }
}

variable "environment" {
  description = "dev, staging or production: the namespace, the branch Argo CD reads and the Vault path"
  type        = string
}

variable "namespace_manifest" {
  description = "YAML of the namespace, its ResourceQuota and LimitRange"
  type        = string
}

variable "auto_sync" {
  description = "Let Argo CD sync and self-heal on its own (off for production: a release manager syncs)"
  type        = bool
}

variable "config_repository" {
  description = "owner/name of the repo Argo CD reads the overlay from"
  type        = string
}

variable "vault_version" {
  description = "Vault CLI image used by the password job"
  type        = string
}

data "kubectl_file_documents" "namespace" {
  content = var.namespace_manifest
}

resource "kubectl_manifest" "namespace" {
  for_each  = data.kubectl_file_documents.namespace.manifests
  yaml_body = each.value
}

resource "kubernetes_job_v1" "postgres_password" {
  metadata {
    name      = "postgres-password-${var.environment}"
    namespace = "vault"
  }

  spec {
    backoff_limit = 4

    template {
      metadata {}

      spec {
        service_account_name = "vault-bootstrap"
        restart_policy       = "Never"

        security_context {
          run_as_non_root = true
          run_as_user     = 100
          run_as_group    = 1000
        }

        container {
          name  = "password"
          image = "hashicorp/vault:${var.vault_version}"
          command = ["/bin/sh", "-c", <<-EOT
            set -eu
            export VAULT_ADDR=http://vault.vault.svc:8200
            VAULT_TOKEN=$(vault write -field=token auth/kubernetes/login role=bootstrap \
              jwt=@/var/run/secrets/kubernetes.io/serviceaccount/token)
            export VAULT_TOKEN
            if vault kv get "secret/postgres/${var.environment}" >/dev/null 2>&1; then
              echo "Postgres password for ${var.environment} already exists, keeping it"
            else
              vault kv put "secret/postgres/${var.environment}" \
                password="$(head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n')"
              echo "Created the Postgres password for ${var.environment}"
            fi
            vault token revoke -self
          EOT
          ]

          env {
            name  = "HOME"
            value = "/tmp"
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
    create = "5m"
  }
}

resource "kubectl_manifest" "application" {
  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name       = "music-store-${var.environment}"
      namespace  = "argocd"
      labels     = { environment = var.environment }
      finalizers = ["resources-finalizer.argocd.argoproj.io"]
    }
    spec = {
      project = "apps"
      source = {
        repoURL        = "https://github.com/${var.config_repository}.git"
        targetRevision = var.environment
        path           = "k8s/overlays/${var.environment}"
      }
      destination = { server = "https://kubernetes.default.svc", namespace = var.environment }
      syncPolicy = {
        automated   = var.auto_sync ? { prune = true, selfHeal = true } : null
        syncOptions = ["PruneLast=true"]
        retry       = { limit = 5, backoff = { duration = "10s", factor = 2, maxDuration = "3m" } }
      }
    }
  })

  depends_on = [kubectl_manifest.namespace, kubernetes_job_v1.postgres_password]
}
