# Bootstrap

This stack creates the trust that the pipeline depends on. A person applies it from a local checkout of `main`.
The pipeline never applies it: a change to this directory takes effect only when a person applies it.

## What it creates

| Resource | Purpose |
| --- | --- |
| S3 bucket `awslabs-tfstate-<account>-<region>` | Terraform state: versioned, SSE-S3 encrypted, private, TLS only. |
| IAM OIDC provider `token.actions.githubusercontent.com` | Lets GitHub Actions jobs sign in without stored keys. |
| Role `/ci/awslabs-gha-plan` | `ReadOnlyAccess` plus stack state read and lock. Trusted for pull requests and `main`. |
| Role `/ci/awslabs-gha-apply` | `AdministratorAccess` plus the guardrail policy. Trusted only for the `lab` environment on `main`. |
| Policy `/ci/awslabs-gha-apply-guardrails` | Deny rules for the apply role's own calls, listed under [Security notes](#security-notes). |
| GitHub environment `lab` | The owner must approve each deployment. Deployments come from `main` only. |
| Ruleset `default-branch` | Pull request required, linear history, no force-push, no deletion. |
| Actions variables | `AWS_REGION`, `TF_STATE_BUCKET`, `AWS_PLAN_ROLE_ARN`, and `AWS_APPLY_ROLE_ARN` in `lab`. |

## Security notes

- The apply role is an administrator of the AWS project. A job that runs in the `lab` environment on `main` can do
  anything the project's service control policies allow. The gates in front of it are the ruleset, the environment
  approval and actions pinned to commit SHAs.
- The guardrail policy guards against mistakes and is not a security boundary. For the apply role's own calls it
  denies four things: anything but reads on the roles and policies under `/ci/` and on IAM OIDC providers, anything
  but reads on the state bucket's settings, all access to the bootstrap state under `bootstrap/`, and deletion of
  state object versions. An administrator can still create another role or user that the policy does not bind.
- Before approving a deployment, look closely at any IAM role, user or policy in the plan, and review the pull
  request diff as well. Workflow changes, provisioners, external data sources and action or provider updates run
  with the apply role, and what they do does not appear in the plan as an IAM change. Provider code and external
  data sources also run earlier, with the plan role, when a pull request job makes the plan.
- The plan role is read-only, and any pull request job in this repository can assume it. A pull request has no single
  branch, so IAM Access Analyzer reports `SPECIFIC_GITHUB_REPO_AND_BRANCH_RECOMMENDED` for its trust policy. That
  warning is accepted for this role.
- `ReadOnlyAccess` covers data as well as configuration: S3 objects, DynamoDB items, SSM parameters, Lambda code and
  environment variables, and CloudWatch logs. It does not cover Secrets Manager secret values. Assume that pull
  request workflow code can read whatever a stack stores in the project.
- The OIDC subject uses GitHub's immutable format, `repo:OWNER@OWNER_ID/REPO@REPO_ID:...`. Compare the
  `oidc_subject_prefix` output with `gh api repos/securexai/awslabs/actions/oidc/customization/sub`.

## Prerequisites

- The `dev-infra-awslabs` toolbox (see the root README).
- AWS credentials for the project: `aws login --profile awslabs`.
- A `gh` login that can administer the repository: `gh auth status`.
- The Region shown in AWS Settings > View all projects > Overview > Additional Info > Region matches `aws_region`
  (default `us-east-2`).

## First apply

State is local for the first run because the bucket does not exist yet. Git ignores `backend_override.tf`, the
local state file and the plan file.

```bash
cd bootstrap
export AWS_PROFILE=awslabs
GITHUB_TOKEN="$(gh auth token)"
export GITHUB_TOKEN

cat > backend_override.tf <<'EOF'
terraform {
  backend "local" {}
}
EOF

terraform init
terraform plan -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
```

If the apply stops partway, run the plan and apply again: Terraform continues from the local state file.

Then move the state into the new bucket:

```bash
bucket="$(terraform output -raw state_bucket_name)"
rm -f backend_override.tf
terraform init -migrate-state -backend-config="bucket=${bucket}" -backend-config="region=us-east-2"
terraform plan
```

If the `terraform init` line fails, fix the cause and run that line again in the same shell, where `bucket` is still
set.

Delete `terraform.tfstate`, `terraform.tfstate.backup` and `bootstrap.tfplan` only after that last plan reports no
changes. Until then the local file is the only copy of the state.

## Later changes

Change the code through a pull request, then apply from `main`:

```bash
cd bootstrap
export AWS_PROFILE=awslabs
GITHUB_TOKEN="$(gh auth token)"
export GITHUB_TOKEN
terraform init -backend-config="bucket=<state bucket>" -backend-config="region=us-east-2"
terraform plan -out=bootstrap.tfplan
terraform apply bootstrap.tfplan
```

To require status checks, change the default of `required_status_checks` in `variables.tf` (for example `["lint"]`)
through a pull request, then apply. Do this only after each named check has run at least once: a required check that
has never reported blocks every merge. A value passed with `-var` lasts only until the next apply.

## Removing it

The state bucket has `prevent_destroy`, so `terraform destroy` stops before deleting state. The bootstrap's own state
is in that bucket too, so move it to a local file before emptying the bucket. To retire the lab:

1. Destroy every stack.
2. Remove the `prevent_destroy` rule from `state.tf` in a reviewed change, and check out `main`.
3. Move the bootstrap state to a local file with the commands below. Continue only if the plan at the end reports
   no changes: a plan that wants to create resources means the state was not moved.
4. Empty the bucket, including old versions and delete markers.
5. Run `terraform destroy`. If it stops partway, run it again. Delete `backend_override.tf` and the local state
   files only after it reports every resource destroyed: until then the local file is the only copy of the state.

Commands for step 3. If one fails before `terraform init -migrate-state` has succeeded, fix the cause and run them
again from `rm -f backend_override.tf`. After it has succeeded, run only `terraform plan` again:

```bash
cd bootstrap
export AWS_PROFILE=awslabs
GITHUB_TOKEN="$(gh auth token)"
export GITHUB_TOKEN

rm -f backend_override.tf
terraform init -backend-config="bucket=<state bucket>" -backend-config="region=us-east-2"

cat > backend_override.tf <<'EOF'
terraform {
  backend "local" {}
}
EOF

terraform init -migrate-state
terraform plan
```

These steps have not been run against the project yet.
