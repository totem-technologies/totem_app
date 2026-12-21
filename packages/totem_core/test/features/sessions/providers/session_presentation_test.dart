import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

void main() {
  test('openDirectChat opens chat and emits a direct-mode request', () {
    final container = ProviderContainer(
      overrides: [sessionScopeProvider.overrideWith((ref) => null)],
    );
    addTearDown(container.dispose);

    final before = container.read(sessionPresentationProvider);
    container.read(sessionPresentationProvider.notifier).openDirectChat();
    final after = container.read(sessionPresentationProvider);

    check(after.panel).equals(SessionPanel.chat);
    check(after.directChatRequest).equals(before.directChatRequest + 1);
  });
}
