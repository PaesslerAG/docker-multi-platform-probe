#!/bin/bash
# Checks that the image tags in the examples match PROBE_VERSION in the
# Dockerfile. On a tag build, the Git tag must match too.
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(sed --quiet 's/^ARG PROBE_VERSION=//p' Dockerfile)"
tag="v${version%-*}"
mismatches="$(git grep --only-matching --extended-regexp 'multi-platform-probe:v[0-9]+(\.[0-9]+)*' \
  | awk -F 'multi-platform-probe:' -v tag="${tag}" '$NF != tag')"
if [[ -n "${mismatches}" ]]; then
  echo "::error::These image tags do not match PROBE_VERSION=${version} in the Dockerfile. Expected ${tag}."
  echo "${mismatches}"
  exit 1
fi
if [[ "${GITHUB_REF_TYPE-}" == tag && "${GITHUB_REF_NAME-}" != "${tag}" ]]; then
  echo "::error::The Git tag ${GITHUB_REF_NAME-} does not match PROBE_VERSION=${version} in the Dockerfile. Expected ${tag}."
  exit 1
fi
