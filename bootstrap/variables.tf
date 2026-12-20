variable "aws_region" {
  description = "The project's selected Region. Every Regional resource is created here."
  type        = string
  default     = "us-east-2"

  validation {
    condition     = can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.aws_region))
    error_message = "The aws_region value must be a Region code such as us-east-2."
  }
}

variable "project_name" {
  description = "Short name used as a prefix for the resources this stack creates."
  type        = string
  default     = "awslabs"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,20}$", var.project_name))
    error_message = "The project_name value must be 2-21 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "github_owner" {
  description = "GitHub account that owns the repository."
  type        = string
  default     = "securexai"
}

variable "github_repository" {
  description = "Name of the GitHub repository whose workflows may assume the CI roles."
  type        = string
  default     = "awslabs"
}

variable "github_environment" {
  description = "GitHub environment that gates terraform apply. The apply role trusts only this environment."
  type        = string
  default     = "lab"
}

variable "deployment_branch" {
  description = "Branch allowed to deploy to the environment and to run plans outside pull requests. Must be the repository's default branch, which the ruleset protects."
  type        = string
  default     = "main"
}

variable "required_status_checks" {
  description = "Status check names the default-branch ruleset requires. Leave empty until the checks have run at least once."
  type        = list(string)
  default     = []
}

variable "oidc_subject_prefix" {
  description = "Override for the GitHub OIDC subject prefix (repo:OWNER@OWNER_ID/REPO@REPO_ID). Null derives it from the GitHub API."
  type        = string
  default     = null
}

variable "state_noncurrent_version_days" {
  description = "Days to keep superseded state file versions before S3 expires them."
  type        = number
  default     = 90

  validation {
    condition     = var.state_noncurrent_version_days >= 30
    error_message = "Keep at least 30 days of state history."
  }
}
