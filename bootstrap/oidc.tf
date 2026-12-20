# GitHub Actions identity provider. IAM verifies GitHub's certificate through
# its trusted root store, so no thumbprint is configured.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}
