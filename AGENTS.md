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

- Prefer meaningful, deterministic, inexpensive behavioral tests and `package:checks`. Do not add tests merely for coverage or count; preserve important regression scenarios when consolidating.
- Keep unit tests free of network, real filesystem, platform channels, media devices, credentials, and wall-clock waits. Use small fakes, `Completer`, `fakeAsync`, or controlled widget pumps. Use `pumpAndSettle` only for finite animations.
- Keep leak tracking enabled and fix first-party leaks. Third-party exceptions must be narrow and test-local; LiveKit may remain suite-allowlisted. Never suppress router-stream leaks.

# Tooling and validation

- Use the Flutter SDK pinned in `.flutter-version` and its bundled Dart. Resolve dependencies with `flutter pub get` and maintain the root lockfile; see `README.md` for setup.
- Format modified Dart files and run targeted analysis and tests during implementation. Run comprehensive `make lint` and `make test` once for cross-package changes or when requested; CI remains the full-validation gate. Do not restore expensive pre-push checks.
- Do not suppress analyzer diagnostics or leaks to pass validation. Regenerate affected code using the repository's generation workflows; do not edit generated files by hand.
- Follow `packages/totem_widgetbook/README.md` for catalog conventions. Keep its package boundary and regenerate stories after editing them.

# Final self-review

- Review the diff for unnecessary code, accidental scope changes, lifecycle errors, stale documentation, generated-code drift, weak tests, and unsuppressed failures before declaring work complete.
