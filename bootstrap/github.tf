# GitHub side of the trust: the protected environment that gates apply, the
# default-branch ruleset and the variables the workflows read.

resource "github_repository_environment" "apply" {
  repository          = data.github_repository.this.name
  environment         = var.github_environment
  can_admins_bypass   = false
  prevent_self_review = false

  reviewers {
    users = [tonumber(data.github_user.owner.id)]
  }

  deployment_branch_policy {
    protected_branches     = false
    custom_branch_policies = true
  }
}

resource "github_repository_environment_deployment_policy" "apply" {
  repository     = data.github_repository.this.name
  environment    = github_repository_environment.apply.environment
  branch_pattern = var.deployment_branch
}

resource "github_repository_ruleset" "default_branch" {
  name        = "default-branch"
  repository  = data.github_repository.this.name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      # Name the deployment branch as well, so it stays protected if the
      # repository's default branch is changed later.
      include = ["~DEFAULT_BRANCH", "refs/heads/${var.deployment_branch}"]
      exclude = []
    }
  }

  rules {
    deletion                = true
    non_fast_forward        = true
    required_linear_history = true

    # A sole maintainer cannot approve their own pull request, so no approving
    # review is required. The environment approval is the human gate.
    pull_request {
      required_approving_review_count = 0
    }

    dynamic "required_status_checks" {
      for_each = length(var.required_status_checks) > 0 ? [1] : []

      content {
        strict_required_status_checks_policy = true

        dynamic "required_check" {
          for_each = toset(var.required_status_checks)

          content {
            context = required_check.value
          }
        }
      }
    }
  }

  # Deployments are meant to come from the default branch. This check stops the
  # plan when var.deployment_branch differs from it, for example after the
  # default branch is changed in GitHub: set the variable to the new default.
  lifecycle {
    precondition {
      condition     = var.deployment_branch == data.github_repository.this.default_branch
      error_message = "The deployment_branch value must be the repository's default branch."
    }
  }
}

resource "github_actions_variable" "aws_region" {
  repository    = data.github_repository.this.name
  variable_name = "AWS_REGION"
  value         = var.aws_region
}

resource "github_actions_variable" "state_bucket" {
  repository    = data.github_repository.this.name
  variable_name = "TF_STATE_BUCKET"
  value         = aws_s3_bucket.state.bucket
}

resource "github_actions_variable" "plan_role_arn" {
  repository    = data.github_repository.this.name
  variable_name = "AWS_PLAN_ROLE_ARN"
  value         = aws_iam_role.plan.arn
}

resource "github_actions_environment_variable" "apply_role_arn" {
  repository    = data.github_repository.this.name
  environment   = github_repository_environment.apply.environment
  variable_name = "AWS_APPLY_ROLE_ARN"
  value         = aws_iam_role.apply.arn
}
