# TFLint configuration shared by the terraform_tflint pre-commit hook and the
# lint workflow. The AWS ruleset version is pinned here.
tflint {
  required_version = ">= 0.66.0"
}

config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "all"
}

plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
