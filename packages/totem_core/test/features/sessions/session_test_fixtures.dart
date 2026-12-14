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
SessionDetailSchema testSession({DateTime? start}) {
  return SessionDetailSchema(
    slug: 'test-session',
    title: 'Test session',
    space: MobileSpaceDetailSchema(
      slug: 'test-space',
      title: 'Test Space',
      imageLink: null,
      shortDescription: 'A test space.',
      content: '',
      author: PublicUserSchema(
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
    duration: 60,
    start: start ?? DateTime(2024, 6, 1),
    attending: true,
    open: true,
    started: true,
    cancelled: false,
    joinable: true,
    ended: false,
    rsvpUrl: '',
    joinUrl: null,
    subscribeUrl: '',
    calLink: '',
    subscribed: false,
    userTimezone: null,
    meetingProvider: MeetingProviderEnum.livekit,
  );
}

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
