#!/usr/bin/env bash
set -euo pipefail

usage() {
  echo "Usage: hugo-starter <target-directory>"
}

if [[ $# -eq 1 && ( $1 == --help || $1 == -h ) ]]; then
  usage
  exit
fi
if [[ $# -ne 1 || -z $1 ]]; then
  usage >&2
  exit 2
fi

# Resolve the companion installer when invoked via a link in the user's PATH.
script=${BASH_SOURCE[0]}
while [[ -L $script ]]; do
  link=$(readlink "$script")
  case "$link" in
    /*) script=$link ;;
    *) script=$(dirname "$script")/$link ;;
  esac
done
installer=$(CDPATH='' cd -- "$(dirname "$script")" && pwd)/install-tooling.sh
if [[ ! -f $installer ]]; then
  printf 'Error: Missing companion installer %s. Use the complete hugo-starter checkout.\n' "$installer" >&2
  exit 1
fi
# shellcheck source=utils/install-tooling.sh
source "$installer"

target=$1
[[ $target == /* ]] || target=$PWD/$target
while [[ $target != / && $target == */ ]]; do target=${target%/}; done
[[ ! -e $target && ! -L $target ]] || fail "Target path already exists: $target"

require_commands gh git install make rsync tar
if ! git var GIT_AUTHOR_IDENT >/dev/null || ! git var GIT_COMMITTER_IDENT >/dev/null; then
  fail "Set up your Git author identity before creating a site (user.name and user.email)."
fi

starter_repo=${ORG:-DilexNetworks}/${STARTER_REPO:-hugo-starter}
tooling_repo=${ORG:-DilexNetworks}/${CORE_TOOLING_REPO:-core-tooling}
validate_repo "$starter_repo"
validate_repo "$tooling_repo"
starter_ref=${STARTER_REF:-}
tooling_tag=${TOOLING_TAG:-}
[[ -z $starter_ref ]] || validate_ref "$starter_ref"
[[ -z $tooling_tag ]] || validate_ref "$tooling_tag"

GH_DEBUG='' GH_PROMPT_DISABLED=1 gh auth status --active --hostname github.com >/dev/null 2>&1 ||
  fail "GitHub authentication check failed. Check your connection and run 'gh auth status --hostname github.com' or 'gh auth login --hostname github.com'."

starter_lookup=$starter_ref
if [[ -z $starter_ref ]]; then
  starter_ref=$(latest_release "$starter_repo")
  starter_lookup=refs/tags/$starter_ref
fi
if [[ -z $tooling_tag ]]; then
  tooling_tag=$(latest_release "$tooling_repo")
fi
starter_sha=$(resolve_commit "$starter_repo" "$starter_lookup")
tooling_sha=$(resolve_commit "$tooling_repo" "refs/tags/$tooling_tag")

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
project=$tmp/project
printf 'Fetching %s@%s (%s)\n' "$starter_repo" "$starter_ref" "$starter_sha"
download_snapshot "$starter_repo" "$starter_sha" "$project"
[[ -d $project/site ]] || fail "The starter snapshot has no site/ directory."

mkdir -p "$project/scripts"
install -m 755 "$installer" "$project/scripts/install-tooling.sh"
ln -sf install-tooling.sh "$project/scripts/update-tooling.sh"

# Older published starters passed a fixed default tag to the installer.
# Route their plain 'make tooling' through the recorded pin as well.
if [[ -f $project/Makefile ]]; then
  sed 's/^TOOLING_VERSION ?= v0\.1\.4$/TOOLING_VERSION ?=/' "$project/Makefile" > "$tmp/Makefile"
  mv "$tmp/Makefile" "$project/Makefile"
else
  cat > "$project/Makefile" <<'MAKEFILE'
SITE_DIR ?= site
.DEFAULT_GOAL := help

.PHONY: tooling tooling-update
tooling:
	@./scripts/install-tooling.sh "$(TOOLING_VERSION)"
tooling-update: tooling

include tooling/mk/core.mk
include tooling/mk/help.mk
include tooling/mk/doctor.mk
include tooling/mk/git.mk
include tooling/mk/release.mk
include tooling/mk/container-hugo.mk

HUGO_CONFIG_ARGS ?= --config $(SITE_DIR)/config/_default/hugo.toml
MAKEFILE
fi

generated_at=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
cat > "$project/CORE_MANIFEST.toml" <<EOF
schema = "core.manifest/v1"
generated_at = "$generated_at"

[components.hugo_starter]
repo = "$starter_repo"
ref = "$starter_ref"
commit = "$starter_sha"
resolved_ref = "$starter_ref"
bootstrap_script = "utils/bootstrap.sh"
copied_paths = ["site/"]

[components.core_tooling]
repo = "$tooling_repo"
tag = "$tooling_tag"
commit = "$tooling_sha"
installed_to = "tooling/"
EOF

(
  cd "$project"
  install_tooling "$tooling_repo" "$tooling_tag" "$tooling_sha"
  unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN
  version_from_starter=
  if [[ -f VERSION && ! -e .bumpversion.cfg ]]; then
    version_from_starter=$(< VERSION)
  fi
  make -s init-versioning || fail "Could not initialize site versioning."
  if [[ $version_from_starter =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && -f .bumpversion.cfg ]]; then
    # Preserve the starter's VERSION when the tooling supplies a new config.
    sed "s/^current_version = .*/current_version = $version_from_starter/" .bumpversion.cfg > "$tmp/bumpversion.cfg"
    mv "$tmp/bumpversion.cfg" .bumpversion.cfg
  fi
  git init -q --initial-branch=main || fail "Could not initialize Git."
  if ! git -c core.excludesFile=/dev/null check-ignore -q tooling/; then
    printf '\n/tooling/\n' >> .gitignore
  fi
  git add -A || fail "Could not stage the generated site."
  git commit -qm "chore: bootstrap site from $starter_repo@$starter_ref + core-tooling $tooling_tag" ||
    fail "Could not create the initial Git commit."
)

# Leave the requested destination available for a retry until setup succeeds.
mkdir -p -- "$(dirname "$target")"
mkdir -- "$target" || fail "Could not create target directory: $target"
rsync -a "$project/" "$target/" || fail "Could not copy the completed site to $target."

printf '\nCreated %s\n' "$target"
printf 'Next, run cd %q and make help.\n' "$target"
