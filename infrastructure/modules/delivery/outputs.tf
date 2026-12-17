output "ci_role_arn" {
  value = aws_iam_role.ci.arn
}

output "terraform_role_arn" {
  value = aws_iam_role.terraform.arn
}

output "ecr_registry" {
  value = split("/", values(aws_ecr_repository.service)[0].repository_url)[0]
}
