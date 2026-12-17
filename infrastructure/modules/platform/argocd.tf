locals {
  argocd_host     = "argocd.${var.domain}"
  config_repo_url = "https://github.com/${var.config_repository}.git"

  application_health = <<-EOT
    hs = {}
    hs.status = "Progressing"
    hs.message = ""
    if obj.status ~= nil and obj.status.health ~= nil then
      hs.status = obj.status.health.status
      if obj.status.health.message ~= nil then
        hs.message = obj.status.health.message
      end
    end
    return hs
  EOT

  rbac_policy = <<-EOT
    p, role:developer, applications, get, */*, allow
    p, role:developer, applications, sync, apps/music-store-dev, allow
    p, role:developer, applications, sync, apps/music-store-staging, allow
    p, role:developer, logs, get, apps/*, allow

    p, role:release-manager, applications, *, apps/*, allow
    p, role:release-manager, applications, get, */*, allow
    p, role:release-manager, logs, get, */*, allow

    g, developer, role:developer
    g, release-manager, role:release-manager
    g, ${var.github_admin}, role:admin
  EOT

  small = {
    requests = { cpu = "20m", memory = "64Mi" }
    limits   = { cpu = "200m", memory = "256Mi" }
  }
}

resource "kubernetes_namespace_v1" "argocd" {
  metadata {
    name   = "argocd"
    labels = { "gateway-access" = "true" }
  }

  depends_on = [helm_release.aws_load_balancer_controller]
}

resource "helm_release" "argocd" {
  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version
  namespace  = kubernetes_namespace_v1.argocd.metadata[0].name
  wait       = true
  timeout    = 600

  disable_openapi_validation = true

  values = [yamlencode({
    global = { domain = local.argocd_host }
    configs = {
      params = { "server.insecure" = true }
      cm = {
        "accounts.developer"       = "login"
        "accounts.release-manager" = "login"
        "dex.config" = yamlencode({
          connectors = [{
            type   = "github"
            id     = "github"
            name   = "GitHub"
            config = { clientID = var.github_oauth_client_id, clientSecret = "$dex.github.clientSecret" }
          }]
        })
        "resource.customizations.health.argoproj.io_Application" = local.application_health
      }
      rbac = {
        "policy.default" = ""
        "scopes"         = "[preferred_username]"
        "policy.csv"     = local.rbac_policy
      }
      secret = {
        githubSecret = var.argocd_webhook_secret
        extra        = { "dex.github.clientSecret" = var.github_oauth_client_secret }
      }
    }
    controller = {
      metrics   = { enabled = true }
      resources = { requests = { cpu = "250m", memory = "512Mi" }, limits = { cpu = "1", memory = "1Gi" } }
    }
    server = {
      metrics   = { enabled = true }
      resources = local.small
    }
    repoServer = {
      metrics   = { enabled = true }
      resources = { requests = { cpu = "50m", memory = "128Mi" }, limits = { cpu = "500m", memory = "512Mi" } }
    }
    applicationSet = {
      metrics   = { enabled = true }
      resources = local.small
    }
    redis         = { resources = local.small }
    dex           = { resources = local.small }
    notifications = { enabled = false }
  })]

  depends_on = [helm_release.cert_manager]
}

resource "kubernetes_secret_v1" "config_repo" {
  metadata {
    name      = "config-repo"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
    labels    = { "argocd.argoproj.io/secret-type" = "repository" }
  }

  data = {
    type                    = "git"
    url                     = local.config_repo_url
    githubAppID             = var.github_app_id
    githubAppInstallationID = var.github_app_installation_id
    githubAppPrivateKey     = var.github_app_private_key
  }

  depends_on = [helm_release.argocd]
}

resource "kubectl_manifest" "argocd_route" {
  yaml_body = yamlencode({
    apiVersion = "gateway.networking.k8s.io/v1"
    kind       = "HTTPRoute"
    metadata   = { name = "argocd-server", namespace = kubernetes_namespace_v1.argocd.metadata[0].name }
    spec = {
      parentRefs = [{ name = "gateway", namespace = "gateway", sectionName = "https" }]
      hostnames  = [local.argocd_host]
      rules      = [{ backendRefs = [{ name = "argocd-server", port = 80 }] }]
    }
  })

  depends_on = [helm_release.argocd, kubectl_manifest.gateway]
}

resource "kubectl_manifest" "root_app" {
  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata   = { name = "root", namespace = kubernetes_namespace_v1.argocd.metadata[0].name }
    spec = {
      project = "default"
      source = {
        repoURL        = local.config_repo_url
        targetRevision = "production"
        path           = "argocd"
      }
      destination = { server = "https://kubernetes.default.svc", namespace = "argocd" }
      syncPolicy = {
        automated = { prune = true, selfHeal = true }
      }
    }
  })

  depends_on = [
    kubernetes_secret_v1.config_repo,
    kubernetes_job_v1.vault_bootstrap,
    kubernetes_storage_class_v1.gp3,
    kubectl_manifest.gateway,
  ]
}
