import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

class TestAdmittedSessionParticipantIdentities
    extends AdmittedSessionParticipantIdentities {
  TestAdmittedSessionParticipantIdentities(this.identities);

  final Set<String> identities;

  @override
  Set<String> build() => Set.unmodifiable(identities);
}

/// A minimal session used by speaking and listening turn screen tests.
SessionDetailSchema testSession({
  String slug = 'test-session',
  String title = 'Test session',
  String spaceSlug = 'test-space',
  String spaceTitle = 'Test Space',
  String? keeperSlug,
  String? keeperName,
  DateTime? start,
  int duration = 60,
  bool ended = false,
}) {
  return SessionDetailSchema(
    slug: slug,
    title: title,
    space: MobileSpaceDetailSchema(
      slug: spaceSlug,
      title: spaceTitle,
      imageLink: null,
      shortDescription: 'A test space.',
      content: '',
      author: PublicUserSchema(
        slug: keeperSlug == null
            ? const Omittable.absent()
            : Omittable(keeperSlug),
        name: keeperName == null
            ? const Omittable.absent()
            : Omittable(keeperName),
        profileAvatarType: ProfileAvatarTypeEnum.td,
        dateCreated: DateTime(2024),
      ),
      category: null,
      subscribers: 0,
      recurring: null,
      price: 0,
      nextEvents: const [],
    ),
    content: '',
    seatsLeft: 10,
    duration: duration,
    start: start ?? DateTime(2024, 6, 1),
    attending: true,
    open: true,
    started: true,
    cancelled: false,
    joinable: true,
    ended: ended,
    rsvpUrl: '',
    joinUrl: null,
    subscribeUrl: '',
    calLink: '',
    subscribed: false,
    userTimezone: null,
    meetingProvider: MeetingProviderEnum.livekit,
  );
}

SessionDetailSchema testSessionWithElapsed(
  DateTime now, {
  Duration elapsed = const Duration(minutes: 5),
  int duration = 10,
  String slug = 'test-session',
  bool ended = false,
}) => testSession(
  slug: slug,
  start: now.subtract(elapsed),
  duration: duration,
  ended: ended,
);

AuthState testAuthenticatedState({
  String slug = 'user-1',
  bool isStaff = false,
}) {
  return AuthState.authenticated(
    user: UserSchema(
      email: 'test@test.com',
      name: const Omittable('Test User'),
      slug: Omittable(slug),
      profileAvatarType: ProfileAvatarTypeEnum.td,
      circleCount: 0,
      dateCreated: DateTime.utc(2024),
      isStaff: isStaff,
    ),
  );
}
