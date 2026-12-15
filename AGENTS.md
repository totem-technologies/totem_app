# Engineering principles and code style

- Prefer less code and straightforward implementations. Read existing implementations and reuse components and framework APIs before adding utilities or layers.
- Prefer Flutter's built-in callback typedefs when their semantics match. Document non-obvious invariants, ownership, and platform workarounds; do not narrate obvious code.
- Keep formatting focused: use `dart format`, avoid unnecessary blank lines and unrelated churn.

# Architecture and Riverpod

- The server owns business state; LiveKit owns connection and media state. The client owns local preferences, ephemeral presentation, and explicit client-to-client features.
- Separate UI and data responsibilities, keep data flow unidirectional, and use immutable state where practical.
- Prefer generated Riverpod providers and declarative dependencies. Keep provider lifetimes and scopes intentional; expose reactive state through provider state, not public Notifier fields or getters. Use explicit methods for mutations, not writes during provider initialization.

# Lifecycle and performance

- Give every resource and asynchronous operation one lifecycle owner. Dispose subscriptions, timers, controllers, overlays, router refresh streams, and platform listeners with their owner. Remove an `OverlayEntry` before disposal; cleanup must be idempotent.
- Prefer cancellation, serialization, or single-flight work. Do not use generation counters, anonymous tokens, artificial timestamps, or UUIDs solely for async coordination. Keep genuine protocol identifiers, revisions, expiry times, and retry counters.
- Preserve media handoff, platform workarounds, and connection ownership. Optimize measured hot paths without recreating video renderers or adding speculative infrastructure.
- Create each app `GoRouter` once in the root `initState`; dispose it and its refresh stream together. Preserve raw auth-stream refresh when redirects require every emission.

# Testing

- Optimize for confidence per test, not coverage percentages or test count. Each test must protect meaningful behavior; remove or merge redundant tests rather than adding coverage at multiple layers or packages without justification. Preserve distinct lifecycle and regression scenarios.
- Default to unit tests and exercise business behavior at the lowest appropriate layer. Use widget tests only for widget-specific behavior; prefer real application logic with fake external dependencies and `package:checks`.
- Before adding any fake, mock, fixture, or helper, search the entire workspace for existing test support. Cross-package support lives in the development-only `packages/totem_test_support/`; package-specific support lives in `test/` trees, including `packages/totem_core/test/setup.dart`, `packages/totem_core/test/support/`, `packages/totem_core/test/features/sessions/session_test_fixtures.dart`, `packages/totem_core/test/features/sessions/livekit_mocks.dart`, and `packages/totem_app/test/support/` and `test/features/auth/`. Keep test infrastructure development-only, minimal, and opt-in.
- Share equivalent fake and mock implementations; configure different initial states or responses rather than declaring new classes. Prefer deleting duplicates over new abstraction layers; justify any genuinely necessary duplicate implementation. Give every test an independent instance and isolated state.
- Tests must be deterministic and independently runnable. Keep unit tests free of network, real filesystem, platform channels, media devices, credentials, and wall-clock waits. Use small fakes, `Completer`, `fakeAsync`, or controlled widget pumps; avoid unnecessary pumping and use `pumpAndSettle` only for finite animations.
- Preserve resource ownership and keep leak tracking enabled; fix first-party leaks. Third-party exceptions must be narrow and test-local; LiveKit may remain suite-allowlisted. Never suppress router-stream leaks.

# Tooling and validation

- Use the Flutter SDK pinned in `.flutter-version` and its bundled Dart. Resolve dependencies with `flutter pub get` and maintain the root lockfile; see `README.md` for setup.
- Format modified Dart files and run targeted analysis and tests during implementation. Run comprehensive `make lint` and `make test` once for cross-package changes or when requested; CI remains the full-validation gate. Do not restore expensive pre-push checks.
- Do not suppress analyzer diagnostics or leaks to pass validation. Regenerate affected code using the repository's generation workflows; do not edit generated files by hand.
- Follow `packages/totem_widgetbook/README.md` for catalog conventions. Keep its package boundary and regenerate stories after editing them.

# Final self-review

- Review the diff for unnecessary code, accidental scope changes, lifecycle errors, stale documentation, generated-code drift, weak tests, and unsuppressed failures before declaring work complete.

## Task completion

- For repository-wide tasks, inventory the full scope and maintain a checklist of outstanding work.
- Continue autonomously until every requirement and acceptance criterion is satisfied.
- Do not treat partial progress, successful compilation, or passing focused tests as task completion.
- Review the complete diff before finishing.
- Resolve actionable problems instead of reporting them as recommendations for future work.
- Preserve progress across context compaction.
- If blocked, complete all independent work before reporting the specific blocker.
- Ask the user only when a material decision, authorization, or unavailable information is required.
