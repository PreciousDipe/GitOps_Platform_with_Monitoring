variable "name" {
  description = "Name prefix of the IAM roles"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster the Terraform role administers"
  type        = string
}

variable "services" {
  description = "One ECR repository is created per service"
  type        = list(string)
}

variable "ecr_namespace" {
  description = "Prefix of the ECR repository names"
  type        = string
}

variable "github_owner_id" {
  description = "Numeric ID of the GitHub owner"
  type        = number
}

variable "config_repository" {
  description = "owner/name of this repo"
  type        = string
}

variable "config_repository_id" {
  description = "Numeric ID of this repo"
  type        = number
}
