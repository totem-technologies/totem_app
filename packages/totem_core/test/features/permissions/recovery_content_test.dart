import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/permissions/platform_info.dart';
import 'package:totem_core/features/permissions/ui/recovery_content.dart';

const _ios = IosApp();
const _android = AndroidApp();

WebPlatform _web(
  WebBrowser browser, {
  HostOs os = HostOs.macos,
  bool touch = false,
  bool inApp = false,
}) => WebPlatform(
  browser: browser,
  os: os,
  hasTouchScreen: touch,
  inAppBrowser: inApp,
);

void main() {
  test('blocked native permission directs the user to device Settings', () {
    for (final platform in [_ios, _android]) {
      final content = recoveryContent(
        MediaKind.microphone,
        MediaPermission.blocked,
        null,
        platform,
      );
      check(content.action).equals(RecoveryAction.openAppSettings);
      check(content.actionLabel).equals('Open Settings');
      final steps = content.sections
          .expand((section) => section.steps)
          .join(' ');
      check(steps).contains('Settings');
      if (platform == _android) {
        check(steps).contains('Permissions');
        check(steps).contains('Allow');
      } else {
        check(steps).contains('Microphone');
      }
    }
  });

  test('camera guidance explains that camera access is optional', () {
    final content = recoveryContent(
      MediaKind.camera,
      MediaPermission.unknown,
      null,
      _ios,
    );

    check(content.message.toLowerCase()).contains('optional');
    check(content.message.toLowerCase()).contains('turn it off any time');
  });

  group('browser site settings', () {
    test('WS1: Chrome and Edge pick the change up without a reload', () {
      for (final browser in [WebBrowser.chrome, WebBrowser.edge]) {
        for (final os in [HostOs.macos, HostOs.android]) {
          final steps = recoveryContent(
            MediaKind.camera,
            MediaPermission.blocked,
            null,
            _web(browser, os: os),
          ).sections.expand((section) => section.steps);
          check(steps.any((step) => step.contains('Reload'))).isFalse();
        }
      }
    });

    test('Safari with a macOS user agent shows Mac and iPad steps', () {
      final content = recoveryContent(
        MediaKind.camera,
        MediaPermission.blocked,
        null,
        _web(WebBrowser.safari),
      );
      check(
        content.sections.map((s) => s.heading),
      ).deepEquals(['On a Mac', 'On an iPad']);
    });

    test('Mac Safari recovery uses Website settings and reloads', () {
      final content = recoveryContent(
        MediaKind.microphone,
        MediaPermission.blocked,
        null,
        _web(WebBrowser.safari),
      );
      final steps = content.sections.first.steps.join(' ');
      check(steps).contains('Websites');
      check(steps.toLowerCase()).contains('reload');
    });

    test('touch only puts the iPad steps first', () {
      final content = recoveryContent(
        MediaKind.camera,
        MediaPermission.blocked,
        null,
        _web(WebBrowser.safari, touch: true),
      );
      check(
        content.sections.map((s) => s.heading),
      ).deepEquals(['On an iPad', 'On a Mac']);
    });

    test('Safari on iPhone shows one set of steps', () {
      final content = recoveryContent(
        MediaKind.camera,
        MediaPermission.blocked,
        null,
        _web(WebBrowser.safari, os: HostOs.ios),
      );
      check(content.sections).length.equals(1);
    });

    test('WF2: Firefox says to reload', () {
      final content = recoveryContent(
        MediaKind.microphone,
        MediaPermission.blocked,
        null,
        _web(WebBrowser.firefox),
      );
      check(
        content.sections.single.steps.last.toLowerCase(),
      ).contains('reload');
    });

    test('W8: Chrome on Android mentions the Android app permission', () {
      final content = recoveryContent(
        MediaKind.microphone,
        MediaPermission.blocked,
        null,
        _web(WebBrowser.chrome, os: HostOs.android),
      );
      check(content.helper).isNotNull().contains('Android Settings');
    });

    test('web blocked offers to check again', () {
      final content = recoveryContent(
        MediaKind.microphone,
        MediaPermission.blocked,
        null,
        _web(WebBrowser.chrome),
      );
      check(content.canCheckAgain).isTrue();
    });
  });

  group('system privacy settings', () {
    test('WC3: macOS points at System Settings and names the browser', () {
      final content = recoveryContent(
        MediaKind.camera,
        MediaPermission.blockedBySystem,
        null,
        _web(WebBrowser.chrome),
      );
      final steps = content.sections.single.steps.join(' ');
      check(steps).contains('System Settings');
      check(steps).contains('Chrome');
    });

    test('Windows points at Privacy & security', () {
      final content = recoveryContent(
        MediaKind.camera,
        MediaPermission.blockedBySystem,
        null,
        _web(WebBrowser.edge, os: HostOs.windows),
      );
      check(
        content.sections.single.steps.join(' '),
      ).contains('Privacy & security');
    });
  });

  test('an unknown iOS browser is never named as one', () {
    final platform = _web(WebBrowser.other, os: HostOs.ios);
    for (final permission in [
      MediaPermission.blocked,
      MediaPermission.blockedBySystem,
    ]) {
      final content = recoveryContent(
        MediaKind.camera,
        permission,
        null,
        platform,
      );
      final text = [
        ...content.sections.expand((section) => section.steps),
        ?content.helper,
      ].join(' ');
      check(text).not((it) => it.contains('Apps → your browser'));
      check(text).contains("the browser you're using");
    }
  });

  test('iOS browsers other than Safari reload first', () {
    final content = recoveryContent(
      MediaKind.microphone,
      MediaPermission.blocked,
      null,
      _web(WebBrowser.chrome, os: HostOs.ios),
    );
    check(content.sections.single.steps.first).equals('Reload the page.');
    // iOS lists apps under Apps only from iOS 18, so no path is given.
    check(content.helper).isNotNull()
      ..contains('find Chrome')
      ..not((it) => it.contains('Apps'));
  });

  test('W8: an unknown Android browser also points at Android settings', () {
    final content = recoveryContent(
      MediaKind.camera,
      MediaPermission.blocked,
      null,
      _web(WebBrowser.other, os: HostOs.android),
    );
    check(content.helper).isNotNull().contains("the browser you're using");
  });

  test('W8: Firefox on Android also points at Android settings', () {
    final content = recoveryContent(
      MediaKind.microphone,
      MediaPermission.blocked,
      null,
      _web(WebBrowser.firefox, os: HostOs.android),
    );
    check(content.sections.single.steps.first).startsWith('Tap');
    check(content.helper).isNotNull().contains('Apps → Firefox');
  });

  test('retry messages leave the action to the Try again button', () {
    for (final problem in DeviceProblem.values) {
      final content = recoveryContent(
        MediaKind.camera,
        MediaPermission.granted,
        problem,
        _ios,
      );
      check(content.actionLabel).equals('Try again');
      check(
        content.message.toLowerCase(),
      ).not((it) => it.contains('try again'));
    }
  });

  test('X9: in use and not found read differently', () {
    final inUse = recoveryContent(
      MediaKind.camera,
      MediaPermission.granted,
      DeviceProblem.inUse,
      _android,
    );
    final notFound = recoveryContent(
      MediaKind.camera,
      MediaPermission.granted,
      DeviceProblem.notFound,
      _android,
    );
    check(inUse.title).not((it) => it.equals(notFound.title));
    check(inUse.actionLabel).equals('Try again');
  });

  test('in-app browser offers opening the page in a system browser', () {
    final content = recoveryContent(
      MediaKind.microphone,
      MediaPermission.unsupported,
      null,
      _web(WebBrowser.other, os: HostOs.ios, inApp: true),
    );
    check(content.action).equals(RecoveryAction.openInBrowser);
    check(content.message).contains('Safari');
  });

  test('unsupported device explains that media access is unavailable', () {
    final content = recoveryContent(
      MediaKind.microphone,
      MediaPermission.unsupported,
      null,
      const OtherPlatform(),
    );
    check(content.action).equals(RecoveryAction.explainUnsupported);
    check(content.message).contains("doesn't support");
  });
}
