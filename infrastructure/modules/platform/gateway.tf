data "http" "gateway_api_crds" {
  url = "https://github.com/kubernetes-sigs/gateway-api/releases/download/${var.gateway_api_version}/standard-install.yaml"

  lifecycle {
    postcondition {
      condition     = self.status_code == 200
      error_message = "Could not download Gateway API ${var.gateway_api_version} CRDs."
    }
  }
}

data "kubectl_file_documents" "gateway_api_crds" {
  content = data.http.gateway_api_crds.response_body
}

resource "kubectl_manifest" "gateway_api_crds" {
  for_each = data.kubectl_file_documents.gateway_api_crds.manifests

  yaml_body         = each.value
  server_side_apply = true
  force_conflicts   = true

  depends_on = [helm_release.aws_load_balancer_controller]
}

resource "helm_release" "nginx_gateway_fabric" {
  name             = "ngf"
  repository       = "oci://ghcr.io/nginx/charts"
  chart            = "nginx-gateway-fabric"
  version          = var.nginx_gateway_fabric_version
  namespace        = "nginx-gateway"
  create_namespace = true
  wait             = true
  timeout          = 600

  disable_openapi_validation = true

  depends_on = [kubectl_manifest.gateway_api_crds, helm_release.aws_load_balancer_controller]
}

resource "kubernetes_namespace_v1" "gateway" {
  metadata {
    name   = "gateway"
    labels = { "app.kubernetes.io/managed-by" = "terraform" }
  }

  depends_on = [helm_release.aws_load_balancer_controller]
}

resource "kubectl_manifest" "gateway_proxy" {
  yaml_body = yamlencode({
    apiVersion = "gateway.nginx.org/v1alpha2"
    kind       = "NginxProxy"
    metadata   = { name = "gateway-proxy", namespace = kubernetes_namespace_v1.gateway.metadata[0].name }
    spec = {
      kubernetes = {
        deployment = {
          container = {
            resources = {
              requests = { cpu = "50m", memory = "64Mi" }
              limits   = { cpu = "500m", memory = "256Mi" }
            }
          }
        }
        service = {
          type                  = "LoadBalancer"
          loadBalancerClass     = "service.k8s.aws/nlb"
          externalTrafficPolicy = "Cluster"
          patches = [{
            type = "StrategicMerge"
            value = {
              metadata = {
                annotations = {
                  "service.beta.kubernetes.io/aws-load-balancer-scheme"          = "internet-facing"
                  "service.beta.kubernetes.io/aws-load-balancer-nlb-target-type" = "ip"
                }
              }
            }
          }]
        }
      }
    }
  })

  depends_on = [helm_release.nginx_gateway_fabric]
}

resource "kubectl_manifest" "gateway_certificate" {
  yaml_body = yamlencode({
    apiVersion = "cert-manager.io/v1"
    kind       = "Certificate"
    metadata   = { name = "gateway-tls", namespace = kubernetes_namespace_v1.gateway.metadata[0].name }
    spec = {
      secretName = "gateway-tls"
      dnsNames   = ["*.${var.domain}"]
      issuerRef  = { name = "letsencrypt", kind = "ClusterIssuer", group = "cert-manager.io" }
    }
  })

  depends_on = [kubectl_manifest.letsencrypt_issuer]
}

resource "kubectl_manifest" "gateway" {
  yaml_body = yamlencode({
    apiVersion = "gateway.networking.k8s.io/v1"
    kind       = "Gateway"
    metadata   = { name = "gateway", namespace = kubernetes_namespace_v1.gateway.metadata[0].name }
    spec = {
      gatewayClassName = "nginx"
      infrastructure = {
        parametersRef = { group = "gateway.nginx.org", kind = "NginxProxy", name = "gateway-proxy" }
      }
      listeners = [{
        name     = "https"
        protocol = "HTTPS"
        port     = 443
        hostname = "*.${var.domain}"
        tls = {
          mode            = "Terminate"
          certificateRefs = [{ kind = "Secret", name = "gateway-tls" }]
        }
        allowedRoutes = {
          namespaces = {
            from     = "Selector"
            selector = { matchLabels = { "gateway-access" = "true" } }
          }
        }
      }]
    }
  })

  depends_on = [kubectl_manifest.gateway_proxy, kubectl_manifest.gateway_certificate]
}

resource "terraform_data" "wait_for_gateway_lb" {
  triggers_replace = [kubectl_manifest.gateway.uid]

  provisioner "local-exec" {
    interpreter = ["bash", "-c"]
    command     = <<-EOT
      for attempt in $(seq 1 60); do
        arn=$(aws resourcegroupstaggingapi get-resources --region "$REGION" \
          --resource-type-filters elasticloadbalancing:loadbalancer \
          --tag-filters "Key=service.k8s.aws/stack,Values=gateway/gateway-nginx" "Key=elbv2.k8s.aws/cluster,Values=$CLUSTER" \
          --query "ResourceTagMappingList[0].ResourceARN" --output text)
        if [ -n "$arn" ] && [ "$arn" != "None" ]; then
          aws elbv2 wait load-balancer-available --region "$REGION" --load-balancer-arns "$arn" && exit 0
        fi
        echo "Waiting for the gateway load balancer ($attempt/60)"
        sleep 10
      done
      echo "No gateway load balancer after 10 minutes. Check: kubectl -n gateway get svc gateway-nginx" >&2
      exit 1
    EOT
    environment = {
      REGION  = var.region
      CLUSTER = var.cluster_name
    }
  }
}

data "aws_lb" "gateway" {
  tags = {
    "service.k8s.aws/stack" = "gateway/gateway-nginx"
    "elbv2.k8s.aws/cluster" = var.cluster_name
  }

  depends_on = [terraform_data.wait_for_gateway_lb]
}

resource "aws_route53_record" "wildcard" {
  zone_id         = data.aws_route53_zone.parent.zone_id
  name            = "*.${var.domain}"
  type            = "A"
  allow_overwrite = true

  alias {
    name                   = data.aws_lb.gateway.dns_name
    zone_id                = data.aws_lb.gateway.zone_id
    evaluate_target_health = false
  }
}
