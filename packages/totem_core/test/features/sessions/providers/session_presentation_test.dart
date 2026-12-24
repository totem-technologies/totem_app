import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

void main() {
  testWidgets('direct chat intent resets when entering another session', (
    tester,
  ) async {
    Widget sessionRoute(String slug) => ProviderScope(
      key: ValueKey(slug),
      overrides: [sessionScopeProvider.overrideWith((_) => null)],
      child: Consumer(
        builder: (context, ref, _) =>
            Text(ref.watch(sessionPresentationProvider).panel.name),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: sessionRoute('first'))),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.text('none')),
    );
    final before = container.read(sessionPresentationProvider);
    container.read(sessionPresentationProvider.notifier).openDirectChat();
    final after = container.read(sessionPresentationProvider);
    await tester.pump();

    check(after.panel).equals(SessionPanel.chat);
    check(after.directChatRequest).equals(before.directChatRequest + 1);
    check(find.text('chat').evaluate()).isNotEmpty();

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp(home: sessionRoute('second'))),
    );
    check(find.text('none').evaluate()).isNotEmpty();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });
}
