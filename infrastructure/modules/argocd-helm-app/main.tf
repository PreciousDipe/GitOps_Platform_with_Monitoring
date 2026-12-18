terraform {
  required_providers {
    kubectl = { source = "alekc/kubectl" }
  }
}

variable "name" {
  description = "Name of the Argo CD Application and the Helm release"
  type        = string
}

variable "namespace" {
  description = "Namespace the chart is installed into"
  type        = string
}

variable "repository" {
  description = "Helm repository URL"
  type        = string
}

variable "chart" {
  description = "Chart name"
  type        = string
}

variable "chart_version" {
  description = "Chart version"
  type        = string
}

variable "values" {
  description = "Helm values (YAML)"
  type        = string
  default     = ""
}

resource "kubectl_manifest" "this" {
  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name       = var.name
      namespace  = "argocd"
      finalizers = ["resources-finalizer.argocd.argoproj.io"]
    }
    spec = {
      project = "platform"
      source = {
        repoURL        = var.repository
        chart          = var.chart
        targetRevision = var.chart_version
        helm           = { releaseName = var.name, values = var.values }
      }
      destination = { server = "https://kubernetes.default.svc", namespace = var.namespace }
      syncPolicy = {
        automated   = { prune = true, selfHeal = true }
        syncOptions = ["ServerSideApply=true"]
      }
    }
  })

  wait_for {
    field {
      key   = "status.health.status"
      value = "Healthy"
    }
  }

  timeouts {
    create = "15m"
    update = "15m"
  }
}
