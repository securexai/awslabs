#!/usr/bin/env bash
#
# install-tools.sh - Install the pinned infrastructure tools into a directory.
#
# Reads versions and SHA-256 digests from versions.env (next to this script),
# downloads each release archive over HTTPS, verifies its digest and installs
# the binary. tools/Containerfile and the lint workflow both call this script,
# so local and CI runs use identical binaries.
#
# Idempotent: a rerun reinstalls the same verified binaries over existing ones.
# It writes only to DEST_DIR and a private temporary directory.
#
# Usage:
#   install-tools.sh DEST_DIR
#
# Compatibility: Bash 5.0+ on Linux x86_64 (the Fedora Toolbx image and the
# ubuntu-24.04 GitHub-hosted runner).

if ((BASH_VERSINFO[0] < 5)); then
  printf 'ERROR: this script requires Bash 5.0+. Current: %s\n' "$BASH_VERSION" >&2
  exit 69
fi

set -o nounset
set -o pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)" || exit 70
readonly SCRIPT_DIR
readonly VERSIONS_FILE="${SCRIPT_DIR}/versions.env"
readonly REQUIRED_PINS=(
  TERRAFORM_VERSION TERRAFORM_SHA256
  TFLINT_VERSION TFLINT_SHA256
  TRIVY_VERSION TRIVY_SHA256
  ACTIONLINT_VERSION ACTIONLINT_SHA256
  ZIZMOR_VERSION ZIZMOR_SHA256
)

declare -A PINS=()
TMP_DIR=''

log() { printf 'INFO: %s\n' "$*" >&2; }

die() {
  local code=$1
  shift
  printf 'ERROR: %s\n' "$*" >&2
  exit "$code"
}

cleanup() {
  if [[ -n "$TMP_DIR" && -d "$TMP_DIR" ]]; then
    rm -rf -- "$TMP_DIR"
  fi
}

load_pins() {
  local line key
  [[ -r "$VERSIONS_FILE" ]] || die 66 "cannot read ${VERSIONS_FILE}"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -z "$line" || "$line" == '#'* ]]; then
      continue
    fi
    if [[ "$line" =~ ^([A-Z][A-Z0-9_]*)=([A-Za-z0-9._-]+)$ ]]; then
      PINS["${BASH_REMATCH[1]}"]=${BASH_REMATCH[2]}
    else
      die 65 "malformed line in ${VERSIONS_FILE}: ${line}"
    fi
  done <"$VERSIONS_FILE"
  for key in "${REQUIRED_PINS[@]}"; do
    [[ -n "${PINS[$key]:-}" ]] || die 65 "missing ${key} in ${VERSIONS_FILE}"
    if [[ "$key" == *_SHA256 && ! "${PINS[$key]}" =~ ^[0-9a-f]{64}$ ]]; then
      die 65 "${key} is not a SHA-256 digest"
    fi
  done
}

# install_tool NAME URL SHA256 DEST_DIR
# Downloads an archive, verifies its digest and installs the binary called NAME.
install_tool() {
  local name=$1 url=$2 sha256=$3 dest_dir=$4
  local work archive binary
  work="${TMP_DIR}/${name}"
  archive="${work}/archive"
  mkdir -p -- "${work}/out" || die 73 "cannot create ${work}/out"

  log "installing ${name} from ${url}"
  curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
    --retry 3 --output "$archive" --url "$url" \
    || die 69 "download failed: ${url}"
  printf '%s  %s\n' "$sha256" "$archive" | sha256sum --check --status - \
    || die 65 "SHA-256 mismatch for ${url}"

  case "$url" in
    *.zip)
      unzip -q -o "$archive" -d "${work}/out" || die 65 "cannot unpack ${url}"
      ;;
    *.tar.gz)
      tar -xzf "$archive" -C "${work}/out" || die 65 "cannot unpack ${url}"
      ;;
    *)
      die 64 "unsupported archive type: ${url}"
      ;;
  esac

  binary=$(find "${work}/out" -type f -name "$name" -print -quit) \
    || die 70 "cannot search ${work}/out"
  [[ -n "$binary" ]] || die 65 "${name} binary not found in ${url}"
  install -m 0755 -- "$binary" "${dest_dir}/${name}" \
    || die 73 "cannot install ${name} into ${dest_dir}"
}

main() {
  local dest_dir platform
  (($# == 1)) || die 64 "usage: install-tools.sh DEST_DIR"
  dest_dir=$1
  platform="$(uname -s)-$(uname -m)" || die 70 "cannot detect the platform"
  [[ "$platform" == Linux-x86_64 ]] \
    || die 69 "only Linux x86_64 archives are pinned (found ${platform})"

  load_pins
  mkdir -p -- "$dest_dir" || die 73 "cannot create ${dest_dir}"
  TMP_DIR=$(mktemp -d) || die 73 "cannot create a temporary directory"
  trap cleanup EXIT

  install_tool terraform \
    "https://releases.hashicorp.com/terraform/${PINS[TERRAFORM_VERSION]}/terraform_${PINS[TERRAFORM_VERSION]}_linux_amd64.zip" \
    "${PINS[TERRAFORM_SHA256]}" "$dest_dir"
  install_tool tflint \
    "https://github.com/terraform-linters/tflint/releases/download/v${PINS[TFLINT_VERSION]}/tflint_linux_amd64.zip" \
    "${PINS[TFLINT_SHA256]}" "$dest_dir"
  install_tool trivy \
    "https://github.com/aquasecurity/trivy/releases/download/v${PINS[TRIVY_VERSION]}/trivy_${PINS[TRIVY_VERSION]}_Linux-64bit.tar.gz" \
    "${PINS[TRIVY_SHA256]}" "$dest_dir"
  install_tool actionlint \
    "https://github.com/rhysd/actionlint/releases/download/v${PINS[ACTIONLINT_VERSION]}/actionlint_${PINS[ACTIONLINT_VERSION]}_linux_amd64.tar.gz" \
    "${PINS[ACTIONLINT_SHA256]}" "$dest_dir"
  install_tool zizmor \
    "https://github.com/zizmorcore/zizmor/releases/download/v${PINS[ZIZMOR_VERSION]}/zizmor-x86_64-unknown-linux-gnu.tar.gz" \
    "${PINS[ZIZMOR_SHA256]}" "$dest_dir"

  log "installed terraform, tflint, trivy, actionlint and zizmor into ${dest_dir}"
}

main "$@"
