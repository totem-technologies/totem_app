import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/features/sessions/providers/session_direct_panel_provider.dart';

void main() {
  test('selecting and clearing a conversation updates the selected ID', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final selectedIds = <String?>[];
    container.listen(sessionDirectPanelProvider, (previous, next) {
      selectedIds.add(next.conversationId);
    });

    container.read(sessionDirectPanelProvider.notifier)
      ..selectConversation('conversation-1')
      ..clearConversation();

    check(selectedIds).deepEquals(['conversation-1', null]);
  });
}
