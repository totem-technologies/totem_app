.PHONY: clean env-dev env-staging env-prod setup doctor prepare-native prepare-web prepare-ios run run-ios run-chrome run-web build-web-release serve-web deploy-web-staging deploy-web-production build-runner build-runner-watch install test test-native test-web test-benchmark benchmark-build benchmark-serve benchmark widgetbook widgetbook-gen widgetbook-build test-app test-core test-core-flutter test-scripts lint lint-native lint-web lint-custom format lint-staged-custom test-changed ensure-very-good check-resolved generate_api_models githooks flutterfire release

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

VERY_GOOD_VERSION ?= 1.8.0
TEST_JOBS ?= 2
TEST_ARGS ?=
VERY_GOOD = $(DART) pub global run very_good_cli:very_good
TEST_COMMAND = $(VERY_GOOD) test
# These files depend on test-file isolation and must not share the optimized bundle.
TEST_CORE_VERY_GOOD_EXCLUDES = \
	--exclude-optimization='test/features/sessions/screens/error_screen_test.dart' \
	--exclude-optimization='test/features/sessions/screens/listening_turn_screen_test.dart' \
	--exclude-optimization='test/features/sessions/widgets/action_bar/action_bar_chat_button_test.dart' \
	--exclude-optimization='test/features/sessions/widgets/participant_reorder_modal_test.dart'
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

ensure-very-good:
	@if ! $(DART) pub global list | grep -Fqx 'very_good_cli $(VERY_GOOD_VERSION)'; then \
		$(DART) pub global activate very_good_cli $(VERY_GOOD_VERSION); \
	fi

test: test-native test-web

test-native: ensure-very-good check-resolved
	@echo "Running native/shared tests..."
	$(MAKE) --jobs=$(TEST_JOBS) test-core test-app test-benchmark test-scripts
	node --test .github/scripts/google-play-upload.test.mjs

test-web: ensure-very-good
	@echo "Running web tests on Chrome..."
	cd $(WEB_DIR) && $(TEST_COMMAND) $(TEST_ARGS) --platform=chrome

test-benchmark: ensure-very-good
	cd $(BENCHMARK_DIR) && $(TEST_COMMAND) $(TEST_ARGS)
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


test-app: ensure-very-good
	@echo "Running app tests..."
	cd $(APP_DIR) && $(TEST_COMMAND) $(TEST_ARGS)

test-core: ensure-very-good
	@echo "Running core tests..."
	cd $(CORE_DIR) && $(TEST_COMMAND) $(TEST_CORE_VERY_GOOD_EXCLUDES) $(TEST_ARGS)

# Plain Flutter remains available when it is faster on a developer's machine.
test-core-flutter:
	cd $(CORE_DIR) && $(FLUTTER) test --no-pub $(TEST_ARGS)

test-scripts: ensure-very-good
	$(TEST_COMMAND) $(TEST_ARGS)

check-resolved:
	@test -f .dart_tool/package_config.json || { echo 'Workspace dependencies are missing. Run flutter pub get from the repository root.' >&2; exit 1; }

lint: check-resolved lint-custom
	$(DART) analyze --fatal-infos packages

lint-custom:
	$(DART) run scripts/check_media_boundary.dart
	$(DART) run scripts/check_omittable_interpolation.dart

lint-native: prepare-native lint-custom
	@echo "Running native/shared linter..."
	cd $(APP_DIR) && $(DART) analyze --fatal-infos
	cd $(CORE_DIR) && $(DART) analyze --fatal-infos
	cd $(BENCHMARK_DIR) && $(DART) analyze --fatal-infos
	cd $(WIDGETBOOK_DIR) && $(DART) analyze --fatal-infos

lint-web: prepare-web
	@echo "Running Web linter..."
	cd $(WEB_DIR) && $(DART) analyze --fatal-infos

format:
	@echo "Formatting code..."
	# Skip generated output and dependency caches even if they are accidentally tracked.
	$(DART_FILES) | xargs -0 $(DART) format

lint-staged-custom:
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
