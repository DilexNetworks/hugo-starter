#!/usr/bin/env bash

fail() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

require_commands() {
  local name
  for name in "$@"; do
    command -v "$name" >/dev/null 2>&1 || fail "Missing required command: $name"
  done
}

validate_repo() {
  [[ $1 =~ ^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$ && $1 != */. && $1 != */.. ]] ||
    fail "Expected a GitHub repository in OWNER/REPO form."
}

validate_ref() {
  [[ $1 =~ ^[A-Za-z0-9_.+/-]+$ && $1 != /* && $1 != */ && $1 != *..* && $1 != *//* ]] ||
    fail "Invalid GitHub ref: $1"
}

validate_sha() {
  [[ $1 =~ ^[0-9a-f]{40}$ ]] || fail "GitHub did not provide a valid commit SHA."
}

github_api() {
  # Suppress diagnostics that could contain temporary private archive URLs.
  GH_DEBUG='' GH_PROMPT_DISABLED=1 gh api --hostname github.com "$@" 2>/dev/null
}

latest_release() {
  local repo=$1 tag
  printf 'Resolving latest release for %s\n' "$repo" >&2
  tag=$(github_api "repos/$repo/releases/latest" --jq .tag_name) ||
    fail "Could not read the latest release for $repo. Check your GitHub login, repository access, connection, and whether the repository has a published release."
  [[ -n $tag && $tag != null ]] || fail "No release tag returned for $repo."
  validate_ref "$tag"
  printf '%s\n' "$tag"
}

resolve_commit() {
  local repo=$1 ref=$2 sha
  sha=$(github_api "repos/$repo/commits/$ref" --jq .sha) ||
    fail "Could not resolve $repo@$ref. Verify the ref and your GitHub access and connection."
  validate_sha "$sha"
  printf '%s\n' "$sha"
}

download_snapshot() {
  local repo=$1 sha=$2 destination=$3
  mkdir -p -- "$destination"
  github_api "repos/$repo/tarball/$sha" > "$destination.tar.gz" ||
    fail "Could not download $repo@$sha. Check your GitHub access and connection."
  tar -xzf "$destination.tar.gz" --strip-components 1 -C "$destination" ||
    fail "Could not unpack the archive for $repo@$sha."
  rm -- "$destination.tar.gz"
}

install_tooling() (
  local repo=$1 tag=$2 sha=$3 tmp
  tmp=$(mktemp -d)
  trap 'rm -rf -- "$tmp"' EXIT
  printf 'Installing %s@%s (%s)\n' "$repo" "$tag" "$sha"
  download_snapshot "$repo" "$sha" "$tmp/source"
  [[ -f $tmp/source/mk/core.mk ]] || fail "The tooling snapshot has no mk/core.mk."

  mkdir -p tooling "$tmp/source/templates"
  printf '%s\n' "$tag" > "$tmp/source/CORE_TOOLING_VERSION"
  printf '%s\n' "$sha" > "$tmp/source/CORE_TOOLING_COMMIT"
  rsync -a --delete --delay-updates "$tmp/source/mk" "$tmp/source/templates" \
    "$tmp/source/CORE_TOOLING_VERSION" "$tmp/source/CORE_TOOLING_COMMIT" tooling/
)

read_pin() {
  awk -F '"' -v key="$1" '
    /^\[/ { core = ($0 == "[components.core_tooling]") }
    core && $1 == key " = " { print $2; exit }
  ' CORE_MANIFEST.toml
}

main() (
  [[ $# -le 1 ]] || fail "Usage: $0 [core-tooling release tag]"
  [[ -f CORE_MANIFEST.toml ]] || fail "Run this command from the root of a generated site with CORE_MANIFEST.toml."
  require_commands gh rsync tar

  local repo pinned_tag pinned_sha tag sha updated_manifest lock=.tooling-install.lock
  mkdir "$lock" || fail "Could not reserve $lock. Check for another tooling install in this site."
  trap 'rm -f -- "$lock/manifest"; rmdir -- "$lock"' EXIT

  repo=$(read_pin repo)
  pinned_tag=$(read_pin tag)
  pinned_sha=$(read_pin commit)
  validate_repo "$repo"
  validate_ref "$pinned_tag"
  validate_sha "$pinned_sha"

  tag=${1:-$pinned_tag}
  validate_ref "$tag"
  if [[ $tag == "$pinned_tag" ]]; then
    install_tooling "$repo" "$pinned_tag" "$pinned_sha"
    return
  fi

  sha=$(resolve_commit "$repo" "refs/tags/$tag")
  updated_manifest=$lock/manifest
  awk -v tag="$tag" -v sha="$sha" '
    /^\[/ { core = ($0 == "[components.core_tooling]") }
    core && /^tag = / { $0 = "tag = \"" tag "\"" }
    core && /^commit = / { $0 = "commit = \"" sha "\"" }
    { print }
  ' CORE_MANIFEST.toml > "$updated_manifest"
  install_tooling "$repo" "$tag" "$sha"
  chmod 644 "$updated_manifest"
  mv -- "$updated_manifest" CORE_MANIFEST.toml
)

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  set -euo pipefail
  main "$@"
fi
