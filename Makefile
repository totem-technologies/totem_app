.PHONY: clean env-dev env-staging env-prod setup doctor prepare-native prepare-web prepare-ios run run-ios run-chrome run-web build-web-release serve-web deploy-web-staging deploy-web-production build-runner build-runner-watch install test test-report test-native test-web test-benchmark benchmark-build benchmark-serve benchmark widgetbook widgetbook-gen widgetbook-build test-widgetbook test-widgetbook-behavior test-widgetbook-comprehensive test-app test-core test-scripts lint lint-native lint-web format lint-changed test-changed generate_api_models githooks flutterfire release

APP_DIR := packages/totem_app
CORE_DIR := packages/totem_core
WEB_DIR := packages/totem_web
BENCHMARK_DIR := packages/totem_benchmark
WIDGETBOOK_DIR := packages/totem_widgetbook
WEB_VIDEO_FLAGS := --dart-define=WEBRTC_USE_HTML_ELEMENT_VIEW=true
FLUTTER ?= flutter
DART ?= dart
# CI resolves once with its selected SDK before invoking lint/test targets.
PREPARE_PUB ?= true

# Each Flutter suite also runs test files concurrently. Bound package-level
# parallelism to avoid starting four compilers and their workers at once.
TEST_JOBS ?= 2
TEST_REPORT_SUITE ?= all
TEST_REPORT_DIR ?= build/test-performance
TEST_ARGS ?=
DART_FILES = git ls-files -z --cached --others --exclude-standard -- '*.dart' ':(exclude)**/build/**' ':(exclude)**/.dart_tool/**' ':(exclude)**/.pub/**' ':(exclude)**/.pub-cache/**' ':(exclude)**/node_modules/**'

clean:
	@echo "Cleaning build artifacts..."
	cd $(CORE_DIR) && $(FLUTTER) clean
	cd $(APP_DIR) && $(FLUTTER) clean
	rm -rf $(APP_DIR)/build/
	rm -rf $(APP_DIR)/.dart_tool/build/

	rm -rf $(APP_DIR)/ios/.symlinks
	rm -rf $(APP_DIR)/ios/Flutter/Flutter.framework
	rm -rf $(APP_DIR)/ios/Flutter/App.framework
# 	rm -rf ~/Library/Developer/Xcode/DerivedData/*
	cd $(WEB_DIR) && $(FLUTTER) clean

# Compose packages/*/.env from the layered sources in config/ for a flavor.
# This is the single source of truth for runtime config; see config/README.md.
# A deploy overwrites .env with the deployed flavor, so run `make env-dev` to
# get back to your local development config.
env-dev:
	$(DART) scripts/setup_env.dart development

env-staging:
	$(DART) scripts/setup_env.dart staging

env-prod:
	$(DART) scripts/setup_env.dart production

setup:
	$(DART) scripts/sdk_management.dart setup '$(FLUTTER)'
	$(FLUTTER) pub get

doctor:
	$(DART) scripts/sdk_management.dart doctor '$(FLUTTER)'

# Resolve dependencies using the selected Flutter SDK.
prepare-native:
ifeq ($(PREPARE_PUB),true)
	$(FLUTTER) pub get
endif

prepare-web:
ifeq ($(PREPARE_PUB),true)
	$(FLUTTER) pub get
endif

prepare-ios:
	$(FLUTTER) pub get

run: prepare-native env-staging
	@echo "Running app..."
	cd $(APP_DIR) && $(FLUTTER) run

# Use RUN_ARGS='-d <ios-device-id>' to select an iOS device.
run-ios: prepare-ios env-staging
	cd $(APP_DIR) && $(FLUTTER) run $(RUN_ARGS)

