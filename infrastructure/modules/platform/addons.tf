locals {
  addons = "${path.module}/addons"

  joined = {
    for group in ["namespaces", "secrets", "monitoring"] : group => join("\n---\n", [
      for f in sort(fileset("${local.addons}/manifests/${group}", "*.yaml")) : file("${local.addons}/manifests/${group}/${f}")
    ])
  }
}

data "kubectl_file_documents" "namespaces" {
  content = local.joined["namespaces"]
}

resource "kubectl_manifest" "namespaces" {
  for_each  = data.kubectl_file_documents.namespaces.manifests
  yaml_body = each.value
}

data "kubectl_file_documents" "projects" {
  content = file("${local.addons}/manifests/projects.yaml")
}

resource "kubectl_manifest" "projects" {
  for_each  = data.kubectl_file_documents.projects.manifests
  yaml_body = each.value

  depends_on = [helm_release.argocd]
}

module "external_secrets" {
  source = "../argocd-helm-app"

  name          = "external-secrets"
  namespace     = "external-secrets"
  repository    = "https://charts.external-secrets.io"
  chart         = "external-secrets"
  chart_version = var.external_secrets_version
  values        = file("${local.addons}/values/external-secrets.yaml")

  depends_on = [kubectl_manifest.namespaces, kubectl_manifest.projects, kubernetes_job_v1.vault_bootstrap]
}

data "kubectl_file_documents" "secrets" {
  content = local.joined["secrets"]
}

resource "kubectl_manifest" "secrets" {
  for_each  = data.kubectl_file_documents.secrets.manifests
  yaml_body = each.value

  depends_on = [module.external_secrets]
}

module "kube_prometheus_stack" {
  source = "../argocd-helm-app"

  name          = "kube-prometheus-stack"
  namespace     = "observability"
  repository    = "https://prometheus-community.github.io/helm-charts"
  chart         = "kube-prometheus-stack"
  chart_version = var.kube_prometheus_stack_version
  values        = file("${local.addons}/values/kube-prometheus-stack.yaml")

  depends_on = [kubectl_manifest.secrets, kubernetes_storage_class_v1.gp3]
}

module "loki" {
  source = "../argocd-helm-app"

  name          = "loki"
  namespace     = "observability"
  repository    = "https://grafana.github.io/helm-charts"
  chart         = "loki"
  chart_version = var.loki_version
  values        = file("${local.addons}/values/loki.yaml")

  depends_on = [kubectl_manifest.namespaces, kubectl_manifest.projects, kubernetes_storage_class_v1.gp3]
}

module "alloy" {
  source = "../argocd-helm-app"

  name          = "alloy"
  namespace     = "observability"
  repository    = "https://grafana.github.io/helm-charts"
  chart         = "alloy"
  chart_version = var.alloy_version
  values        = file("${local.addons}/values/alloy.yaml")

  depends_on = [module.loki, kubectl_manifest.jaeger]
}

data "kubectl_file_documents" "jaeger" {
  content = file("${local.addons}/manifests/jaeger.yaml")
}

resource "kubectl_manifest" "jaeger" {
  for_each  = data.kubectl_file_documents.jaeger.manifests
  yaml_body = each.value

  depends_on = [kubectl_manifest.namespaces]
}

data "kubectl_file_documents" "monitoring" {
  content = local.joined["monitoring"]
}

resource "kubectl_manifest" "monitoring" {
  for_each  = data.kubectl_file_documents.monitoring.manifests
  yaml_body = each.value

  depends_on = [module.kube_prometheus_stack, kubectl_manifest.gateway]
}

resource "kubectl_manifest" "dashboards" {
  for_each = fileset("${local.addons}/dashboards", "*.json")

  yaml_body = yamlencode({
    apiVersion = "v1"
    kind       = "ConfigMap"
    metadata = {
      name        = "dashboard-${trimsuffix(each.value, ".json")}"
      namespace   = "observability"
      labels      = { grafana_dashboard = "1" }
      annotations = { grafana_folder = "Music Store" }
    }
    data = {
      (each.value) = file("${local.addons}/dashboards/${each.value}")
    }
  })

  server_side_apply = true
  force_conflicts   = true

  depends_on = [kubectl_manifest.namespaces]
}
