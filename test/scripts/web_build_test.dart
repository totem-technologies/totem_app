import 'dart:io';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../scripts/web_build.dart';

void main() {
  test('patches the bootstrap script and its inline HTML copy', () {
    const marker = 'r.type="application/javascript",s&&(r.nonce=s);let t=e;';
    const replacement =
        'r.type="application/javascript",r.crossOrigin="anonymous",'
        's&&(r.nonce=s);let t=e;';
    check(
      patchCrossOriginScriptTag('bootstrap: $marker'),
    ).equals('bootstrap: $replacement');
    check(
      patchCrossOriginScriptTag('<script>$marker</script>'),
    ).equals('<script>$replacement</script>');
  });

  test('fails closed when the generated Flutter loader shape changes', () {
    check(
      () => patchCrossOriginScriptTag('no loader marker'),
    ).throws<StateError>();
    check(
      () => patchCrossOriginScriptTag(
        'r.type="application/javascript",s&&(r.nonce=s);let t=e; '
        'r.type="application/javascript",s&&(r.nonce=s);let t=e;',
      ),
    ).throws<StateError>();
  });

  test('selects Flutter from the Dart SDK rather than PATH', () {
    final separator = Platform.pathSeparator;
    final ciRoot = '/ci/flutter'.replaceAll('/', separator);
    final ciDart =
        '$ciRoot${separator}bin${separator}cache${separator}dart-sdk${separator}bin${separator}dart';
    final ciFlutter =
        '$ciRoot${separator}bin${separator}flutter${Platform.isWindows ? '.bat' : ''}';
    check(
      flutterForDart(ciDart, (path) => path == ciFlutter),
    ).equals(ciFlutter);
    check(() => flutterForDart(ciDart, (_) => false)).throws<StateError>();

    final versionedRoot = '/home/user/custom/versions/3.50.0'.replaceAll(
      '/',
      separator,
    );
    final versionedDart =
        '$versionedRoot${separator}bin${separator}cache${separator}dart-sdk${separator}bin${separator}dart';
    final versionedFlutter =
        '$versionedRoot${separator}bin${separator}flutter${Platform.isWindows ? '.bat' : ''}';
    check(
      flutterForDart(versionedDart, (path) => path == versionedFlutter),
    ).equals(versionedFlutter);
    check(
      () => flutterForDart(versionedDart, (_) => false),
    ).throws<StateError>();

    check(
      () => flutterForDart(
        '${separator}usr${separator}bin${separator}dart',
        (_) => true,
      ),
    ).throws<StateError>();
  });

  test('rejects missing or unknown web environment configuration', () {
    check(assetBaseForEnvironment(readEnvironment([]))).isNull();
    check(assetBaseForEnvironment(readEnvironment(['API_URL=x']))).isNull();
    check(
      assetBaseForEnvironment(readEnvironment(['ENVIRONMENT=unknown'])),
    ).isNull();
    check(
      assetBaseForEnvironment(readEnvironment(['ENVIRONMENT="staging"'])),
    ).equals('https://totem-web-staging.lopkerk.workers.dev/');
  });

  test('requires a valid Flutter version in the root version file', () {
    check(expectedFlutterVersionFromConfig('3.50.0\n')).equals('3.50.0');
    check(() => expectedFlutterVersionFromConfig(null)).throws<StateError>();
    check(() => expectedFlutterVersionFromConfig('')).throws<StateError>();
    check(
      () => expectedFlutterVersionFromConfig('{"flutter":"3.50.0"}'),
    ).throws<StateError>();
    check(() => expectedFlutterVersionFromConfig('  ')).throws<StateError>();
    check(
      () => expectedFlutterVersionFromConfig('stable'),
    ).throws<StateError>();
    check(() => expectedFlutterVersionFromConfig('3.50')).throws<StateError>();
  });

  test('detects installed Flutter version mismatches against version file', () {
    final expected = expectedFlutterVersionFromConfig('3.50.0');
    check(
      installedVersionMatches(expected, 0, '{"flutterVersion": "3.50.0"}'),
    ).isTrue();
    check(
      installedVersionMatches(expected, 0, '{"flutterVersion": "3.44.0"}'),
    ).isFalse();
    check(installedVersionMatches(expected, 0, '{}')).isFalse();
    check(
      installedVersionMatches(expected, 1, '{"flutterVersion": "3.50.0"}'),
    ).isFalse();
  });
}
