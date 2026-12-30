FVM ?= ./.fvm/flutter_sdk/bin/
.PHONY: help test lint build widgetbook harbor-push

help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | \
	  awk 'BEGIN {FS = ":.*?## "}; {printf "  %-14s %s\n", $$1, $$2}'

test: ## Run Flutter (frontend/) tests
	$(FVM)flutter test --concurrency=1

lint: ## Run flutter analyze and dart analyze, which have slightly different coverage
	@status=0; \
	$(FVM)flutter analyze || status=1; \
	$(FVM)dart analyze || status=1; \
	exit $$status

build: ## Build Flutter web frontend
	$(FVM)flutter pub get
	$(FVM)flutter build web --wasm --no-web-resources-cdn

widgetbook: ## Run the Widgetbook preview on port 14500
	$(FVM)flutter run -d web-server --web-port 14500 -t lib/widgetbook.dart

harbor-push: HARBOR_IMAGE := adregistry.fnal.gov/test/ap-python-launcher-app
harbor-push: HARBOR_IMAGE_TAG := $(HARBOR_IMAGE):$(HARBOR_TAG)
harbor-push: ## Build and push the Harbor image: make harbor-push HARBOR_TAG=<tag>. Requires Harbor authentication.
	@test -n "$(strip $(HARBOR_TAG))" || { echo "Usage: make harbor-push HARBOR_TAG=<tag>" >&2; exit 1; }
	$(MAKE) build
	docker build -t "$(HARBOR_IMAGE_TAG)" .
	docker push "$(HARBOR_IMAGE_TAG)"