# ASSET_BASE is empty in dev: the splash assets in web/index.html use the
# {{ASSET_BASE}} placeholder, so define it (to "") here or the token leaks into
# the splash <img>/background URLs. Empty means relative, which resolves fine
# against the dev server's "/" base href.
run-chrome: prepare-web env-dev
	@echo "Running app in Chrome..."
	cd $(WEB_DIR) && $(FLUTTER) run -d chrome $(WEB_VIDEO_FLAGS) --web-port=5173 --web-hostname=0.0.0.0 --web-define=ASSET_BASE="http://localhost:5173/"

run-web: prepare-web env-dev
	@echo "Running app in Web Server..."
	cd $(WEB_DIR) && $(FLUTTER) run -d web-server $(WEB_VIDEO_FLAGS) --web-port=5173 --wasm --web-hostname=0.0.0.0 --web-define=ASSET_BASE="http://localhost:5173/" --release

# Build the web app the way it deploys: mounted at /room/, assets fetched from
# a separate origin (here the local serve-web "CDN" on :5173). The `development`
# flavor maps to that local CDN and composes the development .env.
build-web-release: prepare-web env-dev
	@echo "Building web app..."
	$(DART) scripts/web_build.dart
	@echo "Built $(WEB_DIR)/build/web — serve it with: make serve-web"

# Serve the built bundle with CORS headers so an HTML document on another origin
# (e.g. Django at :8000) can fetch these assets via ASSET_BASE. Plain
# `python3 -m http.server` can't set headers, so use the helper script.
serve-web:
	$(DART) scripts/serve_web.dart 5173 $(WEB_DIR)/build/web

# Build with the staging worker as ASSET_BASE and deploy it to Cloudflare.
# Requires wrangler auth (bunx wrangler login, or CLOUDFLARE_API_TOKEN +
# CLOUDFLARE_ACCOUNT_ID).
deploy-web-staging: prepare-web env-staging
	@echo "Building web app (staging)"
	$(DART) scripts/web_build.dart
	cd $(WEB_DIR) && bunx wrangler deploy --env staging

deploy-web-production: prepare-web env-prod
	@echo "Building web app (production)"
	$(DART) scripts/web_build.dart
	cd $(WEB_DIR) && bunx wrangler deploy --env production

build-runner:
	@echo "Running build_runner for code generation..."
	cd $(CORE_DIR) && $(DART) run build_runner build --delete-conflicting-outputs
	cd $(APP_DIR) && $(DART) run build_runner build --delete-conflicting-outputs
# 	cd $(WEB_DIR) && dart run build_runner build --delete-conflicting-outputs

build-runner-watch:
	@echo "Running build_runner in watch mode..."
	cd $(APP_DIR) && $(DART) run build_runner watch --delete-conflicting-outputs

install: prepare-native

test: prepare-native
	$(MAKE) test-native test-web PREPARE_PUB=false TEST_PUB=--no-pub

# Records Flutter JSON test events separately per suite under build/.
# Select a package with TEST_REPORT_SUITE=core|app|web|benchmark|widgetbook|scripts.
test-report: prepare-native
	$(DART) scripts/test/performance_report.dart $(TEST_REPORT_SUITE) --jobs=$(TEST_JOBS) --flutter=$(FLUTTER) --output-dir=$(TEST_REPORT_DIR)

test-native: prepare-native
	@echo "Running native/shared tests..."
	$(MAKE) --jobs=$(TEST_JOBS) test-core test-app test-benchmark test-widgetbook-comprehensive test-scripts TEST_PUB=--no-pub

test-web: prepare-web
	@echo "Running web tests..."
	cd $(WEB_DIR) && $(FLUTTER) test --no-pub $(TEST_ARGS) --platform=chrome

test-benchmark:
	cd $(BENCHMARK_DIR) && $(FLUTTER) test $(TEST_PUB) $(TEST_ARGS)
	node --test scripts/benchmark/metrics.test.mjs

benchmark-build:
	node scripts/benchmark/run.mjs build $(BENCHMARK_ARGS)

benchmark-serve:
	node scripts/benchmark/run.mjs serve $(BENCHMARK_ARGS)

benchmark:
	node scripts/benchmark/run.mjs run $(BENCHMARK_ARGS)

