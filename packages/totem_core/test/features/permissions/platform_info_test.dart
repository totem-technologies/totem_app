import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/permissions/platform_info.dart';

void main() {
  group('WebPlatform.fromUserAgent', () {
    test('recognizes Chrome on macOS', () {
      _checkUserAgent(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
        'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/129.0.0.0 '
        'Safari/537.36',
        browser: WebBrowser.chrome,
        os: HostOs.macos,
      );
    });

    test('recognizes Edge instead of its Chromium base on Windows', () {
      _checkUserAgent(
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/129.0.0.0 Safari/537.36 Edg/129.0.0.0',
        browser: WebBrowser.edge,
        os: HostOs.windows,
      );
    });

    test('distinguishes Chrome from Safari on iOS', () {
      _checkUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/129.0.6668.69 '
        'Mobile/15E148 Safari/604.1',
        browser: WebBrowser.chrome,
        os: HostOs.ios,
      );
      _checkUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 '
        'Mobile/15E148 Safari/604.1',
        browser: WebBrowser.safari,
        os: HostOs.ios,
      );
    });

    test('recognizes Firefox on Android', () {
      _checkUserAgent(
        'Mozilla/5.0 (Android 14; Mobile; rv:131.0) Gecko/131.0 '
        'Firefox/131.0',
        browser: WebBrowser.firefox,
        os: HostOs.android,
      );
    });

    test('marks an Instagram browser on iOS as in-app', () {
      _checkUserAgent(
        'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 '
        'Instagram 341.0.0.29.104 (iPhone14,5; iOS 17_5; en_US; en)',
        browser: WebBrowser.other,
        os: HostOs.ios,
        inApp: true,
      );
    });

    test(
      'marks Facebook Android WebView as in-app despite its Chrome token',
      () {
        _checkUserAgent(
          'Mozilla/5.0 (Linux; Android 14; Pixel 8 Build/AP2A.240805.005; wv) '
          'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 '
          'Chrome/127.0.6533.103 Mobile Safari/537.36 '
          '[FB_IAB/FB4A;FBAV/478.0.0.42.115;]',
          browser: WebBrowser.chrome,
          os: HostOs.android,
          inApp: true,
        );
      },
    );

    test('does not mistake Samsung Internet for Chrome', () {
      _checkUserAgent(
        'Mozilla/5.0 (Linux; Android 14; SM-S921B) AppleWebKit/537.36 '
        '(KHTML, like Gecko) SamsungBrowser/25.0 Chrome/121.0.0.0 '
        'Mobile Safari/537.36',
        browser: WebBrowser.other,
        os: HostOs.android,
      );
    });
  });

  group('iPadOS desktop-class Safari', () {
    // iPadOS 13+ sends the macOS user agent by default.
    const ua =
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
        'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 '
        'Safari/605.1.15';

    test('reports macOS, with touch only as a hint', () {
      final info = WebPlatform.fromUserAgent(ua, maxTouchPoints: 5);
      check(info.os).equals(HostOs.macos);
      check(info.browser).equals(WebBrowser.safari);
      check(info.inAppBrowser).isFalse();
      check(info.hasTouchScreen).isTrue();
    });

    test('a Mac reports no touchscreen', () {
      check(WebPlatform.fromUserAgent(ua).hasTouchScreen).isFalse();
    });
  });
}

void _checkUserAgent(
  String userAgent, {
  required WebBrowser browser,
  required HostOs os,
  bool inApp = false,
}) {
  final info = WebPlatform.fromUserAgent(userAgent);
  check(info.browser).equals(browser);
  check(info.os).equals(os);
  check(info.inAppBrowser).equals(inApp);
}
