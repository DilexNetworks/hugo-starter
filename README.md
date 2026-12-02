# hugo-starter

A minimal, opinionated **Hugo starter repository** designed to be used with the
`core-tooling` process layer.

This repo is intentionally public and contains **no secrets**. It exists to
provide:

- a clean, minimal Hugo site layout
- a reproducible starting point for new sites
- a one-command bootstrap workflow

---

## Create a site

Use Bash, Git, GitHub CLI (`gh`), Make, rsync, and tar. Configure your Git
author name and email and sign in to GitHub with an account that can read the
private `DilexNetworks/core-tooling` repository. The bootstrap uses the existing
GitHub CLI sign-in for its downloads.

```bash
gh auth login --hostname github.com
gh repo clone https://github.com/DilexNetworks/hugo-starter
mkdir -p "$HOME/.local/bin"
ln -s "$PWD/hugo-starter/utils/bootstrap.sh" "$HOME/.local/bin/hugo-starter"
```

Keep the checkout where you cloned it so the link keeps working. Add
`$HOME/.local/bin` to your `PATH` if needed, then run from any directory:

```bash
hugo-starter my-new-site
```

You can also run `/path/to/hugo-starter/utils/bootstrap.sh my-new-site` directly.
The target must be new. The command resolves each latest published release to
a commit, downloads both snapshots, initializes versioning files, and creates
an initial Git commit. `CORE_MANIFEST.toml` records both pins. To select specific
versions, set `STARTER_REF` to a tag, branch, or commit and `TOOLING_TAG` to a
tooling tag before running the command. A failed release lookup stops creation
and reports which repository to check.

After bootstrapping:

```bash
cd my-new-site
make help
make doctor
make build
make dev
```

---

## What this repository contains

```text
site/
  config/_default/
    hugo.toml          # base Hugo configuration
  content/_index.md   # placeholder content
  layouts/partials/
    extend-head.html  # extension hook for modules/themes
  assets/
  static/

utils/
  bootstrap.sh        # one-shot project bootstrap script
  install-tooling.sh  # authenticated tooling install and update

Makefile              # enabled once core-tooling is installed
.gitignore
README.md
```

Everything under `site/` is copied verbatim into new projects.

---

## Tooling and workflow

This starter is designed to work with the **core process layer**:

- [`core-tooling`](https://github.com/DilexNetworks/core-tooling)
  - Makefile includes
  - release/versioning workflow
  - container-based Hugo helpers (optional)

New projects keep the vendored tooling under the Git-ignored `tooling/`
directory. After cloning a generated site, run `make tooling` to restore the
exact core-tooling commit in `CORE_MANIFEST.toml`. To change the pin, run
`make tooling-update TOOLING_VERSION=vX.Y.Z` with the desired tag, then review
the changes to `CORE_MANIFEST.toml`. For older starter refs whose Makefile lacks
these targets, run `./scripts/install-tooling.sh` directly, with an optional
tooling tag. Both operations require GitHub access.

---

## Hugo configuration

Hugo configuration lives under:

```text
site/config/_default/
```

The default `hugo.toml` supports Hugo Modules and is intended to be extended
rather than replaced.

The starter includes an `extend-head.html` partial compatible with Blowfish and
other module-based themes. It safely includes module-provided head assets when
present.

---

## Design principles

- boring over clever
- explicit over magical
- process separated from product
- easy to replace or rewrite

This repo is intentionally small. It should be easy to understand in one sitting.

---

## License

MIT
