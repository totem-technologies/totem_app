import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

void main() {
  test('replacing chat with prompts rejects a stale dismissal', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final controller = container.read(sessionPresentationProvider.notifier)
      ..openPanel(SessionPanel.chat);
    final chat = container.read(sessionPresentationProvider);
    controller.openPanel(SessionPanel.chat);
    check(
      container.read(sessionPresentationProvider).revision,
    ).equals(chat.revision);

    controller.openPanel(SessionPanel.prompts);
    final prompts = container.read(sessionPresentationProvider);
    controller.closePanel(expectedRevision: chat.revision);
    check(
      container.read(sessionPresentationProvider).panel,
    ).equals(SessionPanel.prompts);
    check(
      container.read(sessionPresentationProvider).revision,
    ).equals(prompts.revision);

    controller.togglePanel(SessionPanel.prompts);
    check(
      container.read(sessionPresentationProvider).panel,
    ).equals(SessionPanel.none);
  });
  test('a replacement entry has fresh panels and unread threads', () {
    final root = ProviderContainer();
    addTearDown(root.dispose);
    ProviderContainer entry() => ProviderContainer(
      parent: root,
      overrides: [sessionScopeProvider.overrideWithValue(null)],
    );
    final first = entry();
    first
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.chat);
    first.read(sessionChatUnreadThreadsProvider.notifier).markUnread(null);
    final second = entry();
    addTearDown(second.dispose);
    check(
      second.read(sessionPresentationProvider).panel,
    ).equals(SessionPanel.none);
    check(second.read(sessionChatUnreadThreadsProvider)).isEmpty();
    first.dispose();
    second
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.prompts);
    check(
      second.read(sessionPresentationProvider).panel,
    ).equals(SessionPanel.prompts);
  });
}
