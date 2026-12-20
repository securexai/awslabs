# Credentials come from the environment (AWS_PROFILE and GITHUB_TOKEN).
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project_name
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}

provider "github" {
  owner = var.github_owner
}
