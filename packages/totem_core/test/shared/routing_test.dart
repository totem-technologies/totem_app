import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/shared/routing.dart';

void main() {
  test('parses supported links and rejects unrelated URLs', () {
    const cases = <(String, String?)>[
      (
        'https://www.totem.org/spaces/event/tmf470ckp?utm_source=app&utm_medium=share',
        '/spaces/event/tmf470ckp',
      ),
      ('https://totem.org/spaces/event/abc123', '/spaces/event/abc123'),
      (
        'https://totem.org/spaces/my-space/event/abc123',
        '/spaces/my-space/session/abc123',
      ),
      ('https://totem.org/spaces/my-space', '/spaces/my-space'),
      ('https://totem.kbl.io/spaces/event/abc123', '/spaces/event/abc123'),
      ('https://totem.org/blog/my-post', '/blog/my-post'),
      ('https://totem.org/keeper/john', '/keeper/john'),
      ('https://external.com/spaces/event/abc', null),
      ('https://totem.org/', null),
      ('https://totem.org', null),
      ('https://totem.org/unknown/path', null),
    ];

    for (final (url, expected) in cases) {
      check(RoutingUtils.parseTotemDeepLink(url)).equals(expected);
    }
  });
}
