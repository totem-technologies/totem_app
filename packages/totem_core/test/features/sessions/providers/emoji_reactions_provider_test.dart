import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/presentation/session_presentation_effects.dart';
import 'package:totem_core/features/sessions/providers/emoji_reactions_provider.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/emoji_bar.dart';

void main() {
  group('EmojiReactions Provider', () {
    test('limits history to 10 items (FIFO)', () async {
      var now = DateTime.utc(2026);
      final container = ProviderContainer(
        overrides: [emojiReactionClockProvider.overrideWithValue(() => now)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(emojiReactionsProvider.notifier);

      for (var i = 0; i < 11; i++) {
        await notifier.emitIncomingReaction('user1', 'emoji_$i');
        now = now.add(const Duration(milliseconds: 310));
      }

      final reactions = container.read(emojiReactionsProvider);
      check(reactions).length.equals(10);
      check(reactions.first.emoji).equals('emoji_1');
      check(reactions.last.emoji).equals('emoji_10');
    });
  });

  test('reaction presentation state can be updated by its UI owner', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(emojiReactionsProvider.notifier);
    await notifier.emitIncomingReaction('user1', '👍');
    final reaction = container.read(emojiReactionsProvider).single;

    notifier
      ..markDisplayed(reaction)
      ..remove(reaction);

    check(container.read(emojiReactionsProvider)).isEmpty();
  });

  group('Session reaction presentation', () {
    Future<ProviderContainer> pumpPresentation(
      WidgetTester tester, {
      bool listening = false,
    }) async {
      final presentationEntry = OverlayEntry(
        builder: (_) =>
            const SessionReactionPresentation(child: SizedBox.expand()),
      );
      addTearDown(() async {
        presentationEntry
          ..remove()
          ..dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: listening
              ? [
                  resolveCurrentScreenProvider.overrideWithValue(
                    RoomScreen.listening,
                  ),
                ]
              : const [],
          child: MaterialApp(
            home: Overlay(
              key: emojiReactionOverlayKey,
              initialEntries: [presentationEntry],
            ),
          ),
        ),
      );
      return ProviderScope.containerOf(
        tester.element(find.byKey(emojiReactionOverlayKey)),
      );
    }

    testWidgets('marks, renders, and removes a reaction after presentation', (
      tester,
    ) async {
      final container = await pumpPresentation(tester);
      final notifier = container.read(emojiReactionsProvider.notifier);
      await notifier.emitIncomingReaction('user1', '🔥');
      await tester.pump();

      check(
        container.read(emojiReactionsProvider).single.displayed,
      ).equals(true);
      check(tester.widgetList(find.text('🔥'))).length.equals(1);

      await tester.pump(const Duration(seconds: 4));
      await tester.pump();
      check(container.read(emojiReactionsProvider)).isEmpty();
      check(tester.widgetList(find.text('🔥'))).isEmpty();
    });

    testWidgets('cleans up an active reaction when its owner unmounts', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      var showPresentation = true;
      late StateSetter updatePresentation;
      final presentationEntry = OverlayEntry(
        builder: (_) => StatefulBuilder(
          builder: (context, setState) {
            updatePresentation = setState;
            return showPresentation
                ? const SessionReactionPresentation(child: SizedBox.expand())
                : const SizedBox.shrink();
          },
        ),
      );
      addTearDown(() async {
        presentationEntry
          ..remove()
          ..dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      });
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Overlay(
              key: emojiReactionOverlayKey,
              initialEntries: [presentationEntry],
            ),
          ),
        ),
      );

      await container
          .read(emojiReactionsProvider.notifier)
          .emitIncomingReaction('user1', '💜');
      await tester.pump();
      check(
        container.read(emojiReactionsProvider).single.displayed,
      ).equals(true);
      check(tester.widgetList(find.text('💜'))).length.equals(1);

      updatePresentation(() => showPresentation = false);
      await tester.pump();
      check(container.read(emojiReactionsProvider)).isEmpty();

      await tester.pump(const Duration(seconds: 4));
      check(container.read(emojiReactionsProvider)).isEmpty();
      check(tester.widgetList(find.text('💜'))).isEmpty();
    });

    testWidgets('drops a reaction while the app is hidden', (tester) async {
      final container = await pumpPresentation(tester);
      final notifier = container.read(emojiReactionsProvider.notifier);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      try {
        await notifier.emitIncomingReaction('user1', '👏');
        await tester.pump();
        check(container.read(emojiReactionsProvider)).isEmpty();
        check(tester.widgetList(find.text('👏'))).isEmpty();
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        check(tester.widgetList(find.text('👏'))).isEmpty();
      } finally {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
      }
    });

    testWidgets('presents reactions while listening', (tester) async {
      final container = await pumpPresentation(tester, listening: true);
      await container
          .read(emojiReactionsProvider.notifier)
          .emitIncomingReaction('user1', '🎉');
      await tester.pump();
      check(tester.widgetList(find.text('🎉'))).length.equals(1);
      await tester.pump(const Duration(seconds: 4));
      check(container.read(emojiReactionsProvider)).isEmpty();
      check(tester.widgetList(find.text('🎉'))).isEmpty();
    });
  });

  group('participantEmojis Provider', () {
    test('filters emojis by participant identity', () async {
      var now = DateTime.utc(2026);
      final container = ProviderContainer(
        overrides: [emojiReactionClockProvider.overrideWithValue(() => now)],
      );
      addTearDown(container.dispose);
      final notifier = container.read(emojiReactionsProvider.notifier);

      await notifier.emitIncomingReaction('user1', '👍');
      await notifier.emitIncomingReaction('user2', '❤️');
      now = now.add(const Duration(milliseconds: 310));
      await notifier.emitIncomingReaction('user1', '🔥');

      final user1Emojis = container.read(participantEmojisProvider('user1'));
      final user2Emojis = container.read(participantEmojisProvider('user2'));
      final user3Emojis = container.read(participantEmojisProvider('user3'));

      check(user1Emojis).deepEquals(['👍', '🔥']);
      check(user2Emojis).deepEquals(['❤️']);
      check(user3Emojis).isEmpty();
    });
  });
}
