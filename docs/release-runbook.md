# Release runbook

## Staging review and QA

Before production approval:

- Verify the candidate on staging and get product sign-off.
- Check the key user journeys changed by the release, including the relevant platform(s).
- Confirm the PR's CI is green: Flutter analysis/build checks and any relevant tests. Resolve failures before promotion.
- Check for regressions in adjacent critical flows and confirm there are no known release-blocking issues.

## Current manual release steps

1. Confirm the production candidate has been reviewed and approved. Ensure the git working tree is clean (`git status`) and you are on an up-to-date `main` branch.
2. Run `make release` and choose the version when prompted. The script updates package versions, commits the change, creates an annotated `vX.Y.Z+BUILD` tag, and pushes the commit and tag to `origin`.
3. Open the [GitHub Releases](https://github.com/totem-technologies/totem_app/releases) page. The tag starts a draft release and CI builds staging and production Android/iOS artifacts.
4. **iOS:** The artifacts are automatically uploaded to App Store Connect. After processing, assign the build to the intended TestFlight groups.
5. **Android:** The artifacts are automatically uploaded to Google Play Console. In the console, promote it to the intended groups/track.
6. **Web:** the pushed tag deploys staging. **Publishing** the GitHub draft triggers the production web deployment.
7. Verify the production release on the affected platforms and record the outcome.

## Web exception visibility

Flutter 3.50.0's generated JavaScript entrypoint loader creates a classic script
without `crossOrigin`. Because Django serves the page and the Worker serves the
entrypoint on a different origin, browsers can redact uncaught errors as
`Script error.` even when the asset response permits CORS.

`scripts/web_build.dart` patches the generated bootstrap and its inline copy in
`index.html` before deployment, setting anonymous CORS before the entrypoint
request. It requires the pinned Flutter version and fails the build if the
expected loader shape changes. The generated Dart deferred-script loader already
sets anonymous CORS in the inspected release build. Flutter's wasm path uses
module loading rather than this classic-script path. Third-party scripts without
CORS, browser extensions, and failures before Sentry initializes can still lack
usable exception details.

The staging and production Worker `main.dart.js` responses were checked on
2026-12-30: both returned `Access-Control-Allow-Origin: *` and
`Cache-Control: public, max-age=0, must-revalidate`. These headers apply to
public static assets, not authenticated APIs. Recheck after infrastructure
changes. Stable asset URLs and clients already running across a deployment can
still result in mixed versions; cache revalidation alone is not an atomic
versioning guarantee.

Tagged staging and published production builds generate source maps and upload
them via `sentry_dart_plugin` before deployment, with the same release and dist
passed to the build and upload. Upload success does not prove symbolication.
For a release candidate, use a separately deployed test-only build and confirm
actual Sentry events for cross-origin classic JavaScript, Dart, unhandled promise
rejection, Flutter framework, and async callback exceptions. Check messages,
frames, source lines where supported, release and environment on Chromium and
Safari/WebKit, including JavaScript fallback and wasm where supported; test a
physical iPhone when available. Use distinct page and script origins. Never add
exception triggers to production functionality. WebAssembly symbolication,
deferred bundles, and third-party frames must be verified against received
events rather than assumed from the presence of maps.
