# -----------------------------------------------------------------------------
# Shared tooling
#
# This repo expects shared Makefile includes under ./tooling.
# If tooling is not installed yet, `make` will warn and provide a helper target.
#
# Install:
#   make tooling
# Update:
#   make tooling-update
# -----------------------------------------------------------------------------

TOOLING_DIR ?= tooling
TOOLING_MK_DIR := $(TOOLING_DIR)/mk

# If tooling is missing, don't fail on includes.
HAVE_TOOLING := $(wildcard $(TOOLING_MK_DIR)/core.mk)

ifeq ($(strip $(HAVE_TOOLING)),)
$(warning ⚠️  Shared tooling is not installed (missing $(TOOLING_MK_DIR)/core.mk).)
$(warning    Run 'make tooling' in a generated site to reinstall its pinned tooling.)
endif

.PHONY: tooling tooling-update

# Leave empty to reinstall the commit in CORE_MANIFEST.toml.
TOOLING_VERSION ?=

# Install tooling into ./tooling (no submodules).
tooling:
	@test -x ./scripts/install-tooling.sh || { echo "Create a site with utils/bootstrap.sh first." >&2; exit 1; }
	@./scripts/install-tooling.sh "$(TOOLING_VERSION)"

# Update tooling (re-run install script).
tooling-update: tooling

SITE_DIR ?= site

ifneq ($(strip $(HAVE_TOOLING)),)
include $(TOOLING_MK_DIR)/core.mk
include $(TOOLING_MK_DIR)/help.mk
include $(TOOLING_MK_DIR)/doctor.mk
include $(TOOLING_MK_DIR)/git.mk
include $(TOOLING_MK_DIR)/release.mk

# Optional (Hugo / container-based)
include $(TOOLING_MK_DIR)/container-hugo.mk
endif

# Hugo config lives under config/_default
HUGO_CONFIG_ARGS ?= --config $(SITE_DIR)/config/_default/hugo.toml
