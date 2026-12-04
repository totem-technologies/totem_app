import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:totem_core/features/sessions/transport/session_transport.dart';
import 'fake_session_transport.dart';

void main() {
  test('claim transfers the existing connection exactly once', () async {
    final transport = FakeSessionTransport();
    await transport.connect('url', 'token');
    final lease = ConnectedSessionLease(transport);
    addTearDown(() async {
      await lease.dispose();
      await transport.dispose();
    });
    final claimed = lease.claim();
    check(identical(claimed, transport)).isTrue();
    check(lease.claim).throws<StateError>();
    await lease.dispose();
    check(transport.underlyingDisposals).equals(0);
    check(transport.connectCalls).equals(1);
    await claimed.dispose();
    await claimed.dispose();
    check(transport.underlyingDisposals).equals(1);
  });

  test('unclaimed or disconnected offers have a single cleanup path', () async {
    final transport = FakeSessionTransport();
    await transport.connect('url', 'token');
    final lease = ConnectedSessionLease(transport);
    addTearDown(() async {
      await lease.dispose();
      await transport.dispose();
    });
    await transport.disconnect();
    check(lease.claim).throws<StateError>();
    await lease.dispose();
    await lease.dispose();
    check(transport.underlyingDisposals).equals(1);
  });
}
