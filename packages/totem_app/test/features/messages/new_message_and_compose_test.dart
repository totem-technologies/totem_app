import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:material_ui/material_ui.dart';
import 'package:totem_app/features/messages/screens/new_message_screen.dart';
import 'package:totem_app/features/messages/screens/session_participants_screen.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/providers/compose_to_participants_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

void main() {
  test(
    'compose provider seeds recipients once, toggles selection, and sends',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final provider = composeToParticipantsProvider('session');
      final subscription = container.listen(provider, (_, _) {});
      addTearDown(subscription.close);
      final notifier = container.read(provider.notifier);

      notifier.seedRecipients(['one', 'two']);
      notifier.seedRecipients(['ignored']);
      check(container.read(provider).selected).deepEquals({'one', 'two'});

      notifier.toggleRecipient('one');
      check(container.read(provider).selected).deepEquals({'two'});

      final sending = notifier.send('hello');
      check(container.read(provider).isSending).isTrue();
      check(await sending).isTrue();
      check(container.read(provider).isSending).isFalse();
    },
  );

  testWidgets('session participants displays server-provided participants', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(
            _SessionParticipantsRepository(),
          ),
        ],
        child: MaterialApp(
          home: SessionParticipantsScreen(session: _session()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    check(tester.widgetList(find.text('Server participant'))).length.equals(1);
    check(tester.widgetList(find.text('Vanessa'))).length.equals(0);
    check(tester.widgetList(find.text('PARTICIPANTS · 1'))).length.equals(1);
  });

  testWidgets('new message loads the next server page', (tester) async {
    final repository = _PagedMessagesRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(home: NewMessageScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();

    check(repository.offsets).deepEquals([0, 1]);
    check(
      tester.widgetList(find.text('Second page recipient')),
    ).length.equals(1);
  });

  testWidgets('new message displays the live empty-recipient state', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
          messagesRepositoryProvider.overrideWithValue(
            _EmptyMessagesRepository(),
          ),
        ],
        child: const MaterialApp(home: NewMessageScreen()),
      ),
    );
    await tester.pumpAndSettle();

    check(
      tester.widgetList(find.text('No recipients found.')),
    ).length.equals(1);
    check(tester.widgetList(find.text('Vanessa'))).length.equals(0);
  });
}

SessionDetailSchema _session() => SessionDetailSchema(
  slug: 'session-slug',
  title: 'Test session',
  space: MobileSpaceDetailSchema(
    slug: 'space',
    title: 'Space',
    imageLink: null,
    shortDescription: '',
    content: '',
    category: null,
    recurring: null,
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      dateCreated: DateTime(2024),
      name: Omittable('Keeper'),
      slug: Omittable('keeper'),
      profileAvatarSeed: 'seed',
    ),
    subscribers: 0,
    price: 0,
    nextEvents: const [],
  ),
  content: '',
  seatsLeft: 1,
  duration: 60,
  start: DateTime(2025),
  attending: false,
  open: true,
  started: false,
  cancelled: false,
  joinable: false,
  ended: false,
  rsvpUrl: '',
  joinUrl: null,
  subscribeUrl: '',
  calLink: '',
  subscribed: null,
  userTimezone: null,
  meetingProvider: MeetingProviderEnum.livekit,
);

class _TestAuthController extends AuthController {
  @override
  AuthState build() => AuthState.unauthenticated();

  @override
  bool get isAuthenticated => false;

  @override
  UserSchema? get user => state.user;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> logout() async {}
}

class _SessionParticipantsRepository implements MessagesRepository {
  @override
  Future<PagedSessionParticipantSchema> getSessionParticipants(
    String sessionSlug, {
    String? search,
    int limit = 50,
    int offset = 0,
  }) async => const PagedSessionParticipantSchema(
    items: [
      SessionParticipantSchema(
        name: 'Server participant',
        slug: null,
        profileAvatarSeed: 'server-seed',
        profileImage: null,
      ),
    ],
    count: 1,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PagedMessagesRepository implements MessagesRepository {
  final offsets = <int>[];

  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    offsets.add(offset);
    return PagedRecipientSchema(
      items: [
        RecipientSchema(
          name: offset == 0 ? 'First page recipient' : 'Second page recipient',
          slug: 'recipient-$offset',
          profileAvatarSeed: 'seed-$offset',
          profileImage: null,
          recentSessionTitle: null,
          recentSessionStart: null,
          recentSessionSlug: null,
          allowedActions: const [],
        ),
      ],
      count: offset == 0 ? 51 : 51,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyMessagesRepository implements MessagesRepository {
  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) async => const PagedRecipientSchema(items: [], count: 0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
