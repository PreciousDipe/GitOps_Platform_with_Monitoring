variable "name" {
  description = "Cluster name"
  type        = string
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version"
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets the control plane ENIs and the worker nodes use"
  type        = list(string)
}

variable "instance_type" {
  description = "Worker node instance type"
  type        = string
}

variable "node_count" {
  description = "Number of worker nodes"
  type        = number
}