# Widgetbook catalog of totem_core widgets. Run `make widgetbook-gen` after
# adding or changing a *.stories.dart file to regenerate the story code.
widgetbook:
	cd $(WIDGETBOOK_DIR) && $(FLUTTER) run -d chrome --web-port=5174

widgetbook-gen:
	cd $(WIDGETBOOK_DIR) && $(DART) run build_runner build

widgetbook-build:
	cd $(WIDGETBOOK_DIR) && $(FLUTTER) build web --release

test-widgetbook: test-widgetbook-comprehensive

# Run focused behavioral tests without rendering every catalog story.
test-widgetbook-behavior:
	cd $(WIDGETBOOK_DIR) && $(FLUTTER) test $(TEST_PUB) $(TEST_ARGS) test/catalog_frame_test.dart test/session_card_test.dart test/session_details_page_test.dart test/session_entry_early_arrival_test.dart

# Full story/scenario rendering and Widgetbook snapshot validation.
test-widgetbook-comprehensive:
	cd $(WIDGETBOOK_DIR) && $(FLUTTER) test $(TEST_PUB) $(TEST_ARGS)

test-app:
	@echo "Running app tests..."
	cd $(APP_DIR) && $(FLUTTER) test $(TEST_PUB) $(TEST_ARGS)

test-core:
	@echo "Running core tests..."
	cd $(CORE_DIR) && $(FLUTTER) test $(TEST_PUB) $(TEST_ARGS)

test-scripts:
	$(FLUTTER) test scripts/test $(TEST_PUB) $(TEST_ARGS)

lint: prepare-native
	$(MAKE) lint-native lint-web PREPARE_PUB=false

lint-native: prepare-native
	@echo "Running native/shared linter..."
	$(DART) run scripts/check_media_boundary.dart
	$(DART) run scripts/check_omittable_interpolation.dart
	cd $(APP_DIR) && $(FLUTTER) analyze --no-pub
	cd $(CORE_DIR) && $(FLUTTER) analyze --no-pub
	cd $(BENCHMARK_DIR) && $(FLUTTER) analyze --no-pub
	cd $(WIDGETBOOK_DIR) && $(FLUTTER) analyze --no-pub

lint-web: prepare-web
	@echo "Running Web linter..."
	cd $(WEB_DIR) && $(FLUTTER) analyze --no-pub

format:
	@echo "Formatting code..."
	# Skip generated output and dependency caches even if they are accidentally tracked.
	$(DART_FILES) | xargs -0 $(DART) format

lint-changed:
	$(DART) scripts/git_checks.dart pre-commit

test-changed:
	$(DART) scripts/git_checks.dart changed

generate_api_models:
	# cd $(CORE_DIR) && curl -L https://totem.local/api/mobile/openapi.json | $(DART) run degenerate -i - -o lib/core/api --verbose --clean; $(DART) format .
	cd $(CORE_DIR) && curl -L https://totem.org/api/mobile/openapi.json | dart run degenerate -i - -o lib/core/api --verbose --clean; dart format .

githooks:
	@echo "Setting up git hooks..."
	git config core.hooksPath .githooks
	@echo "Git hooks installed successfully!"

flutterfire:
	$(DART) pub global activate flutterfire_cli
	@command -v flutterfire >/dev/null 2>&1 || { echo "Error: flutterfire CLI not found. Install with: dart pub global activate flutterfire_cli"; exit 1; }
	@test -d $(APP_DIR) || { echo "Error: $(APP_DIR) not found."; exit 1; }
	@test -d $(WEB_DIR) || { echo "Error: $(WEB_DIR) not found."; exit 1; }
	@echo "Configuring Firebase for app package (android + ios)..."
	cd $(APP_DIR) && flutterfire configure --platforms=android,ios,windows,macos
	# @echo "Configuring Firebase for web package..."
	# cd $(WEB_DIR) && flutterfire configure --platforms=web

release:
	@echo "Creating release..."
	$(DART) scripts/release.dart
