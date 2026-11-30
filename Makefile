# Common tasks. Run `make help` for the list.

RELEASE := dart run tool/release.dart

.PHONY: help get analyze test check release-dry release-patch release-minor release-major release

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

get: ## flutter pub get
	flutter pub get

analyze: ## flutter analyze
	flutter analyze --no-fatal-infos

test: ## flutter test
	flutter test

check: analyze test ## analyze + test

release-dry: ## Preview the next patch release (no changes)
	$(RELEASE) patch --dry-run

release-patch: ## Release X.Y.Z+1 and publish (push tag)
	$(RELEASE) patch --push

release-minor: ## Release X.Y+1.0 and publish (push tag)
	$(RELEASE) minor --push

release-major: ## Release X+1.0.0 and publish (push tag)
	$(RELEASE) major --push

release: ## Release a specific version: make release VERSION=1.2.3
	@test -n "$(VERSION)" || (echo "Usage: make release VERSION=1.2.3" && exit 1)
	$(RELEASE) $(VERSION) --push
