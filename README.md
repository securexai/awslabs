# awslabs

A one-person AWS lab managed with Terraform through pull requests. The `main` branch is the source of truth:
a pull request shows the plan, and a merge applies it after approval in the `lab` GitHub environment. GitHub Actions
signs in to AWS with OpenID Connect (OIDC), so no AWS keys are stored anywhere.

Current status: this repository holds the tooling, the lint workflow and the bootstrap code. The plan, apply and
drift workflows and the first stack are added after the bootstrap has been applied.

## Layout

| Path | Purpose |
| --- | --- |
| `bootstrap/` | State bucket, GitHub OIDC provider, CI roles and GitHub guardrails. Applied by a person. |
| `stacks/<name>/` | One root module per independently applied unit, each with its own state key. Not added yet. |
| `modules/<name>/` | Reusable modules shared by stacks. |
| `tools/` | Project toolbox image and the pinned tool versions. |
| `.github/workflows/` | CI. Today: `lint.yml`. |

## Conventions

- One AWS project, one Region (`us-east-2`) and one environment (`lab`). Separate experiments by stack, not by
  environment.
- State lives in S3 under `stacks/<name>/terraform.tfstate` and is locked with the S3 lock file.
- Pull request jobs run with the plan role, which can read stack state and, through `ReadOnlyAccess`, most data
  stored in the project. This repository is public, so keep secrets out of state and plan output, and keep sensitive
  data out of the lab.
- IAM roles and policies under the `/ci/` path belong to `bootstrap/`. Stacks use another path.
- Changes reach `main` only through pull requests. Commit messages follow Conventional Commits
  (`commitlint.config.js`).

## Local toolbox

Terraform and the linters run in a project Toolbx container on Fedora 45, built on the `dev-infra` profile image
from [dev-toolbox](https://github.com/securexai/dev-toolbox). The image adds Terraform, TFLint, Trivy, actionlint
and zizmor at the versions in `tools/versions.env`. Each download is verified against the SHA-256 digest recorded
there.

### Fedora 45 parent images

dev-toolbox's `versions.env` selects Fedora 44 and its `setup.sh` always reads that file. Until dev-toolbox moves to
Fedora 45, build the parent images from a dev-toolbox checkout with the arguments and labels `setup.sh` passes. This
adds `fedora-45` tags next to the existing `fedora-44` images and changes nothing in dev-toolbox:

```bash
cd path/to/dev-toolbox
podman build --network pasta --build-arg FEDORA_RELEASE=45 \
  --tag localhost/dev-base:fedora-45 --file Containerfile .

base_id="$(podman image inspect --format '{{.Id}}' localhost/dev-base:fedora-45)"
podman build --network pasta --pull=never --build-arg "BASE_IMAGE=${base_id}" \
  --label "io.dev-toolbox.parent-id=${base_id}" \
  --tag localhost/dev-python:fedora-45 --file profiles/Containerfile.python .

python_id="$(podman image inspect --format '{{.Id}}' localhost/dev-python:fedora-45)"
podman build --network pasta --pull=never --build-arg "BASE_IMAGE=${python_id}" \
  --label "io.dev-toolbox.parent-id=${python_id}" \
  --tag localhost/dev-infra:fedora-45 --file profiles/Containerfile.infra .
```

### Project image and container

From this repository's root:

```bash
infra_id="$(podman image inspect --format '{{.Id}}' localhost/dev-infra:fedora-45)"
podman build --network pasta --pull=never --build-arg "BASE_IMAGE=${infra_id}" \
  --label "io.dev-toolbox.parent-id=${infra_id}" \
  --tag localhost/dev-infra-awslabs:fedora-45 --file tools/Containerfile tools
toolbox create --image localhost/dev-infra-awslabs:fedora-45 --container dev-infra-awslabs
toolbox enter dev-infra-awslabs
```

`--network pasta` is needed on hosts where Podman no longer supports `slirp4netns`.

## Checks

Inside the toolbox:

```bash
pre-commit install --install-hooks   # once per clone
pre-commit run --all-files
```

Run them on a feature branch: the `no-commit-to-branch` hook fails on `main` by design.

The hooks cover Terraform formatting and validation, TFLint, Trivy, actionlint, zizmor, ShellCheck, shfmt,
markdownlint, secret detection and commit messages. The `lint` workflow repeats the Terraform and workflow checks
in CI with the same pinned binaries.

## Bootstrap

[bootstrap/README.md](bootstrap/README.md) describes what the bootstrap creates and how to apply it.

## Updating pinned versions

Dependabot opens pull requests for GitHub Actions and for the Terraform providers in `bootstrap/`. These pins are
updated by hand:

- `tools/versions.env`: change the version and the SHA-256 digest of a tool together, taking the digest from the
  checksum file listed at the top of that file. Then rebuild the image, create a container under a new name
  (`toolbox create` does not update an existing one) and run the checks.
- `.tflint.hcl`: the TFLint AWS ruleset version.
- `.pre-commit-config.yaml`: hook revisions (`pre-commit autoupdate`).
- `bootstrap/versions.tf`: the Terraform version constraint, kept in step with `tools/versions.env`.
