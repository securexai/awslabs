output "state_bucket_name" {
  description = "Name of the S3 bucket that holds Terraform state."
  value       = aws_s3_bucket.state.bucket
}

output "plan_role_arn" {
  description = "ARN of the read-only role used by terraform plan in GitHub Actions."
  value       = aws_iam_role.plan.arn
}

output "apply_role_arn" {
  description = "ARN of the role used by terraform apply in the protected environment."
  value       = aws_iam_role.apply.arn
}

output "oidc_subject_prefix" {
  description = "GitHub OIDC subject prefix the role trust policies match."
  value       = local.oidc_subject_prefix
}
