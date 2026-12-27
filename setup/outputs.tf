output "role_arns" {
  value = { for name, role in aws_iam_role.github : name => role.arn }
}

output "ecr_repositories" {
  value = [for repo in aws_ecr_repository.service : repo.repository_url]
}
