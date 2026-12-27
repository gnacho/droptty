.DEFAULT_GOAL := help

UUID   := droptty@gnacho.github.io
SCHEMA := src/schemas/org.gnome.shell.extensions.droptty.gschema.xml
# What 0.2.5 saved is read from its own schema.
OLD_SCHEMA := src/schemas/org.gnome.shell.extensions.ghostty-quick-terminal.gschema.xml
ZIP    := dist/$(UUID).shell-extension.zip
JS     := $(shell find src tests -name '*.js')
PO     := $(wildcard po/*.po)
POT    := po/droptty.pot

ESLINT := node_modules/.bin/eslint

.PHONY: setup build install uninstall check fmt lint test clean docs/check js/check schema/check metadata/check po po/check release/check test/install test/headless test/container test/release screenshots help

##@ Bootstrap

setup: ## Install git hooks and generate tool shims
	@./.agents/bootstrap.sh

##@ Build & Quality

build: $(ZIP) ## Pack the extension into dist/

# gnome-extensions pack reads extra sources inside src; the licences sit at the
# root, hence the ../.
$(ZIP): $(JS) src/metadata.json src/droptty.conf $(SCHEMA) $(OLD_SCHEMA) $(PO) LICENSE LICENSE.MIT
	@mkdir -p dist
	gnome-extensions pack --force --out-dir=dist --extra-source=lib --extra-source=../LICENSE --extra-source=../LICENSE.MIT --extra-source=droptty.conf --schema=schemas/$(notdir $(SCHEMA)) --schema=schemas/$(notdir $(OLD_SCHEMA)) --podir=../po src

# Where GNOME Shell keeps what is the user's, for the shell of a recipe.
GNOME_DATA = $${XDG_DATA_HOME:-$$HOME/.local/share}/gnome-shell

# gnome-extensions removes the installed copy and then moves the new one from
# the cache, which it cannot do from another filesystem, so it is given a
# cache next to the extensions. Through a link, what it removes is what is in
# the directory the link points to, and a link inside the copy does the same to
# what that link points to.
install: build ## Install the packed extension for the current user
	@if [ -L "$(GNOME_DATA)/extensions/$(UUID)" ]; then \
		printf 'install: %s is a link: remove it and run this again\n' "$(GNOME_DATA)/extensions/$(UUID)" >&2; \
		exit 1; \
	fi
	@if [ -d "$(GNOME_DATA)/extensions/$(UUID)" ] && [ -n "$$(find "$(GNOME_DATA)/extensions/$(UUID)" -type l 2>/dev/null)" ]; then \
		printf 'install: %s has a link inside: remove it and run this again\n' "$(GNOME_DATA)/extensions/$(UUID)" >&2; \
		exit 1; \
	fi
	@mkdir -p "$(GNOME_DATA)"
	XDG_CACHE_HOME="$(GNOME_DATA)" gnome-extensions install --force $(ZIP)
	@printf 'Log out and back in, then: gnome-extensions enable $(UUID)\n'

# GNOME Shell removes what is in the directory of the extension, and through
# a link that is the directory the link points to.
uninstall: ## Remove the extension for the current user
	@if [ -L "$(GNOME_DATA)/extensions/$(UUID)" ]; then \
		printf 'uninstall: %s is a link: remove the link instead\n' "$(GNOME_DATA)/extensions/$(UUID)" >&2; \
		exit 1; \
	fi
	gnome-extensions uninstall $(UUID)

check: lint test test/install ## Run every quality gate (used by hooks and CI)

fmt: $(ESLINT) ## Fix what ESLint can fix
	$(ESLINT) . --fix

# pre-commit owns file hygiene, shellcheck and the editorial invariants, and
# calls the project gates below. Same set the installed git hooks run.
lint: ## Run every pre-commit hook across the tree
	pre-commit run --all-files --show-diff-on-failure

test: ## Run unit tests for the pure modules
	gjs -m tests/run.js

test/install: build ## Run install.sh against a server of its own
	@./test/install.sh $(ZIP) $(UUID)

test/headless: build ## Drive the built extension in an isolated headless shell
	@./test/headless/run.sh $(ZIP) $(UUID)
	@./test/headless/process.sh $(ZIP) $(UUID)

test/container: ## Run the headless tests on the oldest GNOME Shell and Ghostty
	@./test/container/run.sh

test/release: ## Update to the published release TAG in a headless shell
	@test -n "$(TAG)" || { printf 'test/release: pass TAG=vX.Y.Z\n' >&2; exit 1; }
	@./test/headless/release.sh $(UUID) $(TAG)

# SHOTS narrows it down to some of hero, prefs and shortcuts.
screenshots: build ## Take the readme pictures again in headless shells
	@./test/headless/screenshots.sh $(ZIP) $(UUID) $(SHOTS)

clean: ## Remove build artifacts
	rm -rf build dist

##@ Utilities

docs/check: ## Validate the docs wiki as an OKF v0.2 bundle
	@./.agents/scripts/docs-check.sh docs

# GNOME Shell's own ESLint rules, as the review guidelines recommend.
js/check: $(ESLINT) ## Lint JS with GNOME Shell's ESLint rules
	@$(ESLINT) . && printf 'js/check: ok\n'

$(ESLINT): package.json package-lock.json
	npm ci --no-audit --no-fund --loglevel=error
	@touch $(ESLINT)

# extensions.gnome.org owns the version field; shipping one breaks updates.
metadata/check: ## Validate metadata.json for extensions.gnome.org
	@python3 -c 'import json,sys; m=json.load(open("src/metadata.json")); \
	  sys.exit("metadata/check: drop the version field" if "version" in m else 0); ' \
	  && printf 'metadata/check: ok\n'

release/check: ## Check that TAG matches version-name in metadata.json
	@test -n "$(TAG)" || { printf 'release/check: pass TAG=vX.Y.Z\n'; exit 1; }
	@python3 -c 'import json,sys; m=json.load(open("src/metadata.json")); \
	  sys.exit(0 if "v"+m["version-name"]=="$(TAG)" else "release/check: tag $(TAG) does not match version-name "+m["version-name"])' \
	  && printf 'release/check: ok\n'

# Regenerates the template from the sources and merges it into every
# catalogue, leaving new strings untranslated rather than guessed.
#
# The header xgettext writes is thrown away for the one the template already
# carries, but it is asked for rather than omitted: told to omit it, xgettext
# has no charset to write in and falls back to ASCII, which silently drops
# every non-ASCII character out of the strings themselves. A msgid that lost
# its apostrophe stops matching the source, and gettext then finds nothing to
# translate and quietly answers in English.
po: ## Update the translation template and catalogues from the sources
	@xgettext --from-code=UTF-8 --language=JavaScript --keyword=_ --keyword=N_ --keyword=translate \
	  --package-name='Droptty' --copyright-holder='' \
	  --msgid-bugs-address='https://github.com/gnacho/droptty/issues' \
	  --add-comments=Translators --sort-by-file -o po/.full.pot \
	  $(shell find src -name '*.js' | sort)
	@sed '1,/^$$/d' po/.full.pot > po/.body.pot && rm -f po/.full.pot
	@head -11 $(POT) > po/.head.pot
	@cat po/.head.pot po/.body.pot > $(POT) && rm -f po/.head.pot po/.body.pot
	@for po in $(PO); do msgmerge --quiet --update --backup=none $$po $(POT); done
	@printf 'po: updated\n'

po/check: ## Check the catalogues compile and cover the template
	@for po in $(PO); do msgfmt --check -o /dev/null $$po || exit 1; done
	@for po in $(PO); do msgcmp $$po $(POT) || exit 1; done
	@printf 'po/check: ok\n'

schema/check: ## Validate the GSettings schema
	@glib-compile-schemas --strict --dry-run src/schemas && printf 'schema/check: ok\n'

help: ## Show this help
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} \
	  /^[a-zA-Z0-9_/-]+:.*?##/ { printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2 } \
	  /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) }' $(MAKEFILE_LIST)
