# Bootstrap stack: remote state, GitHub OIDC trust, the two CI roles and the
# GitHub guardrails. Applied by a person, never by the pipeline (see README.md).

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "github_repository" "this" {
  name = var.github_repository
}

data "github_user" "owner" {
  username = var.github_owner
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  iam_prefix = "arn:${local.partition}:iam::${local.account_id}"

  state_bucket_name = "${var.project_name}-tfstate-${local.account_id}-${var.aws_region}"

  # Built from known values instead of resource attributes, so "terraform plan"
  # shows every policy in full rather than "(known after apply)".
  state_bucket_arn  = "arn:${local.partition}:s3:::${local.state_bucket_name}"
  oidc_provider_arn = "${local.iam_prefix}:oidc-provider/token.actions.githubusercontent.com"

  # Repositories created after 2026-07-15 use GitHub's immutable subject format,
  # which embeds the numeric owner and repository IDs. Check the live value with
  # "gh api repos/OWNER/REPO/actions/oidc/customization/sub".
  oidc_subject_prefix = coalesce(
    var.oidc_subject_prefix,
    "repo:${var.github_owner}@${data.github_user.owner.id}/${var.github_repository}@${data.github_repository.this.repo_id}",
  )

  oidc_subjects_plan = [
    "${local.oidc_subject_prefix}:pull_request",
    "${local.oidc_subject_prefix}:ref:refs/heads/${var.deployment_branch}",
  ]
  oidc_subject_apply = "${local.oidc_subject_prefix}:environment:${var.github_environment}"
}
