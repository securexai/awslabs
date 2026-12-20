# Partial configuration: the bucket name contains the AWS account ID, so the
# bucket and Region are passed to "terraform init" instead of being committed.
# README.md in this directory has the first-run and state migration steps.
terraform {
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}
