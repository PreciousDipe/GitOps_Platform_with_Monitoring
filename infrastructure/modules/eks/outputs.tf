output "cluster_name" {
  description = "Only known once the nodes and add-ons are up, so everything that installs into the cluster waits for them"
  value       = aws_eks_cluster.this.name

  depends_on = [
    aws_eks_node_group.default,
    aws_eks_addon.coredns,
    aws_eks_addon.kube_proxy,
    aws_eks_addon.ebs_csi,
    aws_eks_addon.pod_identity_agent,
  ]
}

output "cluster_endpoint" {
  value = aws_eks_cluster.this.endpoint
}

output "cluster_certificate_authority_data" {
  value = aws_eks_cluster.this.certificate_authority[0].data
}
