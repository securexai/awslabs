# Apply role: administrator access, by the repository owner's decision, so new
# stacks need no bootstrap change. It is assumable only by jobs that run in the
# protected GitHub environment. The guardrail policy below holds deny rules for
# this role's own calls, listed under "Security notes" in README.md. It guards
# against mistakes and is not a security boundary: an administrator can create
# another role or user that the policy does not bind.

data "aws_iam_policy_document" "apply_trust" {
  statement {
    sid     = "GitHubActionsApply"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.oidc_subject_apply]
    }

    # The environment subject carries no branch, so pin it here as well as in
    # the environment's deployment branch policy.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:ref"
      values   = ["refs/heads/${var.deployment_branch}"]
    }
  }
}

resource "aws_iam_role" "apply" {
  name                 = "${var.project_name}-gha-apply"
  path                 = "/ci/"
  description          = "Role for terraform apply from the protected GitHub environment."
  assume_role_policy   = data.aws_iam_policy_document.apply_trust.json
  max_session_duration = 3600

  # The trust policy names the provider by ARN, so order the creation explicitly.
  depends_on = [aws_iam_openid_connect_provider.github]
}

resource "aws_iam_role_policy_attachment" "apply_admin" {
  role       = aws_iam_role.apply.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AdministratorAccess"

  # Attach the guardrails first, so an interrupted first apply does not leave
  # the role with administrator access alone.
  depends_on = [aws_iam_role_policy_attachment.apply_guardrails]
}

data "aws_iam_policy_document" "apply_guardrails" {
  # This role may read but not change the CI roles and policies (path /ci/) or
  # any OIDC identity provider. The deny covers this role's own calls only.
  statement {
    sid         = "ProtectCiIdentity"
    effect      = "Deny"
    not_actions = ["iam:Get*", "iam:List*"]
    resources = [
      "${local.iam_prefix}:role/ci/*",
      "${local.iam_prefix}:policy/ci/*",
      "${local.iam_prefix}:oidc-provider/*",
    ]
  }

  # This role cannot change the bucket-level settings of the state bucket
  # (policy, versioning, encryption, public access block, lifecycle, deletion).
  statement {
    sid         = "ProtectStateBucketSettings"
    effect      = "Deny"
    not_actions = ["s3:Get*", "s3:List*"]
    resources   = [local.state_bucket_arn]
  }

  statement {
    sid       = "ProtectBootstrapState"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = ["${local.state_bucket_arn}/bootstrap/*"]
  }

  statement {
    sid       = "ProtectStateHistory"
    effect    = "Deny"
    actions   = ["s3:DeleteObjectVersion"]
    resources = ["${local.state_bucket_arn}/*"]
  }
}

# A change to name, path or description replaces this policy, and the role has
# no guardrails from the detach until that apply finishes. Keep them stable.
resource "aws_iam_policy" "apply_guardrails" {
  name        = "${var.project_name}-gha-apply-guardrails"
  path        = "/ci/"
  description = "Deny rules for the apply role's own calls. See the Security notes in bootstrap/README.md."
  policy      = data.aws_iam_policy_document.apply_guardrails.json
}

resource "aws_iam_role_policy_attachment" "apply_guardrails" {
  role       = aws_iam_role.apply.name
  policy_arn = aws_iam_policy.apply_guardrails.arn
}
